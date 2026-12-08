import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/app_settings.dart';

class PrimaryButton extends StatefulWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.height = 54,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final double height;

  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed && enabled ? .975 : 1,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOutCubic,
        child: FilledButton.icon(
          onPressed: widget.onPressed == null
              ? null
              : () {
                  if (AppSettings.instance.hapticsEnabled) {
                    HapticFeedback.lightImpact();
                  }
                  widget.onPressed!();
                },
          icon: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Icon(widget.icon, key: ValueKey(widget.icon)),
          ),
          label: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(widget.label, key: ValueKey(widget.label)),
          ),
          style: FilledButton.styleFrom(
            minimumSize: Size.fromHeight(widget.height),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
      ),
    );
  }
}
