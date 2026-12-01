import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// WMAX Liquid Glass (Glassmorphism 2.0 / VisionOS / iOS 18 style)
/// Design Tokens & Theme Configuration
/// ─────────────────────────────────────────────────────────────────────────────

abstract final class LiquidGlassTheme {
  // Vibrant organic accent palette
  static const Color cyan = Color(0xFF06B6D4);
  static const Color blue = Color(0xFF2563EB);
  static const Color primary = Color(0xFF0284C7);
  static const Color emerald = Color(0xFF10B981);
  static const Color amber = Color(0xFFF59E0B);
  static const Color rose = Color(0xFFF43F5E);
  static const Color violet = Color(0xFF8B5CF6);

  // Background and surface shades
  static const Color obsidianDark = Color(0xFF070D18);
  static const Color obsidianMid = Color(0xFF0B1426);
  static const Color obsidianDeep = Color(0xFF020617);

  static const Color pearlLight = Color(0xFFF1F5F9);
  static const Color pearlPure = Color(0xFFF8FAFC);
  static const Color pearlCool = Color(0xFFEEF2F6);

  // Optical refraction and specular reflection gradients
  static const LinearGradient refractionLight = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xCCFFFFFF), // 80% white highlight at top-left
      Color(0x4DFFFFFF), // 30% white mid reflection
      Color(0x1AFFFFFF), // 10% white at bottom-right rim
    ],
    stops: [0.0, 0.45, 1.0],
  );

  static const LinearGradient refractionDark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0x73FFFFFF), // 45% white highlight
      Color(0x26FFFFFF), // 15% white mid reflection
      Color(0x0DFFFFFF), // 5% white at bottom-right rim
    ],
    stops: [0.0, 0.45, 1.0],
  );

  static const LinearGradient glossSheen = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0x2EFFFFFF), // 18% white gloss sheen
      Color(0x00FFFFFF), // 0% fade
    ],
    stops: [0.0, 0.42],
  );

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2563EB), Color(0xFF06B6D4)],
  );

  static const LinearGradient dangerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFEF4444), Color(0xFFBE123C)],
  );

  static const LinearGradient emeraldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF10B981), Color(0xFF059669)],
  );
}

/// ─────────────────────────────────────────────────────────────────────────────
/// Hardware-Accelerated Beveled Gradient Border & Top Optical Specular Glow
/// ─────────────────────────────────────────────────────────────────────────────

class _LiquidGlassBevelPainter extends CustomPainter {
  final double radius;
  final double borderWidth;
  final Gradient borderGradient;
  final bool innerHighlight;
  final Color innerHighlightColor;

  const _LiquidGlassBevelPainter({
    required this.radius,
    required this.borderWidth,
    required this.borderGradient,
    this.innerHighlight = true,
    this.innerHighlightColor = const Color(0x66FFFFFF),
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final rect = Offset.zero & size;
    final strokeInset = borderWidth / 2;
    final effectiveRadius =
        radius > strokeInset ? radius - strokeInset : radius;

    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeInset),
      Radius.circular(effectiveRadius),
    );

    // 1. Refraction border gradient
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth
      ..shader = borderGradient.createShader(rect);
    canvas.drawRRect(rrect, borderPaint);

    // 2. Optical top rim specular glow (overhead light highlight)
    if (innerHighlight && size.width > radius * 2) {
      final highlightPath = Path()
        ..moveTo(radius, borderWidth + 0.5)
        ..lineTo(size.width - radius, borderWidth + 0.5);

      final highlightPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            innerHighlightColor.withValues(alpha: 0.0),
            innerHighlightColor,
            innerHighlightColor.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(rect);

      canvas.drawPath(highlightPath, highlightPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassBevelPainter oldDelegate) {
    return oldDelegate.radius != radius ||
        oldDelegate.borderWidth != borderWidth ||
        oldDelegate.borderGradient != borderGradient ||
        oldDelegate.innerHighlight != innerHighlight ||
        oldDelegate.innerHighlightColor != innerHighlightColor;
  }
}

/// ─────────────────────────────────────────────────────────────────────────────
/// Dynamic Ambient Background Glow Generator (LiquidAmbientBackground)
/// Smooth floating colored orbs behind glass panels with 60/120 FPS performance
/// ─────────────────────────────────────────────────────────────────────────────

class LiquidAmbientBackground extends StatefulWidget {
  final Widget child;
  final bool? isDark;
  final bool animated;
  final double speed;
  final List<Color>? orbColors;
  final double blurSigma;

  const LiquidAmbientBackground({
    super.key,
    required this.child,
    this.isDark,
    this.animated = true,
    this.speed = 1.0,
    this.orbColors,
    this.blurSigma = 70.0,
  });

  @override
  State<LiquidAmbientBackground> createState() =>
      _LiquidAmbientBackgroundState();
}

class _LiquidAmbientBackgroundState extends State<LiquidAmbientBackground>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void initState() {
    super.initState();
    if (widget.animated) {
      _startAnimation();
    }
  }

  void _startAnimation() {
    _controller = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: (20000 / (widget.speed > 0 ? widget.speed : 1.0)).round(),
      ),
    )..repeat();
  }

  @override
  void didUpdateWidget(covariant LiquidAmbientBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animated != oldWidget.animated) {
      if (widget.animated) {
        _controller ??= AnimationController(
          vsync: this,
          duration: Duration(
            milliseconds: (20000 / (widget.speed > 0 ? widget.speed : 1.0))
                .round(),
          ),
        );
        _controller!.repeat();
      } else {
        _controller?.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark =
        widget.isDark ?? (Theme.of(context).brightness == Brightness.dark);
    final colors = widget.orbColors ??
        const [
          LiquidGlassTheme.cyan,
          LiquidGlassTheme.blue,
          LiquidGlassTheme.emerald,
          LiquidGlassTheme.amber,
          LiquidGlassTheme.rose,
        ];

    return Stack(
      fit: StackFit.expand,
      children: [
        // RepaintBoundary isolates the smooth floating orbs animation
        RepaintBoundary(
          child: widget.animated && _controller != null
              ? AnimatedBuilder(
                  animation: _controller!,
                  builder: (context, _) => CustomPaint(
                    painter: _LiquidAmbientPainter(
                      progress: _controller!.value,
                      isDark: dark,
                      colors: colors,
                      blurSigma: widget.blurSigma,
                    ),
                    size: Size.infinite,
                  ),
                )
              : CustomPaint(
                  painter: _LiquidAmbientPainter(
                    progress: 0.0,
                    isDark: dark,
                    colors: colors,
                    blurSigma: widget.blurSigma,
                  ),
                  size: Size.infinite,
                ),
        ),
        widget.child,
      ],
    );
  }
}

class _LiquidAmbientPainter extends CustomPainter {
  final double progress;
  final bool isDark;
  final List<Color> colors;
  final double blurSigma;

  _LiquidAmbientPainter({
    required this.progress,
    required this.isDark,
    required this.colors,
    required this.blurSigma,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final w = size.width;
    final h = size.height;
    final t = progress * 2 * math.pi;

    // 1. Base ambient gradient canvas
    final baseRect = Offset.zero & size;
    final basePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? const [
                LiquidGlassTheme.obsidianDark,
                LiquidGlassTheme.obsidianMid,
                LiquidGlassTheme.obsidianDeep,
              ]
            : const [
                LiquidGlassTheme.pearlPure,
                LiquidGlassTheme.pearlLight,
                LiquidGlassTheme.pearlCool,
              ],
      ).createShader(baseRect);
    canvas.drawRect(baseRect, basePaint);

    // 2. Liquid organic floating orbs
    final c1 = colors.isNotEmpty ? colors[0] : LiquidGlassTheme.cyan;
    final c2 = colors.length > 1 ? colors[1] : LiquidGlassTheme.blue;
    final c3 = colors.length > 2 ? colors[2] : LiquidGlassTheme.emerald;
    final c4 = colors.length > 3 ? colors[3] : LiquidGlassTheme.amber;
    final c5 = colors.length > 4 ? colors[4] : LiquidGlassTheme.rose;

    final orbAlpha = isDark ? 0.32 : 0.20;

    // Orb 1: Cyan upper-left pulse
    _drawOrb(
      canvas,
      Offset(w * 0.22 + math.sin(t) * 45, h * 0.18 + math.cos(t * 0.8) * 40),
      w * 0.45,
      c1,
      orbAlpha,
    );

    // Orb 2: Royal Blue upper-right flow
    _drawOrb(
      canvas,
      Offset(
        w * 0.82 + math.cos(t * 0.7) * 50,
        h * 0.30 + math.sin(t * 0.6) * 45,
      ),
      w * 0.50,
      c2,
      orbAlpha,
    );

    // Orb 3: Emerald lower-left breath
    _drawOrb(
      canvas,
      Offset(
        w * 0.25 + math.cos(t * 0.9) * 40,
        h * 0.65 + math.sin(t * 0.7) * 40,
      ),
      w * 0.40,
      c3,
      orbAlpha * 0.88,
    );

    // Orb 4: Amber lower-right warm accent
    _drawOrb(
      canvas,
      Offset(
        w * 0.78 + math.sin(t * 0.6) * 45,
        h * 0.80 + math.cos(t * 0.9) * 40,
      ),
      w * 0.44,
      c4,
      orbAlpha * 0.82,
    );

    // Orb 5: Rose core emotional heart glow
    _drawOrb(
      canvas,
      Offset(
        w * 0.52 + math.sin(t * 1.2) * 35,
        h * 0.46 + math.cos(t * 1.1) * 30,
      ),
      w * 0.36,
      c5,
      orbAlpha * 0.75,
    );
  }

  void _drawOrb(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
    double alpha,
  ) {
    if (radius <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: alpha),
          color.withValues(alpha: alpha * 0.45),
          color.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(rect)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blurSigma);

    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _LiquidAmbientPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.isDark != isDark ||
        oldDelegate.colors != colors ||
        oldDelegate.blurSigma != blurSigma;
  }
}

/// ─────────────────────────────────────────────────────────────────────────────
/// Ultra-Premium Liquid Glass Card (LiquidGlassCard)
/// Frosted glass with BackdropFilter, beveled refraction border, dual drop shadow
/// ─────────────────────────────────────────────────────────────────────────────

class LiquidGlassCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? width;
  final double? height;
  final double blur;
  final double radius;
  final Color? tint;
  final double? opacity;
  final Color? glowColor;
  final double glowSpread;
  final double borderWidth;
  final Gradient? borderGradient;
  final bool innerHighlight;
  final bool surfaceGloss;
  final bool interactive;
  final VoidCallback? onTap;
  final Clip clipBehavior;

  const LiquidGlassCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.width,
    this.height,
    this.blur = 20.0,
    this.radius = 24.0,
    this.tint,
    this.opacity,
    this.glowColor,
    this.glowSpread = 0.0,
    this.borderWidth = 1.2,
    this.borderGradient,
    this.innerHighlight = true,
    this.surfaceGloss = true,
    this.interactive = false,
    this.onTap,
    this.clipBehavior = Clip.antiAlias,
  });

  /// Factory helper for urgent alert/emergency states with vivid glow
  const LiquidGlassCard.alert({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.width,
    this.height,
    this.blur = 22.0,
    this.radius = 24.0,
    this.tint = const Color(0xFFEF4444),
    this.opacity = 0.12,
    this.glowColor = const Color(0xFFEF4444),
    this.glowSpread = 2.0,
    this.borderWidth = 1.5,
    this.borderGradient,
    this.innerHighlight = true,
    this.surfaceGloss = true,
    this.interactive = false,
    this.onTap,
    this.clipBehavior = Clip.antiAlias,
  });

  /// Factory helper for primary / active highlights
  const LiquidGlassCard.accent({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.width,
    this.height,
    this.blur = 22.0,
    this.radius = 24.0,
    this.tint = const Color(0xFF0284C7),
    this.opacity = 0.10,
    this.glowColor = const Color(0xFF0284C7),
    this.glowSpread = 1.0,
    this.borderWidth = 1.4,
    this.borderGradient,
    this.innerHighlight = true,
    this.surfaceGloss = true,
    this.interactive = false,
    this.onTap,
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  State<LiquidGlassCard> createState() => _LiquidGlassCardState();
}

class _LiquidGlassCardState extends State<LiquidGlassCard>
    with SingleTickerProviderStateMixin {
  AnimationController? _bounceController;
  Animation<double>? _scaleAnimation;

  bool get _isClickable => widget.onTap != null || widget.interactive;

  @override
  void initState() {
    super.initState();
    if (_isClickable) {
      _initBounce();
    }
  }

  void _initBounce() {
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(
        parent: _bounceController!,
        curve: Curves.easeInOutCubic,
        reverseCurve: Curves.easeOutBack,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant LiquidGlassCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isClickable && _bounceController == null) {
      _initBounce();
    }
  }

  @override
  void dispose() {
    _bounceController?.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails details) {
    if (!_isClickable) return;
    _bounceController?.forward();
  }

  void _handleTapUp(TapUpDetails details) {
    if (!_isClickable) return;
    _bounceController?.reverse();
    if (widget.onTap != null) {
      HapticFeedback.lightImpact();
      widget.onTap!();
    }
  }

  void _handleTapCancel() {
    if (!_isClickable) return;
    _bounceController?.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final resolvedBorderGradient = widget.borderGradient ??
        (isDark
            ? LiquidGlassTheme.refractionDark
            : LiquidGlassTheme.refractionLight);

    final defaultOpacity = isDark ? 0.55 : 0.72;
    final effectiveOpacity = widget.opacity ?? defaultOpacity;

    final baseColor = widget.tint ??
        (isDark ? const Color(0xFF0F172A) : Colors.white);
    final resolvedTint = baseColor.withValues(alpha: effectiveOpacity);

    final shadows = <BoxShadow>[
      // 1. Optional vivid aura glow
      if (widget.glowColor != null)
        BoxShadow(
          color: widget.glowColor!.withValues(alpha: isDark ? 0.35 : 0.22),
          blurRadius: 30,
          offset: const Offset(0, 6),
          spreadRadius: widget.glowSpread,
        ),
      // 2. Wide ambient floating drop shadow
      BoxShadow(
        color: isDark ? const Color(0x66020617) : const Color(0x0C0B1426),
        blurRadius: 32,
        offset: const Offset(0, 10),
        spreadRadius: -4,
      ),
      // 3. Crisp ground contact shadow
      BoxShadow(
        color: isDark ? const Color(0x44020617) : const Color(0x080B1426),
        blurRadius: 10,
        offset: const Offset(0, 2),
      ),
    ];

    Widget content = Container(
      width: widget.width,
      height: widget.height,
      margin: widget.margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        boxShadow: shadows,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        clipBehavior: widget.clipBehavior,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: widget.blur, sigmaY: widget.blur),
          child: CustomPaint(
            foregroundPainter: _LiquidGlassBevelPainter(
              radius: widget.radius,
              borderWidth: widget.borderWidth,
              borderGradient: resolvedBorderGradient,
              innerHighlight: widget.innerHighlight,
              innerHighlightColor: isDark
                  ? const Color(0x38FFFFFF)
                  : const Color(0x66FFFFFF),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.radius),
                color: resolvedTint,
                gradient:
                    widget.surfaceGloss ? LiquidGlassTheme.glossSheen : null,
              ),
              child: Padding(
                padding: widget.padding ?? const EdgeInsets.all(16),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );

    if (_isClickable && _scaleAnimation != null) {
      content = GestureDetector(
        onTapDown: _handleTapDown,
        onTapUp: _handleTapUp,
        onTapCancel: _handleTapCancel,
        behavior: HitTestBehavior.opaque,
        child: AnimatedBuilder(
          animation: _scaleAnimation!,
          builder: (context, child) => Transform.scale(
            scale: _scaleAnimation!.value,
            child: child,
          ),
          child: content,
        ),
      );
    }

    return content;
  }
}

/// ─────────────────────────────────────────────────────────────────────────────
/// Tactile Liquid Glass Button (LiquidGlassButton)
/// Micro-bounce physics, gloss gradient, and primary/secondary/danger/ghost
/// ─────────────────────────────────────────────────────────────────────────────

enum LiquidGlassButtonVariant {
  primary, // Vibrant accent gradient glass
  secondary, // Pure frosted translucent glass
  danger, // Crimson emergency glass
  ghost, // Ultra-translucent pill
}

class LiquidGlassButton extends StatefulWidget {
  final Widget? child;
  final String? label;
  final Widget? icon;
  final Widget? trailingIcon;
  final VoidCallback? onPressed;
  final LiquidGlassButtonVariant variant;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double height;
  final double radius;
  final double blur;
  final bool isLoading;
  final Color? accentColor;
  final TextStyle? labelStyle;

  const LiquidGlassButton({
    super.key,
    this.child,
    this.label,
    this.icon,
    this.trailingIcon,
    this.onPressed,
    this.variant = LiquidGlassButtonVariant.primary,
    this.padding,
    this.width,
    this.height = 50.0,
    this.radius = 18.0,
    this.blur = 16.0,
    this.isLoading = false,
    this.accentColor,
    this.labelStyle,
  });

  @override
  State<LiquidGlassButton> createState() => _LiquidGlassButtonState();
}

class _LiquidGlassButtonState extends State<LiquidGlassButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  bool get _isEnabled => widget.onPressed != null && !widget.isLoading;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 110),
      reverseDuration: const Duration(milliseconds: 200),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOutCubic,
        reverseCurve: Curves.easeOutBack,
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    if (!_isEnabled) return;
    _controller.forward();
  }

  void _onTapUp(TapUpDetails details) {
    if (!_isEnabled) return;
    _controller.reverse();
    HapticFeedback.lightImpact();
    widget.onPressed?.call();
  }

  void _onTapCancel() {
    if (!_isEnabled) return;
    _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = widget.accentColor ?? LiquidGlassTheme.blue;

    // Resolve variant visual characteristics
    final (
      Color? solidColor,
      Gradient? gradient,
      List<BoxShadow> shadows,
      Color contentColor,
      Gradient borderGradient,
    ) = switch (widget.variant) {
      LiquidGlassButtonVariant.primary => (
          null,
          LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(primaryColor, Colors.white, 0.15)!,
              primaryColor,
              Color.lerp(primaryColor, Colors.black, 0.12)!,
            ],
          ),
          [
            BoxShadow(
              color: primaryColor.withValues(alpha: 0.38),
              blurRadius: 18,
              offset: const Offset(0, 5),
            ),
          ],
          Colors.white,
          const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xB3FFFFFF), Color(0x33FFFFFF)],
          ),
        ),
      LiquidGlassButtonVariant.secondary => (
          (isDark ? const Color(0xFF1E293B) : Colors.white)
              .withValues(alpha: isDark ? 0.68 : 0.78),
          null,
          [
            BoxShadow(
              color: const Color(0x0F0B1426),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
          isDark ? Colors.white : const Color(0xFF0F172A),
          isDark
              ? LiquidGlassTheme.refractionDark
              : LiquidGlassTheme.refractionLight,
        ),
      LiquidGlassButtonVariant.danger => (
          null,
          LiquidGlassTheme.dangerGradient,
          [
            BoxShadow(
              color: const Color(0xFFEF4444).withValues(alpha: 0.42),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
          Colors.white,
          const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xCCFFFFFF), Color(0x33FFFFFF)],
          ),
        ),
      LiquidGlassButtonVariant.ghost => (
          (isDark ? Colors.white : const Color(0xFF0F172A))
              .withValues(alpha: 0.08),
          null,
          const <BoxShadow>[],
          isDark ? Colors.white : const Color(0xFF1E293B),
          LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.28),
              Colors.white.withValues(alpha: 0.08),
            ],
          ),
        ),
    };

    Widget innerChild;
    if (widget.isLoading) {
      innerChild = SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          valueColor: AlwaysStoppedAnimation<Color>(contentColor),
        ),
      );
    } else if (widget.child != null) {
      innerChild = widget.child!;
    } else {
      final textStyle = widget.labelStyle ??
          TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: contentColor,
            letterSpacing: 0.2,
          );

      innerChild = Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.icon != null) ...[
            IconTheme(
              data: IconThemeData(color: contentColor, size: 19),
              child: widget.icon!,
            ),
            const SizedBox(width: 8),
          ],
          if (widget.label != null) Text(widget.label!, style: textStyle),
          if (widget.trailingIcon != null) ...[
            const SizedBox(width: 8),
            IconTheme(
              data: IconThemeData(color: contentColor, size: 19),
              child: widget.trailingIcon!,
            ),
          ],
        ],
      );
    }

    final buttonCore = Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        boxShadow: shadows,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: widget.blur, sigmaY: widget.blur),
          child: CustomPaint(
            foregroundPainter: _LiquidGlassBevelPainter(
              radius: widget.radius,
              borderWidth: 1.2,
              borderGradient: borderGradient,
              innerHighlight: true,
              innerHighlightColor: Colors.white.withValues(alpha: 0.40),
            ),
            child: Stack(
              children: [
                // Base background fill/gradient
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: solidColor,
                      gradient: gradient,
                    ),
                  ),
                ),
                // Specular gloss reflection along top half
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: widget.height * 0.48,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(widget.radius),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: 0.28),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
                // Center content
                Padding(
                  padding: widget.padding ??
                      const EdgeInsets.symmetric(horizontal: 20),
                  child: Center(child: innerChild),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: _isEnabled,
      child: Opacity(
        opacity: _isEnabled ? 1.0 : 0.45,
        child: GestureDetector(
          onTapDown: _onTapDown,
          onTapUp: _onTapUp,
          onTapCancel: _onTapCancel,
          behavior: HitTestBehavior.opaque,
          child: AnimatedBuilder(
            animation: _scaleAnimation,
            builder: (context, child) => Transform.scale(
              scale: _scaleAnimation.value,
              child: child,
            ),
            child: buttonCore,
          ),
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────────────────────
/// Sleek Liquid Glass Pill (LiquidGlassPill)
/// For persona switcher, status badges, and interactive tab indicators
/// ─────────────────────────────────────────────────────────────────────────────

class LiquidGlassPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final Color? color;
  final String? badge;
  final int? badgeCount;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final double fontSize;
  final double iconSize;

  const LiquidGlassPill({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.color,
    this.badge,
    this.badgeCount,
    this.onTap,
    this.padding,
    this.fontSize = 12.0,
    this.iconSize = 16.0,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColor = color ?? LiquidGlassTheme.primary;

    final effectivePadding = padding ??
        const EdgeInsets.symmetric(horizontal: 14, vertical: 7.5);

    Widget pillContent = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(
            icon,
            size: iconSize,
            color: selected
                ? Colors.white
                : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569)),
          ),
          const SizedBox(width: 6),
        ],
        Text(
          label,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected
                ? Colors.white
                : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155)),
            letterSpacing: 0.1,
          ),
        ),
        if (badge != null || (badgeCount != null && badgeCount! > 0)) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            decoration: BoxDecoration(
              color: selected
                  ? Colors.white.withValues(alpha: 0.28)
                  : activeColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              badge ?? '$badgeCount',
              style: TextStyle(
                fontSize: fontSize * 0.82,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : activeColor,
              ),
            ),
          ),
        ],
      ],
    );

    Widget container;
    if (selected) {
      container = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(100),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(activeColor, Colors.white, 0.18)!,
              activeColor,
              Color.lerp(activeColor, Colors.black, 0.12)!,
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.65),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: activeColor.withValues(alpha: 0.40),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Padding(
          padding: effectivePadding,
          child: pillContent,
        ),
      );
    } else {
      container = ClipRRect(
        borderRadius: BorderRadius.circular(100),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(100),
              color: (isDark ? Colors.white : const Color(0xFF0B1426))
                  .withValues(alpha: isDark ? 0.08 : 0.05),
              border: Border.all(
                color: Colors.white.withValues(alpha: isDark ? 0.20 : 0.45),
                width: 1.0,
              ),
            ),
            child: Padding(
              padding: effectivePadding,
              child: pillContent,
            ),
          ),
        ),
      );
    }

    if (onTap != null) {
      return GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap!();
        },
        behavior: HitTestBehavior.opaque,
        child: container,
      );
    }

    return container;
  }
}

/// ─────────────────────────────────────────────────────────────────────────────
/// Floating Curved Frosted Glass Navigation Bar (LiquidGlassNavBar)
/// Apple VisionOS / Liquid Glass dock with blur-through and active indicator
/// ─────────────────────────────────────────────────────────────────────────────

class LiquidGlassNavItem {
  final IconData icon;
  final IconData? activeIcon;
  final String label;
  final String? badge;
  final bool hasAlert;
  final Key? key;

  const LiquidGlassNavItem({
    required this.icon,
    this.activeIcon,
    required this.label,
    this.badge,
    this.hasAlert = false,
    this.key,
  });
}

class LiquidGlassNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<LiquidGlassNavItem> items;
  final Color? accentColor;
  final EdgeInsetsGeometry margin;
  final double blur;
  final double radius;
  final double height;

  const LiquidGlassNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
    this.accentColor,
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 10),
    this.blur = 22.0,
    this.radius = 28.0,
    this.height = 78.0,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryAccent = accentColor ?? LiquidGlassTheme.primary;

    return Container(
      margin: margin,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          // Deep floating ambient elevation
          BoxShadow(
            color: isDark
                ? const Color(0x66020617)
                : const Color(0x1F0F172A),
            blurRadius: 36,
            offset: const Offset(0, 12),
            spreadRadius: -4,
          ),
          // Accent colored atmospheric glow
          BoxShadow(
            color: primaryAccent.withValues(alpha: 0.10),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: CustomPaint(
            foregroundPainter: _LiquidGlassBevelPainter(
              radius: radius,
              borderWidth: 1.4,
              borderGradient: isDark
                  ? LiquidGlassTheme.refractionDark
                  : LiquidGlassTheme.refractionLight,
              innerHighlight: true,
              innerHighlightColor: isDark
                  ? const Color(0x38FFFFFF)
                  : const Color(0x66FFFFFF),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                color: (isDark ? const Color(0xFF0A1120) : Colors.white)
                    .withValues(alpha: isDark ? 0.72 : 0.82),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: List.generate(items.length, (index) {
                  final item = items[index];
                  final isSelected = index == currentIndex;

                  return Expanded(
                    child: Semantics(
                      button: true,
                      selected: isSelected,
                      label: item.label,
                      child: InkWell(
                        key: item.key ?? ValueKey('nav-$index'),
                        onTap: () {
                          if (!isSelected) {
                            HapticFeedback.selectionClick();
                            onTap(index);
                          }
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? primaryAccent.withValues(
                                    alpha: isDark ? 0.22 : 0.12,
                                  )
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(20),
                            border: isSelected
                                ? Border.all(
                                    color: primaryAccent.withValues(alpha: 0.35),
                                    width: 1.0,
                                  )
                                : null,
                            boxShadow: isSelected
                                ? [
                                    BoxShadow(
                                      color: primaryAccent.withValues(alpha: 0.18),
                                      blurRadius: 10,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Icon(
                                    isSelected
                                        ? (item.activeIcon ?? item.icon)
                                        : item.icon,
                                    size: 24,
                                    color: isSelected
                                        ? primaryAccent
                                        : (isDark
                                            ? const Color(0xFF64748B)
                                            : const Color(0xFF94A3B8)),
                                  ),
                                  if (item.hasAlert)
                                    Positioned(
                                      top: -2,
                                      right: -2,
                                      child: Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: LiquidGlassTheme.rose,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: LiquidGlassTheme.rose
                                                  .withValues(alpha: 0.6),
                                              blurRadius: 6,
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                  else if (item.badge != null)
                                    Positioned(
                                      top: -3,
                                      right: -7,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: LiquidGlassTheme.rose,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          item.badge!,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: isSelected
                                      ? primaryAccent
                                      : (isDark
                                          ? const Color(0xFF64748B)
                                          : const Color(0xFF64748B)),
                                  letterSpacing: -0.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────────────────────
/// Static Box Decoration Generators (LiquidGlassDecoration)
/// For direct styling without restructuring existing widget trees
/// ─────────────────────────────────────────────────────────────────────────────

abstract final class LiquidGlassDecoration {
  static BoxDecoration card({
    Color? tint,
    double opacity = 0.72,
    double radius = 24.0,
    Color? glowColor,
    bool isDark = false,
  }) {
    final base = tint ?? (isDark ? const Color(0xFF0F172A) : Colors.white);
    return BoxDecoration(
      color: base.withValues(alpha: opacity),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.45),
        width: 1.2,
      ),
      boxShadow: [
        if (glowColor != null)
          BoxShadow(
            color: glowColor.withValues(alpha: 0.30),
            blurRadius: 28,
            offset: const Offset(0, 6),
          ),
        BoxShadow(
          color: isDark ? const Color(0x66020617) : const Color(0x0C0B1426),
          blurRadius: 32,
          offset: const Offset(0, 10),
          spreadRadius: -4,
        ),
        BoxShadow(
          color: isDark ? const Color(0x44020617) : const Color(0x080B1426),
          blurRadius: 10,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  static BoxDecoration pill({
    Color? color,
    bool selected = false,
    bool isDark = false,
  }) {
    if (selected) {
      final activeColor = color ?? LiquidGlassTheme.primary;
      return BoxDecoration(
        borderRadius: BorderRadius.circular(100),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(activeColor, Colors.white, 0.18)!,
            activeColor,
            Color.lerp(activeColor, Colors.black, 0.12)!,
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.65),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: activeColor.withValues(alpha: 0.40),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      );
    }
    return BoxDecoration(
      borderRadius: BorderRadius.circular(100),
      color: (isDark ? Colors.white : const Color(0xFF0B1426))
          .withValues(alpha: isDark ? 0.08 : 0.05),
      border: Border.all(
        color: Colors.white.withValues(alpha: isDark ? 0.20 : 0.45),
        width: 1.0,
      ),
    );
  }
}
