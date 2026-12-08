import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/config/api_config.dart';
import '../../core/services/app_settings.dart';
import '../../core/services/backend_status_service.dart';
import '../../core/services/voice_feedback_service.dart';
import '../../shared/widgets/backend_url_dialog.dart';
import '../../shared/widgets/premium_card.dart';
import '../../shared/widgets/status_chip.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.showTitle = true,
    this.voiceFeedback,
  });

  final bool showTitle;
  final VoiceFeedback? voiceFeedback;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final VoiceFeedback _voiceFeedback;
  late final bool _ownsVoiceFeedback;

  @override
  void initState() {
    super.initState();
    _ownsVoiceFeedback = widget.voiceFeedback == null;
    _voiceFeedback = widget.voiceFeedback ?? TtsVoiceFeedbackService();
  }

  @override
  void dispose() {
    if (_ownsVoiceFeedback) {
      _voiceFeedback.dispose();
    } else {
      _voiceFeedback.stop();
    }
    super.dispose();
  }

  Future<void> _editBackendUrl(BuildContext context) async {
    final updated = await showBackendUrlDialog(context);
    if (updated != null && updated.trim().isNotEmpty) {
      ApiConfig.setBaseUrl(updated);
      await BackendStatusService.instance.checkHealth();
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    final scheme = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: Listenable.merge([settings, BackendStatusService.instance]),
      builder: (context, _) {
        final statusService = BackendStatusService.instance;
        final speedNormalized =
            ((settings.speechRate - 0.20) / 0.65).clamp(0.0, 1.0);

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
          children: [
            if (widget.showTitle) ...[
              Text(
                'Settings',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
              ),
              const SizedBox(height: 14),
            ],
            _Section(
              title: 'Appearance',
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text(
                        'Light',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text(
                        'Dark',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text(
                        'System',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  selected: {settings.themeMode},
                  onSelectionChanged: (value) =>
                      settings.setThemeMode(value.first),
                ),
              ),
            ),
            _Section(
              title: 'Voice & Speech',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Auto-speak detected signs'),
                    subtitle: const Text(
                      'Speaks recognized signs & alerts aloud for visually impaired users',
                    ),
                    value: settings.autoSpeakSigns,
                    onChanged: settings.setAutoSpeakSigns,
                  ),
                  const SizedBox(height: 6),
                  _SliderRow(
                    label: 'Speech speed',
                    valueText: '${(speedNormalized * 100).round()}%',
                    value: settings.speechRate,
                    min: 0.20,
                    max: 0.85,
                    onChanged: settings.setSpeechRate,
                  ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: () => unawaited(
                      _voiceFeedback.speakDetectedSign(
                        'স্বাগতম, বাংলা সাইন ভাষা যোগাযোগ ব্যবস্থা।',
                      ),
                    ),
                    icon: const Icon(Icons.volume_up_rounded, size: 18),
                    label: const Text('Test Voice (স্বাগতম)'),
                  ),
                ],
              ),
            ),
            _Section(
              title: 'Recognition',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SliderRow(
                    label: 'Confidence threshold',
                    valueText: '${(settings.confidenceThreshold * 100).round()}%',
                    value: settings.confidenceThreshold,
                    min: 0.30,
                    max: 0.75,
                    onChanged: settings.setConfidenceThreshold,
                  ),
                  Text(
                    'Lower accepts 60–70% matched signs; higher requires stricter confidence.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            _Section(
              title: 'Accessibility',
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Large text'),
                    subtitle: const Text('Scales text across all screens'),
                    value: settings.largeText,
                    onChanged: settings.setLargeText,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Haptic feedback'),
                    value: settings.hapticsEnabled,
                    onChanged: settings.setHapticsEnabled,
                  ),
                ],
              ),
            ),
            _Section(
              title: 'Backend Server',
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ApiConfig.baseUrl,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          statusService.isActive
                              ? 'Connected (${statusService.signVideos} signs)'
                              : (statusService.errorMessage ?? 'Not connected'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: statusService.isActive
                                    ? scheme.tertiary
                                    : scheme.error,
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: () => _editBackendUrl(context),
                    child: const Text('Change URL'),
                  ),
                ],
              ),
            ),
            _Section(
              title: 'About',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const StatusChip(
                    label: 'Thesis Demo',
                    icon: Icons.school_rounded,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Bangla Sign Language Two-Way Communication System',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Version 1.0.0 • 102 BdSLW Classes',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Supervisor : Prof. Dr. Nasima Begum',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Co-Supervisor : Shahriar Raj',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Developed by',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 4),
                  const Text('Md. Mizanur Rahman'),
                  const Text('Nashrah Zakir'),
                  const Text('Lamia Akter Jesmin'),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: settings.resetDefaults,
                    icon: const Icon(Icons.restore_rounded, size: 18),
                    label: const Text('Reset to defaults'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PremiumCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            Text(
              valueText,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
