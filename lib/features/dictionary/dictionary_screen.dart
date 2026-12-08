import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/models/sign_video.dart';
import '../../core/services/bdsl_api_client.dart';
import '../../core/services/voice_feedback_service.dart';
import '../../shared/media/sign_video_player.dart';
import '../../shared/widgets/premium_card.dart';
import '../../shared/widgets/status_chip.dart';

class DictionaryScreen extends StatefulWidget {
  const DictionaryScreen({
    super.key,
    this.apiClient = const BdslApiClient(),
    this.voiceFeedback,
  });

  final BdslApiClient apiClient;
  final VoiceFeedback? voiceFeedback;

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
  final _searchController = TextEditingController();
  late final VoiceFeedback _voiceFeedback;
  late final bool _ownsVoiceFeedback;

  List<SignVideo> _allSigns = const [];
  SignVideo? _selected;
  bool _loading = true;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _ownsVoiceFeedback = widget.voiceFeedback == null;
    _voiceFeedback = widget.voiceFeedback ?? TtsVoiceFeedbackService();
    _loadSigns();
  }

  @override
  void dispose() {
    _searchController.dispose();
    if (_ownsVoiceFeedback) {
      _voiceFeedback.dispose();
    } else {
      _voiceFeedback.stop();
    }
    super.dispose();
  }

  Future<void> _loadSigns({bool forceRefresh = false}) async {
    if (forceRefresh) {
      BdslApiClient.clearSignCache();
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final signs = await widget.apiClient.listSigns();
      if (!mounted) return;
      setState(() {
        _allSigns = signs;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = BdslApiClient.friendlyError(error);
        _loading = false;
      });
    }
  }

  String _displayWord(SignVideo video) => video.word.replaceAll('_', ' / ');

  List<SignVideo> get _filteredSigns {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _allSigns;
    return _allSigns.where((video) {
      final raw = video.word.toLowerCase();
      final display = _displayWord(video).toLowerCase();
      return raw.contains(q) || display.contains(q);
    }).toList(growable: false);
  }

  void _selectSign(SignVideo video) {
    setState(() => _selected = video);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final filtered = _filteredSigns;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Word Dictionary',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ),
              if (!_loading && _error == null)
                StatusChip(
                  label: _query.trim().isEmpty
                      ? '${_allSigns.length} Words'
                      : '${filtered.length}/${_allSigns.length}',
                  icon: Icons.menu_book_rounded,
                  compact: true,
                ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Refresh directory',
                visualDensity: VisualDensity.compact,
                onPressed: _loading ? null : () => _loadSigns(forceRefresh: true),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'শব্দ খুঁজুন... (Search 102 words)',
              isDense: true,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                    )
                  : null,
              filled: true,
              fillColor: scheme.surfaceContainerLow,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        if (_selected != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: PremiumCard(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const StatusChip(
                        label: 'Sign Preview',
                        icon: Icons.sign_language_rounded,
                        compact: true,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _displayWord(_selected!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                        ),
                      ),
                      IconButton.filledTonal(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Speak word',
                        onPressed: () => unawaited(
                          _voiceFeedback.speakDetectedSign(_selected!.word),
                        ),
                        icon: const Icon(Icons.volume_up_rounded, size: 18),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Close video',
                        onPressed: () => setState(() => _selected = null),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      height: 190,
                      width: double.infinity,
                      child: SignVideoPlayer(url: _selected!.absoluteVideoUrl),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Expanded(child: _buildGrid(context, filtered)),
      ],
    );
  }

  Widget _buildGrid(BuildContext context, List<SignVideo> filtered) {
    final scheme = Theme.of(context).colorScheme;

    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Loading sign word dictionary...'),
          ],
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_rounded, size: 48, color: scheme.error),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: scheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                onPressed: () => _loadSigns(forceRefresh: true),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (filtered.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'কোনো শব্দ পাওয়া যায়নি ("$_query")।',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: 58,
      ),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final video = filtered[index];
        final originalNumber = _allSigns.indexOf(video) + 1;
        final isSelected = _selected?.word == video.word;
        return Material(
          color: isSelected
              ? scheme.primaryContainer.withValues(alpha: .65)
              : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _selectSign(video),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected
                      ? scheme.primary
                      : scheme.outlineVariant.withValues(alpha: .4),
                  width: isSelected ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: .14),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$originalNumber',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _displayWord(video),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  Icon(
                    isSelected
                        ? Icons.pause_circle_outline_rounded
                        : Icons.play_circle_outline_rounded,
                    size: 18,
                    color: isSelected ? scheme.primary : scheme.secondary,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
