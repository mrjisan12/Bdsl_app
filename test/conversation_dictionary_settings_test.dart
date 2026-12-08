import 'package:bdsl/app/theme.dart';
import 'package:bdsl/core/models/sign_video.dart';
import 'package:bdsl/core/services/app_settings.dart';
import 'package:bdsl/core/services/bdsl_api_client.dart';
import 'package:bdsl/core/services/speech_input_client.dart';
import 'package:bdsl/core/services/voice_feedback_service.dart';
import 'package:bdsl/features/conversation/conversation_screen.dart';
import 'package:bdsl/features/dictionary/dictionary_screen.dart';
import 'package:bdsl/features/home/home_shell.dart';
import 'package:bdsl/features/settings/settings_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeApiClient extends BdslApiClient {
  _FakeApiClient({this.searchHandler, this.directoryItems = const []});

  final Future<SignLookupResult> Function(String query)? searchHandler;
  final List<SignVideo> directoryItems;
  final List<String> searched = [];

  @override
  Future<SignLookupResult> searchSign(String query) {
    searched.add(query);
    if (searchHandler != null) return searchHandler!(query);
    return Future.value(
      SignLookupResult(
        query: query,
        found: false,
        match: null,
        suggestions: const [],
      ),
    );
  }

  @override
  Future<List<SignVideo>> listSigns() => Future.value(directoryItems);
}

class _FakeSpeechInput implements SpeechInputClient {
  void Function(String errorMsg)? onError;
  void Function(String status)? onStatus;
  void Function(String recognizedWords, bool finalResult)? onResult;
  int stopCalls = 0;

  @override
  Future<bool> initialize({
    required void Function(String errorMsg) onError,
    required void Function(String status) onStatus,
  }) async {
    this.onError = onError;
    this.onStatus = onStatus;
    return true;
  }

  @override
  Future<void> listen({
    required void Function(String recognizedWords, bool finalResult) onResult,
  }) async {
    this.onResult = onResult;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> cancel() async {}
}

class _FakeVoiceFeedback implements VoiceFeedback {
  final ValueNotifier<bool> _speaking = ValueNotifier<bool>(false);
  final List<String> detected = [];
  final List<String> notFound = [];
  bool _disposed = false;

  @override
  ValueListenable<bool> get isSpeaking => _speaking;

  @override
  Future<void> speakNotFound(String word) async {
    notFound.add(word);
  }

  @override
  Future<void> speakDetectedSign(String word) async {
    detected.add(word);
  }

  @override
  Future<void> speakRetrySign() async {}

  @override
  Future<void> speakError(String message) async {}

  @override
  Future<void> stop() async {
    if (!_disposed) _speaking.value = false;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _speaking.dispose();
  }
}

Widget _wrapScaffold(Widget child) {
  return MaterialApp(
    theme: BdslTheme.light(),
    home: Scaffold(body: SafeArea(child: child)),
  );
}

void main() {
  setUp(() {
    AppSettings.instance.resetDefaults();
  });

  testWidgets(
    'DictionaryScreen loads words, filters, previews sign video, and speaks word without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final voice = _FakeVoiceFeedback();
      addTearDown(voice.dispose);

      final api = _FakeApiClient(
        directoryItems: const [
          SignVideo(
            word: 'পানি',
            videoUrl: '/static/sign_videos/পানি.mp4',
            filename: 'পানি.mp4',
          ),
          SignVideo(
            word: 'তুমি_আপনি',
            videoUrl: '/static/sign_videos/তুমি_আপনি.mp4',
            filename: 'তুমি_আপনি.mp4',
          ),
          SignVideo(
            word: 'কোরবানি ঈদ',
            videoUrl: '/static/sign_videos/কোরবানি%20ঈদ.mp4',
            filename: 'কোরবানি ঈদ.mp4',
          ),
        ],
      );

      await tester.pumpWidget(
        _wrapScaffold(
          DictionaryScreen(apiClient: api, voiceFeedback: voice),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      expect(find.text('Word Dictionary'), findsOneWidget);
      expect(find.text('3 Words'), findsOneWidget);
      expect(find.text('তুমি / আপনি'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'কোরবানি');
      await tester.pump();
      expect(find.text('1/3'), findsOneWidget);
      expect(find.text('পানি'), findsNothing);

      await tester.tap(find.text('কোরবানি ঈদ'));
      await tester.pump();
      expect(find.text('Sign Preview'), findsOneWidget);

      await tester.tap(find.byTooltip('Speak word'));
      await tester.pump();
      expect(voice.detected, ['কোরবানি ঈদ']);
    },
  );

  testWidgets(
    'ConversationScreen handles quick words, voice input, and unknown words with suggestions & TTS without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final speech = _FakeSpeechInput();
      final voice = _FakeVoiceFeedback();
      addTearDown(voice.dispose);

      final api = _FakeApiClient(
        searchHandler: (query) async {
          if (query == 'পানি') {
            return const SignLookupResult(
              query: 'পানি',
              found: true,
              match: SignVideo(
                word: 'পানি',
                videoUrl: '/static/sign_videos/পানি.mp4',
                filename: 'পানি.mp4',
              ),
              suggestions: [],
            );
          }
          return const SignLookupResult(
            query: 'আকাশ',
            found: false,
            match: null,
            suggestions: [
              SignVideo(
                word: 'ঢাকা',
                videoUrl: '/static/sign_videos/ঢাকা.mp4',
                filename: 'ঢাকা.mp4',
              ),
            ],
          );
        },
      );

      await tester.pumpWidget(
        _wrapScaffold(
          ConversationScreen(
            apiClient: api,
            speechClient: speech,
            voiceFeedback: voice,
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Deaf ↔ Hearing Live Conversation'), findsOneWidget);

      // Tap quick word chip -> plays matched sign
      await tester.tap(find.text('পানি'));
      await tester.pump();
      expect(api.searched, ['পানি']);
      expect(find.text('Showing sign: পানি'), findsOneWidget);

      // Speak unknown word via mic -> auto stops mic, shows suggestions, speaks notFound
      await tester.tap(find.byTooltip('Speak word'));
      await tester.pump();
      speech.onResult?.call('আকাশ', true);
      await tester.pump();

      expect(speech.stopCalls, greaterThanOrEqualTo(1));
      expect(find.text('"আকাশ" শব্দটি আমাদের রেকর্ডে নেই'), findsOneWidget);
      expect(find.text('ঢাকা'), findsOneWidget);
      expect(voice.notFound, ['আকাশ']);
    },
  );

  testWidgets(
    'SettingsScreen updates shared AppSettings live and tests voice',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final voice = _FakeVoiceFeedback();
      addTearDown(voice.dispose);

      await tester.pumpWidget(
        _wrapScaffold(SettingsScreen(voiceFeedback: voice)),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      // Ensure all three theme labels stay on a single line cleanly on 360px width.
      for (final label in ['Light', 'Dark', 'System']) {
        final rect = tester.getRect(find.text(label));
        expect(rect.height, lessThan(28));
      }

      await tester.tap(find.text('Dark'));
      await tester.pump();
      expect(AppSettings.instance.themeMode, ThemeMode.dark);

      await tester.tap(find.text('Test Voice (স্বাগতম)'));
      await tester.pump();
      expect(voice.detected, ['স্বাগতম, বাংলা সাইন ভাষা যোগাযোগ ব্যবস্থা।']);

      await tester.scrollUntilVisible(find.text('Large text'), 120);
      await tester.ensureVisible(find.text('Large text'));
      await tester.pump();
      await tester.tap(find.text('Large text'));
      await tester.pump();
      expect(AppSettings.instance.largeText, isTrue);

      await tester.scrollUntilVisible(find.text('Reset to defaults'), 120);
      await tester.ensureVisible(find.text('Reset to defaults'));
      await tester.pump();
      expect(find.text('Supervisor : Prof. Dr. Nasima Begum'), findsOneWidget);
      expect(find.text('Co-Supervisor : Shahriar Raj'), findsOneWidget);
      expect(find.text('Md. Mizanur Rahman'), findsOneWidget);
      expect(find.text('Nashrah Zakir'), findsOneWidget);
      expect(find.text('Lamia Akter Jesmin'), findsOneWidget);
      await tester.tap(find.text('Reset to defaults'));
      await tester.pump();
      expect(AppSettings.instance.themeMode, ThemeMode.system);
      expect(AppSettings.instance.largeText, isFalse);
    },
  );

  testWidgets(
    'HomeShell displays all 4 tabs and all 3 mode cards above the fold on 360x740 screen',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: BdslTheme.light(),
          darkTheme: BdslTheme.dark(),
          themeMode: ThemeMode.light,
          home: const HomeShell(),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Settings'), findsNothing);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Conversation'), findsOneWidget);
      expect(find.text('Dictionary'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      // Quick Light/Dark toggle on Home header updates AppSettings cleanly.
      await tester.tap(find.text('Dark'));
      await tester.pump();
      expect(AppSettings.instance.themeMode, ThemeMode.dark);

      // All 3 mode cards must be visible above the fold (above the 68px bottom nav).
      for (final title in [
        'Sign to Text & Speech',
        'Speech / Text to Sign',
        'Conversation Mode',
      ]) {
        final rect = tester.getRect(find.text(title));
        expect(rect.bottom, lessThanOrEqualTo(670));
      }

      // Interactive bottom nav switches tabs smoothly without overflow.
      await tester.tap(find.text('Conversation'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull);
      expect(find.text('Deaf ↔ Hearing Live Conversation'), findsOneWidget);
    },
  );
}
