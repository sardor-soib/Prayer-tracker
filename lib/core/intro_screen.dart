import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'setup_flow.dart';

/// Short "how it works" page: shown once before setup, and again from Settings (owner request).
class IntroScreen extends StatelessWidget {
  const IntroScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: cs.primary),
          const SizedBox(width: 16),
          Expanded(child: Text(text, style: tt.bodyLarge)),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(l.introTitle, key: const ValueKey('intro-title')),
        actions: const [LanguageMenu()],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(l.introLead, style: tt.titleMedium),
                  const SizedBox(height: 24),
                  point(Icons.check_circle_outline, l.introAda),
                  point(Icons.history_toggle_off, l.introQada),
                  point(Icons.grid_view, l.introHistory),
                  point(Icons.widgets_outlined, l.introWidgets),
                  point(Icons.lock_outline, l.introPrivacy),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: FilledButton(key: const ValueKey('intro-start'), onPressed: onDone, child: Text(l.introStart)),
            ),
          ],
        ),
      ),
    );
  }
}
