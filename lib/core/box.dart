enum BoxState { ada, qada, owed, menstrual, open }

class Box {
  final String module, item, date;
  final BoxState state;
  final bool generated;

  const Box(this.module, this.item, this.date, this.state, {this.generated = false});

  Map<String, Object> toRow() =>
      {'module': module, 'item': item, 'date': date, 'state': state.name, 'generated': generated ? 1 : 0};

  static Box fromRow(Map<String, Object?> r) => Box(r['module'] as String, r['item'] as String,
      r['date'] as String, BoxState.values.byName(r['state'] as String),
      generated: r['generated'] == 1);

  @override
  bool operator ==(Object other) =>
      other is Box && other.module == module && other.item == item && other.date == date &&
      other.state == state && other.generated == generated;

  @override
  int get hashCode => Object.hash(module, item, date, state, generated);

  @override
  String toString() => 'Box($module,$item,$date,${state.name}${generated ? ',gen' : ''})';
}
