import 'package:flutter/material.dart';

import '../../core/models/sign_video.dart';
import '../../core/services/bdsl_api_client.dart';
import '../../shared/media/sign_video_player.dart';
import '../../shared/widgets/app_background.dart';
import '../../shared/widgets/premium_card.dart';
import '../../shared/widgets/primary_button.dart';
import '../../shared/widgets/sign_directory_sheet.dart';
import '../../shared/widgets/status_chip.dart';

class TextToSignScreen extends StatefulWidget {
  const TextToSignScreen({
    super.key,
    this.initialText,
    this.apiClient = const BdslApiClient(),
  });

  final String? initialText;
  final BdslApiClient apiClient;

  @override
  State<TextToSignScreen> createState() => _TextToSignScreenState();
}

class _TextToSignScreenState extends State<TextToSignScreen> {
  late final TextEditingController _controller;

  SignLookupResult? _result;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText ?? '');
    if ((widget.initialText ?? '').trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookup());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _lookup([String? value]) async {
    final query = (value ?? _controller.text).trim();
    if (query.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.apiClient.searchSign(query);
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) setState(() => _error = BdslApiClient.friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openDirectory() async {
    final selected = await showSignDirectorySheet(
      context,
      apiClient: widget.apiClient,
    );
    if (!mounted || selected == null) return;
    setState(() {
      _error = null;
      _controller.text = selected.word.replaceAll('_', ' / ');
      _result = SignLookupResult(
        query: selected.word,
        found: true,
        match: selected,
        suggestions: const [],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final match = _result?.match;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text(
          'Text to Sign',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton.icon(
            onPressed: _openDirectory,
            icon: const Icon(Icons.menu_book_rounded, size: 18),
            label: const Text('102 Words'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: AppBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onSubmitted: _lookup,
              decoration: InputDecoration(
                hintText: 'বাংলায় একটি শব্দ লিখুন...',
                filled: true,
                fillColor: scheme.surfaceContainerLow,
                suffixIcon: Padding(
                  padding: const EdgeInsets.all(10),
                  child: IconButton.filled(
                    onPressed: _loading ? null : _lookup,
                    icon: _loading
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_error != null)
              PremiumCard(
                child: Text(_error!, style: TextStyle(color: scheme.error)),
              ),
            if (match != null) ...[
              PremiumCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const StatusChip(
                      label: 'Matched sign video',
                      icon: Icons.check_circle_rounded,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      match.word,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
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
            ] else if (_result != null) ...[
              PremiumCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'No exact sign found',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Try one of the suggestions below or browse the supported directory.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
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
            ] else ...[
              PremiumCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reverse Translation',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Type a Bengali word and the backend will return the matching sign video.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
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
            ],
            const SizedBox(height: 18),
            if ((_result?.suggestions ?? const <SignVideo>[]).isNotEmpty) ...[
              Text('Suggestions', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _result!.suggestions
                    .map(
                      (video) => ActionChip(
                        label: Text(video.word),
                        onPressed: () {
                          _controller.text = video.word;
                          _lookup(video.word);
                        },
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 18),
            PrimaryButton(
              label: 'Search Sign',
              icon: Icons.search_rounded,
              onPressed: _loading ? null : _lookup,
            ),
          ],
        ),
      ),
    );
  }
}
