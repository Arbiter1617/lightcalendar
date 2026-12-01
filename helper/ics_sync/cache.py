"""Events cache builder and feed status merger."""

from __future__ import annotations

import datetime
import json
import time
from typing import Any

from . import alarms, config, holidays, parser, storage, utils

def _rebuild_cache(
    feeds: list[dict[str, Any]],
    tz_name: str | None,
    holidays_enabled: bool = False,
    holidays_region: str = "",
    astro_enabled: bool = False,
    existing_cache: dict[str, Any] | None = None,
    astro_lunar: bool = True,
    astro_seasons: bool = True,
    extra_tz_names: list[str] | None = None,
    range_start: datetime.date | None = None,
    range_end: datetime.date | None = None,
) -> dict[str, Any]:
    """
    Rebuild events_cache.json from ICS files, local events, holidays, and
    astronomical data. Preserves fired_alerts and feeds_status from existing cache.
    """
    all_events: list[dict[str, Any]] = []
    def_start, def_end = config.default_window()
    r_start = range_start or def_start
    r_end = range_end or def_end

    if existing_cache is None:
        existing_cache = storage._read_json(config.CACHE_FILE, {})
    fired_alerts = dict(existing_cache.get("fired_alerts", {}))
    fired_alerts_file = storage._read_json(config.FIRED_ALERTS_FILE, {})
    if isinstance(fired_alerts_file, dict):
        fired_alerts.update(fired_alerts_file)
    feeds_status = existing_cache.get("feeds_status", {})

    # 1. ICS feed events
    for feed in feeds:
        if not feed.get("enabled", True):
            continue
        feed_id = feed.get("id", "")
        feed_name = feed.get("name", "")
        color = feed.get("color", "#1565c0")
        ics_path = config.FEEDS_DIR / f"{feed_id}.ics"

        if ics_path.is_file():
            try:
                with open(ics_path, "r", encoding="utf-8", errors="replace") as fh:
                    ics_text = fh.read()
                raw_events = parser.parse_ics_file(ics_text)
                feed_events = parser._ics_events_to_cache(
                    raw_events, feed_id, feed_name, color, tz_name,
                    range_start=r_start, range_end=r_end,
                )
                feed_notifs = feed.get("notifications", [])
                if feed_notifs:
                    for ev in feed_events:
                        if not ev.get("notifications"):
                            ev["notifications"] = list(feed_notifs)
                all_events.extend(feed_events)
            except (OSError, IOError) as e:
                utils._stderr(f"Warning: Failed to read {ics_path}: {e}")

    # 2. Alarms (alarms.ics), parsed identically with source_type="alarm"
    if config.ALARMS_ICS_FILE.is_file():
        try:
            with open(config.ALARMS_ICS_FILE, "r", encoding="utf-8", errors="replace") as fh:
                alarm_text = fh.read()
            raw_alarms = parser.parse_ics_file(alarm_text)
            alarm_events = parser._ics_events_to_cache(
                raw_alarms, "alarms", "Alarms", "#c62828", tz_name,
                floating_as_local=True, range_start=r_start, range_end=r_end,
            )
            for ev in alarm_events:
                ev["source_type"] = "alarm"
                ev["feed_id"] = "alarms"
                ev["feed_name"] = "Alarms"
            all_events.extend(alarm_events)
        except (OSError, IOError) as e:
            utils._stderr(f"Warning: Failed to read alarms.ics: {e}")

    # 3. Local events
    local_events = storage._read_json(config.LOCAL_EVENTS_FILE, [])
    if local_events:
        all_events.extend(parser._local_events_to_cache(
            local_events, tz_name, range_start=r_start, range_end=r_end,
        ))

    # 4. Holidays
    if holidays_enabled and holidays_region:
        all_events.extend(holidays._compute_holiday_events(
            holidays_region, range_start=r_start, range_end=r_end,
        ))

    # 5. Astronomical events
    if astro_enabled:
        all_events.extend(holidays._compute_astronomical_events(
            lunar_enabled=astro_lunar, seasons_enabled=astro_seasons,
            range_start=r_start, range_end=r_end,
        ))

    # 6. Timers read from timers.json for single-call UI sync
    timers = storage._read_json(config.TIMERS_FILE, [])
    tz_names = [tz_name] if tz_name else []
    if extra_tz_names:
        tz_names.extend(extra_tz_names)
    tz_offsets = utils._collect_tz_offsets(tz_names)
    tz_abbrs = utils._collect_tz_abbrs(tz_names)
    local_tz_id = utils._get_local_iana_id()

    cache = {
        "last_updated": utils._fmt_timestamp(),
        "window_start": r_start.isoformat(),
        "window_end": r_end.isoformat(),
        "is_custom_window": False,
        "fired_alerts": fired_alerts,
        "feeds_status": feeds_status,
        "tz_offsets": tz_offsets,
        "tz_abbrs": tz_abbrs,
        "local_tz_id": local_tz_id,
        "events": all_events,
        "timers": timers,
    }
    return cache


def _merge_feeds_with_status(feeds: list[dict[str, Any]], cache: dict[str, Any] | None = None) -> list[dict[str, Any]]:
    """Attach sync status and event counts from events_cache.json without mutating feeds.json."""
    if cache is None:
        with storage.FileLock("cache", shared=True):
            cache = storage._read_json(config.CACHE_FILE, {})
    feeds_status = cache.get("feeds_status", {}) if isinstance(cache, dict) else {}
    enriched: list[dict[str, Any]] = []
    for feed in feeds:
        item = dict(feed)
        status_info = feeds_status.get(feed.get("id", ""), {})
        item["last_sync"] = status_info.get("last_sync", "")
        item["event_count"] = status_info.get("count")
        item["status"] = status_info.get("status", "")
        item["error"] = status_info.get("error", "")
        enriched.append(item)
    return enriched


def _rebuild_and_write_cache(tz_name: str | None = None) -> None:
    """Rebuild the full cache and write atomically."""
    with storage.FileLock("feeds", shared=True):
        feeds = storage._read_json(config.FEEDS_FILE, [])
    with storage.FileLock("cache"):
        existing = storage._read_json(config.CACHE_FILE, {})
        h_enabled = existing.get("_holidays_enabled", False)
        h_region = existing.get("_holidays_region", "")
        a_enabled = existing.get("_astro_enabled", False)
        a_lunar = existing.get("_astro_lunar", True)
        a_seasons = existing.get("_astro_seasons", True)
        cache = _rebuild_cache(
            feeds, tz_name, h_enabled, h_region, a_enabled, existing,
            astro_lunar=a_lunar, astro_seasons=a_seasons,
        )
        cache["_holidays_enabled"] = h_enabled
        cache["_holidays_region"] = h_region
        cache["_astro_enabled"] = a_enabled
        cache["_astro_lunar"] = a_lunar
        cache["_astro_seasons"] = a_seasons
        storage._atomic_write_json(config.CACHE_FILE, cache)
