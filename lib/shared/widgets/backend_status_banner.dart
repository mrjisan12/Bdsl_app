import 'package:flutter/material.dart';

import '../../core/config/api_config.dart';
import '../../core/services/backend_status_service.dart';
import 'premium_card.dart';

class BackendStatusBanner extends StatelessWidget {
  const BackendStatusBanner({super.key, this.compact = false});

  final bool compact;

  Future<void> _showEditIpDialog(BuildContext context) async {
    final controller = TextEditingController(text: ApiConfig.baseUrl);
    final updated = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Backend Server URL'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            hintText: 'http://192.168.10.247:8000',
            labelText: 'PC IP & Port',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Save & Retry'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (updated != null && updated.trim().isNotEmpty) {
      ApiConfig.setBaseUrl(updated);
      await BackendStatusService.instance.checkHealth();
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = BackendStatusService.instance;
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final state = service.state;

        final (Color tint, IconData icon, String title, String subtitle) =
            switch (state) {
          BackendHealthState.checking => (
              scheme.primary,
              Icons.sync_rounded,
              'Checking backend...',
              ApiConfig.baseUrl,
            ),
          BackendHealthState.active => (
              scheme.tertiary,
              Icons.check_circle_rounded,
              'Backend Active',
              service.signVideos > 0
                  ? '${service.device} • ${service.signVideos} signs ready'
                  : 'Connected to ${ApiConfig.baseUrl}',
            ),
          BackendHealthState.error => (
              scheme.error,
              Icons.cloud_off_rounded,
              'Connection Problem',
              service.errorMessage ?? 'Cannot reach ${ApiConfig.baseUrl}',
            ),
        };

        return PremiumCard(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 16,
            vertical: compact ? 8 : 12,
          ),
          child: Row(
            children: [
              Container(
                width: compact ? 30 : 36,
                height: compact ? 30 : 36,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: .14),
                  shape: BoxShape.circle,
                ),
                child: state == BackendHealthState.checking
                    ? Padding(
                        padding: EdgeInsets.all(compact ? 7 : 9),
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: tint,
                        ),
                      )
                    : Icon(icon, color: tint, size: compact ? 17 : 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: tint,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  color: tint,
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      subtitle,
                      maxLines: compact ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              if (state == BackendHealthState.error) ...[
                IconButton(
                  tooltip: 'Change server IP',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _showEditIpDialog(context),
                  icon: const Icon(Icons.edit_rounded, size: 18),
                ),
                FilledButton.tonalIcon(
                  onPressed: service.checkHealth,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Retry'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ] else if (state == BackendHealthState.active) ...[
                IconButton(
                  tooltip: 'Re-check connection',
                  visualDensity: VisualDensity.compact,
                  onPressed: service.checkHealth,
                  icon: Icon(Icons.refresh_rounded, size: 18, color: tint),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
