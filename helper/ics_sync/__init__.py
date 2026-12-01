"""CLI backend package for io.github.arbiter1617.lightcalendar (KDE Plasma 6)."""

from __future__ import annotations

from . import alarms, cache, cli, config, fetcher, holidays, parser, storage, utils
from .cli import build_parser, cmd_claim_timer_alert, main
from .holidays import _compute_astronomical_events, _compute_holiday_events, _list_timezones, _parse_iso6709_coord
from .parser import _ics_events_to_cache, parse_ics_file
from .storage import FileLock, _ensure_dirs

__all__ = [
    "alarms",
    "build_parser",
    "cache",
    "cli",
    "cmd_claim_timer_alert",
    "config",
    "fetcher",
    "FileLock",
    "holidays",
    "main",
    "parse_ics_file",
    "parser",
    "storage",
    "utils",
    "_compute_astronomical_events",
    "_compute_holiday_events",
    "_ensure_dirs",
    "_ics_events_to_cache",
    "_list_timezones",
    "_parse_iso6709_coord",
]
