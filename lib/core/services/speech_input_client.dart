import 'package:speech_to_text/speech_to_text.dart';

/// Abstraction over speech recognition so UI flows can be verified in tests.
abstract class SpeechInputClient {
  Future<bool> initialize({
    required void Function(String errorMsg) onError,
    required void Function(String status) onStatus,
  });

  Future<void> listen({
    required void Function(String recognizedWords, bool finalResult) onResult,
  });

  Future<void> stop();

  Future<void> cancel();
}

/// Default device speech recognition client backed by [SpeechToText].
class DeviceSpeechInputClient implements SpeechInputClient {
  DeviceSpeechInputClient({SpeechToText? speech})
      : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;

  @override
  Future<bool> initialize({
    required void Function(String errorMsg) onError,
    required void Function(String status) onStatus,
  }) {
    return _speech.initialize(
      onError: (error) => onError(error.errorMsg),
      onStatus: onStatus,
    );
  }

  @override
  Future<void> listen({
    required void Function(String recognizedWords, bool finalResult) onResult,
  }) {
    return _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: 'bn_BD',
        listenMode: ListenMode.confirmation,
        partialResults: true,
      ),
      onResult: (result) =>
          onResult(result.recognizedWords, result.finalResult),
    );
  }

  @override
  Future<void> stop() => _speech.stop();

  @override
  Future<void> cancel() => _speech.cancel();
}
