import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/models/prediction.dart';
import '../../core/services/app_settings.dart';
import '../../core/services/backend_status_service.dart';
import '../../core/services/bdsl_api_client.dart';
import '../../core/services/camera_frame_encoder.dart';
import '../../core/services/voice_feedback_service.dart';
import '../../shared/widgets/app_background.dart';
import '../../shared/widgets/backend_status_banner.dart';
import '../../shared/widgets/confidence_bar.dart';
import '../../shared/widgets/premium_card.dart';
import '../../shared/widgets/primary_button.dart';
import '../../shared/widgets/scanning_overlay.dart';
import '../../shared/widgets/status_chip.dart';

class SignToTextScreen extends StatefulWidget {
  const SignToTextScreen({
    super.key,
    this.returnPrediction = false,
    this.apiClient = const BdslApiClient(),
    this.voiceFeedback,
    this.skipCameraInit = false,
  });

  final bool returnPrediction;
  final BdslApiClient apiClient;
  final VoiceFeedback? voiceFeedback;
  final bool skipCameraInit;

  @override
  State<SignToTextScreen> createState() => _SignToTextScreenState();
}

enum _ScanMode { idle, live, clipCountdown, clipCapture, clipAnalyzing }

class _SignToTextScreenState extends State<SignToTextScreen>
    with WidgetsBindingObserver {
  static const int _targetFrames = 32;
  static const int _frameIntervalMs = 75;
  static const Duration _prepCountdownDuration = Duration(milliseconds: 800);

  late final VoiceFeedback _voiceFeedback;
  late final bool _ownsVoiceFeedback;
  final _encoder = PersistentFrameEncoder();
  final _recent = <String>[];

  List<CameraDescription> _cameras = const [];
  int _selectedCameraIndex = 0;
  CameraController? _cameraController;
  WebSocketChannel? _channel;
  StreamSubscription<PredictionFrame>? _liveSub;

  SignPrediction? _topPrediction;
  List<SignPrediction> _predictions = const [];
  String _status = 'Ready';
  bool _initializing = false;
  bool _encoding = false;
  bool _voiceEnabled = true;
  bool _showingFeedbackDialog = false;
  _ScanMode _mode = _ScanMode.idle;

  int _framesCollected = 0;
  bool _backendAnalyzing = false;
  int _analyzeSeconds = 0;
  Timer? _analyzeTimer;
  Timer? _prepTimer;
  String? _errorMessage;
  DateTime _lastFrameSent = DateTime.fromMillisecondsSinceEpoch(0);
  final List<FrameEncodeJob> _clipJobs = [];
  int _captureSessionId = 0;

  String? _lastLiveCandidate;
  String? _lastSpokenWord;
  DateTime _lastSpokenAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get _isBusy => _mode != _ScanMode.idle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsVoiceFeedback = widget.voiceFeedback == null;
    _voiceFeedback = widget.voiceFeedback ?? TtsVoiceFeedbackService();
    _voiceEnabled = AppSettings.instance.autoSpeakSigns;

    if (!widget.skipCameraInit) {
      _initializeCamera();
      if (!BackendStatusService.instance.isActive) {
        BackendStatusService.instance.checkHealth();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _stopActiveScan();
    }
  }

  Future<void> _initializeCamera({CameraDescription? camera}) async {
    setState(() {
      _initializing = true;
      _status = 'Opening camera';
    });
    try {
      final cameras = _cameras.isEmpty ? await availableCameras() : _cameras;
      if (cameras.isEmpty) {
        throw StateError('No camera found on this device.');
      }
      final preferred = camera ??
          cameras.firstWhere(
            (item) => item.lensDirection == CameraLensDirection.front,
            orElse: () => cameras.first,
          );
      final selectedIndex = cameras.indexWhere(
        (item) => item.name == preferred.name,
      );
      final oldController = _cameraController;
      final controller = CameraController(
        preferred,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await oldController?.dispose();
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _cameras = cameras;
        _selectedCameraIndex = selectedIndex < 0 ? 0 : selectedIndex;
        _cameraController = controller;
        _status = '${_cameraLabel(preferred)} ready';
      });
    } catch (error) {
      if (mounted) {
        final msg = 'Camera error: $error';
        setState(() {
          _status = msg;
          _errorMessage = msg;
        });
        if (_voiceEnabled) {
          unawaited(_voiceFeedback.speakError(msg));
        }
      }
    } finally {
      if (mounted) setState(() => _initializing = false);
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _initializing) return;
    await _stopActiveScan(status: 'Switching camera');
    final nextIndex = (_selectedCameraIndex + 1) % _cameras.length;
    await _initializeCamera(camera: _cameras[nextIndex]);
  }

  String _cameraLabel(CameraDescription camera) {
    return switch (camera.lensDirection) {
      CameraLensDirection.front => 'Front camera',
      CameraLensDirection.back => 'Back camera',
      CameraLensDirection.external => 'External camera',
    };
  }

  String get _activeCameraLabel {
    final controller = _cameraController;
    if (controller == null) return 'Camera';
    return _cameraLabel(controller.description);
  }

  IconData get _activeCameraIcon {
    final direction = _cameraController?.description.lensDirection;
    return direction == CameraLensDirection.back
        ? Icons.camera_rear_rounded
        : Icons.camera_front_rounded;
  }

  CameraDescription _nextCamera() {
    if (_cameras.isEmpty) {
      final controller = _cameraController;
      if (controller != null) return controller.description;
      throw StateError('No camera available.');
    }
    return _cameras[(_selectedCameraIndex + 1) % _cameras.length];
  }

  String get _nextCameraLabel {
    if (_cameras.length < 2) return 'No other camera';
    return 'Switch to ${_cameraLabel(_nextCamera()).toLowerCase()}';
  }

  int _currentRotationDegrees(CameraController controller) {
    return CameraFrameEncoder.computeRotationDegrees(
      camera: controller.description,
      deviceOrientation: controller.value.deviceOrientation,
    );
  }

  Future<Uint8List> _encodeFrame(
    CameraImage image,
    CameraController controller,
  ) {
    return _encoder.toJpegAsync(
      image,
      rotationDegrees: _currentRotationDegrees(controller),
      targetShortSide: 224,
      quality: 68,
    );
  }

  Future<void> _ensureStreamStopped(CameraController controller) async {
    if (controller.value.isStreamingImages) {
      await controller.stopImageStream();
    }
  }

  void _startAnalyzeTimer() {
    _analyzeTimer?.cancel();
    _analyzeSeconds = 0;
    _analyzeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _mode != _ScanMode.clipAnalyzing) return;
      setState(() {
        _analyzeSeconds++;
        _status = 'Analyzing on backend... (${_analyzeSeconds}s)';
      });
    });
  }

  void _stopAnalyzeTimer() {
    _analyzeTimer?.cancel();
    _analyzeTimer = null;
  }

  Future<bool> _ensureBackendReachable() async {
    if (BackendStatusService.instance.isActive) return true;
    setState(() {
      _errorMessage = null;
      _status = 'Checking backend...';
    });
    final ok = await BackendStatusService.instance.checkHealth();
    if (!ok && mounted) {
      final msg = BackendStatusService.instance.errorMessage ??
          'Backend unreachable. Check Wi-Fi and tap Retry.';
      setState(() {
        _errorMessage = msg;
        _status = 'Connection problem';
      });
      await _showErrorDialog(msg);
    }
    return ok;
  }

  Future<void> _startClipScan() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized || _isBusy) {
      return;
    }

    if (!await _ensureBackendReachable()) return;
    if (!mounted) return;

    unawaited(_voiceFeedback.stop());
    final sessionId = ++_captureSessionId;
    _clipJobs.clear();
    _lastFrameSent = DateTime.fromMillisecondsSinceEpoch(0);
    setState(() {
      _mode = _ScanMode.clipCountdown;
      _framesCollected = 0;
      _backendAnalyzing = false;
      _errorMessage = null;
      _status = 'Get ready to perform sign...';
    });

    _prepTimer?.cancel();
    _prepTimer = Timer(_prepCountdownDuration, () {
      if (!mounted ||
          sessionId != _captureSessionId ||
          _mode != _ScanMode.clipCountdown) {
        return;
      }
      unawaited(_beginClipStream(controller, sessionId));
    });
  }

  Future<void> _beginClipStream(
    CameraController controller,
    int sessionId,
  ) async {
    if (!mounted || sessionId != _captureSessionId) return;
    setState(() {
      _mode = _ScanMode.clipCapture;
      _status = 'Perform sign now (0/$_targetFrames)';
    });

    try {
      await _ensureStreamStopped(controller);
      await controller.startImageStream(
        (image) => _handleClipFrame(image, controller, sessionId),
      );
    } catch (error) {
      final msg = 'Could not start camera stream: $error';
      await _stopActiveScan(status: 'Capture failed', errorMessage: msg);
      await _showErrorDialog(msg);
    }
  }

  void _handleClipFrame(
    CameraImage image,
    CameraController controller,
    int sessionId,
  ) {
    if (_mode != _ScanMode.clipCapture ||
        sessionId != _captureSessionId ||
        _clipJobs.length >= _targetFrames) {
      return;
    }

    final now = DateTime.now();
    if (now.difference(_lastFrameSent).inMilliseconds < _frameIntervalMs) {
      return;
    }
    _lastFrameSent = now;

    // Only copy raw planes (~1-2 ms) during capture so recording runs at full frame rate.
    final job = _encoder.snapshot(
      image,
      rotationDegrees: _currentRotationDegrees(controller),
      targetShortSide: 224,
      quality: 68,
    );
    _clipJobs.add(job);
    final count = _clipJobs.length;
    setState(() {
      _framesCollected = count;
      _status = 'Perform sign now ($count/$_targetFrames)';
    });
    if (count >= _targetFrames) {
      _finishClipCapture(sessionId);
    }
  }

  Future<void> _finishClipCapture(int sessionId) async {
    if (_mode != _ScanMode.clipCapture || sessionId != _captureSessionId) {
      return;
    }

    final controller = _cameraController;
    if (controller != null) {
      await _ensureStreamStopped(controller);
    }
    if (!mounted || sessionId != _captureSessionId) return;

    final jobsToEncode = List<FrameEncodeJob>.from(_clipJobs);
    _clipJobs.clear();

    setState(() {
      _mode = _ScanMode.clipAnalyzing;
      _backendAnalyzing = true;
      _errorMessage = null;
      _status = 'Preparing ${jobsToEncode.length} frames...';
    });

    try {
      final framesToSend = await _encoder.encodeBatch(jobsToEncode);
      if (!mounted || sessionId != _captureSessionId) return;
      _startAnalyzeTimer();
      setState(() => _status = 'Analyzing ${framesToSend.length} frames...');
      final result = await widget.apiClient.predictFrames(framesToSend, topK: 5);
      if (!mounted || sessionId != _captureSessionId) return;
      _stopAnalyzeTimer();
      setState(() {
        _mode = _ScanMode.idle;
        _backendAnalyzing = false;
      });
      await handlePredictionResult(result, isLive: false);
    } catch (error) {
      _stopAnalyzeTimer();
      if (!mounted || sessionId != _captureSessionId) return;
      final friendly = BdslApiClient.friendlyError(error);
      BackendStatusService.instance.checkHealth();
      setState(() {
        _mode = _ScanMode.idle;
        _backendAnalyzing = false;
        _errorMessage = friendly;
        _status = 'Prediction failed';
      });
      await _showErrorDialog(friendly);
    }
  }

  Future<void> _startLiveScan() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized || _isBusy) {
      return;
    }

    if (!await _ensureBackendReachable()) return;
    if (!mounted) return;

    unawaited(_voiceFeedback.stop());
    final sessionId = ++_captureSessionId;
    _lastLiveCandidate = null;
    setState(() {
      _mode = _ScanMode.live;
      _framesCollected = 0;
      _backendAnalyzing = false;
      _errorMessage = null;
      _status = 'Connecting to backend';
    });

    try {
      _lastFrameSent = DateTime.fromMillisecondsSinceEpoch(0);
      final channel = widget.apiClient.openLiveSocket(topK: 5, predictEvery: 8);
      await channel.ready.timeout(const Duration(seconds: 8));
      if (!mounted || sessionId != _captureSessionId) {
        await channel.sink.close();
        return;
      }
      _channel = channel;
      _liveSub = widget.apiClient.liveEventStream(channel).listen(
        _onLiveEvent,
        onError: (error) {
          if (mounted) {
            BackendStatusService.instance.checkHealth();
            final friendly = BdslApiClient.friendlyError(error);
            _stopActiveScan(status: 'Connection lost', errorMessage: friendly);
            unawaited(_showErrorDialog(friendly));
          }
        },
        onDone: () {
          if (mounted && _mode == _ScanMode.live) {
            _stopActiveScan(status: 'Disconnected');
          }
        },
        cancelOnError: false,
      );

      await _ensureStreamStopped(controller);
      await controller.startImageStream(
        (image) => _handleLiveCameraImage(image, controller, sessionId),
      );
      if (mounted && sessionId == _captureSessionId && _framesCollected == 0) {
        setState(() => _status = 'Streaming camera...');
      }
    } catch (error) {
      BackendStatusService.instance.checkHealth();
      final friendly = BdslApiClient.friendlyError(error);
      await _stopActiveScan(
        status: 'Connection failed',
        errorMessage: friendly,
      );
      await _showErrorDialog(friendly);
    }
  }

  Future<void> _stopActiveScan({
    String status = 'Paused',
    String? errorMessage,
  }) async {
    _captureSessionId++;
    _prepTimer?.cancel();
    _prepTimer = null;
    _stopAnalyzeTimer();
    _clipJobs.clear();
    _lastLiveCandidate = null;
    final controller = _cameraController;
    if (controller != null) {
      await _ensureStreamStopped(controller);
    }
    await _liveSub?.cancel();
    await _channel?.sink.close();
    _liveSub = null;
    _channel = null;
    if (mounted) {
      setState(() {
        _mode = _ScanMode.idle;
        _backendAnalyzing = false;
        _framesCollected = 0;
        _status = status;
        if (errorMessage != null) {
          _errorMessage = errorMessage;
        }
      });
    }
  }

  Future<void> _handleLiveCameraImage(
    CameraImage image,
    CameraController controller,
    int sessionId,
  ) async {
    if (_mode != _ScanMode.live ||
        sessionId != _captureSessionId ||
        _encoding ||
        _channel == null) {
      return;
    }
    final now = DateTime.now();
    if (now.difference(_lastFrameSent).inMilliseconds < _frameIntervalMs) {
      return;
    }
    _lastFrameSent = now;
    _encoding = true;

    try {
      final bytes = await _encodeFrame(image, controller);
      final channel = _channel;
      if (channel != null &&
          _mode == _ScanMode.live &&
          sessionId == _captureSessionId) {
        widget.apiClient.sendFrame(channel, bytes);
      }
    } catch (error) {
      if (mounted && sessionId == _captureSessionId) {
        setState(() => _status = 'Frame error: $error');
      }
    } finally {
      _encoding = false;
    }
  }

  void _onLiveEvent(PredictionFrame event) {
    if (!mounted) return;
    switch (event.type) {
      case 'ready':
        if (_framesCollected == 0) {
          setState(() {
            _status = 'Buffering 0/${event.framesNeeded} frames';
          });
        }
      case 'buffering':
        setState(() {
          _framesCollected = event.framesBuffered;
          _backendAnalyzing = false;
          _status =
              'Collecting frames (${event.framesBuffered}/${event.framesNeeded})';
        });
      case 'predicting':
        setState(() {
          _framesCollected = event.framesBuffered;
          _backendAnalyzing = true;
          _status = 'Analyzing gesture...';
        });
      case 'prediction':
        _backendAnalyzing = false;
        unawaited(handlePredictionResult(event, isLive: true));
      case 'error':
        final detail = event.detail ?? 'Unknown backend error';
        setState(() {
          _backendAnalyzing = false;
          _errorMessage = detail;
          _status = 'Backend error';
        });
        if (_voiceEnabled) {
          unawaited(_voiceFeedback.speakError(detail));
        }
    }
  }

  bool _isPredictionReliable(PredictionFrame frame) {
    final top = frame.topPrediction;
    if (!frame.isConfident || top == null) return false;
    final directThreshold = AppSettings.instance.confidenceThreshold;
    final marginThreshold = (directThreshold - 0.10).clamp(0.25, 0.70);
    final second =
        frame.predictions.length > 1 ? frame.predictions[1].confidence : 0.0;
    final margin = top.confidence - second;
    return top.confidence >= directThreshold ||
        (top.confidence >= marginThreshold && margin >= 0.15);
  }

  @visibleForTesting
  Future<void> handlePredictionResult(
    PredictionFrame frame, {
    required bool isLive,
  }) async {
    if (!mounted) return;

    if (!_isPredictionReliable(frame)) {
      _lastLiveCandidate = null;
      if (isLive) {
        setState(() {
          _status = frame.detail ?? 'Perform a clear sign in frame...';
        });
        return;
      }

      setState(() {
        _status = 'Unclear sign — please try again';
      });
      await _showRetrySignDialog(frame.detail);
      return;
    }

    final top = frame.topPrediction!;
    if (isLive) {
      final confirmed = top.confidence >= 0.55 ||
          (_lastLiveCandidate == top.className && top.confidence >= 0.35);
      _lastLiveCandidate = top.className;
      if (!confirmed) {
        setState(() {
          _status = 'Confirming "${top.className}"...';
        });
        return;
      }
    }

    setState(() {
      _topPrediction = top;
      _predictions = frame.predictions;
      _errorMessage = null;
      _status = 'Prediction updated';
      _recent.remove(top.className);
      _recent.insert(0, top.className);
      if (_recent.length > 8) _recent.removeLast();
    });

    if (_voiceEnabled) {
      final now = DateTime.now();
      final shouldSpeak = !isLive ||
          _lastSpokenWord != top.className ||
          now.difference(_lastSpokenAt).inSeconds >= 4;
      if (shouldSpeak) {
        _lastSpokenWord = top.className;
        _lastSpokenAt = now;
        unawaited(_voiceFeedback.speakDetectedSign(top.className));
      }
    }
  }

  Future<void> _showRetrySignDialog(String? detail) async {
    if (!mounted || _showingFeedbackDialog) return;
    _showingFeedbackDialog = true;
    if (_voiceEnabled) {
      unawaited(_voiceFeedback.speakRetrySign());
    }

    try {
      final shouldRetry = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final scheme = Theme.of(dialogContext).colorScheme;
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            icon: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.front_hand_rounded,
                color: scheme.primary,
                size: 30,
              ),
            ),
            title: const Text(
              'সাইনটি স্পষ্ট বোঝা যায়নি',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'অনুগ্রহ করে ক্যামেরার সামনে স্পষ্টভাবে এই সাইনটি আবার চেষ্টা করুন।',
                  textAlign: TextAlign.center,
                  style: Theme.of(dialogContext).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  detail ??
                      'Could not recognize the sign clearly. Please keep your hands in frame and try again.',
                  textAlign: TextAlign.center,
                  style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                ValueListenableBuilder<bool>(
                  valueListenable: _voiceFeedback.isSpeaking,
                  builder: (context, speaking, _) {
                    return OutlinedButton.icon(
                      onPressed: _voiceFeedback.speakRetrySign,
                      icon: Icon(
                        speaking
                            ? Icons.graphic_eq_rounded
                            : Icons.volume_up_rounded,
                      ),
                      label: Text(
                        speaking
                            ? 'অডিও চলছে...'
                            : 'আবার শুনুন (Play Audio)',
                      ),
                    );
                  },
                ),
              ],
            ),
            actionsAlignment: MainAxisAlignment.spaceBetween,
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('বন্ধ করুন'),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.pop(dialogContext, true),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('আবার চেষ্টা করুন'),
              ),
            ],
          );
        },
      );

      await _voiceFeedback.stop();
      if (shouldRetry == true && mounted && !_isBusy) {
        unawaited(_startClipScan());
      }
    } finally {
      _showingFeedbackDialog = false;
    }
  }

  Future<void> _showErrorDialog(String message) async {
    if (!mounted || _showingFeedbackDialog) return;
    _showingFeedbackDialog = true;
    if (_voiceEnabled) {
      unawaited(_voiceFeedback.speakError(message));
    }

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          final scheme = Theme.of(dialogContext).colorScheme;
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            icon: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                color: scheme.error,
                size: 30,
              ),
            ),
            title: const Text(
              'সমস্যা হয়েছে',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'একটি ত্রুটি হয়েছে। অনুগ্রহ করে আবার চেষ্টা করুন।',
                  textAlign: TextAlign.center,
                  style: Theme.of(dialogContext).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                ValueListenableBuilder<bool>(
                  valueListenable: _voiceFeedback.isSpeaking,
                  builder: (context, speaking, _) {
                    return OutlinedButton.icon(
                      onPressed: () => _voiceFeedback.speakError(message),
                      icon: Icon(
                        speaking
                            ? Icons.graphic_eq_rounded
                            : Icons.volume_up_rounded,
                      ),
                      label: Text(
                        speaking
                            ? 'অডিও চলছে...'
                            : 'আবার শুনুন (Play Audio)',
                      ),
                    );
                  },
                ),
              ],
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('ঠিক আছে'),
              ),
            ],
          );
        },
      );
      await _voiceFeedback.stop();
    } finally {
      _showingFeedbackDialog = false;
    }
  }

  @override
  void dispose() {
    _captureSessionId++;
    _prepTimer?.cancel();
    _stopAnalyzeTimer();
    WidgetsBinding.instance.removeObserver(this);
    _liveSub?.cancel();
    _channel?.sink.close();
    _cameraController?.dispose();
    _encoder.dispose();
    if (_ownsVoiceFeedback) {
      _voiceFeedback.dispose();
    } else {
      _voiceFeedback.stop();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final topPrediction = _topPrediction;
    final scanning =
        _mode == _ScanMode.live || _mode == _ScanMode.clipCapture;

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Sign to Text'),
          actions: [
            IconButton(
              tooltip: _voiceEnabled ? 'Mute voice output' : 'Enable voice output',
              onPressed: () {
                setState(() => _voiceEnabled = !_voiceEnabled);
                if (!_voiceEnabled) {
                  _voiceFeedback.stop();
                }
              },
              icon: Icon(
                _voiceEnabled
                    ? Icons.volume_up_rounded
                    : Icons.volume_off_rounded,
              ),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          children: [
            const BackendStatusBanner(compact: true),
            const SizedBox(height: 8),
            PremiumCard(
              padding: EdgeInsets.zero,
              child: SizedBox(
                height: 332,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _CameraPreview(controller: _cameraController),
                      if (scanning) const ScanningOverlay(),
                      Positioned(
                        left: 12,
                        top: 12,
                        right: 64,
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: StatusChip(
                            label: _status,
                            icon: scanning
                                ? Icons.fiber_manual_record_rounded
                                : Icons.videocam_rounded,
                            color: scanning ? scheme.error : scheme.primary,
                            compact: true,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 10,
                        top: 10,
                        child: IconButton.filledTonal(
                          tooltip: _nextCameraLabel,
                          onPressed: _cameras.length < 2 || _initializing || _isBusy
                              ? null
                              : _switchCamera,
                          icon: const Icon(Icons.cameraswitch_rounded),
                        ),
                      ),
                      Positioned(
                        left: 12,
                        bottom: 12,
                        right: 12,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: StatusChip(
                                label: _activeCameraLabel,
                                icon: _activeCameraIcon,
                                color: scheme.secondary,
                                compact: true,
                              ),
                            ),
                            if (_mode == _ScanMode.idle) ...[
                              const SizedBox(width: 8),
                              Flexible(
                                child: StatusChip(
                                  label: 'Hands in frame',
                                  icon: Icons.accessibility_new_rounded,
                                  color: scheme.tertiary,
                                  compact: true,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (_mode == _ScanMode.clipCountdown)
                        Container(
                          color: Colors.black45,
                          child: const Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.front_hand_rounded,
                                  color: Colors.white,
                                  size: 48,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  'Get ready...',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (_mode == _ScanMode.clipCapture ||
                          (_mode == _ScanMode.live &&
                              _framesCollected < _targetFrames))
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: LinearProgressIndicator(
                            value: (_framesCollected / _targetFrames)
                                .clamp(0.0, 1.0),
                            minHeight: 5,
                          ),
                        ),
                      if (_initializing)
                        Container(
                          color: Colors.black26,
                          child: const Center(child: CircularProgressIndicator()),
                        )
                      else if (_backendAnalyzing)
                        Positioned(
                          right: 16,
                          bottom: 16,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black87,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox.square(
                                  dimension: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _mode == _ScanMode.clipAnalyzing
                                      ? 'Analyzing (${_analyzeSeconds}s)'
                                      : 'Predicting...',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (_errorMessage != null) ...[
              PremiumCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline_rounded, color: scheme.error),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: TextStyle(
                          color: scheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Speak error',
                      onPressed: () =>
                          _voiceFeedback.speakError(_errorMessage!),
                      icon: const Icon(Icons.volume_up_rounded, size: 18),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _errorMessage = null),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            PremiumCard(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Detected Sign',
                          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                      if (topPrediction != null)
                        IconButton.filledTonal(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Speak detected word',
                          onPressed: () => _voiceFeedback.speakDetectedSign(
                            topPrediction.className,
                          ),
                          icon: const Icon(Icons.volume_up_rounded, size: 17),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    layoutBuilder: (currentChild, previousChildren) => Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        ...previousChildren,
                        if (currentChild != null) currentChild,
                      ],
                    ),
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, .15),
                          end: Offset.zero,
                        ).animate(anim),
                        child: child,
                      ),
                    ),
                    child: Text(
                      topPrediction?.className ?? 'Waiting for gesture',
                      key: ValueKey(
                        topPrediction?.className ?? '__waiting__',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Confidence',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      Text(
                        topPrediction == null
                            ? '--'
                            : '${(topPrediction.confidence * 100).toStringAsFixed(2)}%',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: scheme.tertiary,
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ConfidenceBar(value: topPrediction?.confidence ?? 0, height: 8),
                  if (widget.returnPrediction && topPrediction != null) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () =>
                            Navigator.pop(context, topPrediction.className),
                        icon: const Icon(Icons.send_rounded),
                        label: Text('Use "${topPrediction.className}"'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            PrimaryButton(
              height: 46,
              label: _mode == _ScanMode.clipCountdown
                  ? 'Cancel Countdown'
                  : _mode == _ScanMode.clipCapture
                      ? 'Stop Capture ($_framesCollected/$_targetFrames)'
                      : _mode == _ScanMode.clipAnalyzing
                          ? 'Cancel Analysis (${_analyzeSeconds}s)'
                          : 'Scan 1 Sign (2.5s)',
              icon: _mode == _ScanMode.clipCountdown ||
                      _mode == _ScanMode.clipCapture ||
                      _mode == _ScanMode.clipAnalyzing
                  ? Icons.stop_rounded
                  : Icons.radio_button_checked_rounded,
              onPressed: _initializing || _mode == _ScanMode.live
                  ? null
                  : (_mode == _ScanMode.clipCountdown ||
                          _mode == _ScanMode.clipCapture ||
                          _mode == _ScanMode.clipAnalyzing)
                      ? () => _stopActiveScan(status: 'Cancelled')
                      : _startClipScan,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _initializing ||
                            _mode == _ScanMode.clipCountdown ||
                            _mode == _ScanMode.clipCapture ||
                            _mode == _ScanMode.clipAnalyzing
                        ? null
                        : _mode == _ScanMode.live
                            ? () => _stopActiveScan()
                            : _startLiveScan,
                    icon: Icon(
                      _mode == _ScanMode.live
                          ? Icons.stop_rounded
                          : Icons.play_arrow_rounded,
                    ),
                    label: Text(
                      _mode == _ScanMode.live
                          ? 'Stop Live Scan'
                          : 'Start Live Scan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Reset prediction',
                  onPressed: () {
                    setState(() {
                      _topPrediction = null;
                      _predictions = const [];
                      _recent.clear();
                    });
                  },
                  icon: const Icon(Icons.refresh_rounded),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: _nextCameraLabel,
                  onPressed:
                      _cameras.length < 2 || _initializing || _isBusy
                          ? null
                          : _switchCamera,
                  icon: const Icon(Icons.cameraswitch_rounded),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Top predictions',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (_predictions.isEmpty)
              Text(_status, style: TextStyle(color: scheme.onSurfaceVariant))
            else
              ..._predictions.map(
                (prediction) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(child: Text(prediction.className)),
                      Text('${(prediction.confidence * 100).toStringAsFixed(2)}%'),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Text(
              'Recent predictions',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _recent.map((word) => StatusChip(label: word)).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _CameraPreview extends StatelessWidget {
  const _CameraPreview({required this.controller});

  final CameraController? controller;

  @override
  Widget build(BuildContext context) {
    final camera = controller;
    final scheme = Theme.of(context).colorScheme;
    if (camera == null || !camera.value.isInitialized) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              scheme.surfaceContainerHighest,
              scheme.primaryContainer.withValues(alpha: .52),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Icon(
            Icons.videocam_rounded,
            size: 78,
            color: scheme.primary.withValues(alpha: .65),
          ),
        ),
      );
    }
    final isPortrait =
        MediaQuery.orientationOf(context) == Orientation.portrait;
    final previewSize = camera.value.previewSize;
    final previewWidth = isPortrait
        ? (previewSize?.height ?? 240)
        : (previewSize?.width ?? 320);
    final previewHeight = isPortrait
        ? (previewSize?.width ?? 320)
        : (previewSize?.height ?? 240);

    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: previewWidth,
        height: previewHeight,
        child: CameraPreview(camera),
      ),
    );
  }
}
