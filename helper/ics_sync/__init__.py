"""CLI backend package for io.github.arbiter1617.lightcalendar (KDE Plasma 6)."""

from __future__ import annotations

from . import (
    alarms,
    alerts_cmds,
    astro,
    cache,
    cli,
    config,
    events_cmds,
    feeds_cmds,
    fetcher,
    holidays,
    parser,
    storage,
    timezones,
    utils,
)
from .alerts_cmds import cmd_claim_timer_alert
from .astro import _compute_astronomical_events
from .cli import build_parser, main
from .holidays import _compute_holiday_events
from .parser import _ics_events_to_cache, parse_ics_file
from .storage import FileLock, _ensure_dirs
from .timezones import _list_timezones, _parse_iso6709_coord

__all__ = [
    "alarms",
    "alerts_cmds",
    "astro",
    "build_parser",
    "cache",
    "cli",
    "cmd_claim_timer_alert",
    "config",
    "events_cmds",
    "feeds_cmds",
    "fetcher",
    "FileLock",
    "holidays",
    "main",
    "parse_ics_file",
    "parser",
    "storage",
    "timezones",
    "utils",
    "_compute_astronomical_events",
    "_compute_holiday_events",
    "_ensure_dirs",
    "_ics_events_to_cache",
    "_list_timezones",
    "_parse_iso6709_coord",
]
