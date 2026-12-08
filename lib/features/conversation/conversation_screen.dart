import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../app/routes.dart';
import '../../core/models/sign_video.dart';
import '../../core/services/bdsl_api_client.dart';
import '../../shared/media/sign_video_player.dart';
import '../../shared/models/mock_data.dart';
import '../../shared/models/mock_models.dart';
import '../../shared/widgets/premium_card.dart';
import '../../shared/widgets/status_chip.dart';

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({super.key});

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  final _api = const BdslApiClient();
  final _speech = SpeechToText();
  final _textController = TextEditingController();
  final _scrollController = ScrollController();

  late List<ConversationMessage> _messages;
  SignVideo? _activeVideo;
  bool _loadingVideo = false;
  bool _speechAvailable = false;
  bool _listening = false;
  String? _statusHint;

  @override
  void initState() {
    super.initState();
    _messages = List<ConversationMessage>.from(conversationMessages);
    _initSpeech();
  }

  Future<void> _initSpeech() async {
    final available = await _speech.initialize(
      onError: (error) {
        if (mounted) {
          setState(() {
            _listening = false;
            _statusHint = 'Mic error: ${error.errorMsg}';
          });
        }
      },
      onStatus: (status) {
        if ((status == 'done' || status == 'notListening') && mounted) {
          setState(() => _listening = false);
        }
      },
    );
    if (mounted) setState(() => _speechAvailable = available);
  }

  @override
  void dispose() {
    _speech.cancel();
    _textController.dispose();
    _scrollController.dispose();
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
  }) async {
    final word = rawWord.trim();
    if (word.isEmpty) return;

    setState(() {
      _messages.add(ConversationMessage(text: word, icon: icon, isMe: isMe));
      _statusHint = null;
    });
    _scrollToBottom();

    if (playSignVideo) {
      await _lookupAndPlayWord(word);
    }
  }

  Future<void> _lookupAndPlayWord(String word) async {
    setState(() {
      _loadingVideo = true;
      _statusHint = 'Finding sign for "$word"...';
    });
    try {
      final result = await _api.searchSign(word);
      if (!mounted) return;
      if (result.match != null) {
        setState(() {
          _activeVideo = result.match;
          _statusHint = 'Showing sign: ${result.match!.word}';
        });
      } else {
        setState(() {
          _statusHint = 'No sign video found for "$word"';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _statusHint = 'Backend unreachable: $error');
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
    if (!_speechAvailable) {
      setState(() => _statusHint = 'Speech recognition unavailable on device.');
      return;
    }
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }

    setState(() {
      _listening = true;
      _statusHint = 'Listening for Bengali word...';
    });
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: 'bn_BD',
        listenMode: ListenMode.confirmation,
        partialResults: true,
      ),
      onResult: (result) {
        if (!mounted) return;
        final words = result.recognizedWords.trim();
        if (words.isNotEmpty) {
          _textController.text = words;
        }
        if (result.finalResult && words.isNotEmpty) {
          _textController.clear();
          setState(() => _listening = false);
          _addWordMessage(
            words,
            icon: Icons.mic_rounded,
            isMe: true,
          );
        }
      },
    );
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
      );
    }
  }

  void _resetConversation() {
    setState(() {
      _messages = List<ConversationMessage>.from(conversationMessages);
      _activeVideo = null;
      _statusHint = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Conversation',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const StatusChip(label: 'Word Mode', icon: Icons.bolt_rounded),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'Reset conversation',
                onPressed: _resetConversation,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: recentWords.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final word = recentWords[index];
              return ActionChip(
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
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            itemCount: _messages.length,
            itemBuilder: (context, index) {
              final message = _messages[index];
              return _ChatBubble(
                message: message,
                onTap: () => _lookupAndPlayWord(message.text),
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
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.sign_language_rounded,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _statusHint ?? _activeVideo?.word ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                      if (_loadingVideo)
                        const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else if (_activeVideo != null)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Close video',
                          onPressed: () => setState(() {
                            _activeVideo = null;
                            _statusHint = null;
                          }),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                    ],
                  ),
                  if (_activeVideo != null) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(
                        height: 170,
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
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: PremiumCard(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Sign via camera',
                  onPressed: _captureSignWord,
                  icon: const Icon(Icons.front_hand_rounded),
                ),
                IconButton(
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
                      hintText: 'বাংলা শব্দ লিখুন...',
                      isDense: true,
                      filled: true,
                      fillColor: scheme.surfaceContainerHighest.withValues(
                        alpha: .65,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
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
  const _ChatBubble({required this.message, required this.onTap});

  final ConversationMessage message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = message.isMe
        ? scheme.primary
        : scheme.surfaceContainerHighest;
    final textColor = message.isMe ? scheme.onPrimary : scheme.onSurface;
    return Align(
      alignment: message.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .75,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(22).copyWith(
              bottomRight: Radius.circular(message.isMe ? 6 : 22),
              bottomLeft: Radius.circular(message.isMe ? 22 : 6),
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
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.play_circle_outline_rounded,
                color: textColor.withValues(alpha: .8),
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
