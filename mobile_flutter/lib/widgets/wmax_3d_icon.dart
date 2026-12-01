import 'package:flutter/material.dart';

/// A local, resolution-independent embossed glyph or raised ceramic tile.
/// Uses the caller's semantic color and footprint; contains no timers or IO.
class Wmax3DIcon extends StatelessWidget {
  final IconData icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;
  final List<Shadow>? shadows;
  final bool _tile;

  const Wmax3DIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
    this.shadows,
  }) : _tile = false;

  const Wmax3DIcon.tile(
    this.icon, {
    super.key,
    this.size = 44,
    this.color,
    this.semanticLabel,
  }) : shadows = null,
       _tile = true;

  Widget _glyph(Color tone, double dimension, {String? label}) {
    final depth = dimension * 0.055;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(tone, Colors.white, 0.28)!,
          tone,
          Color.lerp(tone, Colors.black, 0.12)!,
        ],
        stops: const [0, 0.5, 1],
      ).createShader(bounds),
      child: Icon(
        icon,
        size: dimension,
        color: tone,
        semanticLabel: label,
        shadows: [
          Shadow(
            color: Color.lerp(tone, Colors.black, 0.40)!,
            offset: Offset(0, depth),
          ),
          Shadow(
            color: Color.lerp(tone, Colors.black, 0.25)!,
            offset: Offset(depth * 0.6, depth * 1.7),
          ),
          Shadow(
            color: Colors.black.withValues(alpha: 0.16),
            offset: Offset(0, depth * 2),
            blurRadius: depth * 2,
          ),
          ...?shadows,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final tone = color ?? theme.color ?? const Color(0xFF2864EE);
    final dimension = size ?? theme.size ?? 24;
    if (!_tile) return _glyph(tone, dimension, label: semanticLabel);
    final radius = dimension * 0.29;
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: dimension,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                top: dimension * 0.07,
                bottom: -dimension * 0.07,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color.lerp(tone, Colors.black, 0.25),
                    borderRadius: BorderRadius.circular(radius),
                    boxShadow: [
                      BoxShadow(
                        color: tone.withValues(alpha: 0.23),
                        blurRadius: dimension * 0.3,
                        offset: Offset(0, dimension * 0.15),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(tone, Colors.white, 0.35)!,
                        tone,
                        Color.lerp(tone, Colors.black, 0.08)!,
                      ],
                      stops: const [0, 0.6, 1],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.48),
                      width: dimension * 0.035,
                    ),
                  ),
                  child: Center(child: _glyph(Colors.white, dimension * 0.57)),
                ),
              ),
              Positioned(
                left: dimension * 0.15,
                right: dimension * 0.25,
                top: dimension * 0.10,
                height: dimension * 0.045,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.33),
                    borderRadius: BorderRadius.circular(dimension),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
