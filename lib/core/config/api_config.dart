import 'package:flutter/services.dart' show rootBundle;

class ApiConfig {
  ApiConfig._();

  static const String _dartDefineBaseUrl = String.fromEnvironment(
    'BDSL_API_BASE',
    defaultValue: '',
  );

  static String _baseUrl = 'http://10.0.2.2:8000';

  static String get baseUrl => _baseUrl;

  static Future<void> load() async {
    if (_dartDefineBaseUrl.trim().isNotEmpty) {
      _baseUrl = _normalizeBaseUrl(_dartDefineBaseUrl);
      return;
    }

    try {
      final envText = await rootBundle.loadString('.env');
      final env = _parseEnv(envText);
      final envBaseUrl = env['BDSL_API_BASE']?.trim();
      if (envBaseUrl != null && envBaseUrl.isNotEmpty) {
        _baseUrl = _normalizeBaseUrl(envBaseUrl);
      }
    } catch (_) {
      _baseUrl = 'http://10.0.2.2:8000';
    }
  }

  static void setBaseUrl(String rawUrl) {
    var trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return;
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    if (!RegExp(r':\d+($|/)').hasMatch(trimmed)) {
      trimmed = '${trimmed.replaceFirst(RegExp(r'/+$'), '')}:8000';
    }
    _baseUrl = _normalizeBaseUrl(trimmed);
  }

  static Uri uri(String path, [Map<String, String>? queryParameters]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$baseUrl$normalizedPath').replace(
      queryParameters: queryParameters,
    );
  }

  static Uri wsUri(String path, [Map<String, String>? queryParameters]) {
    final base = Uri.parse(baseUrl);
    final scheme = base.scheme == 'https' ? 'wss' : 'ws';
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri(
      scheme: scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: normalizedPath,
      queryParameters: queryParameters,
    );
  }

  static String absoluteUrl(String pathOrUrl) {
    if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) {
      return pathOrUrl;
    }
    final normalizedPath = pathOrUrl.startsWith('/') ? pathOrUrl : '/$pathOrUrl';
    return '$baseUrl$normalizedPath';
  }

  static Map<String, String> _parseEnv(String envText) {
    final values = <String, String>{};
    for (final rawLine in envText.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) {
        continue;
      }

      final separatorIndex = line.indexOf('=');
      if (separatorIndex <= 0) {
        continue;
      }

      final key = line.substring(0, separatorIndex).trim();
      var value = line.substring(separatorIndex + 1).trim();
      if ((value.startsWith('"') && value.endsWith('"')) ||
          (value.startsWith("'") && value.endsWith("'"))) {
        value = value.substring(1, value.length - 1);
      }
      values[key] = value;
    }
    return values;
  }

  static String _normalizeBaseUrl(String value) {
    return value.trim().replaceFirst(RegExp(r'/+$'), '');
  }
}
