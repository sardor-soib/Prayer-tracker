import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'app_scope.dart';
import 'history/history_screen.dart';
import 'setup_flow.dart';
import 'ui/theme.dart';

/// Root widget. Material localizations come from material_ui, not flutter_localizations (its
/// MaterialLocalizations is a different type, so uz/ru would find none).
class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).settings;
    return ListenableBuilder(
      listenable: s,
      builder: (c, _) => MaterialApp(
        onGenerateTitle: (c) => AppLocalizations.of(c).appTitle,
        locale: s.locale == null ? null : Locale(s.locale!),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        themeMode: ThemeMode.system,
        home: s.setupDone ? const _Shell() : const SetupFlow(), // first-run gate (PLAN-008 D1)
      ),
    );
  }
}

class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: _tab == 0
            ? SingleChildScrollView(
                key: const ValueKey('today-scroll'),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final m in AppScope.of(context).modules) m.todaySection(context)],
                ),
              )
            : _tab == 1
            ? const HistoryScreen()
            : Center(child: Text(l.comingSoon)), // Settings (Task 9)
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.today), label: l.tabToday),
          NavigationDestination(icon: const Icon(Icons.grid_view), label: l.tabHistory),
          NavigationDestination(icon: const Icon(Icons.settings), label: l.tabSettings),
        ],
      ),
    );
  }
}
