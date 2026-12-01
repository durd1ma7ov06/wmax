import 'package:flutter/material.dart';

/// Shared surfaces keep depth on the icons and the information easy to read.
abstract final class WmaxSurface {
  static const background = Color(0xFFF4F7FC);
  static const ink = Color(0xFF142343);
  static const muted = Color(0xFF64748B);
  static const blue = Color(0xFF2864EE);

  static BoxDecoration decoration({Color? tint, double radius = 22}) =>
      BoxDecoration(
        color: tint == null ? Colors.white : null,
        gradient: tint == null
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color.lerp(Colors.white, tint, 0.06)!, Colors.white],
              ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: tint == null
              ? const Color(0xFFE7EDF6)
              : tint.withValues(alpha: 0.18),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06142C58),
            blurRadius: 22,
            offset: Offset(0, 7),
          ),
        ],
      );
}
