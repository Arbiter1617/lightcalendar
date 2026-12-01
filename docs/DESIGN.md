# Design Direction: Light Calendar

## 1. Design Read & Identity Motif

Light Calendar (`io.github.arbiter1617.lightcalendar`) is a native KDE Plasma 6 desktop applet and taskbar clock combining event aggregation (ICS feeds, local events, holidays, solar/lunar astronomy) with built-in Timer, Pomodoro, Alarm, and Stopwatch utilities.

- **Visual Motif**: Split-pane utility workbench pairing crisp `1px` surface framing, `6px`/`8px` uniform corners, and high-contrast Breeze-aligned typography with tabular monospace digits reserved strictly for live ticking countdowns.
- **Liveliness Dials (Part 3)**:
  - **ENERGY: 1 (Calm)** - Desktop utility checked dozens of times a day; legibility and low visual noise come first.
  - **RHYTHM: 2 (Balanced)** - Clear asymmetry between the interactive event/tools sidebar (`gridUnit * 21`, `~378px`) and the 7-column calendar grid (`gridUnit * 23`, `~414px`) beneath a full-width `PlasmaExtras.PlasmoidHeading`, plus structured KCM configuration forms and interactive timezone selector.
  - **MOTION: 1 (Restrained)** - Direct state transitions (`250ms OutCubic` creator drawer slide, state highlights on hover/press/focus) only; no decorative loops and honors KDE reduced-motion settings (`Kirigami.Units.longDuration === 0`).

---

## 2. Color System & Contrast (`R-01`, `R-25`, `R-29`, `R-34`)

All pairs are verified against WCAG AA (`>= 4.5:1` normal text, `>= 3.0:1` large text `>= 18px` and UI boundaries) via `antislop-human/contrast-check.py`.

### Theme Modes
- **System Theme (`useCustomTheme = false`, default)**: Uses native `Kirigami.Theme` tokens (`backgroundColor`, `textColor`, `disabledTextColor`, `highlightColor`, `negativeTextColor`) so both KDE Breeze Dark and Breeze Light work without unreadable hardcodes.
- **Custom Theme (`useCustomTheme = true`)**:
  - **Primary canvas**: `#1e2026` (subtle slate gradient option: `#1b1e24` to `#252932`; neutral slate gradient exists solely to provide gentle vertical depth on transparent desktop panels, avoiding purple-indigo decorative tones).
  - **Primary ink**: `#eff0f1` (`14.27:1` on `#1e2026`).
  - **Secondary / muted ink**: `#9ba2ac` (`6.32:1` on `#1e2026`, `5.66:1` on `#252932`). Adjacent-month calendar days use `0.60` opacity / muted tone (`5.70:1` on `#1e2026`).
  - **Single primary accent**: `#3daee9` (KDE Breeze Cyan). Any filled accent/category surface computes foreground ink luminance dynamically (`#111317` dark ink gives `7.46:1` on `#3daee9`; `#ffffff` light ink on darker accents gives `>= 5.13:1`).
  - **Urgency / danger text**: Uses `Kirigami.Theme.negativeTextColor` in system theme, and `#ff7b72` (`6.46:1` on dark canvas `#1e2026`) or `#b71c1c` (`5.76:1` on Breeze Light `#eff0f1`) in custom mode.
  - **Interactive card/control borders**: `>= 3.0:1` boundary contrast (`#6c7380` on `#1e2026` is `3.41:1`; accent highlight border `#2f759a`+`#3daee9` is `>= 3.20:1`).

### Shared Event & Feed Category Palette (`ThemeUtils.js`)
One shared 6-color WCAG-verified category set used by event creation, alarms, and ICS feed configuration:
1. `#c62828` (Crimson - white ink `5.62:1`)
2. `#e67e22` (Amber - `#111317` ink `6.53:1`)
3. `#2e7d32` (Forest - white ink `5.13:1`)
4. `#3daee9` (Breeze Cyan - `#111317` ink `7.46:1`)
5. `#1565c0` (Cobalt - white ink `5.75:1`)
6. `#546e7a` (Slate - white ink `5.40:1`)

---

## 3. Typography & Hierarchy (`R-06`, `R-29`)

- **Body & Headings**: Native desktop font (`Qt.application.font.family`) in regular/bold weights, minimum `12px` readable UI copy in the popup (`>= 12px`, upgrading `9px-11px` defaults) and `Kirigami.Theme.defaultFont` / `Kirigami.Theme.smallFont` in Plasma KCM settings tabs.
- **Monospace Reserve**: `monospace` font family is used exclusively on live ticking countdowns and stopwatch digits so proportional glyph widths never cause layout jitter every 50ms/1s.

---

## 4. Layout, Geometry, Cards & Elevation (`R-05`, `R-11`, `R-12`, `R-14`)

- **Radius Scale**: `6px` for buttons, chips, calendar day cells, view tabs, and color swatches; `8px` (user-configurable up to slider limit) for cards, sidebar containers, and popup shell; circular badges reserved for the empty-state checkmark motif, never pill-shaped CTA buttons.
- **Elevation**: Zero `DropShadow` blur. The slide-over event/alarm drawer separates from the left pane via a darker container surface and a crisp `1px` contrast border.
- **Event Cards**: No decorative 4px left accent bar. Events differentiate visually via a `1px` category border, light category tint, category/source badge (`Holiday`, `Astronomy`, `Alarm`, or feed name), and clear action icons (`document-edit`, `edit-delete`).
- **Clock Tools Hub & Header**: Popup chrome uses `PlasmaExtras.PlasmoidHeading` for top-bar actions (`New event`, `Clock Tools`, `Refresh`, `Settings`, `Pin`) and a centered `1px` vertical divider; inside Clock Tools, a 2x2 tool launcher (`Timer`, `Pomodoro`, `Alarm`, `Stopwatch`) highlights live active state with a bottom `Back to Events` `ActionButton`. Event and Alarm time fields pair direct `HH:MM` keyboard entry with a modal circular analog clock dial (`TimePickerPopup.qml`), while Timer provides numeric `[ ] h [ ] m [ ] s` input boxes and one-tap duration presets.

---

## 5. Icons, Motion & Copy (`R-02`, `R-04`, `R-15`, `R-19`, `C-1`)

- **Icons**: Monochrome KDE Plasma/Kirigami theme icons (`list-add`, `chronometer`, `view-calendar-time-spent`, `notifications`, `chronometer-start`, `clock`, `media-skip-forward`, `go-previous`, `view-refresh`, `internet-services`, `mark-location`, `mail-attachment`, `dialog-close`, `dialog-ok-apply`, `appointment-new`) replace all literal Unicode emojis across QML and astronomical/CLI labels.
- **Copy**: All user-facing QML strings use `i18n(...)`, direct verb-object CTAs (`Add Calendar`, `Add Time Zone`, `Start Timer`, `Save Event`), plain punctuation (zero em dashes anywhere), and plain ASCII installer prefixes (`[ok]`).
- **Motion**: Drawer slide uses `250ms OutCubic` only when `Kirigami.Units.longDuration > 0`; sync progress shows `BusyIndicator` / subtle non-disorienting feedback and halts rotation under reduced motion.

---

## 6. Accessibility, Responsiveness & States (`R-03`, `R-26`, `R-27`, `R-32`, `R-39`)

- **Keyboard & Screen Reader**: Native QML buttons (`PlasmaComponents3.ToolButton`, `QQC2.Button`, `QQC2.TabButton`, `QQC2.ItemDelegate`) replace raw clickable `Rectangle+MouseArea` patterns wherever possible, and custom tiles/cells/map controls implement `activeFocusOnTab: true`, `Keys.onReturnPressed` / `Keys.onSpacePressed`, `Keys.onEscapePressed` (closing overlays), visible `2px` focus rings, hover/pressed visual states, `Qt.PointingHandCursor` / `ForbiddenCursor`, and `Accessible.role` / `Accessible.name` bindings.
- **Target Sizing**: Action controls in touch/click areas use `>= 36px-44px` hit areas (`44x44px` minimum target for primary/action buttons and swatch containers where space allows, with clear spacing between destructive and primary actions).
- **Tooltips**: Tooltips appear both on hover and keyboard focus (`hovered || activeFocus`), and timezone map cities can be browsed/selected both via the keyboard-accessible list and interactive map without relying on hover-only preview.
- **Data States**: Main popup, feed settings, and timezone settings expose explicit **loading**, **empty**, and **error (with retry)** UI states, validate URLs/inputs before external actions, and persist feed notifications, refresh intervals, colors, and timezone conversions accurately end-to-end.
