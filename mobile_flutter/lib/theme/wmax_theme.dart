import 'dart:ui';
import 'package:flutter/material.dart';

/// WMAX 3D Design System — Glassmorphic, Neumorphic, depth-rich.
class WmaxTheme {
  WmaxTheme._();

  // ── Brand palette ──────────────────────────────────────────────
  static const Color ink        = Color(0xFF0B1426);
  static const Color inkLight   = Color(0xFF1E293B);
  static const Color muted      = Color(0xFF64748B);
  static const Color subtle     = Color(0xFF94A3B8);
  static const Color surface    = Color(0xFFF0F4FA);
  static const Color card       = Color(0xFFFFFFFF);

  // Accent gradients
  static const Color primary    = Color(0xFF3B82F6);
  static const Color primaryDk  = Color(0xFF1D4ED8);
  static const Color accent     = Color(0xFF06B6D4);
  static const Color accentDk   = Color(0xFF0891B2);

  // Semantic
  static const Color danger     = Color(0xFFEF4444);
  static const Color dangerDk   = Color(0xFFDC2626);
  static const Color warning    = Color(0xFFF59E0B);
  static const Color success    = Color(0xFF10B981);
  static const Color successDk  = Color(0xFF059669);

  // ── Background gradient (main scaffold) ────────────────────────
  static const LinearGradient bgGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFEEF2FF), Color(0xFFF0F9FF), Color(0xFFF0FDF4)],
    stops: [0.0, 0.5, 1.0],
  );

  static const LinearGradient darkBgGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0F172A), Color(0xFF020617)],
  );

  // ── 3D Card decoration ─────────────────────────────────────────
  static BoxDecoration glass({
    Color? tint,
    double opacity = 0.7,
    double borderOpacity = 0.18,
    double blur = 24,
    double radius = 24,
  }) {
    final base = tint ?? Colors.white;
    return BoxDecoration(
      color: base.withValues(alpha: opacity),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: Colors.white.withValues(alpha: borderOpacity),
        width: 1.2,
      ),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF0B1426).withValues(alpha: 0.06),
          blurRadius: 32,
          offset: const Offset(0, 8),
          spreadRadius: -4,
        ),
        BoxShadow(
          color: const Color(0xFF0B1426).withValues(alpha: 0.04),
          blurRadius: 12,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  /// Elevated 3D "floating" card with strong depth.
  static BoxDecoration elevated3D({
    Color color = card,
    double radius = 24,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.5),
        width: 1.5,
      ),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF1E40AF).withValues(alpha: 0.08),
          blurRadius: 40,
          offset: const Offset(0, 12),
          spreadRadius: -6,
        ),
        BoxShadow(
          color: const Color(0xFF0B1426).withValues(alpha: 0.05),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
        // Inner highlight for 3D pop
        const BoxShadow(
          color: Color(0x12FFFFFF),
          blurRadius: 0,
          offset: Offset(0, -1),
          spreadRadius: 0,
        ),
      ],
    );
  }

  /// Neumorphic-style pressed/inset decoration.
  static BoxDecoration neumorphicInset({
    Color bg = const Color(0xFFF1F5F9),
    double radius = 18,
  }) {
    return BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.06),
          blurRadius: 6,
          offset: const Offset(2, 2),
        ),
        const BoxShadow(
          color: Color(0xCCFFFFFF),
          blurRadius: 6,
          offset: Offset(-2, -2),
        ),
      ],
    );
  }

  /// 3D icon container with gradient and glow.
  static BoxDecoration iconBubble(Color color, {double radius = 14}) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(color, Colors.white, 0.25)!,
          color,
          Color.lerp(color, Colors.black, 0.1)!,
        ],
        stops: const [0.0, 0.5, 1.0],
      ),
      border: Border.all(
        color: Color.lerp(color, Colors.white, 0.45)!,
        width: 1.2,
      ),
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: 0.35),
          blurRadius: 12,
          offset: const Offset(0, 4),
          spreadRadius: -2,
        ),
        BoxShadow(
          color: color.withValues(alpha: 0.15),
          blurRadius: 4,
          offset: const Offset(0, 1),
        ),
      ],
    );
  }

  /// Animated pill-gradient for nav bar or status.
  static LinearGradient pillGradient(Color start, Color end) {
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [start, end],
    );
  }
}

/// Frosted glass container — wraps child with BackdropFilter blur.
class GlassContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsets? padding;
  final EdgeInsets? margin;
  final double blur;
  final double opacity;
  final double radius;
  final Color? tint;
  final Color? borderColor;

  const GlassContainer({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.blur = 20,
    this.opacity = 0.72,
    this.radius = 24,
    this.tint,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding ?? const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: (tint ?? Colors.white).withValues(alpha: opacity),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: borderColor ?? Colors.white.withValues(alpha: 0.22),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0B1426).withValues(alpha: 0.06),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                  spreadRadius: -4,
                ),
              ],
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Shimmer highlight that sweeps across a card for a 3D gleam effect.
class ShimmerHighlight extends StatefulWidget {
  final Widget child;
  final double width;
  final double height;

  const ShimmerHighlight({
    super.key,
    required this.child,
    this.width = double.infinity,
    this.height = double.infinity,
  });

  @override
  State<ShimmerHighlight> createState() => _ShimmerHighlightState();
}

class _ShimmerHighlightState extends State<ShimmerHighlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        return ShaderMask(
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(-1.0 + 2.0 * _ctrl.value, -0.3),
              end: Alignment(-0.5 + 2.0 * _ctrl.value, 0.3),
              colors: const [
                Color(0x00FFFFFF),
                Color(0x18FFFFFF),
                Color(0x00FFFFFF),
              ],
            ).createShader(bounds);
          },
          blendMode: BlendMode.srcATop,
          child: widget.child,
        );
      },
    );
  }
}
