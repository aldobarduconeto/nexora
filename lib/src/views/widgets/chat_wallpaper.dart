import 'dart:math';
import 'package:flutter/material.dart';
import 'package:nexora/src/views/widgets/app_theme.dart';

/// Widget de plano de fundo procedural para a tela de chat.
/// Suporta os estilos: 'none', 'aurora', 'mesh', 'hex', 'grid', 'dots'.
class ChatWallpaperBackground extends StatelessWidget {
  const ChatWallpaperBackground({
    super.key,
    required this.wallpaperStyle,
    required this.child,
  });

  final String wallpaperStyle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final background = AppTheme.chatBackground(theme);
    if (wallpaperStyle == 'none') {
      return ColoredBox(color: background, child: child);
    }

    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: background)),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _WallpaperPainter(
                style: wallpaperStyle,
                accentColor: colors.primary,
                secondaryColor: colors.tertiary,
                isDark: isDark,
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _WallpaperPainter extends CustomPainter {
  final String style;
  final Color accentColor;
  final Color secondaryColor;
  final bool isDark;

  _WallpaperPainter({
    required this.style,
    required this.accentColor,
    required this.secondaryColor,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    switch (style) {
      case 'aurora':
        _paintAurora(canvas, size);
        break;
      case 'hex':
        _paintHex(canvas, size);
        break;
      case 'grid':
        _paintGrid(canvas, size);
        break;
      case 'dots':
        _paintDots(canvas, size);
        break;
      case 'mesh':
      default:
        _paintMesh(canvas, size);
        break;
    }
  }

  void _paintAurora(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final orbA = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.55, -0.6),
        radius: 0.95,
        colors: [
          accentColor.withValues(alpha: isDark ? 0.085 : 0.06),
          Colors.transparent,
        ],
      ).createShader(rect);
    final orbB = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.65, 0.55),
        radius: 0.85,
        colors: [
          secondaryColor.withValues(alpha: isDark ? 0.065 : 0.045),
          Colors.transparent,
        ],
      ).createShader(rect);

    canvas.drawRect(rect, orbA);
    canvas.drawRect(rect, orbB);

    // Constelação sutil de nós P2P sobre a aurora
    final starPaint = Paint()
      ..color = accentColor.withValues(alpha: isDark ? 0.09 : 0.06)
      ..style = PaintingStyle.fill;
    final linkPaint = Paint()
      ..color = accentColor.withValues(alpha: isDark ? 0.032 : 0.024)
      ..strokeWidth = 0.9;

    const step = 110.0;
    final cols = (size.width / step).ceil() + 1;
    final rows = (size.height / step).ceil() + 1;
    final pts = <List<Offset>>[];

    for (int r = 0; r < rows; r++) {
      final row = <Offset>[];
      for (int c = 0; c < cols; c++) {
        final seed = (r * 41 + c * 23) % 100;
        row.add(Offset(c * step + sin(seed) * 24, r * step + cos(seed) * 24));
      }
      pts.add(row);
    }

    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        final p = pts[r][c];
        final radius = ((r + c) % 3 == 0) ? 2.2 : 1.3;
        canvas.drawCircle(p, radius, starPaint);
        if (c + 1 < cols && (r + c) % 2 == 0) {
          canvas.drawLine(p, pts[r][c + 1], linkPaint);
        }
        if (r + 1 < rows && (r * c) % 2 == 0) {
          canvas.drawLine(p, pts[r + 1][c], linkPaint);
        }
      }
    }
  }

  void _paintHex(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = accentColor.withValues(alpha: isDark ? 0.048 : 0.038)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    const r = 26.0;
    final hexHeight = sqrt(3) * r;
    final horizDist = 1.5 * r;

    final cols = (size.width / horizDist).ceil() + 2;
    final rows = (size.height / hexHeight).ceil() + 2;

    for (int col = 0; col < cols; col++) {
      for (int row = 0; row < rows; row++) {
        final cx = col * horizDist;
        final cy = row * hexHeight + (col.isOdd ? hexHeight / 2 : 0);
        final path = Path();
        for (int i = 0; i < 6; i++) {
          final angle = pi / 3 * i;
          final px = cx + r * cos(angle);
          final py = cy + r * sin(angle);
          if (i == 0) {
            path.moveTo(px, py);
          } else {
            path.lineTo(px, py);
          }
        }
        path.close();
        canvas.drawPath(path, paint);
      }
    }
  }

  void _paintGrid(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = accentColor.withValues(alpha: isDark ? 0.045 : 0.035)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    const spacing = 36.0;
    for (double x = 0; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  void _paintDots(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = accentColor.withValues(alpha: isDark ? 0.085 : 0.065)
      ..style = PaintingStyle.fill;

    const spacing = 28.0;
    for (double x = spacing / 2; x < size.width; x += spacing) {
      for (double y = spacing / 2; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.3, paint);
      }
    }
  }

  void _paintMesh(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = accentColor.withValues(alpha: isDark ? 0.04 : 0.03)
      ..strokeWidth = 1.0;

    final nodePaint = Paint()
      ..color = accentColor.withValues(alpha: isDark ? 0.085 : 0.06)
      ..style = PaintingStyle.fill;

    const cellWidth = 90.0;
    const cellHeight = 90.0;
    final cols = (size.width / cellWidth).ceil() + 1;
    final rows = (size.height / cellHeight).ceil() + 1;

    final points = <List<Offset>>[];

    for (int r = 0; r < rows; r++) {
      final rowPoints = <Offset>[];
      for (int c = 0; c < cols; c++) {
        final seed = (r * 31 + c * 17) % 100;
        final offsetX = (sin(seed) * 16);
        final offsetY = (cos(seed) * 16);
        rowPoints.add(
          Offset(c * cellWidth + offsetX, r * cellHeight + offsetY),
        );
      }
      points.add(rowPoints);
    }

    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        final p = points[r][c];
        canvas.drawCircle(p, 2.0, nodePaint);

        if (c + 1 < cols) {
          canvas.drawLine(p, points[r][c + 1], linePaint);
        }
        if (r + 1 < rows) {
          canvas.drawLine(p, points[r + 1][c], linePaint);
        }
        if (r + 1 < rows && c + 1 < cols && (r + c) % 2 == 0) {
          canvas.drawLine(p, points[r + 1][c + 1], linePaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WallpaperPainter oldDelegate) =>
      oldDelegate.style != style ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.secondaryColor != secondaryColor ||
      oldDelegate.isDark != isDark;
}
