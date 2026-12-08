import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/routes.dart';
import '../../core/models/sign_video.dart';
import '../../core/services/bdsl_api_client.dart';
import '../../core/services/speech_input_client.dart';
import '../../core/services/voice_feedback_service.dart';
import '../../shared/media/sign_video_player.dart';
import '../../shared/widgets/app_background.dart';
import '../../shared/widgets/listening_wave.dart';
import '../../shared/widgets/premium_card.dart';
import '../../shared/widgets/primary_button.dart';
import '../../shared/widgets/sign_directory_sheet.dart';
import '../../shared/widgets/status_chip.dart';

class SpeechToSignScreen extends StatefulWidget {
  const SpeechToSignScreen({
    super.key,
    this.initialWord,
    this.apiClient = const BdslApiClient(),
    this.speechClient,
    this.voiceFeedback,
  });

  final String? initialWord;
  final BdslApiClient apiClient;
  final SpeechInputClient? speechClient;
  final VoiceFeedback? voiceFeedback;

  @override
  State<SpeechToSignScreen> createState() => _SpeechToSignScreenState();
}

class _SpeechToSignScreenState extends State<SpeechToSignScreen> {
  static const Duration _matchedSettleDelay = Duration(milliseconds: 450);
  static const Duration _unmatchedSettleDelay = Duration(milliseconds: 1100);
  static const Duration _statusFallbackDelay = Duration(milliseconds: 150);

  late final SpeechInputClient _speech;
  late final VoiceFeedback _voiceFeedback;
  late final bool _ownsVoiceFeedback;

  bool _available = false;
  bool _listening = false;
  bool _sawListeningStatus = false;
  bool _loading = false;
  bool _sessionHandled = false;
  bool _showingNotFoundDialog = false;
  int _listenSessionId = 0;
  int _lookupGeneration = 0;
  Timer? _statusFallbackTimer;
  Timer? _settleTimer;

  final Map<String, SignLookupResult> _prefetchedResults = {};
  final Map<String, Future<SignLookupResult>> _inflightLookups = {};

  String _recognizedText = '';
  String? _error;
  SignLookupResult? _lookup;

  @override
  void initState() {
    super.initState();
    _speech = widget.speechClient ?? DeviceSpeechInputClient();
    _ownsVoiceFeedback = widget.voiceFeedback == null;
    _voiceFeedback = widget.voiceFeedback ?? TtsVoiceFeedbackService();

    _initializeSpeech();
    final initial = widget.initialWord?.trim();
    if (initial != null && initial.isNotEmpty) {
      _recognizedText = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookupText(initial));
    }
  }

  Future<void> _initializeSpeech() async {
    try {
      final available = await _speech.initialize(
        onError: _handleSpeechError,
        onStatus: _handleSpeechStatus,
      );
      if (mounted) {
        setState(() => _available = available);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _available = false;
          _error = 'Could not initialize speech recognition: $error';
        });
      }
    }
  }

  void _handleSpeechError(String errorMsg) {
    if (!mounted) return;
    // Ignore late recognizer teardown errors once an utterance has already been handled.
    if (_sessionHandled && !_listening) return;
    _cancelListenTimers();
    _sessionHandled = true;
    unawaited(_safeStopSpeech());
    setState(() {
      _listening = false;
      _error = _friendlySpeechError(errorMsg);
    });
  }

  void _handleSpeechStatus(String status) {
    if (!mounted) return;
    if (status == 'listening') {
      _sawListeningStatus = true;
      return;
    }

    // 'notListening' can fire before recognition results arrive (onEndOfSpeech)
    // or from an overlapping teardown; only finalize on 'done'.
    if (status == 'notListening') {
      if (_sawListeningStatus && _listening && _recognizedText.trim().isNotEmpty) {
        setState(() => _listening = false);
      }
      return;
    }

    if (status != 'done') return;

    final sessionId = _listenSessionId;
    if (_listening) {
      setState(() => _listening = false);
    }

    if (_sessionHandled) return;

    // Some Android recognizers emit 'done' right before or without finalResult.
    _statusFallbackTimer?.cancel();
    _statusFallbackTimer = Timer(_statusFallbackDelay, () {
      if (!mounted || sessionId != _listenSessionId || _sessionHandled) return;
      _sessionHandled = true;
      _settleTimer?.cancel();
      final text = _recognizedText.trim();
      if (text.isNotEmpty) {
        unawaited(_lookupText(text));
      } else if (_error == null) {
        setState(
          () => _error = 'No speech detected. Tap the mic and speak a word.',
        );
      }
    });
  }

  String _friendlySpeechError(String raw) {
    final normalized = raw.toLowerCase();
    if (normalized.contains('no_match') ||
        normalized.contains('speech_timeout')) {
      return 'No speech was recognized. Please tap the mic and speak clearly.';
    }
    if (normalized.contains('network')) {
      return 'Speech recognition requires an active internet connection.';
    }
    if (normalized.contains('permission')) {
      return 'Microphone permission is required for speech recognition.';
    }
    if (normalized.contains('audio')) {
      return 'Microphone audio error. Please try speaking again.';
    }
    if (normalized.contains('busy')) {
      return 'Speech recognizer is busy. Please wait a moment and retry.';
    }
    if (normalized.contains('language')) {
      return 'Bengali (বাংলা) speech recognition is unavailable on this device.';
    }
    return 'Speech recognition error: $raw';
  }

  void _cancelListenTimers() {
    _statusFallbackTimer?.cancel();
    _statusFallbackTimer = null;
    _settleTimer?.cancel();
    _settleTimer = null;
  }

  Future<void> _safeStopSpeech() async {
    try {
      await _speech.stop();
    } catch (_) {
      // Ignore stop failures from recognizer teardown.
    }
  }

  void _stopListeningImmediately() {
    _cancelListenTimers();
    if (mounted && _listening) {
      setState(() => _listening = false);
    } else {
      _listening = false;
    }
    unawaited(_safeStopSpeech());
  }

  Future<SignLookupResult> _fetchSignDeduplicated(String query) {
    final cached = _prefetchedResults[query];
    if (cached != null) return Future.value(cached);

    final inflight = _inflightLookups[query];
    if (inflight != null) return inflight;

    final future = widget.apiClient.searchSign(query).then((result) {
      _prefetchedResults[query] = result;
      _inflightLookups.remove(query);
      return result;
    }).catchError((Object error, StackTrace stackTrace) {
      _inflightLookups.remove(query);
      throw error;
    });

    _inflightLookups[query] = future;
    return future;
  }

  void _onPartialSpeechResult(int sessionId, String recognizedWords) {
    final text = recognizedWords.trim();
    if (text.isEmpty || _sessionHandled || sessionId != _listenSessionId) {
      return;
    }

    _settleTimer?.cancel();
    _settleTimer = Timer(_unmatchedSettleDelay, () {
      _commitSettledSpeech(sessionId, text);
    });

    // Speculatively look up in background so video shows instantaneously once settled.
    _fetchSignDeduplicated(text).then((result) {
      if (!mounted ||
          sessionId != _listenSessionId ||
          _sessionHandled ||
          _recognizedText.trim() != text) {
        return;
      }
      if (result.found && result.match != null) {
        _settleTimer?.cancel();
        _settleTimer = Timer(_matchedSettleDelay, () {
          _commitSettledSpeech(sessionId, text);
        });
      }
    }).catchError((_) {
      // Final lookup will surface any backend/network error cleanly.
    });
  }

  void _commitSettledSpeech(int sessionId, String text) {
    if (!mounted || sessionId != _listenSessionId || _sessionHandled) return;
    _sessionHandled = true;
    _stopListeningImmediately();
    unawaited(_lookupText(text));
  }

  Future<void> _toggleListening() async {
    if (_loading) return;

    if (_listening) {
      _sessionHandled = true;
      _stopListeningImmediately();
      final text = _recognizedText.trim();
      if (text.isNotEmpty) {
        await _lookupText(text);
      } else if (mounted && _error == null) {
        setState(
          () => _error = 'No speech detected. Tap the mic and speak a word.',
        );
      }
      return;
    }

    if (!_available) {
      await _initializeSpeech();
      if (!mounted) return;
      if (!_available) {
        setState(() {
          _error =
              'Speech recognition is unavailable or microphone permission was denied.';
        });
        return;
      }
    }

    unawaited(_voiceFeedback.stop());

    final sessionId = ++_listenSessionId;
    _sessionHandled = false;
    _sawListeningStatus = false;
    _cancelListenTimers();

    setState(() {
      _error = null;
      _recognizedText = '';
      _listening = true;
    });

    try {
      await _speech.listen(
        onResult: (recognizedWords, finalResult) {
          if (!mounted || sessionId != _listenSessionId) return;
          if (_recognizedText != recognizedWords) {
            setState(() => _recognizedText = recognizedWords);
          }
          if (finalResult) {
            _onFinalSpeechResult(sessionId, recognizedWords);
          } else {
            _onPartialSpeechResult(sessionId, recognizedWords);
          }
        },
      );
    } catch (error) {
      if (!mounted || sessionId != _listenSessionId) return;
      _sessionHandled = true;
      _cancelListenTimers();
      setState(() {
        _listening = false;
        _error = 'Could not start listening: $error';
      });
    }
  }

  Future<void> _onFinalSpeechResult(
    int sessionId,
    String recognizedWords,
  ) async {
    if (_sessionHandled || sessionId != _listenSessionId) return;
    _sessionHandled = true;
    _stopListeningImmediately();
    if (!mounted) return;

    final query = recognizedWords.trim();
    if (query.isEmpty) {
      setState(
        () => _error = 'No speech detected. Tap the mic and speak a word.',
      );
      return;
    }
    await _lookupText(query);
  }

  Future<void> _lookupText([String? explicitQuery]) async {
    final query = (explicitQuery ?? _recognizedText).trim();
    if (query.isEmpty) {
      setState(() => _error = 'Please speak a word first.');
      return;
    }
    if (_loading) return;

    if (_listening) {
      _sessionHandled = true;
      _stopListeningImmediately();
    }
    if (!mounted) return;

    final generation = ++_lookupGeneration;
    final cached = _prefetchedResults[query];
    if (cached != null) {
      setState(() {
        _listening = false;
        _error = null;
        _lookup = cached;
      });
      if (!cached.found || cached.match == null) {
        await _showWordNotFoundDialog(query, cached.suggestions);
      }
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await _fetchSignDeduplicated(query);
      if (!mounted || generation != _lookupGeneration) return;
      setState(() {
        _listening = false;
        _lookup = result;
      });
      if (!result.found || result.match == null) {
        await _showWordNotFoundDialog(query, result.suggestions);
      }
    } catch (error) {
      if (!mounted || generation != _lookupGeneration) return;
      setState(() {
        _listening = false;
        _error = BdslApiClient.friendlyError(error);
      });
    } finally {
      if (mounted && generation == _lookupGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _showWordNotFoundDialog(
    String query,
    List<SignVideo> suggestions,
  ) async {
    if (!mounted || _showingNotFoundDialog) return;
    _showingNotFoundDialog = true;
    unawaited(_voiceFeedback.speakNotFound(query));

    try {
      final action = await showDialog<String>(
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
                Icons.search_off_rounded,
                color: scheme.error,
                size: 30,
              ),
            ),
            title: const Text(
              'শব্দটি রেকর্ডে নেই',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '"$query"',
                    style: Theme.of(dialogContext).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '"$query" শব্দটি আমাদের রেকর্ডে পাওয়া যায়নি।',
                  textAlign: TextAlign.center,
                  style: Theme.of(dialogContext).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'This word is not available in our records.',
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
                      onPressed: () => _voiceFeedback.speakNotFound(query),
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
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: () => Navigator.pop(dialogContext, 'directory'),
                  icon: const Icon(Icons.menu_book_rounded, size: 18),
                  label: const Text('সাপোর্টেড শব্দ তালিকা দেখুন'),
                ),
                if (suggestions.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'নিচে কাছাকাছি কিছু শব্দের সাজেশন দেওয়া আছে।',
                    textAlign: TextAlign.center,
                    style: Theme.of(dialogContext).textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ],
            ),
            actionsAlignment: MainAxisAlignment.spaceBetween,
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'close'),
                child: const Text('বন্ধ করুন'),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.pop(dialogContext, 'retry'),
                icon: const Icon(Icons.mic_rounded, size: 18),
                label: const Text('আবার বলুন'),
              ),
            ],
          );
        },
      );

      await _voiceFeedback.stop();
      if (!mounted) return;
      if (action == 'retry' && !_listening) {
        unawaited(_toggleListening());
      } else if (action == 'directory') {
        unawaited(_openDirectory());
      }
    } finally {
      _showingNotFoundDialog = false;
    }
  }

  Future<void> _openDirectory() async {
    if (_listening) {
      _sessionHandled = true;
      _stopListeningImmediately();
    }
    final selected = await showSignDirectorySheet(
      context,
      apiClient: widget.apiClient,
    );
    if (!mounted || selected == null) return;
    setState(() {
      _error = null;
      _recognizedText = selected.word.replaceAll('_', ' / ');
      _lookup = SignLookupResult(
        query: selected.word,
        found: true,
        match: selected,
        suggestions: const [],
      );
    });
  }

  @override
  void dispose() {
    _cancelListenTimers();
    _speech.cancel();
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
    final match = _lookup?.match;
    final activeColor = scheme.error;
    final idleColor = scheme.primary;

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text(
            'Speech to Sign',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            TextButton.icon(
              onPressed: _openDirectory,
              icon: const Icon(Icons.menu_book_rounded, size: 18),
              label: const Text('102 Words'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            TextButton.icon(
              onPressed: () => Navigator.pushNamed(context, AppRoutes.textToSign),
              icon: const Icon(Icons.keyboard_rounded, size: 18),
              label: const Text('Text'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            PremiumCard(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _loading ? null : _toggleListening,
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      width: 124,
                      height: 124,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: _listening
                            ? LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  activeColor,
                                  activeColor.withValues(alpha: .82),
                                ],
                              )
                            : null,
                        color: _listening
                            ? null
                            : idleColor.withValues(alpha: .12),
                        border: Border.all(
                          color: _listening ? activeColor : idleColor,
                          width: _listening ? 3 : 2,
                        ),
                        boxShadow: _listening
                            ? [
                                BoxShadow(
                                  color: activeColor.withValues(alpha: .38),
                                  blurRadius: 24,
                                  spreadRadius: 4,
                                ),
                              ]
                            : null,
                      ),
                      child: Icon(
                        _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                        size: 54,
                        color: _listening ? Colors.white : idleColor,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ListeningWave(
                      active: _listening,
                      color: _listening ? activeColor : idleColor,
                    ),
                    const SizedBox(height: 10),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: (_listening ? activeColor : idleColor)
                            .withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: (_listening ? activeColor : idleColor)
                              .withValues(alpha: .28),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _listening
                                ? Icons.graphic_eq_rounded
                                : Icons.touch_app_rounded,
                            size: 16,
                            color: _listening ? activeColor : idleColor,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _listening
                                  ? 'Listening... Tap to stop'
                                  : 'Tap to speak (বাংলা)',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _listening ? activeColor : idleColor,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            PremiumCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const StatusChip(
                    label: 'Recognized Text',
                    icon: Icons.mic_rounded,
                  ),
                  const SizedBox(height: 12),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    layoutBuilder: (currentChild, previousChildren) => Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        ...previousChildren,
                        if (currentChild != null) currentChild,
                      ],
                    ),
                    child: Text(
                      _recognizedText.isEmpty ? 'No speech yet' : _recognizedText,
                      key: ValueKey(_recognizedText),
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              PremiumCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(Icons.error_outline_rounded, color: scheme.error),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: scheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _error = null),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (match != null) ...[
              PremiumCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const StatusChip(
                      label: 'Matched Sign',
                      icon: Icons.check_circle_rounded,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        match.word,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              PremiumCard(
                padding: EdgeInsets.zero,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: SizedBox(
                    height: 320,
                    child: SignVideoPlayer(url: match.absoluteVideoUrl),
                  ),
                ),
              ),
            ] else
              PremiumCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _lookup == null
                                ? 'Speak one word to play its sign video.'
                                : '"${_lookup!.query}" শব্দটি আমাদের রেকর্ডে নেই।',
                            style: TextStyle(
                              color: _lookup == null
                                  ? scheme.onSurfaceVariant
                                  : scheme.error,
                              fontWeight: _lookup == null
                                  ? FontWeight.normal
                                  : FontWeight.w700,
                            ),
                          ),
                        ),
                        if (_lookup != null)
                          IconButton(
                            tooltip: 'Play audio notice',
                            onPressed: () =>
                                _voiceFeedback.speakNotFound(_lookup!.query),
                            icon: Icon(
                              Icons.volume_up_rounded,
                              color: scheme.primary,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _openDirectory,
                        icon: const Icon(Icons.menu_book_rounded, size: 18),
                        label: const Text(
                          'Browse 102 Words (শব্দ তালিকা)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            if ((_lookup?.suggestions ?? const <SignVideo>[]).isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _lookup!.suggestions
                    .map(
                      (video) => ActionChip(
                        label: Text(video.word),
                        onPressed: () {
                          setState(() => _recognizedText = video.word);
                          _lookupText(video.word);
                        },
                      ),
                    )
                    .toList(),
              ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: _loading ? 'Searching...' : 'Find Sign Video',
              icon: Icons.search_rounded,
              onPressed: _loading ? null : () => _lookupText(),
            ),
          ],
        ),
      ),
    );
  }
}
