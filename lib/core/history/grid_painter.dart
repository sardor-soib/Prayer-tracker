import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/day_cell.dart';
import '../ui/theme.dart';

/// GitHub-style day grid: columns are weeks, rows Mon..Sun (design `.activity`).
class GridPainter extends CustomPainter {
  GridPainter({
    required this.colors,
    required this.marks,
    required this.ac,
    required this.labels,
    required this.tappable,
    required this.today,
    required this.outline,
    required this.onTap,
    this.textDirection = TextDirection.ltr,
  });

  /// Column-major, 7 per week, Mon..Sun.
  final List<Color> colors;
  final List<DayMark> marks; // same order as colors
  final AppColors ac;

  /// Semantics label per cell; null = no node (future days).
  final List<String?> labels;
  final List<bool> tappable;
  final int today; // index, or -1
  final Color outline;
  final ValueChanged<int> onTap;
  final TextDirection textDirection; // semantics labels need one

  static const double cell = 16, pitch = 20;

  static Size sizeFor(int count) => Size((count / 7).ceil() * pitch - (pitch - cell), 7 * pitch - (pitch - cell));

  static Rect rectOf(int i) => Rect.fromLTWH(i ~/ 7 * pitch, i % 7 * pitch, cell, cell);

  /// The whole pitch slot is the hit area (no dead gap, OQ-2).
  static int? indexAt(Offset p, int count) {
    if (p.dx < 0 || p.dy < 0) return null;
    final row = p.dy ~/ pitch;
    final i = p.dx ~/ pitch * 7 + row;
    return row < 7 && i < count ? i : null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < colors.length; i++) {
      if (i != today) paintDayCell(canvas, rectOf(i), colors[i], marks[i], ac);
    }
    if (today >= 0 && today < colors.length) {
      final stroke = Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      final path = Path()..addRRect(RRect.fromRectAndRadius(rectOf(today).deflate(.5), const Radius.circular(4)));
      final dashed = Path();
      for (final m in path.computeMetrics()) {
        for (double d = 0; d < m.length; d += 5) {
          dashed.addPath(m.extractPath(d, d + 3), Offset.zero);
        }
      }
      canvas.drawPath(dashed, stroke);
    }
  }

  @override
  SemanticsBuilderCallback? get semanticsBuilder =>
      (size) => [
        for (var i = 0; i < labels.length; i++)
          if (labels[i] != null)
            CustomPainterSemantics(
              rect: rectOf(i),
              properties: SemanticsProperties(
                label: labels[i],
                textDirection: textDirection,
                button: tappable[i],
                onTap: tappable[i] ? () => onTap(i) : null,
              ),
            ),
      ];

  @override
  bool shouldRepaint(GridPainter oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.marks != marks ||
      oldDelegate.ac != ac ||
      oldDelegate.today != today ||
      oldDelegate.outline != outline;

  @override
  bool shouldRebuildSemantics(GridPainter oldDelegate) =>
      oldDelegate.labels != labels || oldDelegate.tappable != tappable;
}
