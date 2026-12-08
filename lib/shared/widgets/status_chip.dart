import 'package:flutter/material.dart';

class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    this.icon,
    this.color,
    this.compact = false,
  });

  final String label;
  final IconData? icon;
  final Color? color;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? Theme.of(context).colorScheme.primary;
    return Chip(
      visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
      materialTapTargetSize:
          compact ? MaterialTapTargetSize.shrinkWrap : null,
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 6)
          : null,
      labelPadding: compact
          ? const EdgeInsets.only(left: 2, right: 6)
          : null,
      avatar: icon == null
          ? null
          : Icon(icon, size: compact ? 14 : 16, color: tint),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      labelStyle: TextStyle(
        color: tint,
        fontWeight: FontWeight.w700,
        fontSize: compact ? 12 : null,
      ),
      backgroundColor: tint.withValues(alpha: .1),
      side: BorderSide(color: tint.withValues(alpha: .18)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    );
  }
}
