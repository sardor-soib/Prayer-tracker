import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// One trackable row: 4px strip, name, time, 48dp tick with a 28px box (design-system .prow/.tick).
class ItemRow extends StatelessWidget {
  const ItemRow({
    super.key,
    required this.name,
    required this.time,
    required this.checked,
    required this.onChanged,
    this.doneStrip,
    this.current = false,
    this.height = 52,
  });
  final String name, time;
  final bool checked, current;
  final ValueChanged<bool> onChanged;
  final Color? doneStrip; // strip colour once ticked (prayer: sky colour); idle otherwise
  final double height;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ac = AppColors.of(context);
    final tt = Theme.of(context).textTheme;
    return Container(
      height: height,
      color: current ? cs.secondaryContainer : null,
      child: Row(children: [
        Container(width: 4, color: current ? cs.primary : checked ? (doneStrip ?? ac.skyIdle) : ac.skyIdle),
        const SizedBox(width: 16),
        Expanded(
          child: Text(name,
              style: tt.bodyLarge!.copyWith(fontWeight: current ? FontWeight.w500 : FontWeight.w400),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
        ),
        Text(time,
            style: tt.bodyMedium!.copyWith(
                color: current ? cs.onSecondaryContainer : cs.onSurfaceVariant, fontFeatures: kTabular)),
        // Custom tick, not Checkbox: the design box is 28px and Checkbox draws 18px.
        Semantics(
          checked: checked,
          label: name,
          button: true,
          excludeSemantics: true,
          child: InkResponse(
            onTap: () => onChanged(!checked),
            radius: 24,
            child: SizedBox.square(
              dimension: 48,
              child: Center(
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: checked ? cs.primary : null,
                    border: Border.all(width: 2, color: checked || current ? cs.primary : ac.skyIdle),
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: checked ? Icon(Icons.check, size: 16, color: cs.onPrimary) : null,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
      ]),
    );
  }
}
