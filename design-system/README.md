# Prayer Tracker design system

Material 3 structure, "sky of the day" direction. Source of truth for the Flutter theme and widgets.

| File | What it is |
|---|---|
| `styles.css` | Tokens (`:root` light, `:root[data-theme="dark"]` dark) and every component class |
| `index.html` | Living style guide: foundations, all components, Dev Mode inspector, Copy as prompt |
| `concept.html` | Two concept screens (Today, and a day opened from History) built only from components |
| `icons.html` | Icon sprite showcase |
| `theme.js` | Shared light/dark switch for the pages (defaults to the system setting) |

Open `index.html` in a browser; no build step.

## Direction (owner-approved)
- One interaction colour: indigo `--primary` (#4252C4 light, #9AA6F0 dark).
- Quiet neutrals; panels are outlined cards (1px `--outline-variant`, soft shadow under .08 alpha; dark uses tonal surfaces + `--edge`).
- Sky colours (`--sky-*`) only as the 4px state strip on prayer rows; never text or text backgrounds.
- History day colours (`--day-*`) keep the owner's meaning: blue all on time, green made up, yellow some owed, red all owed, grey menstruation. Each also has a shape cue (outline, dot, dashed) so colour is never the only signal.
- Golos Text (Latin + Cyrillic for en / uz / ru), weights 400/500/600, nothing below 12px, tabular figures for times and counts.
- 4dp grid, 56 list rows, 48 touch targets, 12 panel radius.

## Contrast (WCAG, computed from the hex values)
Text pairs are listed next to each token in `styles.css`; all body text pairs are ≥ 4.5:1 and most are ≥ 6:1. Disabled controls use 38% opacity (exempt from WCAG contrast).

## Extending
- **New token**: add it to both the light and dark blocks in `styles.css`, in the right group, with a semantic name (`--role`, not `--blue-500`). Never inline a raw value in a component.
- **New component**: add a CSS class block using tokens only, a `<section id="key">` in `index.html` showing every variant and state, a `SPECS.key` entry (name, file, desc, props, tokens, metrics), and a sidebar link. The Copy-as-prompt button appears automatically.
- **New module** (fasting, reading): reuse the prayer-row and history-cell components; add a sky-like colour group only if the module has its own time-of-day meaning.
- **Theme change**: edit the token blocks only; every page and component follows.

## Mapping to Flutter
- Colour roles → `ColorScheme` (light + dark); `--sky-*` and `--day-*` → a `ThemeExtension`.
- Type scale → `TextTheme` with Golos Text.
- Spacing, shape, elevation, motion → `const` values in one theme file.
- Each component → one widget under `lib/core/ui/` (paths in `SPECS`).
