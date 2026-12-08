import 'package:flutter/material.dart';

import '../../app/routes.dart';
import '../../shared/models/mock_data.dart';
import '../../shared/widgets/backend_status_banner.dart';
import '../../shared/widgets/mode_card.dart';
import '../../shared/widgets/premium_card.dart';
import '../../shared/widgets/status_chip.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Row(
          children: [
            const Hero(
              tag: 'app-logo',
              child: CircleAvatar(
                radius: 24,
                child: Icon(Icons.front_hand_rounded),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'স্বাগতম',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  Text(
                    'BdSL Connect',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ],
              ),
            ),
            IconButton.filledTonal(
              onPressed: () => Navigator.pushNamed(context, AppRoutes.settings),
              icon: const Icon(Icons.settings_rounded),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const BackendStatusBanner(),
        const SizedBox(height: 16),
        _StaggerIn(
          delayMs: 0,
          child: PremiumCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    width: 128,
                    height: 92,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer.withValues(alpha: .55),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(
                          Icons.record_voice_over_rounded,
                          size: 62,
                          color: scheme.primary,
                        ),
                        Positioned(
                          right: 22,
                          bottom: 18,
                          child: Icon(
                            Icons.front_hand_rounded,
                            size: 38,
                            color: scheme.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                StatusChip(
                  label: 'AI Accessibility',
                  icon: Icons.auto_awesome_rounded,
                  color: scheme.tertiary,
                ),
                const SizedBox(height: 14),
                Text(
                  'Two-Way Communication',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'বাংলা সাইন ভাষা থেকে টেক্সট ও কথায়, আবার কথা বা লেখা থেকে সাইন উপস্থাপনায়।',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _StaggerIn(
          delayMs: 70,
          child: ModeCard(
            title: 'Sign to Text & Speech',
            subtitle: 'ক্যামেরা ব্যবহার করে বাংলা সাইন ভাষা চিনুন',
            icon: Icons.camera_alt_rounded,
            color: scheme.primary,
            onTap: () => Navigator.pushNamed(context, AppRoutes.signToText),
          ),
        ),
        const SizedBox(height: 12),
        _StaggerIn(
          delayMs: 130,
          child: ModeCard(
            title: 'Speech / Text to Sign',
            subtitle: 'বাংলা কথা বা লেখা সাইন ভিডিওতে রূপান্তর করুন',
            icon: Icons.mic_rounded,
            color: scheme.secondary,
            onTap: () => Navigator.pushNamed(context, AppRoutes.speechToSign),
          ),
        ),
        const SizedBox(height: 12),
        _StaggerIn(
          delayMs: 190,
          child: ModeCard(
            title: 'Conversation Mode',
            subtitle: 'দুই ব্যবহারকারীর জন্য লাইভ কথোপকথন',
            icon: Icons.forum_rounded,
            color: scheme.tertiary,
            onTap: () => Navigator.pushNamed(context, AppRoutes.conversation),
          ),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Text(
                'Recent translations',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pushNamed(context, AppRoutes.history),
              child: const Text('সব দেখুন'),
            ),
          ],
        ),
        ...recentTranslations.asMap().entries.map(
          (entry) => _StaggerIn(
            delayMs: 240 + entry.key * 45,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PremiumCard(
                onTap: () => Navigator.pushNamed(
                  context,
                  AppRoutes.speechToSign,
                  arguments: entry.value,
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Icon(Icons.history_rounded, color: scheme.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        entry.value,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    Icon(
                      Icons.play_circle_fill_rounded,
                      color: scheme.secondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StaggerIn extends StatelessWidget {
  const _StaggerIn({required this.delayMs, required this.child});

  final int delayMs;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 360 + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
