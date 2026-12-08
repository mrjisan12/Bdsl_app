import 'package:flutter/material.dart';

class Prediction {
  const Prediction({required this.word, required this.confidence});

  final String word;
  final double confidence;
}

class SpeechResult {
  const SpeechResult(this.text);

  final String text;
}

class SignWord {
  const SignWord({required this.word, required this.icon});

  final String word;
  final IconData icon;
}

class HistoryItem {
  const HistoryItem({
    required this.icon,
    required this.text,
    required this.time,
    required this.group,
  });

  final IconData icon;
  final String text;
  final String time;
  final String group;
}

class ConversationMessage {
  const ConversationMessage({
    required this.text,
    required this.icon,
    required this.isMe,
  });

  final String text;
  final IconData icon;
  final bool isMe;
}
