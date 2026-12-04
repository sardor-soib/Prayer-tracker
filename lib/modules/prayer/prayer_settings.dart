import 'package:material_ui/material_ui.dart';

import '../../core/module_ui.dart';
import '../../core/settings.dart';
import '../../l10n/app_localizations.dart';
import 'prayer_ui.dart';
import 'starting_qada_form.dart';

/// Every Aladhan method id (owner OQ-4 B), in Aladhan id order. 6 does not exist; 99 Custom needs methodSettings.
const kAladhanMethods = [0, 1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23];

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
      (c, next) => StartingQadaForm(module: ui.module, clock: ui.clock, onDone: () async => next()),
    ),
  ];
}

/// `female` has a default, so "chosen" means the key was written (also survives a kill mid-setup).
bool genderChosen(Settings s) => s.p.containsKey('female');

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
    children: [LocationEditor(ui: widget.ui, city: _city, country: _country)],
  );
}

/// Location editor (D7): GPS button, City/Country fields, the current value and the privacy disclosure.
/// The owner of [city]/[country] saves them (Next in setup, Save in Settings) via [saveTypedLocation].
class LocationEditor extends StatefulWidget {
  const LocationEditor({super.key, required this.ui, required this.city, required this.country});
  final PrayerModuleUi ui;
  final TextEditingController city, country;

  @override
  State<LocationEditor> createState() => _LocationEditorState();
}

class _LocationEditorState extends State<LocationEditor> {
  bool _busy = false, _failed = false;

  Future<void> _locate() async {
    setState(() => _busy = true);
    final fix = await widget.ui.locator.locate();
    if (fix != null) {
      await widget.ui.module.settings.setLocation(lat: fix.lat, lng: fix.lng); // coordinates win (FR-009.1 AC-3)
      widget.ui.timesChanged();
      widget.city.clear(); // else Next would save the old typed city over the fix
      widget.country.clear();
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
            final lat = s.lat, lng = s.lng, city = s.city, country = s.country;
            final v = lat != null && lng != null
                ? '${lat.toStringAsFixed(2)}, ${lng.toStringAsFixed(2)}'
                : city != null && country != null
                ? '$city, $country'
                : l.notSet;
            return Text(v, key: const ValueKey('location-value'), style: tt.titleMedium);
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
        ],
      ),
    );
  }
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
  const ExtraPrayersSwitches({super.key, required this.ui});
  final PrayerModuleUi ui;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ui.module.settings;
    return ListenableBuilder(
      listenable: s,
      builder: (c, _) => Column(
        children: [
          SwitchListTile(key: const ValueKey('extra-witr'), title: Text(l.witr), value: s.witr, onChanged: s.setWitr),
          SwitchListTile(
            key: const ValueKey('extra-qiyam'),
            title: Text(l.qiyam),
            value: s.qiyam,
            onChanged: s.setQiyam,
          ),
        ],
      ),
    );
  }
}
