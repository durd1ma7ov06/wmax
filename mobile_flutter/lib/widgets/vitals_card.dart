import 'dart:ui';
import 'package:flutter/material.dart';

import 'liquid_glass.dart';
import 'wmax_3d_icon.dart';
import 'wmax_surface.dart';

class MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final String unit;
  final IconData icon;
  final Color color;
  final String status;
  final bool isAlert;
  final String? measurementNote;
  final VoidCallback? onTap;

  const MetricCard({
    super.key,
    required this.title,
    required this.value,
    required this.unit,
    required this.icon,
    required this.color,
    required this.status,
    required this.isAlert,
    this.measurementNote,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final missing =
        value.trim().isEmpty || const {'--', '—', '–'}.contains(value.trim());
    final statusColor = missing
        ? WmaxSurface.muted
        : isAlert
        ? const Color(0xFFBE123C)
        : const Color(0xFF059669);
    final compact = MediaQuery.sizeOf(context).width < 360;

    final cardContent = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 6 : 11,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Wmax3DIcon.tile(icon, color: color, size: 30),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: WmaxSurface.muted,
                  ),
                ),
              ),
              if (onTap != null)
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 11,
                  color: WmaxSurface.muted.withValues(alpha: 0.5),
                ),
            ],
          ),
          if (measurementNote != null)
            Text(
              measurementNote!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w500,
                color: WmaxSurface.muted,
              ),
            ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  missing ? '—' : value,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                    color: missing
                        ? const Color(0xFF97A5BB)
                        : isAlert
                        ? const Color(0xFFBE123C)
                        : WmaxSurface.ink,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  unit,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF8C9BB1),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.065),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    status,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Container(
      decoration: LiquidGlassDecoration.card(
        tint: isAlert ? const Color(0xFFFEF2F2) : Colors.white,
        glowColor: isAlert ? const Color(0xFFEF4444) : null,
        radius: 22,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Material(
            color: Colors.transparent,
            child: onTap != null
                ? InkWell(
                    onTap: onTap,
                    borderRadius: BorderRadius.circular(22),
                    child: cardContent,
                  )
                : cardContent,
          ),
        ),
      ),
    );
  }
}
