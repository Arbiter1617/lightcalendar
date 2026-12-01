"""Configuration constants and XDG data paths for ics_sync."""

from __future__ import annotations

import datetime
import os
import pathlib
import re

def _resolve_xdg_data_home() -> pathlib.Path:
    xdg = os.environ.get("XDG_DATA_HOME", "").strip()
    if xdg:
        return pathlib.Path(xdg)
    return pathlib.Path.home() / ".local" / "share"


LEGACY_DATA_DIR_NAME = "nobara-lightcalendar"
DATA_DIR = _resolve_xdg_data_home() / "lightcalendar"
LEGACY_DATA_DIR = _resolve_xdg_data_home() / LEGACY_DATA_DIR_NAME
FEEDS_FILE = DATA_DIR / "feeds.json"
LOCAL_EVENTS_FILE = DATA_DIR / "local_events.json"
ALARMS_ICS_FILE = DATA_DIR / "alarms.ics"
TIMERS_FILE = DATA_DIR / "timers.json"
FIRED_ALERTS_FILE = DATA_DIR / "fired_alerts.json"
CACHE_FILE = DATA_DIR / "events_cache.json"
FEEDS_DIR = DATA_DIR / "feeds"
LOCKS_DIR = DATA_DIR / "locks"

# Valid 16-character hex timer ID pattern
_TIMER_ID_RE = re.compile(r'^[0-9a-f]{16}$')

DIR_PERMS = 0o700
FILE_PERMS = 0o600

MAX_ICS_BYTES = 10 * 1024 * 1024  # 10 MB
EXPAND_PAST_DAYS = 31     # ~1 month prior
EXPAND_FUTURE_DAYS = 155  # ~5 months forward
DOWNLOAD_TIMEOUT = 30     # seconds
DUE_RETRY_WAIT = 5        # seconds


def default_window(today: datetime.date | None = None) -> tuple[datetime.date, datetime.date]:
    """Return the default [1mo prior, 5mo forward] expansion bounds."""
    anchor = today or datetime.date.today()
    return (
        anchor - datetime.timedelta(days=EXPAND_PAST_DAYS),
        anchor + datetime.timedelta(days=EXPAND_FUTURE_DAYS),
    )

