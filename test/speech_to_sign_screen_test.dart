import 'package:bdsl/app/theme.dart';
import 'package:bdsl/core/models/sign_video.dart';
import 'package:bdsl/core/services/bdsl_api_client.dart';
import 'package:bdsl/core/services/speech_input_client.dart';
import 'package:bdsl/core/services/voice_feedback_service.dart';
import 'package:bdsl/features/speech_to_sign/speech_to_sign_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSpeechInputClient implements SpeechInputClient {
  bool initializeResult = true;
  int stopCalls = 0;
  int cancelCalls = 0;
  int listenCalls = 0;

  void Function(String errorMsg)? onError;
  void Function(String status)? onStatus;
  void Function(String recognizedWords, bool finalResult)? onResult;

  @override
  Future<bool> initialize({
    required void Function(String errorMsg) onError,
    required void Function(String status) onStatus,
  }) async {
    this.onError = onError;
    this.onStatus = onStatus;
    return initializeResult;
  }

  @override
  Future<void> listen({
    required void Function(String recognizedWords, bool finalResult) onResult,
  }) async {
    listenCalls++;
    this.onResult = onResult;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
  }
}

class _FakeVoiceFeedback implements VoiceFeedback {
  final ValueNotifier<bool> _speaking = ValueNotifier<bool>(false);
  final List<String> spokenWords = [];
  int stopCalls = 0;

  @override
  ValueListenable<bool> get isSpeaking => _speaking;

  @override
  Future<void> speakNotFound(String word) async {
    spokenWords.add(word);
    _speaking.value = true;
  }

  @override
  Future<void> speakDetectedSign(String word) async {
    spokenWords.add(word);
  }

  @override
  Future<void> speakRetrySign() async {}

  @override
  Future<void> speakError(String message) async {}

  @override
  Future<void> stop() async {
    stopCalls++;
    _speaking.value = false;
  }

  @override
  void dispose() {
    _speaking.dispose();
  }
}

class _FakeApiClient extends BdslApiClient {
  _FakeApiClient(this._handler, [this._directoryHandler]);

  final Future<SignLookupResult> Function(String query) _handler;
  final Future<List<SignVideo>> Function()? _directoryHandler;
  final List<String> queries = [];

  @override
  Future<SignLookupResult> searchSign(String query) {
    queries.add(query);
    return _handler(query);
  }

  @override
  Future<List<SignVideo>> listSigns() {
    if (_directoryHandler != null) return _directoryHandler();
    return Future.value(const []);
  }
}

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: BdslTheme.light(),
    home: child,
  );
}

void main() {
  testWidgets(
    'automatically stops listening and returns to Tap to speak when speech is retrieved',
    (tester) async {
      final speech = _FakeSpeechInputClient();
      final voice = _FakeVoiceFeedback();
      final api = _FakeApiClient((query) async {
        // Return not-found with empty video URL so VideoPlayer platform channel is not invoked,
        // or test matched state? Let's return found: false only? Wait: we want to check video match
        // without instantiating platform VideoPlayerController, OR test not-found dialog too!
        // Let's return found: true with a dummy result? Note SignVideoPlayer calls VideoPlayerController.
        // We can check after finalResult before closing or let SignVideoPlayer fail gracefully.
        return SignLookupResult(
          query: query,
          found: true,
          match: SignVideo(
            word: query,
            videoUrl: '/static/sign_videos/$query.mp4',
            filename: '$query.mp4',
          ),
          suggestions: const [],
        );
      });

      await tester.pumpWidget(
        _wrap(
          SpeechToSignScreen(
            apiClient: api,
            speechClient: speech,
            voiceFeedback: voice,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Tap to speak (বাংলা)'), findsOneWidget);

      await tester.tap(find.text('Tap to speak (বাংলা)'));
      await tester.pump();

      expect(find.text('Listening... Tap to stop'), findsOneWidget);
      expect(speech.listenCalls, 1);

      speech.onResult?.call('পানি', true);
      await tester.pump();
      await tester.pump();

      expect(speech.stopCalls, greaterThanOrEqualTo(1));
      expect(api.queries, ['পানি']);
      expect(find.text('Tap to speak (বাংলা)'), findsOneWidget);
      expect(find.text('Listening... Tap to stop'), findsNothing);
      expect(voice.spokenWords, isEmpty);

      voice.dispose();
    },
  );

  testWidgets(
    'falls back to lookup and stops listening when status done arrives after partial result',
    (tester) async {
      final speech = _FakeSpeechInputClient();
      final voice = _FakeVoiceFeedback();
      final api = _FakeApiClient(
        (query) async => SignLookupResult(
          query: query,
          found: false,
          match: null,
          suggestions: const [],
        ),
      );

      await tester.pumpWidget(
        _wrap(
          SpeechToSignScreen(
            apiClient: api,
            speechClient: speech,
            voiceFeedback: voice,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Tap to speak (বাংলা)'));
      await tester.pump();
      expect(find.text('Listening... Tap to stop'), findsOneWidget);

      speech.onStatus?.call('listening');
      speech.onStatus?.call('notListening');
      await tester.pump(const Duration(milliseconds: 200));

      // Results arriving after Android 'notListening' must still be processed cleanly.
      speech.onResult?.call('আকাশ', false);
      speech.onStatus?.call('done');
      await tester.pump();

      expect(find.text('Tap to speak (বাংলা)'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(api.queries, ['আকাশ']);
      expect(find.text('শব্দটি রেকর্ডে নেই'), findsOneWidget);
      expect(voice.spokenWords, ['আকাশ']);

      // Trailing teardown error after session completed should be ignored.
      speech.onError?.call('error_no_match');
      await tester.pump();
      expect(
        find.text(
          'No speech was recognized. Please tap the mic and speak clearly.',
        ),
        findsNothing,
      );

      await tester.tap(find.text('বন্ধ করুন'));
      await tester.pumpAndSettle();
      voice.dispose();
    },
  );

  testWidgets(
    'speculatively prefetches and auto-stops mic quickly from partial match without waiting for finalResult',
    (tester) async {
      final speech = _FakeSpeechInputClient();
      final voice = _FakeVoiceFeedback();
      final api = _FakeApiClient(
        (query) async => SignLookupResult(
          query: query,
          found: true,
          match: SignVideo(
            word: 'কোরবানি ঈদ',
            videoUrl: '/static/sign_videos/কোরবানি%20ঈদ.mp4',
            filename: 'কোরবানি ঈদ.mp4',
          ),
          suggestions: const [],
        ),
      );

      await tester.pumpWidget(
        _wrap(
          SpeechToSignScreen(
            apiClient: api,
            speechClient: speech,
            voiceFeedback: voice,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Tap to speak (বাংলা)'));
      await tester.pump();
      expect(find.text('Listening... Tap to stop'), findsOneWidget);

      speech.onResult?.call('korbani eid', false);
      await tester.pump();
      expect(api.queries, ['korbani eid']);

      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();

      expect(find.text('Tap to speak (বাংলা)'), findsOneWidget);
      expect(find.text('Listening... Tap to stop'), findsNothing);
      expect(find.text('Matched Sign'), findsOneWidget);
      expect(find.text('কোরবানি ঈদ'), findsOneWidget);
      expect(api.queries.length, 1);

      voice.dispose();
    },
  );

  testWidgets(
    'shows popup with text and audio when spoken word is not in database',
    (tester) async {
      final speech = _FakeSpeechInputClient();
      final voice = _FakeVoiceFeedback();
      final api = _FakeApiClient(
        (query) async => SignLookupResult(
          query: query,
          found: false,
          match: null,
          suggestions: const [
            SignVideo(
              word: 'পাখা',
              videoUrl: '/static/sign_videos/পাখা.mp4',
              filename: 'পাখা.mp4',
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        _wrap(
          SpeechToSignScreen(
            apiClient: api,
            speechClient: speech,
            voiceFeedback: voice,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Tap to speak (বাংলা)'));
      await tester.pump();

      speech.onResult?.call('রেলগাড়ি', true);
      await tester.pumpAndSettle();

      expect(find.text('Tap to speak (বাংলা)'), findsOneWidget);
      expect(find.text('শব্দটি রেকর্ডে নেই'), findsOneWidget);
      expect(
        find.text('"রেলগাড়ি" শব্দটি আমাদের রেকর্ডে পাওয়া যায়নি।'),
        findsOneWidget,
      );
      expect(
        find.text('This word is not available in our records.'),
        findsOneWidget,
      );
      expect(voice.spokenWords, ['রেলগাড়ি']);

      await tester.tap(find.text('অডিও চলছে...'));
      await tester.pump();
      expect(voice.spokenWords, ['রেলগাড়ি', 'রেলগাড়ি']);

      await tester.tap(find.text('বন্ধ করুন'));
      await tester.pumpAndSettle();

      expect(voice.stopCalls, greaterThanOrEqualTo(1));
      expect(find.text('শব্দটি রেকর্ডে নেই'), findsNothing);
      await tester.scrollUntilVisible(find.text('পাখা'), 100);
      expect(find.text('পাখা'), findsOneWidget);

      voice.dispose();
    },
  );

  testWidgets(
    'handles speech recognition errors and backend errors cleanly',
    (tester) async {
      final speech = _FakeSpeechInputClient();
      final voice = _FakeVoiceFeedback();
      final api = _FakeApiClient(
        (_) async => throw const BdslApiException('Cannot reach backend.'),
      );

      await tester.pumpWidget(
        _wrap(
          SpeechToSignScreen(
            apiClient: api,
            speechClient: speech,
            voiceFeedback: voice,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Tap to speak (বাংলা)'));
      await tester.pump();
      expect(find.text('Listening... Tap to stop'), findsOneWidget);

      speech.onError?.call('error_no_match');
      await tester.pump();

      expect(find.text('Tap to speak (বাংলা)'), findsOneWidget);
      expect(
        find.text(
          'No speech was recognized. Please tap the mic and speak clearly.',
        ),
        findsOneWidget,
      );
      expect(find.text('শব্দটি রেকর্ডে নেই'), findsNothing);

      await tester.tap(find.text('Tap to speak (বাংলা)'));
      await tester.pump();
      speech.onResult?.call('পানি', true);
      await tester.pumpAndSettle();

      expect(find.text('Tap to speak (বাংলা)'), findsOneWidget);
      expect(find.text('Cannot reach backend.'), findsOneWidget);
      expect(find.text('শব্দটি রেকর্ডে নেই'), findsNothing);
      expect(voice.spokenWords, isEmpty);

      voice.dispose();
    },
  );

  testWidgets(
    'opens supported word directory, searches, and selects a sign word',
    (tester) async {
      final speech = _FakeSpeechInputClient();
      final voice = _FakeVoiceFeedback();
      final api = _FakeApiClient(
        (_) async => const SignLookupResult(
          query: '',
          found: false,
          match: null,
          suggestions: [],
        ),
        () async => const [
          SignVideo(
            word: 'পানি',
            videoUrl: '/static/sign_videos/পানি.mp4',
            filename: 'পানি.mp4',
          ),
          SignVideo(
            word: 'কোরবানি ঈদ',
            videoUrl: '/static/sign_videos/কোরবানি%20ঈদ.mp4',
            filename: 'কোরবানি ঈদ.mp4',
          ),
          SignVideo(
            word: 'তুমি_আপনি',
            videoUrl: '/static/sign_videos/তুমি_আপনি.mp4',
            filename: 'তুমি_আপনি.mp4',
          ),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          SpeechToSignScreen(
            apiClient: api,
            speechClient: speech,
            voiceFeedback: voice,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('102 Words'));
      await tester.pumpAndSettle();

      expect(find.text('Supported Word Directory'), findsOneWidget);
      expect(find.text('3 Words'), findsOneWidget);
      expect(find.text('তুমি / আপনি'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'কোরবানি');
      await tester.pump();

      expect(find.text('1/3'), findsOneWidget);
      expect(find.text('কোরবানি ঈদ'), findsOneWidget);
      expect(find.text('পানি'), findsNothing);

      await tester.tap(find.text('কোরবানি ঈদ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Supported Word Directory'), findsNothing);
      expect(find.text('Matched Sign'), findsOneWidget);
      expect(find.text('কোরবানি ঈদ'), findsWidgets);

      voice.dispose();
    },
  );
}
