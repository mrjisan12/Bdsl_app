import 'package:flutter/material.dart';

import '../../app/routes.dart';
import '../../shared/models/mock_data.dart';
import '../../shared/widgets/app_background.dart';
import '../../shared/widgets/premium_card.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final groups = historyItems.map((item) => item.group).toSet();
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('History')),
      body: AppBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            for (final group in groups) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 10),
                child: Text(
                  group,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              ...historyItems
                  .where((item) => item.group == group)
                  .map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: PremiumCard(
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.speechToSign,
                          arguments: item.text,
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(child: Icon(item.icon)),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.text,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(item.time),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Play sign video',
                              onPressed: () => Navigator.pushNamed(
                                context,
                                AppRoutes.speechToSign,
                                arguments: item.text,
                              ),
                              icon: const Icon(Icons.play_circle_fill_rounded),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}
