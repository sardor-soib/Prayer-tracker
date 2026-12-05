import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'app_scope.dart';
import 'intro_screen.dart';

/// First-run setup (PLAN-008 D4): every module's steps in registry order. Each step writes its values to
/// Settings as they are chosen, so a kill mid-setup restarts at step 1 with the earlier answers kept.
class SetupFlow extends StatefulWidget {
  const SetupFlow({super.key});

  @override
  State<SetupFlow> createState() => _SetupFlowState();
}

class _SetupFlowState extends State<SetupFlow> {
  int _i = 0;

  void _back() => setState(() => _i--);

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    if (!scope.settings.introSeen) {
      return IntroScreen(
        onDone: () async {
          await scope.settings.setIntroSeen(true);
          if (mounted) setState(() {});
        },
      );
    }
    final steps = [for (final m in scope.modules) ...m.setupSteps(context)];
    final step = steps[_i];
    Future<void> next() async {
      if (_i < steps.length - 1) {
        setState(() => _i++);
        return;
      }
      await scope.settings.setSetupDone(true); // App swaps to the shell
      scope.start.run();
    }

    return PopScope(
      canPop: _i == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: _i > 0 ? BackButton(key: const ValueKey('setup-back'), onPressed: _back) : null,
          title: Text(step.title(context), key: const ValueKey('setup-title')),
          actions: const [LanguageMenu(key: ValueKey('setup-language'))],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(value: (_i + 1) / steps.length),
          ),
        ),
        body: SafeArea(
          top: false,
          child: KeyedSubtree(key: ValueKey(step.id), child: step.build(context, next)),
        ),
      ),
    );
  }
}

/// Language override (PLAN-008 D12): phone language or one of the app's languages, named as endonyms.
/// The start chain reschedules reminder text in the new language (a no-op during setup, D2).
class LanguageMenu extends StatelessWidget {
  const LanguageMenu({super.key, this.child});

  /// Settings passes a tile; setup shows the globe icon.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scope = AppScope.of(context);
    final current = scope.settings.locale ?? '';
    return PopupMenuButton<String>(
      icon: child == null ? const Icon(Icons.language) : null,
      tooltip: child == null ? l.language : null,
      itemBuilder: (_) => [
        for (final (v, label) in [('', l.languagePhone), ('en', l.langEn), ('uz', l.langUz), ('ru', l.langRu)])
          CheckedPopupMenuItem(
            key: ValueKey('lang-${v.isEmpty ? 'phone' : v}'),
            value: v,
            checked: v == current,
            child: Text(label),
          ),
      ],
      onSelected: (v) async {
        await scope.settings.setLocale(v.isEmpty ? null : v);
        scope.start.run();
      },
      child: child,
    );
  }
}
