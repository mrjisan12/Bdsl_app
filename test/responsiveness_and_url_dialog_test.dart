import 'package:bdsl/app/theme.dart';
import 'package:bdsl/core/config/api_config.dart';
import 'package:bdsl/core/models/sign_video.dart';
import 'package:bdsl/core/services/bdsl_api_client.dart';
import 'package:bdsl/core/services/speech_input_client.dart';
import 'package:bdsl/core/services/voice_feedback_service.dart';
import 'package:bdsl/features/conversation/conversation_screen.dart';
import 'package:bdsl/features/dictionary/dictionary_screen.dart';
import 'package:bdsl/features/home/home_shell.dart';
import 'package:bdsl/features/settings/settings_screen.dart';
import 'package:bdsl/features/sign_to_text/sign_to_text_screen.dart';
import 'package:bdsl/features/speech_to_sign/speech_to_sign_screen.dart';
import 'package:bdsl/features/splash/splash_screen.dart';
import 'package:bdsl/features/text_to_sign/text_to_sign_screen.dart';
import 'package:bdsl/shared/widgets/backend_url_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoopSpeech implements SpeechInputClient {
  @override
  Future<void> cancel() async {}

  @override
  Future<bool> initialize({
    required void Function(String errorMsg) onError,
    required void Function(String status) onStatus,
  }) async =>
      true;

  @override
  Future<void> listen({
    required void Function(String recognizedWords, bool finalResult) onResult,
  }) async {}

  @override
  Future<void> stop() async {}
}

class _NoopVoice implements VoiceFeedback {
  final ValueNotifier<bool> _speaking = ValueNotifier<bool>(false);
  bool _disposed = false;

  @override
  ValueListenable<bool> get isSpeaking => _speaking;

  @override
  Future<void> speakDetectedSign(String word) async {}

  @override
  Future<void> speakError(String message) async {}

  @override
  Future<void> speakNotFound(String word) async {}

  @override
  Future<void> speakRetrySign() async {}

  @override
  Future<void> stop() async {}

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _speaking.dispose();
  }
}

class _StubApi extends BdslApiClient {
  const _StubApi();

  @override
  Future<List<SignVideo>> listSigns() async => const [
        SignVideo(
          word: 'পানি',
          videoUrl: '/static/sign_videos/পানি.mp4',
          filename: 'পানি.mp4',
        ),
        SignVideo(
          word: 'বিশ্ববিদ্যালয়',
          videoUrl: '/static/sign_videos/বিশ্ববিদ্যালয়.mp4',
          filename: 'বিশ্ববিদ্যালয়.mp4',
        ),
      ];
}

void main() {
  test('ApiConfig.tryNormalizeUrl validates and rejects malformed URLs', () {
    expect(ApiConfig.tryNormalizeUrl('192.168.0.105'), 'http://192.168.0.105:8000');
    expect(ApiConfig.tryNormalizeUrl('http://10.0.2.2:8000/'), 'http://10.0.2.2:8000');
    expect(ApiConfig.tryNormalizeUrl(''), isNull);
    expect(ApiConfig.tryNormalizeUrl('bad url with spaces'), isNull);
    expect(ApiConfig.tryNormalizeUrl('http://'), isNull);
  });

  testWidgets(
    'showBackendUrlDialog validates URL and disposes controller safely without red screen error',
    (tester) async {
      String? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: BdslTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  result = await showBackendUrlDialog(context);
                },
                child: const Text('Open Dialog'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Invalid URL stays open with inline validation instead of crashing.
      await tester.enterText(find.byType(TextField), 'bad url');
      await tester.tap(find.text('Save & Retry'));
      await tester.pump();
      expect(
        find.text('Enter a valid IP or URL (e.g. http://192.168.0.105:8000)'),
        findsOneWidget,
      );

      // Valid URL pops cleanly with zero TextEditingController-used-after-dispose exception.
      await tester.enterText(find.byType(TextField), '192.168.0.105');
      await tester.tap(find.text('Save & Retry'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(result, 'http://192.168.0.105:8000');
    },
  );

  testWidgets(
    'all major screens render cleanly on ultra-narrow 320x568 viewport with 1.15x large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final voice = _NoopVoice();
      addTearDown(voice.dispose);
      final speech = _NoopSpeech();
      const api = _StubApi();

      Widget wrapScaled(Widget child) {
        return MaterialApp(
          theme: BdslTheme.light(),
          builder: (context, inner) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.15),
            ),
            child: inner!,
          ),
          home: child,
        );
      }

      final screens = <Widget>[
        const SplashScreen(),
        const HomeShell(),
        SpeechToSignScreen(
          apiClient: api,
          speechClient: speech,
          voiceFeedback: voice,
        ),
        const TextToSignScreen(apiClient: api),
        SignToTextScreen(
          apiClient: api,
          voiceFeedback: voice,
          skipCameraInit: true,
        ),
        Scaffold(
          body: SafeArea(
            child: DictionaryScreen(apiClient: api, voiceFeedback: voice),
          ),
        ),
        Scaffold(
          body: SafeArea(
            child: ConversationScreen(
              apiClient: api,
              speechClient: speech,
              voiceFeedback: voice,
            ),
          ),
        ),
        Scaffold(
          body: SafeArea(child: SettingsScreen(voiceFeedback: voice)),
        ),
      ];

      for (final screen in screens) {
        await tester.pumpWidget(wrapScaled(screen));
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          tester.takeException(),
          isNull,
          reason: 'Unexpected layout/render exception on ${screen.runtimeType}',
        );
      }
      // Drain SplashScreen's 2-second navigation timer cleanly.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
    },
  );
}
