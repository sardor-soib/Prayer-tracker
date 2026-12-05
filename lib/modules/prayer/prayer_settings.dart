import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/app_scope.dart';
import '../../core/module_ui.dart';
import '../../core/settings.dart';
import '../../l10n/app_localizations.dart';
import 'locator.dart';
import 'prayer_rules.dart';
import 'prayer_ui.dart';
import 'starting_qada_form.dart';

/// Every Aladhan method id (owner OQ-4 B), in Aladhan id order. 6 does not exist; 99 Custom sends Settings angles.
const kAladhanMethods = [0, 1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, kCustomMethod];

String methodName(AppLocalizations l, int id) => switch (id) {
  0 => l.method0,
  1 => l.method1,
  2 => l.method2,
  3 => l.method3,
  4 => l.method4,
  5 => l.method5,
  7 => l.method7,
  8 => l.method8,
  9 => l.method9,
  10 => l.method10,
  11 => l.method11,
  12 => l.method12,
  13 => l.method13,
  14 => l.method14,
  15 => l.method15,
  16 => l.method16,
  17 => l.method17,
  18 => l.method18,
  19 => l.method19,
  20 => l.method20,
  21 => l.method21,
  22 => l.method22,
  23 => l.method23,
  kCustomMethod => l.method99,
  _ => '$id',
};

/// Prayer setup steps (PLAN-008 D4/D5): location -> method + school -> gender -> extra prayers -> starting qada.
/// shortcut: gender lives in the Prayer module; when a second module needs it, move it to a core step before these.
List<SetupStep> prayerSetupSteps(PrayerModuleUi ui) {
  final s = ui.module.settings;
  return [
    SetupStep('location', (c) => AppLocalizations.of(c).location, (c, next) => _LocationStep(ui: ui, next: next)),
    SetupStep(
      'method',
      (c) => AppLocalizations.of(c).method,
      (c, next) => _StepBody(
        next: next,
        children: [MethodSchoolFields(ui: ui)],
      ),
    ),
    SetupStep(
      'gender',
      (c) => AppLocalizations.of(c).gender,
      // Next stays disabled until Man or Woman is tapped (OQ-7 A).
      (c, next) => ListenableBuilder(
        listenable: s,
        builder: (c, _) => _StepBody(
          next: genderChosen(s) ? next : null,
          children: [GenderChoice(ui: ui)],
        ),
      ),
    ),
    SetupStep(
      'extra',
      (c) => AppLocalizations.of(c).extraPrayers,
      (c, next) => _StepBody(
        next: next,
        children: [ExtraPrayersSwitches(ui: ui)],
      ),
    ),
    SetupStep(
      'starting',
      (c) => AppLocalizations.of(c).startingQada,
      (c, next) => StartingQadaForm(
        module: ui.module,
        clock: ui.clock,
        prepare: () => ui.prepare(ui.clock()),
        onDone: () async => next(),
      ),
    ),
  ];
}

/// `female` has a default, so "chosen" means the key was written (also survives a kill mid-setup).
bool genderChosen(Settings s) => s.p.containsKey('female');

/// "41.31, 69.28", "City, Country" or Not set (D7).
String locationText(AppLocalizations l, Settings s) {
  final lat = s.lat, lng = s.lng, city = s.city, country = s.country;
  return city != null && country != null
      ? '$city, $country'
      : lat != null && lng != null
      ? '${lat.toStringAsFixed(2)}, ${lng.toStringAsFixed(2)}'
      : l.notSet;
}

/// Saves typed city/country when both are non-empty after trim and differ from Settings (D7).
/// setLocation drops lat/lng; marks times for a forced refresh. True if saved.
Future<bool> saveTypedLocation(PrayerModuleUi ui, String city, String country) async {
  final s = ui.module.settings, c = city.trim(), k = country.trim();
  if (c.isEmpty || k.isEmpty || (c == s.city && k == s.country)) return false;
  await s.setLocation(city: c, country: k);
  ui.timesChanged();
  return true;
}

/// Scrollable step content with the step's own Next button.
class _StepBody extends StatelessWidget {
  const _StepBody({required this.next, required this.children});
  final VoidCallback? next;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton(
            key: const ValueKey('setup-next'),
            onPressed: next,
            child: Text(AppLocalizations.of(context).setupNext),
          ),
        ),
      ),
    ],
  );
}

class _LocationStep extends StatefulWidget {
  const _LocationStep({required this.ui, required this.next});
  final PrayerModuleUi ui;
  final VoidCallback next;

  @override
  State<_LocationStep> createState() => _LocationStepState();
}

class _LocationStepState extends State<_LocationStep> {
  late final _city = TextEditingController(text: widget.ui.module.settings.city);
  late final _country = TextEditingController(text: widget.ui.module.settings.country);

  @override
  void dispose() {
    _city.dispose();
    _country.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _StepBody(
    next: () async {
      await saveTypedLocation(widget.ui, _city.text, _country.text);
      widget.next();
    },
    children: [LocationEditor(ui: widget.ui, city: _city, country: _country, autoLocate: true)],
  );
}

/// Location editor (D7): GPS button, City/Country fields, the current value and the privacy disclosure.
/// The owner of [city]/[country] saves them (Next in setup, Save in Settings) via [saveTypedLocation].
class LocationEditor extends StatefulWidget {
  const LocationEditor({
    super.key,
    required this.ui,
    required this.city,
    required this.country,
    this.autoLocate = false,
  });
  final PrayerModuleUi ui;
  final TextEditingController city, country;

  /// Setup: detect once on open when no location is saved yet (owner choice).
  final bool autoLocate;

  @override
  State<LocationEditor> createState() => _LocationEditorState();
}

class _LocationEditorState extends State<LocationEditor> {
  bool _busy = false, _failed = false;
  List<Place> _places = const [];
  Timer? _debounce;
  String _searched = '';

  @override
  void initState() {
    super.initState();
    widget.city.addListener(_onCity);
    final s = widget.ui.module.settings;
    if (widget.autoLocate && s.lat == null && s.city == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _locate();
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.city.removeListener(_onCity);
    super.dispose();
  }

  String get _lang => Localizations.localeOf(context).languageCode;

  /// Typing in City: suggest places after a short pause; text we set ourselves never searches.
  void _onCity() {
    final q = widget.city.text.trim();
    if (q == _searched) return;
    _searched = q;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      final found = await widget.ui.locator.search(q, _lang);
      if (mounted && widget.city.text.trim() == q) setState(() => _places = found);
    });
  }

  /// Saves a place with its coordinates (they win for times, FR-009.1 AC-3) and its name for display;
  /// the fields show the name so Next/Save see no typed change.
  Future<void> _use(Place p) async {
    await widget.ui.module.settings.setLocation(lat: p.lat, lng: p.lng, city: p.city, country: p.country);
    widget.ui.timesChanged();
    _searched = p.city;
    widget.city.text = p.city;
    widget.country.text = p.country;
    if (mounted) setState(() => _places = const []);
  }

  Future<void> _locate() async {
    setState(() => _busy = true);
    final lang = _lang, typed = widget.city.text, fix = await widget.ui.locator.locate();
    if (!mounted) return; // Next pressed meanwhile: the step is gone (review W-1)
    // Review W-1: a city typed while detecting wins over the late fix.
    if (fix != null && widget.city.text == typed) {
      final named = await widget.ui.locator.name(fix.lat, fix.lng, lang);
      if (!mounted) return;
      if (widget.city.text == typed && named != null) {
        await _use(named);
      } else if (widget.city.text == typed) {
        await widget.ui.module.settings.setLocation(lat: fix.lat, lng: fix.lng);
        widget.ui.timesChanged();
        _searched = '';
        widget.city.clear(); // else Next would save the old typed city over the fix
        widget.country.clear();
      }
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _failed = fix == null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final s = widget.ui.module.settings;
    Widget field(String k, TextEditingController c, String label) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        key: ValueKey('location-$k'),
        controller: c,
        maxLength: 64,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListenableBuilder(
          listenable: s,
          builder: (c, _) {
            return Text(locationText(l, s), key: const ValueKey('location-value'), style: tt.titleMedium);
          },
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          key: const ValueKey('location-gps'),
          onPressed: _busy ? null : _locate,
          icon: _busy
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.my_location),
          label: Text(l.locationUseGps),
        ),
        if (_failed) ...[
          const SizedBox(height: 8),
          Text(
            l.locationFailed,
            key: const ValueKey('location-failed'),
            style: tt.bodyMedium!.copyWith(color: cs.error),
          ),
        ],
        const SizedBox(height: 16),
        field('city', widget.city, l.locationCity),
        for (final (i, p) in _places.indexed)
          ListTile(
            key: ValueKey('place-$i'),
            dense: true,
            leading: const Icon(Icons.place_outlined),
            title: Text(p.city),
            subtitle: Text(p.country),
            onTap: () => _use(p),
          ),
        field('country', widget.country, l.locationCountry),
        Text(
          l.locationPrivacy,
          key: const ValueKey('location-privacy'),
          style: tt.bodySmall!.copyWith(color: cs.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// Calculation method (no pre-selection) and Asr school (D8). Changes mark times for a forced refresh.
class MethodSchoolFields extends StatelessWidget {
  const MethodSchoolFields({super.key, required this.ui});
  final PrayerModuleUi ui;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ui.module.settings;
    return ListenableBuilder(
      listenable: s,
      builder: (c, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<int>(
            key: const ValueKey('method-field'),
            isExpanded: true,
            initialValue: s.method,
            hint: Text(l.notSet),
            decoration: InputDecoration(labelText: l.method, border: const OutlineInputBorder()),
            items: [
              for (final id in kAladhanMethods)
                DropdownMenuItem(
                  key: ValueKey('method-$id'),
                  value: id,
                  child: Text(methodName(l, id), overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) async {
              await s.setMethod(v);
              ui.timesChanged();
            },
          ),
          const SizedBox(height: 24),
          Text(l.school, style: Theme.of(c).textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            key: const ValueKey('school'),
            segments: [
              ButtonSegment(value: 1, label: Text(l.schoolHanafi, key: const ValueKey('school-1'))),
              ButtonSegment(value: 0, label: Text(l.schoolStandard, key: const ValueKey('school-0'))),
            ],
            selected: {s.school},
            showSelectedIcon: false,
            onSelectionChanged: (v) async {
              await s.setSchool(v.first);
              ui.timesChanged();
            },
          ),
          if (s.method == kCustomMethod) ...[
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(child: _AngleField('fajr', l.fajrAngle, s.fajrAngle, (v) => s.setFajrAngle(v), ui)),
                const SizedBox(width: 16),
                Expanded(child: _AngleField('isha', l.ishaAngle, s.ishaAngle, (v) => s.setIshaAngle(v), ui)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One custom angle in degrees; saves only values in 10..25 (others are typos) and marks times for a refresh.
class _AngleField extends StatelessWidget {
  const _AngleField(this.id, this.label, this.value, this.save, this.ui);
  final String id, label;
  final double value;
  final Future<void> Function(double) save;
  final PrayerModuleUi ui;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: ValueKey('angle-$id'),
    initialValue: '$value',
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(labelText: label, suffixText: '°', border: const OutlineInputBorder()),
    onChanged: (t) async {
      final v = double.tryParse(t.replaceAll(',', '.'));
      if (v == null || v < 10 || v > 25) return;
      await save(v);
      ui.timesChanged();
    },
  );
}

/// Man / Woman, nothing selected until chosen (OQ-7 A).
class GenderChoice extends StatelessWidget {
  const GenderChoice({super.key, required this.ui});
  final PrayerModuleUi ui;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ui.module.settings;
    return ListenableBuilder(
      listenable: s,
      builder: (c, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            key: const ValueKey('gender'),
            segments: [
              ButtonSegment(value: false, label: Text(l.genderMale, key: const ValueKey('gender-male'))),
              ButtonSegment(value: true, label: Text(l.genderFemale, key: const ValueKey('gender-female'))),
            ],
            selected: {if (genderChosen(s)) s.female},
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            onSelectionChanged: (v) {
              if (v.isNotEmpty) s.setFemale(v.first);
            },
          ),
          const SizedBox(height: 12),
          Text(l.genderHint, style: TextStyle(color: Theme.of(c).colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// Witr and Qiyam switches (FR-006.3); Today and History follow Settings directly.
class ExtraPrayersSwitches extends StatelessWidget {
  const ExtraPrayersSwitches({super.key, required this.ui, this.keyPrefix = 'extra'});
  final PrayerModuleUi ui;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ui.module.settings;
    return ListenableBuilder(
      listenable: s,
      builder: (c, _) => Column(
        children: [
          SwitchListTile(
            key: ValueKey('$keyPrefix-witr'),
            title: Text(l.witr),
            subtitle: Text(l.witrNote),
            value: s.witr,
            onChanged: (v) async {
              await s.setWitr(v);
              ui.syncWidget(); // the one settings change that skips start.run() (PLAN-009 D5.3)
            },
          ),
          SwitchListTile(
            key: ValueKey('$keyPrefix-qiyam'),
            title: Text(l.qiyam),
            subtitle: Text(l.qiyamNote),
            value: s.qiyam,
            onChanged: (v) async {
              await s.setQiyam(v);
              ui.syncWidget();
            },
          ),
        ],
      ),
    );
  }
}

/// Prayer rows of the Settings tab (D13). Location/method/school edits run the chain and report a failed fetch (D9).
class PrayerSettingsSection extends StatefulWidget {
  const PrayerSettingsSection({super.key, required this.ui});
  final PrayerModuleUi ui;

  @override
  State<PrayerSettingsSection> createState() => _PrayerSettingsSectionState();
}

enum _Note { off, inexact }

class _PrayerSettingsSectionState extends State<PrayerSettingsSection> {
  Listenable? _start;
  Future<_Note?> _note = Future.value();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start?.removeListener(_refresh);
    _start = AppScope.of(context).start..addListener(_refresh);
    _note = _readNote();
  }

  @override
  void dispose() {
    _start?.removeListener(_refresh);
    super.dispose();
  }

  // Re-read after each chain: returning from a system settings page fires one (resume).
  void _refresh() => setState(() {
    _note = _readNote();
  });

  Future<_Note?> _readNote() async {
    final n = widget.ui.notifications;
    try {
      if (!await n.notificationsEnabled()) return _Note.off;
      if (!await n.canScheduleExact()) return _Note.inexact;
    } catch (_) {} // seam errors: no note
    return null;
  }

  Future<void> _edit(Widget Function(BuildContext) body) async {
    final s = widget.ui.module.settings;
    Object snapshot() => (s.lat, s.lng, s.city, s.country, s.method, s.school, s.fajrAngle, s.ishaAngle);
    final before = snapshot();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (c) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(c).bottom),
        child: body(c),
      ),
    );
    if (!mounted || snapshot() == before) return;
    final messenger = ScaffoldMessenger.of(context);
    final l = AppLocalizations.of(context);
    await AppScope.of(context).start.run(); // forced refresh inside the chain (setters marked timesChanged)
    // With no location the fetch never ran, so "check the city name" would mislead (I-3).
    if (!widget.ui.timesOk && s.method != null && (s.lat != null || s.city != null)) {
      messenger.showSnackBar(SnackBar(content: Text(l.timesFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ui = widget.ui, s = ui.module.settings, start = AppScope.of(context).start;
    return ListenableBuilder(
      listenable: Listenable.merge([s, start]),
      builder: (c, _) => Column(
        children: [
          ListTile(
            key: const ValueKey('set-location'),
            leading: const Icon(Icons.place),
            title: Text(l.location),
            subtitle: Text(locationText(l, s)),
            onTap: () => _edit((c) => _LocationSheet(ui: ui)),
          ),
          ListTile(
            key: const ValueKey('set-method'),
            leading: const Icon(Icons.schedule),
            title: Text(l.method),
            subtitle: Text(s.method == null ? l.notSet : methodName(l, s.method!)),
            onTap: () => _edit((c) => MethodSchoolFields(ui: ui)),
          ),
          ExtraPrayersSwitches(ui: ui, keyPrefix: 'set'),
          ListTile(
            key: const ValueKey('set-gender'),
            title: Text(l.gender),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: GenderChoice(ui: ui),
            ),
          ),
          SwitchListTile(
            key: const ValueKey('set-reminders'),
            secondary: const Icon(Icons.notifications),
            title: Text(l.reminderChannel),
            value: s.reminders,
            onChanged: (v) async {
              await s.setReminders(v);
              start.run();
            },
          ),
          if (s.reminders)
            FutureBuilder(
              future: _note,
              builder: (c, snap) => switch (snap.data) {
                _Note.off => _NoteRow(
                  text: l.notificationsOff,
                  onOpen: () async {
                    try {
                      await ui.notifications.openSettings();
                    } catch (_) {} // seam error: nothing to open
                  },
                ),
                _Note.inexact => _NoteRow(
                  text: l.remindersInexact,
                  onOpen: () async {
                    try {
                      await ui.notifications.requestExact();
                    } catch (_) {} // seam error: still re-run so the note is re-read
                    start.run();
                  },
                ),
                null => const SizedBox.shrink(),
              },
            ),
          ListTile(
            key: const ValueKey('set-redo'),
            leading: const Icon(Icons.restart_alt),
            title: Text(l.startingRedo),
            onTap: () => showStartingQadaRedo(context, ui.module, ui.clock),
          ),
        ],
      ),
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.text, required this.onOpen});
  final String text;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
        TextButton(onPressed: onOpen, child: Text(AppLocalizations.of(context).openSettings)),
      ],
    ),
  );
}

/// Location editor with its own Save (D7); a GPS fix is saved immediately by the editor.
class _LocationSheet extends StatefulWidget {
  const _LocationSheet({required this.ui});
  final PrayerModuleUi ui;

  @override
  State<_LocationSheet> createState() => _LocationSheetState();
}

class _LocationSheetState extends State<_LocationSheet> {
  late final _city = TextEditingController(text: widget.ui.module.settings.city);
  late final _country = TextEditingController(text: widget.ui.module.settings.country);

  @override
  void dispose() {
    _city.dispose();
    _country.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LocationEditor(ui: widget.ui, city: _city, country: _country),
      const SizedBox(height: 16),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: FilledButton(
          key: const ValueKey('location-save'),
          onPressed: () async {
            await saveTypedLocation(widget.ui, _city.text, _country.text);
            if (context.mounted) Navigator.pop(context);
          },
          child: Text(MaterialLocalizations.of(context).saveButtonLabel),
        ),
      ),
    ],
  );
}
