# Light Calendar

Zero-daemon KDE Plasma 6 applet (`io.github.arbiter1617.lightcalendar`) for offline-first ICS feed sync, local events, alarms, timers, Pomodoro cycles, and world clock tools.

## Project Structure

- `plasmoid/`: KDE Plasma 6 `Plasma/Applet` KPackage (`metadata.json`, `contents/config/`, `contents/code/ThemeUtils.js`, `contents/ui/main.qml`, `CompactRepresentation.qml`, `FullRepresentation.qml`, `components/`, `views/`, `config/`)
- `helper/`: Python 3 stdlib backend (`ics_sync/` package and `ics_sync.py` entrypoint)
- `tests/`: Unit tests covering parser, storage, alarms, holidays/timezones, Pomodoro alerts, and CLI (`python3 -m unittest discover -s tests -v`)
- `docs/`: Design direction (`DESIGN.md`) and audit reports
- `install.py`: Installer and uninstaller for the Plasma applet and helper script (automatically migrates data from legacy `~/.local/share/nobara-lightcalendar` to `~/.local/share/lightcalendar`)

## Install

```bash
python3 install.py
```

To uninstall:

```bash
python3 install.py --uninstall
```

## Run Tests

```bash
python3 -m unittest discover -s tests -v
```
