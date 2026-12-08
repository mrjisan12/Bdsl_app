import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'app_settings.dart';

/// Abstraction for speaking feedback messages aloud so UI code can be tested
/// independently of platform TTS channels.
abstract class VoiceFeedback {
  ValueListenable<bool> get isSpeaking;

  Future<void> speakNotFound(String word);

  Future<void> speakDetectedSign(String word);

  Future<void> speakRetrySign();

  Future<void> speakError(String message);

  Future<void> stop();

  void dispose();
}

/// Platform text-to-speech implementation backed by [FlutterTts].
class TtsVoiceFeedbackService implements VoiceFeedback {
  TtsVoiceFeedbackService({FlutterTts? tts}) : _tts = tts ?? FlutterTts() {
    _configureHandlers();
  }

  static const _banglaLocales = ['bn-BD', 'bn-IN', 'bn'];
  static const _englishLocales = ['en-US', 'en-GB', 'en'];

  final FlutterTts _tts;
  final ValueNotifier<bool> _speaking = ValueNotifier<bool>(false);
  bool _disposed = false;

  @override
  ValueListenable<bool> get isSpeaking => _speaking;

  void _configureHandlers() {
    _tts.setStartHandler(() {
      if (!_disposed) _speaking.value = true;
    });
    _tts.setCompletionHandler(() {
      if (!_disposed) _speaking.value = false;
    });
    _tts.setCancelHandler(() {
      if (!_disposed) _speaking.value = false;
    });
    _tts.setErrorHandler((_) {
      if (!_disposed) _speaking.value = false;
    });
  }

  @override
  Future<void> speakNotFound(String word) {
    final trimmed = word.trim();
    final isAsciiWord =
        trimmed.isNotEmpty && trimmed.codeUnits.every((c) => c < 128);
    final bangla = trimmed.isEmpty
        ? 'দুঃখিত, এই শব্দটি আমাদের রেকর্ডে নেই।'
        : 'দুঃখিত, $trimmed শব্দটি আমাদের রেকর্ডে নেই।';
    final english = isAsciiWord
        ? 'Sorry, the word $trimmed is not in our records.'
        : 'Sorry, this word is not in our records.';
    return _speakBilingual(banglaText: bangla, englishText: english);
  }

  @override
  Future<void> speakDetectedSign(String word) {
    final trimmed = word.trim().replaceAll('_', ' বা ');
    if (trimmed.isEmpty) return Future.value();
    return _speakBilingual(
      banglaText: trimmed,
      englishText: 'Sign detected.',
    );
  }

  @override
  Future<void> speakRetrySign() {
    return _speakBilingual(
      banglaText: 'দুঃখিত, সাইনটি স্পষ্ট বোঝা যায়নি। অনুগ্রহ করে আবার চেষ্টা করুন।',
      englishText: 'Could not recognize the sign clearly. Please try again.',
    );
  }

  @override
  Future<void> speakError(String message) {
    final trimmed = message.trim();
    return _speakBilingual(
      banglaText: 'দুঃখিত, একটি সমস্যা হয়েছে। অনুগ্রহ করে আবার চেষ্টা করুন।',
      englishText: trimmed.isEmpty
          ? 'An error occurred. Please try again.'
          : trimmed,
    );
  }

  Future<void> _speakBilingual({
    required String banglaText,
    required String englishText,
  }) async {
    if (_disposed) return;
    try {
      await _tts.stop();
      if (!kIsWeb && Platform.isIOS) {
        await _tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [
            IosTextToSpeechAudioCategoryOptions.duckOthers,
            IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
          ],
          IosTextToSpeechAudioMode.voicePrompt,
        );
      }
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.setSpeechRate(AppSettings.instance.speechRate);

      final banglaLocale = await _findAvailableLocale(_banglaLocales);
      if (banglaLocale != null) {
        await _tts.setLanguage(banglaLocale);
        await _tts.speak(banglaText);
        return;
      }

      final englishLocale = await _findAvailableLocale(_englishLocales);
      if (englishLocale != null) {
        await _tts.setLanguage(englishLocale);
      }
      await _tts.speak(englishText);
    } catch (error) {
      if (!_disposed) _speaking.value = false;
      debugPrint('VoiceFeedback error: $error');
    }
  }

  Future<String?> _findAvailableLocale(List<String> candidates) async {
    for (final locale in candidates) {
      try {
        final available = await _tts.isLanguageAvailable(locale);
        if (available == true || available == 1) {
          return locale;
        }
      } catch (_) {
        // Try the next candidate locale if engine query fails.
      }
    }
    return null;
  }

  @override
  Future<void> stop() async {
    if (_disposed) return;
    _speaking.value = false;
    try {
      await _tts.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    try {
      _tts.stop();
    } catch (_) {}
    _speaking.dispose();
  }
}
