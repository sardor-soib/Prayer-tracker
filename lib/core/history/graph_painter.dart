import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Owed total over time: a baseline and one 2px polyline scaled to [0, max(1, max(series))].
class GraphPainter extends CustomPainter {
  GraphPainter({required this.series, required this.line, required this.base});
  final List<int> series;
  final Color line, base;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(0, size.height - .5),
      Offset(size.width, size.height - .5),
      Paint()
        ..color = base
        ..strokeWidth = 1,
    );
    if (series.isEmpty) return;
    final top = series.fold(1, (a, b) => a > b ? a : b);
    final dx = series.length > 1 ? size.width / (series.length - 1) : 0.0;
    final h = size.height - 2; // keep the 2px stroke inside
    final path = Path();
    for (var i = 0; i < series.length; i++) {
      final p = Offset(i * dx, 1 + h - h * series[i] / top);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(GraphPainter oldDelegate) =>
      !listEquals(series, oldDelegate.series) || oldDelegate.line != line || oldDelegate.base != base;
}
