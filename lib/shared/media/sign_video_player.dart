import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class SignVideoPlayer extends StatefulWidget {
  const SignVideoPlayer({super.key, required this.url, this.autoPlay = true});

  final String url;
  final bool autoPlay;

  @override
  State<SignVideoPlayer> createState() => _SignVideoPlayerState();
}

class _SignVideoPlayerState extends State<SignVideoPlayer> {
  VideoPlayerController? _controller;
  bool _failed = false;
  String? _errorMessage;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SignVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _reload();
    }
  }

  void _reload() {
    _controller?.dispose();
    _controller = null;
    setState(() {
      _failed = false;
      _errorMessage = null;
    });
    _load();
  }

  Future<VideoPlayerController> _createAndInit(VideoViewType viewType) async {
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.url),
      viewType: viewType,
    );
    try {
      await controller.initialize();
      return controller;
    } catch (_) {
      await controller.dispose();
      rethrow;
    }
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    VideoPlayerController? controller;
    try {
      try {
        controller = await _createAndInit(VideoViewType.textureView);
      } catch (textureError) {
        if (!mounted || generation != _loadGeneration) return;
        debugPrint(
          'SignVideoPlayer textureView failed for ${widget.url}, '
          'retrying with platformView: $textureError',
        );
        controller = await _createAndInit(VideoViewType.platformView);
      }

      if (!mounted || generation != _loadGeneration) {
        await controller.dispose();
        return;
      }

      _controller = controller;
      if (mounted && generation == _loadGeneration) {
        setState(() {});
      }
      unawaited(controller.setLooping(true));
      if (widget.autoPlay) {
        unawaited(controller.play());
      }
    } catch (error) {
      debugPrint('SignVideoPlayer failed for ${widget.url}: $error');
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _failed = true;
          _errorMessage = '$error';
        });
      }
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final scheme = Theme.of(context).colorScheme;
    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.videocam_off_rounded, color: scheme.error, size: 48),
              const SizedBox(height: 10),
              Text(
                'Could not play sign video',
                style: Theme.of(context).textTheme.titleSmall,
                textAlign: TextAlign.center,
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 4),
                Text(
                  _errorMessage!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _reload,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (controller == null || !controller.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }
    final size = controller.value.size;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (size.width > 0 && size.height > 0)
          FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: VideoPlayer(controller),
            ),
          )
        else
          Center(child: VideoPlayer(controller)),
        Positioned(
          right: 10,
          bottom: 10,
          child: IconButton.filledTonal(
            onPressed: () {
              setState(() {
                controller.value.isPlaying ? controller.pause() : controller.play();
              });
            },
            icon: Icon(
              controller.value.isPlaying
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
            ),
          ),
        ),
      ],
    );
  }
}
