import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config/api_config.dart';
import '../models/prediction.dart';
import '../models/sign_video.dart';

class BdslApiClient {
  const BdslApiClient();

  static http.Client _sharedClient = http.Client();
  static final Map<String, SignLookupResult> _signCache = {};
  static String? _directoryCacheBaseUrl;
  static List<SignVideo>? _directoryCache;

  static void clearSignCache() {
    _signCache.clear();
    _directoryCacheBaseUrl = null;
    _directoryCache = null;
  }

  Future<http.Response> _getWithKeepAlive(
    Uri uri, {
    required Duration timeout,
  }) async {
    try {
      return await _sharedClient.get(uri).timeout(timeout);
    } on http.ClientException {
      // Recover transparently if the server closed an idle keep-alive socket.
      _sharedClient.close();
      _sharedClient = http.Client();
      return await _sharedClient.get(uri).timeout(timeout);
    }
  }

  Future<Map<String, dynamic>> health() async {
    try {
      final response = await _getWithKeepAlive(
        ApiConfig.uri('/health'),
        timeout: const Duration(seconds: 6),
      );
      _ensureSuccess(response);
      return jsonDecode(response.body) as Map<String, dynamic>;
    } on FormatException {
      throw BdslApiException(
        'Invalid backend URL (${ApiConfig.baseUrl}). Tap Change IP to fix.',
      );
    } on TimeoutException {
      throw BdslApiException(
        'Connection timed out (${ApiConfig.baseUrl}). Check Wi-Fi or backend.',
      );
    } on SocketException {
      throw BdslApiException(
        'Cannot reach backend (${ApiConfig.baseUrl}). Make sure server is running.',
      );
    } on http.ClientException {
      throw BdslApiException(
        'Connection error (${ApiConfig.baseUrl}). Check server and Wi-Fi.',
      );
    }
  }

  Future<List<SignVideo>> listSigns() async {
    if (_directoryCacheBaseUrl == ApiConfig.baseUrl &&
        _directoryCache != null) {
      return _directoryCache!;
    }

    try {
      final response = await _getWithKeepAlive(
        ApiConfig.uri('/api/v1/signs'),
        timeout: const Duration(seconds: 10),
      );
      _ensureSuccess(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final rawItems = data['items'] as List<dynamic>? ?? const [];
      final seen = <String>{};
      final items = <SignVideo>[];
      for (final item in rawItems.whereType<Map<String, dynamic>>()) {
        final video = SignVideo.fromJson(item);
        if (video.word.isNotEmpty && seen.add(video.word)) {
          items.add(video);
        }
      }
      final unmodifiable = List<SignVideo>.unmodifiable(items);
      _directoryCacheBaseUrl = ApiConfig.baseUrl;
      _directoryCache = unmodifiable;
      return unmodifiable;
    } on FormatException {
      throw BdslApiException(
        'Invalid backend URL (${ApiConfig.baseUrl}).',
      );
    } on TimeoutException {
      throw const BdslApiException(
        'Sign directory timed out. Please retry.',
      );
    } on SocketException {
      throw BdslApiException(
        'Cannot reach backend (${ApiConfig.baseUrl}).',
      );
    } on http.ClientException {
      throw const BdslApiException(
        'Network connection interrupted. Please retry.',
      );
    }
  }

  Future<SignLookupResult> searchSign(String query) async {
    final trimmed = query.trim();
    final cacheKey = '${ApiConfig.baseUrl}::$trimmed';
    final cached = _signCache[cacheKey];
    if (cached != null) return cached;

    try {
      final response = await _getWithKeepAlive(
        ApiConfig.uri('/api/v1/signs/search', {'q': trimmed}),
        timeout: const Duration(seconds: 10),
      );
      _ensureSuccess(response);
      final result = SignLookupResult.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
      if (_signCache.length >= 256) {
        _signCache.remove(_signCache.keys.first);
      }
      _signCache[cacheKey] = result;
      return result;
    } on FormatException {
      throw BdslApiException(
        'Invalid backend URL (${ApiConfig.baseUrl}).',
      );
    } on TimeoutException {
      throw const BdslApiException('Sign lookup timed out. Please retry.');
    } on SocketException {
      throw BdslApiException(
        'Cannot reach backend (${ApiConfig.baseUrl}).',
      );
    } on http.ClientException {
      throw const BdslApiException(
        'Network connection interrupted. Please retry.',
      );
    }
  }

  Future<PredictionFrame> predictFrames(
    List<Uint8List> frames, {
    int topK = 5,
  }) async {
    final client = http.Client();
    try {
      final request = http.MultipartRequest(
        'POST',
        ApiConfig.uri('/api/v1/predict/frames', {'top_k': '$topK'}),
      );
      request.headers['Connection'] = 'close';
      for (var i = 0; i < frames.length; i++) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'files',
            frames[i],
            filename: 'frame_$i.jpg',
          ),
        );
      }

      final response = await (() async {
        final streamed = await client.send(request);
        return http.Response.fromStream(streamed);
      })().timeout(const Duration(seconds: 95));

      _ensureSuccess(response);
      return PredictionFrame.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    } on TimeoutException {
      throw const BdslApiException(
        'Backend took too long to respond. Please try again.',
      );
    } on SocketException {
      throw BdslApiException(
        'Cannot connect to backend (${ApiConfig.baseUrl}). Check Wi-Fi & server.',
      );
    } on http.ClientException {
      throw const BdslApiException(
        'Connection interrupted while uploading/predicting. Please retry.',
      );
    } finally {
      client.close();
    }
  }

  WebSocketChannel openLiveSocket({int topK = 5, int predictEvery = 8}) {
    return WebSocketChannel.connect(
      ApiConfig.wsUri('/api/v1/ws/live', {
        'top_k': '$topK',
        'predict_every': '$predictEvery',
      }),
    );
  }

  Stream<PredictionFrame> liveEventStream(WebSocketChannel channel) {
    return channel.stream
        .where((event) => event is String)
        .map((event) => jsonDecode(event as String) as Map<String, dynamic>)
        .map(PredictionFrame.fromJson);
  }

  Stream<PredictionFrame> predictionStream(WebSocketChannel channel) {
    return liveEventStream(channel).where((frame) => frame.type == 'prediction');
  }

  void sendFrame(WebSocketChannel channel, Uint8List jpegBytes) {
    channel.sink.add(jpegBytes);
  }

  static String friendlyError(Object error) {
    if (error is BdslApiException) return error.message;
    if (error is FormatException) {
      return 'Invalid backend URL (${ApiConfig.baseUrl}).';
    }
    if (error is TimeoutException) {
      return 'Connection timed out. Check backend & Wi-Fi.';
    }
    if (error is SocketException) {
      return 'Cannot reach backend (${ApiConfig.baseUrl}).';
    }
    final text = '$error';
    if (text.contains('ClientException') ||
        text.contains('WebSocketChannelException') ||
        text.contains('SocketException')) {
      return 'Backend connection problem (${ApiConfig.baseUrl}). Tap Retry.';
    }
    return text;
  }

  static void _ensureSuccess(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw BdslApiException(
        'Backend error ${response.statusCode}: ${response.body}',
      );
    }
  }
}

class BdslApiException implements Exception {
  const BdslApiException(this.message);

  final String message;

  @override
  String toString() => message;
}
