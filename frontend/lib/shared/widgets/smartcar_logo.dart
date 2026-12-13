import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';

enum SmartCarLogoVariant {
  primary,
  horizontal,
  iconOnly,
  monochromeWhite,
  monochromeDark,
}

/// Reusable SmartCar brand logo widget.
/// Renders the official SmartCar emblem (split purple/white mobility arc +
/// curved mirrors + dual-tone front-facing car silhouette) and wordmark.
class SmartCarLogo extends StatelessWidget {
  final SmartCarLogoVariant variant;
  final double symbolSize;
  final double wordmarkFontSize;
  final bool showTagline;
  final bool onDarkBackground;

  const SmartCarLogo({
    super.key,
    this.variant = SmartCarLogoVariant.primary,
    this.symbolSize = 84,
    this.wordmarkFontSize = 30,
    this.showTagline = false,
    this.onDarkBackground = true,
  });

  @override
  Widget build(BuildContext context) {
    final symbol = Semantics(
      label: 'SmartCar logo',
      image: true,
      child: CustomPaint(
        size: Size.square(symbolSize),
        painter: _SmartCarSymbolPainter(variant: variant),
      ),
    );

    if (variant == SmartCarLogoVariant.iconOnly) {
      return symbol;
    }

    final wordmark = _buildWordmark();

    if (variant == SmartCarLogoVariant.horizontal) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          symbol,
          SizedBox(width: symbolSize * 0.2),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                wordmark,
                if (showTagline) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Ride Together. Go Further.',
                    style: AppTypography.bodySm.copyWith(
                      color: onDarkBackground
                          ? const Color(0xFFCCCCCC)
                          : AppColors.onSurfaceVariant,
                      fontSize: (wordmarkFontSize * 0.36).clamp(10.0, 14.0),
                      fontWeight: FontWeight.w400,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        symbol,
        SizedBox(height: symbolSize * 0.14),
        wordmark,
      ],
    );
  }

  Widget _buildWordmark() {
    final isWhite =
        variant == SmartCarLogoVariant.monochromeWhite || onDarkBackground;
    final isDark = variant == SmartCarLogoVariant.monochromeDark;

    final baseStyle = AppTypography.displayLg.copyWith(
      fontSize: wordmarkFontSize,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.9,
      height: 1.08,
    );

    if (isWhite) {
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'Smart',
              style: baseStyle.copyWith(color: Colors.white),
            ),
            TextSpan(
              text: 'Car',
              style: baseStyle.copyWith(color: const Color(0xFF884DF2)),
            ),
          ],
        ),
      );
    }
    if (isDark) {
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'Smart',
              style: baseStyle.copyWith(color: const Color(0xFF241044)),
            ),
            TextSpan(
              text: 'Car',
              style: baseStyle.copyWith(color: const Color(0xFF884DF2)),
            ),
          ],
        ),
      );
    }

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'Smart',
            style: baseStyle.copyWith(color: AppColors.onSurface),
          ),
          TextSpan(
            text: 'Car',
            style: baseStyle.copyWith(color: const Color(0xFF884DF2)),
          ),
        ],
      ),
    );
  }
}

class _SmartCarSymbolPainter extends CustomPainter {
  final SmartCarLogoVariant variant;

  const _SmartCarSymbolPainter({required this.variant});

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 320.0;
    canvas.save();
    canvas.scale(scale, scale);

    final isDarkTextVariant = variant == SmartCarLogoVariant.monochromeDark;
    final primaryLightColor =
        isDarkTextVariant ? const Color(0xFF241044) : Colors.white;

    const purpleGrad = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF9B5CFF), Color(0xFF6E35E8)],
    );

    final purplePaint = Paint()
      ..shader = purpleGrad.createShader(const Rect.fromLTWH(35, 30, 250, 225));
    final lightPaint = Paint()..color = primaryLightColor;

    // 1. Overhead Mobility Arc (clipped, split diagonally white / purple)
    final arcPath = Path()
      ..moveTo(65, 112)
      ..arcToPoint(
        const Offset(255, 112),
        radius: const Radius.elliptical(105, 105),
        clockwise: true,
      )
      ..lineTo(228, 122)
      ..arcToPoint(
        const Offset(92, 122),
        radius: const Radius.elliptical(76, 76),
        clockwise: false,
      )
      ..close();

    canvas.save();
    canvas.clipPath(arcPath);
    canvas.drawRect(const Rect.fromLTWH(40, 30, 240, 110), purplePaint);
    final arcLeftSplit = Path()
      ..moveTo(40, 30)
      ..lineTo(162, 30)
      ..lineTo(128, 135)
      ..lineTo(40, 135)
      ..close();
    canvas.drawPath(arcLeftSplit, lightPaint);
    canvas.restore();

    // 2. Curved Side Mirrors
    final leftMirror = Path()
      ..moveTo(38, 132)
      ..cubicTo(34, 123, 46, 118, 62, 124)
      ..cubicTo(72, 128, 70, 138, 56, 140)
      ..cubicTo(45, 141, 41, 138, 38, 132)
      ..close();
    canvas.drawPath(leftMirror, purplePaint);

    final rightMirror = Path()
      ..moveTo(282, 132)
      ..cubicTo(286, 123, 274, 118, 258, 124)
      ..cubicTo(248, 128, 250, 138, 264, 140)
      ..cubicTo(275, 141, 279, 138, 282, 132)
      ..close();
    canvas.drawPath(rightMirror, purplePaint);

    // 3. Car Silhouette with Windshield & Headlights Cut Out
    final carOuter = Path()
      ..moveTo(86, 135)
      ..cubicTo(92, 110, 108, 102, 160, 102)
      ..cubicTo(212, 102, 228, 110, 234, 135)
      ..cubicTo(262, 142, 276, 156, 276, 184)
      ..lineTo(276, 226)
      ..cubicTo(276, 236, 270, 242, 260, 242)
      ..lineTo(238, 242)
      ..cubicTo(230, 242, 226, 236, 224, 226)
      ..cubicTo(218, 202, 194, 194, 160, 194)
      ..cubicTo(126, 194, 102, 202, 96, 226)
      ..cubicTo(94, 236, 90, 242, 82, 242)
      ..lineTo(60, 242)
      ..cubicTo(50, 242, 44, 236, 44, 226)
      ..lineTo(44, 184)
      ..cubicTo(44, 156, 58, 142, 86, 135)
      ..close();

    final windshield = Path()
      ..moveTo(104, 134)
      ..cubicTo(110, 118, 122, 114, 160, 114)
      ..cubicTo(198, 114, 210, 118, 216, 134)
      ..lineTo(174, 134)
      ..lineTo(170, 128)
      ..lineTo(150, 128)
      ..lineTo(146, 134)
      ..close();

    final leftLight = _rotatedOval(80, 176, 16, 9, -12 * math.pi / 180);
    final rightLight = _rotatedOval(240, 176, 16, 9, 12 * math.pi / 180);

    final cutouts = Path.combine(
      PathOperation.union,
      windshield,
      Path.combine(PathOperation.union, leftLight, rightLight),
    );
    final carFinal = Path.combine(PathOperation.difference, carOuter, cutouts);

    canvas.save();
    canvas.clipPath(carFinal);
    canvas.drawRect(const Rect.fromLTWH(35, 95, 250, 160), lightPaint);
    final carLowerSweep = Path()
      ..moveTo(35, 135)
      ..cubicTo(95, 132, 132, 145, 162, 182)
      ..cubicTo(182, 206, 225, 212, 285, 204)
      ..lineTo(285, 255)
      ..lineTo(35, 255)
      ..close();
    canvas.drawPath(carLowerSweep, purplePaint);
    canvas.restore();

    canvas.restore();
  }

  Path _rotatedOval(
    double cx,
    double cy,
    double rx,
    double ry,
    double angleRad,
  ) {
    final oval = Path()
      ..addOval(
          Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2));
    final matrix = Matrix4.identity()
      ..translateByDouble(cx, cy, 0.0, 1.0)
      ..rotateZ(angleRad);
    return oval.transform(matrix.storage);
  }

  @override
  bool shouldRepaint(covariant _SmartCarSymbolPainter oldDelegate) =>
      oldDelegate.variant != variant;
}
