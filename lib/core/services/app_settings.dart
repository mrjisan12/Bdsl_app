import 'package:flutter/material.dart';

/// Shared reactive settings controller driving live theme, accessibility,
/// speech synthesis rate, and sign recognition threshold across the app.
class AppSettings extends ChangeNotifier {
  AppSettings._();

  static final AppSettings instance = AppSettings._();

  ThemeMode _themeMode = ThemeMode.system;
  double _speechRate = 0.48;
  bool _autoSpeakSigns = true;
  double _confidenceThreshold = 0.45;
  bool _largeText = false;
  bool _hapticsEnabled = true;

  ThemeMode get themeMode => _themeMode;
  double get speechRate => _speechRate;
  bool get autoSpeakSigns => _autoSpeakSigns;
  double get confidenceThreshold => _confidenceThreshold;
  bool get largeText => _largeText;
  bool get hapticsEnabled => _hapticsEnabled;

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
  }

  void setSpeechRate(double rate) {
    final clamped = rate.clamp(0.2, 0.85);
    if ((_speechRate - clamped).abs() < 0.001) return;
    _speechRate = clamped;
    notifyListeners();
  }

  void setAutoSpeakSigns(bool enabled) {
    if (_autoSpeakSigns == enabled) return;
    _autoSpeakSigns = enabled;
    notifyListeners();
  }

  void setConfidenceThreshold(double threshold) {
    final clamped = threshold.clamp(0.30, 0.75);
    if ((_confidenceThreshold - clamped).abs() < 0.001) return;
    _confidenceThreshold = clamped;
    notifyListeners();
  }

  void setLargeText(bool enabled) {
    if (_largeText == enabled) return;
    _largeText = enabled;
    notifyListeners();
  }

  void setHapticsEnabled(bool enabled) {
    if (_hapticsEnabled == enabled) return;
    _hapticsEnabled = enabled;
    notifyListeners();
  }

  void resetDefaults() {
    _themeMode = ThemeMode.system;
    _speechRate = 0.48;
    _autoSpeakSigns = true;
    _confidenceThreshold = 0.45;
    _largeText = false;
    _hapticsEnabled = true;
    notifyListeners();
  }
}
