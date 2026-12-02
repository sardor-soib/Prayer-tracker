# Prayer Tracker design system

Material 3 structure, "Emerald, sharp" direction. Source of truth for the Flutter theme and widgets.

| File | What it is |
|---|---|
| `styles.css` | Tokens (`:root` light, `:root[data-theme="dark"]` dark) and every component class |
| `index.html` | Living style guide: foundations, all components, Dev Mode inspector, Copy as prompt |
| `concept.html` | Two concept screens (Today, and a day opened from History) built only from components |
| `icons.html` | Icon sprite showcase |
| `theme.js` | Shared light/dark switch for the pages (defaults to the system setting) |

Open `index.html` in a browser; no build step.

## Direction (owner-approved)
- One interaction colour: emerald `--primary` (#0F7A63 light, #5ED3B5 dark). Corners 4px (sharp); circles only where the control is round by nature (radio, switch, progress).
- Tonal mint neutrals; panels are white/tonal blocks without borders (hairline row dividers inside, soft shadow under .08 alpha; dark uses tonal surfaces + `--edge`).
- Sky colours (`--sky-*`) only as the 4px state strip on prayer rows; never text or text backgrounds.
- History day colours (`--day-*`) keep the owner's meaning: blue all on time, green made up, yellow some owed, red all owed, grey menstruation. Solid colours (owner choice, 2026-12-02); today is dashed and not-yet days are soft grey. The cell has an accessible label with its state, since colour is the only visual cue.
- Rubik (Latin + Cyrillic for en / uz / ru), weights 400/500/600, nothing below 12px, tabular figures for times and counts.
- 4dp grid, 56 list rows, 48 touch targets, 4px panel radius.

## Contrast (WCAG, computed from the hex values)
All text pairs pass AA (≥ 4.5:1) in both themes:

```
light primary / on-primary: 5.3
light primary-container / on-primary-container: 10.5
light secondary / on-secondary: 6.5
light secondary-container / on-secondary-container: 10.9
light surface / on-surface: 14.9
light surface / on-surface-variant: 5.7
light surface-container-lowest / on-surface: 16.7
light surface-container-lowest / on-surface-variant: 6.4
light surface / primary: 4.7
light surface-container-lowest / primary: 5.3
light inverse-surface / inverse-on-surface: 11.7
dark  primary / on-primary: 7.2
dark  primary-container / on-primary-container: 6.7
dark  secondary / on-secondary: 7.7
dark  secondary-container / on-secondary-container: 8.2
dark  surface / on-surface: 15.6
dark  surface / on-surface-variant: 8.1
dark  surface-container-lowest / on-surface: 14.1
dark  surface-container-lowest / on-surface-variant: 7.3
dark  surface / primary: 10.1
dark  surface-container-lowest / primary: 9.1
dark  inverse-surface / inverse-on-surface: 11.2
```
 Disabled controls use 38% opacity (exempt from WCAG contrast).

## Extending
- **New token**: add it to both the light and dark blocks in `styles.css`, in the right group, with a semantic name (`--role`, not `--blue-500`). Never inline a raw value in a component.
- **New component**: add a CSS class block using tokens only, a `<section id="key">` in `index.html` showing every variant and state, a `SPECS.key` entry (name, file, desc, props, tokens, metrics), and a sidebar link. The Copy-as-prompt button appears automatically.
- **New module** (fasting, reading): reuse the prayer-row and history-cell components; add a sky-like colour group only if the module has its own time-of-day meaning.
- **Theme change**: edit the token blocks only; every page and component follows.

## Mapping to Flutter
- Colour roles → `ColorScheme` (light + dark); `--sky-*` and `--day-*` → a `ThemeExtension`.
- Type scale → `TextTheme` with Rubik.
- Spacing, shape, elevation, motion → `const` values in one theme file.
- Each component → one widget under `lib/core/ui/` (paths in `SPECS`).
