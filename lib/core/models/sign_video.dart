import '../config/api_config.dart';

class SignVideo {
  const SignVideo({
    required this.word,
    required this.videoUrl,
    required this.filename,
  });

  final String word;
  final String videoUrl;
  final String filename;

  String get absoluteVideoUrl => ApiConfig.absoluteUrl(videoUrl);

  factory SignVideo.fromJson(Map<String, dynamic> json) {
    return SignVideo(
      word: json['word'] as String? ?? '',
      videoUrl: json['video_url'] as String? ?? '',
      filename: json['filename'] as String? ?? '',
    );
  }
}

class SignLookupResult {
  const SignLookupResult({
    required this.query,
    required this.found,
    required this.match,
    required this.suggestions,
  });

  final String query;
  final bool found;
  final SignVideo? match;
  final List<SignVideo> suggestions;

  factory SignLookupResult.fromJson(Map<String, dynamic> json) {
    final match = json['match'];
    return SignLookupResult(
      query: json['query'] as String? ?? '',
      found: json['found'] as bool? ?? false,
      match: match is Map<String, dynamic> ? SignVideo.fromJson(match) : null,
      suggestions: (json['suggestions'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(SignVideo.fromJson)
          .toList(growable: false),
    );
  }
}
