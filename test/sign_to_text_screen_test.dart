import 'package:bdsl/app/theme.dart';
import 'package:bdsl/core/models/prediction.dart';
import 'package:bdsl/core/services/voice_feedback_service.dart';
import 'package:bdsl/features/sign_to_text/sign_to_text_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeVoiceFeedback implements VoiceFeedback {
  final ValueNotifier<bool> _speaking = ValueNotifier<bool>(false);
  final List<String> detectedSigns = [];
  final List<String> errors = [];
  int retryCalls = 0;
  int stopCalls = 0;
  bool _disposed = false;

  @override
  ValueListenable<bool> get isSpeaking => _speaking;

  @override
  Future<void> speakNotFound(String word) async {}

  @override
  Future<void> speakDetectedSign(String word) async {
    detectedSigns.add(word);
    if (!_disposed) _speaking.value = true;
  }

  @override
  Future<void> speakRetrySign() async {
    retryCalls++;
    if (!_disposed) _speaking.value = true;
  }

  @override
  Future<void> speakError(String message) async {
    errors.add(message);
    if (!_disposed) _speaking.value = true;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    if (!_disposed) _speaking.value = false;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _speaking.dispose();
  }
}

Widget _wrap(Widget child) {
  return MaterialApp(theme: BdslTheme.light(), home: child);
}

void main() {
  testWidgets(
    'speaks detected sign aloud and accepts 60-70% matched sign with clear margin',
    (tester) async {
      final voice = _FakeVoiceFeedback();
      addTearDown(voice.dispose);
      await tester.pumpWidget(
        _wrap(
          SignToTextScreen(
            voiceFeedback: voice,
            skipCameraInit: true,
          ),
        ),
      );
      await tester.pump();

      final dynamic state = tester.state(find.byType(SignToTextScreen));
      await state.handlePredictionResult(
        const PredictionFrame(
          isConfident: true,
          motionScore: 4.2,
          topPrediction: SignPrediction(label: 31, className: 'পানি', confidence: 0.42),
          predictions: [
            SignPrediction(label: 31, className: 'পানি', confidence: 0.42),
            SignPrediction(label: 2, className: 'মা', confidence: 0.12),
          ],
        ),
        isLive: false,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('পানি'), findsWidgets);
      expect(voice.detectedSigns, ['পানি']);

      await tester.tap(find.byTooltip('Speak detected word'));
      await tester.pump();
      expect(voice.detectedSigns, ['পানি', 'পানি']);
    },
  );

  testWidgets(
    'shows retry popup with text and voice when sign is uncertain or low-motion',
    (tester) async {
      final voice = _FakeVoiceFeedback();
      addTearDown(voice.dispose);
      await tester.pumpWidget(
        _wrap(
          SignToTextScreen(
            voiceFeedback: voice,
            skipCameraInit: true,
          ),
        ),
      );
      await tester.pump();

      final dynamic state = tester.state(find.byType(SignToTextScreen));
      final future = state.handlePredictionResult(
        const PredictionFrame(
          isConfident: false,
          motionScore: 0.4,
          detail: 'No sign movement detected. Please perform the sign clearly.',
          topPrediction: null,
          predictions: [],
        ),
        isLive: false,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('সাইনটি স্পষ্ট বোঝা যায়নি'), findsOneWidget);
      expect(
        find.text('অনুগ্রহ করে ক্যামেরার সামনে স্পষ্টভাবে এই সাইনটি আবার চেষ্টা করুন।'),
        findsOneWidget,
      );
      expect(voice.retryCalls, 1);
      expect(find.text('Waiting for gesture'), findsOneWidget);

      await tester.tap(find.text('বন্ধ করুন'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await future;

      expect(voice.stopCalls, greaterThanOrEqualTo(1));
    },
  );

  testWidgets(
    'live mode suppresses uncertain noise and speaks once on confirmed detection',
    (tester) async {
      final voice = _FakeVoiceFeedback();
      addTearDown(voice.dispose);
      await tester.pumpWidget(
        _wrap(
          SignToTextScreen(
            voiceFeedback: voice,
            skipCameraInit: true,
          ),
        ),
      );
      await tester.pump();

      final dynamic state = tester.state(find.byType(SignToTextScreen));

      // Ambiguous low-confidence frame should be ignored in live mode.
      await state.handlePredictionResult(
        const PredictionFrame(
          isConfident: false,
          motionScore: 3.1,
          detail: 'Could not recognize the sign clearly. Please try again.',
          topPrediction: SignPrediction(label: 85, className: 'পুলিশ', confidence: 0.25),
          predictions: [
            SignPrediction(label: 85, className: 'পুলিশ', confidence: 0.25),
            SignPrediction(label: 1, className: 'আমি', confidence: 0.21),
          ],
        ),
        isLive: true,
      );
      await tester.pump();

      expect(find.text('Waiting for gesture'), findsOneWidget);
      expect(voice.detectedSigns, isEmpty);

      // Moderate confidence (0.42) needs consecutive confirmation in live mode.
      const moderate = PredictionFrame(
        isConfident: true,
        motionScore: 5.0,
        topPrediction: SignPrediction(label: 5, className: 'আমি', confidence: 0.42),
        predictions: [
          SignPrediction(label: 5, className: 'আমি', confidence: 0.42),
          SignPrediction(label: 9, className: 'মা', confidence: 0.14),
        ],
      );
      await state.handlePredictionResult(moderate, isLive: true);
      await tester.pump();
      expect(voice.detectedSigns, isEmpty);

      await state.handlePredictionResult(moderate, isLive: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('আমি'), findsWidgets);
      expect(voice.detectedSigns, ['আমি']);
    },
  );

  testWidgets(
    'renders without RenderFlex overflow on compact 360x740 phone screen and shows scan buttons without scrolling',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final voice = _FakeVoiceFeedback();
      addTearDown(voice.dispose);

      await tester.pumpWidget(
        _wrap(
          SignToTextScreen(
            voiceFeedback: voice,
            skipCameraInit: true,
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);

      final scan1Rect = tester.getRect(find.text('Scan 1 Sign (2.5s)'));
      final liveRect = tester.getRect(find.text('Start Live Scan'));
      expect(scan1Rect.bottom, lessThanOrEqualTo(740));
      expect(liveRect.bottom, lessThanOrEqualTo(740));
    },
  );
}
