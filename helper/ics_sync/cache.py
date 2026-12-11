"""Events cache builder and feed status merger."""

from __future__ import annotations

import datetime
import json
import time
from typing import Any

from . import alarms, astro, config, holidays, parser, storage, utils

def _attach_live_runtime_state(
    cache: dict[str, Any],
    tz_name: str | None = None,
    extra_tzs: list[str] | None = None,
    *,
    is_custom_window: bool = False,
) -> dict[str, Any]:
    """Attach live timers, fired alerts, and timezone metadata to a cache payload."""
    with storage.FileLock("timers", shared=True):
        timers = storage._read_json(config.TIMERS_FILE, [])
    with storage.FileLock("alerts", shared=True):
        fired_alerts_file = storage._read_json(config.FIRED_ALERTS_FILE, {})
    cache["timers"] = timers if isinstance(timers, list) else []
    fired = dict(cache.get("fired_alerts", {})) if isinstance(cache.get("fired_alerts"), dict) else {}
    if isinstance(fired_alerts_file, dict):
        fired.update(fired_alerts_file)
    cache["fired_alerts"] = fired
    tz_names = [tz_name] if tz_name else []
    if extra_tzs:
        tz_names.extend(extra_tzs)
    cache["tz_offsets"] = utils._collect_tz_offsets(tz_names)
    cache["tz_abbrs"] = utils._collect_tz_abbrs(tz_names)
    cache["local_tz_id"] = utils._get_local_iana_id()
    cache["is_custom_window"] = is_custom_window
    return cache


def _extract_builtin_flags(
    existing_cache: dict[str, Any] | None,
    *,
    holidays_enabled: bool | None = None,
    holidays_region: str | None = None,
    astro_enabled: bool | None = None,
    astro_lunar: bool | None = None,
    astro_seasons: bool | None = None,
) -> tuple[bool, str, bool, bool, bool]:
    """Resolve effective built-in holiday/astro flags from overrides or stored cache metadata."""
    base = existing_cache if isinstance(existing_cache, dict) else {}
    h_enabled = bool(base.get("_holidays_enabled", False)) if holidays_enabled is None else holidays_enabled
    h_region = str(base.get("_holidays_region", "")) if not holidays_region else holidays_region
    a_enabled = bool(base.get("_astro_enabled", False)) if astro_enabled is None else astro_enabled
    a_lunar = bool(base.get("_astro_lunar", True)) if astro_lunar is None else astro_lunar
    a_seasons = bool(base.get("_astro_seasons", True)) if astro_seasons is None else astro_seasons
    return h_enabled, h_region, a_enabled, a_lunar, a_seasons


def _apply_builtin_flags(
    cache: dict[str, Any],
    flags: tuple[bool, str, bool, bool, bool],
) -> None:
    """Persist built-in calendar settings on the cache dictionary."""
    cache["_holidays_enabled"] = flags[0]
    cache["_holidays_region"] = flags[1]
    cache["_astro_enabled"] = flags[2]
    cache["_astro_lunar"] = flags[3]
    cache["_astro_seasons"] = flags[4]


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
    astronomical data. Preserves feeds_status and attaches live runtime state.
    """
    all_events: list[dict[str, Any]] = []
    def_start, def_end = config.default_window()
    r_start = range_start or def_start
    r_end = range_end or def_end

    if existing_cache is None:
        existing_cache = storage._read_json(config.CACHE_FILE, {})
    feeds_status = existing_cache.get("feeds_status", {}) if isinstance(existing_cache, dict) else {}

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
                event_cls=parser.AlarmEvent,
            )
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
        all_events.extend(astro._compute_astronomical_events(
            lunar_enabled=astro_lunar, seasons_enabled=astro_seasons,
            range_start=r_start, range_end=r_end,
        ))

    cache: dict[str, Any] = {
        "last_updated": utils._fmt_timestamp(),
        "window_start": r_start.isoformat(),
        "window_end": r_end.isoformat(),
        "feeds_status": feeds_status,
        "events": all_events,
    }
    return _attach_live_runtime_state(
        cache, tz_name, extra_tz_names,
        is_custom_window=(range_start is not None or range_end is not None),
    )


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


def _write_cache_snapshot(cache: dict[str, Any]) -> None:
    """Persist compact cache snapshot (keeping fired_alerts authoritative in fired_alerts.json)."""
    to_write = dict(cache)
    to_write.pop("fired_alerts", None)
    to_write.pop("is_custom_window", None)
    storage._atomic_write_json(config.CACHE_FILE, to_write)


def _rebuild_and_write_cache(
    tz_name: str | None = None,
    extra_tz_names: list[str] | None = None,
) -> dict[str, Any]:
    """Rebuild the full cache, persist to disk, and return the hydrated payload."""
    with storage.FileLock("feeds", shared=True):
        feeds = storage._read_json(config.FEEDS_FILE, [])
    with storage.FileLock("cache"):
        existing = storage._read_json(config.CACHE_FILE, {})
        flags = _extract_builtin_flags(existing)
        cache = _rebuild_cache(
            feeds, tz_name, flags[0], flags[1], flags[2], existing,
            astro_lunar=flags[3], astro_seasons=flags[4],
            extra_tz_names=extra_tz_names,
        )
        _apply_builtin_flags(cache, flags)
        _write_cache_snapshot(cache)
        return cache
