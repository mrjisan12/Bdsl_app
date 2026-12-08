import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/routes.dart';
import '../../core/models/sign_video.dart';
import '../../core/services/app_settings.dart';
import '../../core/services/bdsl_api_client.dart';
import '../../core/services/speech_input_client.dart';
import '../../core/services/voice_feedback_service.dart';
import '../../shared/media/sign_video_player.dart';
import '../../shared/models/mock_models.dart';
import '../../shared/widgets/premium_card.dart';
import '../../shared/widgets/sign_directory_sheet.dart';
import '../../shared/widgets/status_chip.dart';

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({
    super.key,
    this.apiClient = const BdslApiClient(),
    this.speechClient,
    this.voiceFeedback,
  });

  final BdslApiClient apiClient;
  final SpeechInputClient? speechClient;
  final VoiceFeedback? voiceFeedback;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  static const List<String> _quickWords = [
    'আমি',
    'তুমি',
    'পানি',
    'মা',
    'বাবা',
    'স্কুল',
    'বিশ্ববিদ্যালয়',
    'কোরবানি ঈদ',
  ];

  late final SpeechInputClient _speech;
  late final VoiceFeedback _voiceFeedback;
  late final bool _ownsVoiceFeedback;
  final _textController = TextEditingController();
  final _scrollController = ScrollController();

  final List<ConversationMessage> _messages = [];
  SignVideo? _activeVideo;
  List<SignVideo> _suggestions = const [];
  bool _loadingVideo = false;
  bool _speechAvailable = false;
  bool _listening = false;
  bool _sawListeningStatus = false;
  bool _sessionHandled = false;
  int _listenSessionId = 0;
  Timer? _statusFallbackTimer;
  String? _statusHint;
  bool _isErrorHint = false;

  @override
  void initState() {
    super.initState();
    _speech = widget.speechClient ?? DeviceSpeechInputClient();
    _ownsVoiceFeedback = widget.voiceFeedback == null;
    _voiceFeedback = widget.voiceFeedback ?? TtsVoiceFeedbackService();
    _initSpeech();
  }

  Future<void> _initSpeech() async {
    try {
      final available = await _speech.initialize(
        onError: _onSpeechError,
        onStatus: _onSpeechStatus,
      );
      if (mounted) setState(() => _speechAvailable = available);
    } catch (_) {
      if (mounted) setState(() => _speechAvailable = false);
    }
  }

  void _onSpeechError(String errorMsg) {
    if (!mounted) return;
    if (_sessionHandled && !_listening) return;
    _statusFallbackTimer?.cancel();
    _sessionHandled = true;
    unawaited(_safeStopSpeech());
    setState(() {
      _listening = false;
      _isErrorHint = true;
      _statusHint = 'Mic error: $errorMsg';
    });
  }

  void _onSpeechStatus(String status) {
    if (!mounted) return;
    if (status == 'listening') {
      _sawListeningStatus = true;
      return;
    }
    if (status == 'notListening') {
      if (_sawListeningStatus &&
          _listening &&
          _textController.text.trim().isNotEmpty) {
        setState(() => _listening = false);
      }
      return;
    }
    if (status != 'done') return;

    final sessionId = _listenSessionId;
    if (_listening) setState(() => _listening = false);
    if (_sessionHandled) return;

    _statusFallbackTimer?.cancel();
    _statusFallbackTimer = Timer(const Duration(milliseconds: 150), () {
      if (!mounted || sessionId != _listenSessionId || _sessionHandled) return;
      _sessionHandled = true;
      final words = _textController.text.trim();
      if (words.isNotEmpty) {
        _textController.clear();
        unawaited(
          _addWordMessage(words, icon: Icons.mic_rounded, isMe: true),
        );
      } else {
        setState(() {
          _isErrorHint = true;
          _statusHint = 'No speech detected. Tap mic and speak a word.';
        });
      }
    });
  }

  Future<void> _safeStopSpeech() async {
    try {
      await _speech.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    _statusFallbackTimer?.cancel();
    _speech.cancel();
    _textController.dispose();
    _scrollController.dispose();
    if (_ownsVoiceFeedback) {
      _voiceFeedback.dispose();
    } else {
      _voiceFeedback.stop();
    }
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _addWordMessage(
    String rawWord, {
    required IconData icon,
    required bool isMe,
    bool playSignVideo = true,
    bool speakAloud = false,
  }) async {
    final word = rawWord.trim();
    if (word.isEmpty) return;

    setState(() {
      _messages.add(ConversationMessage(text: word, icon: icon, isMe: isMe));
      _statusHint = null;
      _isErrorHint = false;
      _suggestions = const [];
    });
    _scrollToBottom();

    if (speakAloud && AppSettings.instance.autoSpeakSigns) {
      unawaited(_voiceFeedback.speakDetectedSign(word));
    }

    if (playSignVideo) {
      await _lookupAndPlayWord(word, announceIfMissing: isMe);
    }
  }

  Future<void> _lookupAndPlayWord(
    String word, {
    bool announceIfMissing = false,
  }) async {
    setState(() {
      _loadingVideo = true;
      _isErrorHint = false;
      _suggestions = const [];
      _statusHint = 'Finding sign for "$word"...';
    });
    try {
      final result = await widget.apiClient.searchSign(word);
      if (!mounted) return;
      if (result.found && result.match != null) {
        setState(() {
          _activeVideo = result.match;
          _isErrorHint = false;
          _suggestions = const [];
          _statusHint = 'Showing sign: ${result.match!.word}';
        });
      } else {
        setState(() {
          _activeVideo = null;
          _isErrorHint = true;
          _suggestions = result.suggestions.take(5).toList(growable: false);
          _statusHint = '"$word" শব্দটি আমাদের রেকর্ডে নেই';
        });
        if (announceIfMissing && AppSettings.instance.autoSpeakSigns) {
          unawaited(_voiceFeedback.speakNotFound(word));
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _activeVideo = null;
          _isErrorHint = true;
          _suggestions = const [];
          _statusHint = BdslApiClient.friendlyError(error);
        });
      }
    } finally {
      if (mounted) setState(() => _loadingVideo = false);
    }
  }

  Future<void> _sendTypedWord() async {
    final word = _textController.text.trim();
    if (word.isEmpty) return;
    _textController.clear();
    await _addWordMessage(
      word,
      icon: Icons.keyboard_rounded,
      isMe: true,
    );
  }

  Future<void> _toggleVoiceInput() async {
    if (_listening) {
      _sessionHandled = true;
      _statusFallbackTimer?.cancel();
      setState(() => _listening = false);
      unawaited(_safeStopSpeech());
      final words = _textController.text.trim();
      if (words.isNotEmpty) {
        _textController.clear();
        await _addWordMessage(words, icon: Icons.mic_rounded, isMe: true);
      }
      return;
    }

    if (!_speechAvailable) {
      await _initSpeech();
      if (!mounted) return;
      if (!_speechAvailable) {
        setState(() {
          _isErrorHint = true;
          _statusHint = 'Speech recognition unavailable on device.';
        });
        return;
      }
    }

    unawaited(_voiceFeedback.stop());
    final sessionId = ++_listenSessionId;
    _sessionHandled = false;
    _sawListeningStatus = false;
    _statusFallbackTimer?.cancel();

    setState(() {
      _listening = true;
      _isErrorHint = false;
      _textController.clear();
      _statusHint = 'Listening for Bengali word...';
    });

    try {
      await _speech.listen(
        onResult: (recognizedWords, finalResult) {
          if (!mounted || sessionId != _listenSessionId) return;
          final words = recognizedWords.trim();
          if (words.isNotEmpty) {
            _textController.text = words;
          }
          if (finalResult && !_sessionHandled) {
            _sessionHandled = true;
            _statusFallbackTimer?.cancel();
            setState(() => _listening = false);
            unawaited(_safeStopSpeech());
            _textController.clear();
            if (words.isNotEmpty) {
              unawaited(
                _addWordMessage(words, icon: Icons.mic_rounded, isMe: true),
              );
            } else {
              setState(() {
                _isErrorHint = true;
                _statusHint = 'No speech detected. Tap mic and speak a word.';
              });
            }
          }
        },
      );
    } catch (error) {
      if (!mounted || sessionId != _listenSessionId) return;
      _sessionHandled = true;
      setState(() {
        _listening = false;
        _isErrorHint = true;
        _statusHint = 'Could not start mic: $error';
      });
    }
  }

  Future<void> _captureSignWord() async {
    final result = await Navigator.pushNamed(
      context,
      AppRoutes.signToText,
      arguments: true,
    );
    if (!mounted) return;
    if (result is String && result.trim().isNotEmpty) {
      await _addWordMessage(
        result.trim(),
        icon: Icons.front_hand_rounded,
        isMe: false,
        playSignVideo: false,
        speakAloud: true,
      );
    }
  }

  Future<void> _pickFromDirectory() async {
    final selected = await showSignDirectorySheet(
      context,
      apiClient: widget.apiClient,
    );
    if (!mounted || selected == null) return;
    final display = selected.word.replaceAll('_', ' / ');
    setState(() {
      _messages.add(
        ConversationMessage(
          text: display,
          icon: Icons.menu_book_rounded,
          isMe: true,
        ),
      );
      _activeVideo = selected;
      _isErrorHint = false;
      _suggestions = const [];
      _statusHint = 'Showing sign: ${selected.word}';
    });
    _scrollToBottom();
  }

  void _resetConversation() {
    unawaited(_voiceFeedback.stop());
    setState(() {
      _messages.clear();
      _activeVideo = null;
      _suggestions = const [];
      _statusHint = null;
      _isErrorHint = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Conversation',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ),
              const StatusChip(
                label: 'Two-Way',
                icon: Icons.swap_horiz_rounded,
                compact: true,
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: '102 Words Directory',
                visualDensity: VisualDensity.compact,
                onPressed: _pickFromDirectory,
                icon: const Icon(Icons.menu_book_rounded),
              ),
              IconButton(
                tooltip: 'Clear conversation',
                visualDensity: VisualDensity.compact,
                onPressed: _messages.isEmpty && _activeVideo == null
                    ? null
                    : _resetConversation,
                icon: const Icon(Icons.delete_sweep_rounded),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _quickWords.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final word = _quickWords[index];
              return ActionChip(
                visualDensity: VisualDensity.compact,
                label: Text(word),
                onPressed: () => _addWordMessage(
                  word,
                  icon: Icons.touch_app_rounded,
                  isMe: true,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _messages.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: PremiumCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.forum_rounded,
                            size: 36,
                            color: scheme.primary,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Deaf ↔ Hearing Live Conversation',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '• Deaf user: Tap the hand icon to sign (speaks aloud automatically).\n'
                            '• Hearing user: Speak, type, or tap a word above to show the sign video.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  height: 1.45,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  itemCount: _messages.length,
                  itemBuilder: (context, index) {
                    final message = _messages[index];
                    return _ChatBubble(
                      message: message,
                      onPlaySign: () => _lookupAndPlayWord(message.text),
                      onSpeak: () => unawaited(
                        _voiceFeedback.speakDetectedSign(message.text),
                      ),
                    );
                  },
                ),
        ),
        if (_activeVideo != null || _loadingVideo || _statusHint != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: PremiumCard(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _isErrorHint
                            ? Icons.info_outline_rounded
                            : Icons.sign_language_rounded,
                        size: 18,
                        color: _isErrorHint ? scheme.error : scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _statusHint ?? _activeVideo?.word ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                color: _isErrorHint ? scheme.error : null,
                              ),
                        ),
                      ),
                      if (_loadingVideo)
                        const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Close panel',
                          onPressed: () => setState(() {
                            _activeVideo = null;
                            _statusHint = null;
                            _suggestions = const [];
                            _isErrorHint = false;
                          }),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                    ],
                  ),
                  if (_suggestions.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: _suggestions
                          .map(
                            (video) => ActionChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(video.word),
                              onPressed: () => _addWordMessage(
                                video.word,
                                icon: Icons.touch_app_rounded,
                                isMe: true,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  if (_activeVideo != null) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(
                        height: 165,
                        width: double.infinity,
                        child: SignVideoPlayer(
                          url: _activeVideo!.absoluteVideoUrl,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
          child: PremiumCard(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Sign via camera',
                  onPressed: _captureSignWord,
                  icon: const Icon(Icons.front_hand_rounded),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: _listening ? 'Stop mic' : 'Speak word',
                  onPressed: _toggleVoiceInput,
                  color: _listening ? scheme.error : null,
                  icon: Icon(
                    _listening ? Icons.stop_rounded : Icons.mic_rounded,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: TextField(
                    controller: _textController,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendTypedWord(),
                    decoration: InputDecoration(
                      hintText: _listening ? 'Listening...' : 'বাংলা শব্দ লিখুন...',
                      isDense: true,
                      filled: true,
                      fillColor: scheme.surfaceContainerHighest.withValues(
                        alpha: .65,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton.filled(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Send word',
                  onPressed: _sendTypedWord,
                  icon: const Icon(Icons.send_rounded, size: 18),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    required this.message,
    required this.onPlaySign,
    required this.onSpeak,
  });

  final ConversationMessage message;
  final VoidCallback onPlaySign;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color =
        message.isMe ? scheme.primary : scheme.surfaceContainerHighest;
    final textColor = message.isMe ? scheme.onPrimary : scheme.onSurface;
    return Align(
      alignment: message.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: onPlaySign,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .78,
          ),
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(20).copyWith(
              bottomRight: Radius.circular(message.isMe ? 6 : 20),
              bottomLeft: Radius.circular(message.isMe ? 20 : 6),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(message.icon, color: textColor, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  message.text,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: onSpeak,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.volume_up_rounded,
                    color: textColor.withValues(alpha: .88),
                    size: 18,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: onPlaySign,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.play_circle_outline_rounded,
                    color: textColor.withValues(alpha: .88),
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
