class SignPrediction {
  const SignPrediction({
    required this.label,
    required this.className,
    required this.confidence,
  });

  final int label;
  final String className;
  final double confidence;

  factory SignPrediction.fromJson(Map<String, dynamic> json) {
    return SignPrediction(
      label: (json['label'] as num).toInt(),
      className: json['class_name'] as String? ?? 'Unknown',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0,
    );
  }
}

class PredictionFrame {
  const PredictionFrame({
    required this.predictions,
    required this.topPrediction,
    this.type = 'prediction',
    this.framesBuffered = 0,
    this.framesNeeded = 32,
    this.isConfident = true,
    this.motionScore = 0,
    this.detail,
  });

  final List<SignPrediction> predictions;
  final SignPrediction? topPrediction;
  final String type;
  final int framesBuffered;
  final int framesNeeded;
  final bool isConfident;
  final double motionScore;
  final String? detail;

  factory PredictionFrame.fromJson(Map<String, dynamic> json) {
    final predictions = (json['predictions'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(SignPrediction.fromJson)
        .toList(growable: false);
    final top = json['top_prediction'];
    return PredictionFrame(
      predictions: predictions,
      topPrediction: top is Map<String, dynamic>
          ? SignPrediction.fromJson(top)
          : predictions.isNotEmpty
              ? predictions.first
              : null,
      type: json['type'] as String? ?? 'prediction',
      framesBuffered: (json['frames_buffered'] as num?)?.toInt() ?? 0,
      framesNeeded: (json['frames_needed'] as num?)?.toInt() ??
          (json['num_frames'] as num?)?.toInt() ??
          32,
      isConfident: json['is_confident'] as bool? ?? true,
      motionScore: (json['motion_score'] as num?)?.toDouble() ?? 0,
      detail: json['detail'] as String? ?? json['message'] as String?,
    );
  }
}
