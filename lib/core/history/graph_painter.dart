import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// On-time share over time: a baseline and a 2px polyline scaled to [0, 100]; null points break the line.
class GraphPainter extends CustomPainter {
  GraphPainter({required this.series, required this.line, required this.base});
  final List<int?> series;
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
    final dx = series.length > 1 ? size.width / (series.length - 1) : 0.0;
    final h = size.height - 2; // keep the 2px stroke inside
    final path = Path();
    var pen = false;
    for (var i = 0; i < series.length; i++) {
      final v = series[i];
      if (v == null) {
        pen = false;
        continue;
      }
      final p = Offset(i * dx, 1 + h - h * v / 100);
      pen ? path.lineTo(p.dx, p.dy) : path.moveTo(p.dx, p.dy);
      if (!pen) path.addOval(Rect.fromCircle(center: p, radius: 1)); // a lone week still shows
      pen = true;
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
