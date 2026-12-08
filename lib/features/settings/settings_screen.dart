import 'package:flutter/material.dart';

import '../../shared/widgets/premium_card.dart';
import '../../shared/widgets/status_chip.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.showTitle = true});

  final bool showTitle;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  double _speed = .55;
  double _confidence = .72;
  bool _largeText = false;
  bool _haptics = true;
  String _appearance = 'System';

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        if (widget.showTitle) ...[
          Text(
            'Settings',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 16),
        ],
        _Section(
          title: 'Appearance',
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Light', label: Text('Light')),
              ButtonSegment(value: 'Dark', label: Text('Dark')),
              ButtonSegment(value: 'System', label: Text('System')),
            ],
            selected: {_appearance},
            onSelectionChanged: (value) =>
                setState(() => _appearance = value.first),
          ),
        ),
        _Section(
          title: 'Speech',
          child: Column(
            children: [
              _SliderRow(
                label: 'Speed',
                value: _speed,
                onChanged: (value) => setState(() => _speed = value),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: 'Bangla Female',
                decoration: const InputDecoration(labelText: 'Voice selection'),
                items: const [
                  DropdownMenuItem(
                    value: 'Bangla Female',
                    child: Text('Bangla Female'),
                  ),
                  DropdownMenuItem(
                    value: 'Bangla Male',
                    child: Text('Bangla Male'),
                  ),
                ],
                onChanged: (value) {},
              ),
            ],
          ),
        ),
        _Section(
          title: 'Recognition',
          child: _SliderRow(
            label: 'Confidence threshold',
            value: _confidence,
            onChanged: (value) => setState(() => _confidence = value),
          ),
        ),
        _Section(
          title: 'Accessibility',
          child: Column(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Large text'),
                value: _largeText,
                onChanged: (value) => setState(() => _largeText = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Haptic feedback'),
                value: _haptics,
                onChanged: (value) => setState(() => _haptics = value),
              ),
            ],
          ),
        ),
        _Section(
          title: 'About',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              StatusChip(label: 'Thesis Demo', icon: Icons.school_rounded),
              SizedBox(height: 12),
              Text('Bangla Sign Language Two-Way Communication System'),
              SizedBox(height: 8),
              Text('Version 1.0.0'),
              SizedBox(height: 8),
              Text('Team: BdSL Connect Research Group'),
            ],
          ),
        ),
      ],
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
      padding: const EdgeInsets.only(bottom: 14),
      child: PremiumCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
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
    required this.value,
    required this.onChanged,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            Text('${(value * 100).round()}%'),
          ],
        ),
        Slider(value: value, onChanged: onChanged),
      ],
    );
  }
}
