import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'app_scope.dart';
import 'csv_actions.dart';
import 'intro_screen.dart';
import 'setup_flow.dart';

/// Settings tab (PLAN-008 D11): module sections, language, CSV export/import, About and licences.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final l = AppLocalizations.of(context);
    final tt = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            height: 56,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(l.tabSettings, style: tt.titleLarge),
            ),
          ),
        ),
        for (final m in scope.modules) ?m.settingsSection(context),
        LanguageMenu(
          key: const ValueKey('set-language'),
          child: ListenableBuilder(
            listenable: scope.settings,
            builder: (c, _) => ListTile(
              leading: const Icon(Icons.language),
              title: Text(l.language),
              subtitle: Text(switch (scope.settings.locale) {
                'en' => l.langEn,
                'uz' => l.langUz,
                'ru' => l.langRu,
                _ => l.languagePhone,
              }),
            ),
          ),
        ),
        ListTile(
          key: const ValueKey('set-export'),
          leading: const Icon(Icons.download),
          title: Text(l.exportHistory),
          onTap: () => exportHistory(context),
        ),
        ListTile(
          key: const ValueKey('set-import'),
          leading: const Icon(Icons.upload),
          title: Text(l.importHistory),
          onTap: () => importHistory(context),
        ),
        ListTile(
          key: const ValueKey('set-intro'),
          leading: const Icon(Icons.help_outline),
          title: Text(l.howItWorks),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (c) => IntroScreen(onDone: () => Navigator.of(c).pop())),
          ),
        ),
        ListTile(
          key: const ValueKey('set-about'),
          leading: const Icon(Icons.info_outline),
          title: Text(l.about),
          onTap: () => showLicensePage(context: context, applicationName: l.appTitle),
        ),
      ],
    );
  }
}
