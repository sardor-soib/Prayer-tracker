import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Shape cue of a history cell, so the states differ by more than colour (design critique fix 2).
enum DayMark { fill, dot, half, ring }

/// Paints one history cell into [r] with 4dp corners: a fill, a made-up dot, a half fill (some owed) or a ring (owed).
void paintDayCell(Canvas c, Rect r, Color color, DayMark mark, AppColors ac) {
  final rr = RRect.fromRectAndRadius(r, const Radius.circular(4));
  final p = Paint()..color = color;
  switch (mark) {
    case DayMark.fill:
      c.drawRRect(rr, p);
    case DayMark.dot:
      c.drawRRect(rr, p);
      c.drawCircle(r.center, r.shortestSide * .17, Paint()..color = ac.dayOntime);
    case DayMark.half:
      c.drawRRect(rr, Paint()..color = ac.dayEmpty);
      c
        ..save()
        ..clipRRect(rr)
        ..drawPath(
          Path()
            ..moveTo(r.left, r.top)
            ..lineTo(r.right, r.top)
            ..lineTo(r.left, r.bottom)
            ..close(),
          p,
        )
        ..restore();
    case DayMark.ring:
      c.drawRRect(
        rr.deflate(1),
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
  }
}

/// One cell as a widget: legend and edit-sheet swatches.
class DayCell extends StatelessWidget {
  const DayCell(this.color, this.mark, {super.key, this.size = 12});
  final Color color;
  final DayMark mark;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _CellPainter(color, mark, AppColors.of(context)));
}

class _CellPainter extends CustomPainter {
  _CellPainter(this.color, this.mark, this.ac);
  final Color color;
  final DayMark mark;
  final AppColors ac;

  @override
  void paint(Canvas canvas, Size size) => paintDayCell(canvas, Offset.zero & size, color, mark, ac);

  @override
  bool shouldRepaint(_CellPainter o) => o.color != color || o.mark != mark || o.ac != ac;
}
