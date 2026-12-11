# Light Calendar

Light Calendar is a KDE Plasma 6 desktop widget and taskbar clock (`io.github.arbiter1617.lightcalendar`) built without a background daemon. It combines offline calendar storage, remote ICS feed syncing, local event and alarm management, clock tools, multi-timezone display, and theme customization inside one Plasma applet.

| Default view (no events) | Populated schedule & active Pomodoro |
|---|---|
| ![Light Calendar default empty state view](docs/images/calendar-empty.png) | ![Light Calendar main split-pane view showing events, active Pomodoro strip, and monthly grid](docs/images/calendar-overview.png) |

## Features at a Glance

- **Calendars & ICS feeds:** View remote ICS calendars, local events, scheduled alarms, regional holidays, and lunar/solar events side by side with the monthly grid.
- **Built-in clock tools:** Launch countdown timers, Pomodoro sessions, scheduled alarms, or a lap-tracking stopwatch from the widget header.
- **Multi-timezone panel clock:** Display time in any timezone, check additional cities from a searchable list or world map, and cycle panel timezones by scrolling over the clock.
- **Theme and background customization:** Match KDE Breeze Dark and Breeze Light automatically via Kirigami theme tokens, or configure custom solid, gradient, single-image, and slideshow backgrounds.
- **Low memory usage:** Pre-indexes events by date and stores a 6-month sliding cache (`-31` to `+155` days) while keeping full source files on disk and loading older or future ranges on demand as you navigate.
- **Daemon-free helper:** Runs a Python helper script on demand from Plasma when reading cache data, syncing feeds, editing events, or saving timers.

## Installation

### Prerequisites

- **KDE Plasma 6** (`plasmashell` and `kpackagetool6`)
- **Python 3.10 or newer** (standard library only, no third-party `pip` packages required)
- **`notify-send` (`libnotify`)** for desktop notifications from event alerts, alarms, timers, and Pomodoro phases

### Install directly from Git

Clone the repository and run the installer script from your terminal:

```bash
git clone https://github.com/Arbiter1617/lightcalendar.git
cd lightcalendar
python3 install.py
```

The installer handles four steps:
1. Creates `~/.local/share/lightcalendar` (with `0700` directory and `0600` file permissions) and automatically copies existing data if upgrading from a legacy `~/.local/share/nobara-lightcalendar` folder.
2. Installs `ics_sync.py` and the `ics_sync` helper package into `~/.local/share/lightcalendar`.
3. Installs the KDE Plasma applet package via `kpackagetool6` (or copies it directly into `~/.local/share/plasma/plasmoids/` if `kpackagetool6` is unavailable).
4. Verifies the helper CLI and initializes the 6-month sliding cache.

### Add the widget to your panel

1. Right-click your KDE taskbar and choose **Add or Manage Widgets...**.
2. Search for **Light Calendar** and drag it onto your panel or desktop.

To preview the widget standalone without restarting your desktop session:

```bash
plasmawindowed io.github.arbiter1617.lightcalendar
```

### Update or uninstall

To pull updates and apply them to an active panel widget:

```bash
cd lightcalendar
git pull
python3 install.py
systemctl --user restart plasma-plasmashell
```

To remove the widget cleanly:

```bash
python3 install.py --uninstall
```

The uninstaller asks whether to keep or remove `~/.local/share/lightcalendar`. If you previously used `com.nobara.lightcalendar`, remove the old package with `python3 install.py --uninstall-legacy`.

## Features in Detail

### Calendar Grid and ICS Aggregation

- Navigate through **Days**, **Months**, and **Years** views, jump back with **Today**, and choose Sunday or Monday as the start of the week.
- Up to three distinct category dots appear per day cell so busy days stay clear at a glance.
- Subscribe to remote or local `.ics` feeds (`https://`, `http://`, `file://`, or local filesystem path) with conditional HTTP `ETag` and `Last-Modified` requests (capped at 10 MiB per feed), custom category colors, per-feed sync intervals (`Never`, `15m`, `30m`, `1h`, `6h`, `24h`), and per-feed reminder defaults.
- Full recurrence expansion handles `RRULE` schedules (`DAILY`, `WEEKLY`, `MONTHLY`, `YEARLY`, `COUNT`, `UNTIL`, `BYDAY`), `EXDATE` exclusions, and single-instance `RECURRENCE-ID` overrides.
- Optional built-in calendars calculate holidays offline for 17 regions (`India`, `US`, `UK`, `Germany`, `Canada`, `Australia`, `Japan`, `France`, `Brazil`, `Mexico`, `South Korea`, `Italy`, `Spain`, `Netherlands`, `Sweden`, `Norway`, `Russia`) alongside lunar phases and solstices/equinoxes.

### Events and Alarms Editor

![Slide-over event creation drawer with category palette, repeat schedule, and time inputs](docs/images/event-editor.png)

- Clicking **+** opens a slide-over drawer to add or edit local events (`local_events.json`) or scheduled alarms (`alarms.ics`).
- Events support all-day toggles, recurring rules, single-occurrence vs full-series deletion, validated `https://`/`http://` meeting **Join Meeting** links, locations, descriptions, file attachments, and configurable pre-event notification minutes.
- Start and end times accept direct `HH:MM` typing or selection from a circular 12-hour analog clock dial (`TimePickerPopup`).

### Built-in Clock Tools

| Clock Tools launcher | Active Pomodoro & focus controls |
|---|---|
| ![Clock Tools 2x2 launcher grid](docs/images/clock-tools-hub.png) | ![Pomodoro focus timer with presets and phase controls](docs/images/pomodoro-timer.png) |

Click the stopwatch icon in the header to switch the left pane between your events and four utilities:

- **Timer:** Create countdowns with numeric hours/minutes/seconds inputs, quick duration presets (`1m`, `5m`, `10m`, `15m`, `30m`, `1h`), and optional labels. Active timers persist to `timers.json`, appear in a live strip above your daily events, and dispatch a deduplicated notification even if they finish while the popup is closed.
- **Pomodoro:** Track Focus, Short Break, and Long Break phases across a 4-session cycle with one-tap `25/5` and `50/10` presets, custom durations, auto-advance toggle, and desktop phase completion alerts.
- **Alarm:** Create one-time or repeating alarms stored as standard iCalendar `VEVENT`/`VALARM` entries in `alarms.ics`.
- **Stopwatch:** Measure elapsed time in centiseconds (`MM:SS.cc` / `HH:MM:SS.cc`) with pause, reset, and chronological lap logging.

### Multi-Timezone Clock and World Map

![Add Time Zone configuration view showing world map markers and searchable city list](docs/images/timezone-map.png)

- Configure the taskbar clock layout (**Stacked** or **Side-by-Side**), bold time weight, seconds display, and preset or custom date/time format strings.
- Browse and add secondary timezones using the region dropdown, text search, or interactive world map markers.
- Enable **Switch displayed time zone by scrolling over clock applet** to cycle between `Local` and saved timezones directly with the mouse wheel over the taskbar clock.

### Appearance, Caching, and Accessibility

- **Themes and backgrounds:** Leave custom theming disabled to track your active KDE Plasma theme (`Breeze Dark` / `Breeze Light`), or enable custom theming with solid color, vertical/horizontal gradient, single image, or timed folder slideshow (`5s` to `3600s`) backdrops, image dimming overlay, configurable accent/text/subtext pickers, `0-24px` border radius, and custom typography.
- **Fast lookup and sliding cache window:** The frontend pre-indexes events and calendar dots once per cache load (`O(1)` lookup per cell) and keeps `events_cache.json` scoped to `-31` days past through `+155` days forward (`~6` months). Browsing outside that window loads the target range on demand from local ICS and JSON files without overwriting the compact default cache or bloating idle Plasma memory.
- **Keyboard access:** Interactive controls, calendar cells, tabs, drawers, and map markers support `Tab` navigation, `Enter`/`Space` activation, `Escape` dismissal, visible focus rings, screen-reader names, and hover/focus tooltips.

## Project Structure

```text
.
├── install.py                  # Installer, legacy migration, and uninstaller
├── plasmoid/                   # KDE Plasma 6 KPackage (QML UI, JS theme helpers, kcfg)
├── helper/
│   ├── ics_sync.py             # CLI entrypoint invoked on demand by Plasma
│   └── ics_sync/               # Parser, fetcher, alarms, holidays, cache, storage modules
├── tests/                      # Unit tests (parser, storage, alarms, holidays, CLI)
└── docs/                       # Design spec and README screenshots
```

## Development and Testing

Run the Python unit test suite without modifying local user data (`tests/` isolates all file I/O inside temporary directories):

```bash
python3 -m unittest discover -s tests -v
```

All 24 unit tests cover ICS parsing, `RRULE`/`EXDATE`/`RECURRENCE-ID` expansion, storage locking/permissions, alarms CRUD, timers persistence, Pomodoro alert dispatching, timezone lookups, custom sound/ICS snapshot behavior, and sliding cache window behavior.

## License

Licensed under [GPL-3.0-or-later](LICENSE).
