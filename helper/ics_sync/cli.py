"""CLI subcommands, argument parser, and entrypoint for ics_sync."""

from __future__ import annotations

import argparse
import base64
import datetime
import json
import os
import pathlib
import shutil
import subprocess
import sys
import time
from typing import Any

from . import alarms as _alarms_mod, cache as _cache_mod, config, fetcher, holidays, parser, storage, utils

def _parse_tz_list_arg(args: argparse.Namespace) -> list[str]:
    raw = getattr(args, "tz_list", None) or ""
    return [item.strip() for item in str(raw).split(",") if item.strip()]


def _cache_window_stale(cache: dict[str, Any] | None) -> bool:
    """Return True if cache lacks window bounds or has drifted past the 6-month sliding threshold."""
    if not isinstance(cache, dict):
        return True
    ws = utils._parse_date(str(cache.get("window_start", "")))
    we = utils._parse_date(str(cache.get("window_end", "")))
    if ws is None or we is None:
        return True
    today = datetime.date.today()
    # Keep at least 14 days prior and 120 days forward in the cached default window
    return ws > (today - datetime.timedelta(days=14)) or we < (today + datetime.timedelta(days=120))


def _attach_live_runtime_state(
    cache: dict[str, Any],
    tz_name: str | None,
    extra_tzs: list[str],
    *,
    is_custom_window: bool = False,
) -> dict[str, Any]:
    with storage.FileLock("timers", shared=True):
        timers = storage._read_json(config.TIMERS_FILE, [])
    with storage.FileLock("alerts", shared=True):
        fired_alerts_file = storage._read_json(config.FIRED_ALERTS_FILE, {})
    cache["timers"] = timers if isinstance(timers, list) else []
    fired = dict(cache.get("fired_alerts", {}))
    if isinstance(fired_alerts_file, dict):
        fired.update(fired_alerts_file)
    cache["fired_alerts"] = fired
    tz_names = [tz_name] if tz_name else []
    tz_names.extend(extra_tzs)
    cache["tz_offsets"] = utils._collect_tz_offsets(tz_names)
    cache["tz_abbrs"] = utils._collect_tz_abbrs(tz_names)
    cache["local_tz_id"] = utils._get_local_iana_id()
    cache["is_custom_window"] = is_custom_window
    return cache


def cmd_read_cache(args: argparse.Namespace) -> None:
    """Print events_cache.json or expand a custom date window from local files on demand."""
    tz_name = getattr(args, "timezone", None)
    extra_tzs = _parse_tz_list_arg(args)
    raw_ws = getattr(args, "window_start", None)
    raw_we = getattr(args, "window_end", None)

    with storage.FileLock("cache", shared=True):
        existing_cache = storage._read_json(config.CACHE_FILE, None)

    if raw_ws or raw_we:
        w_start = utils._parse_date(raw_ws or "")
        w_end = utils._parse_date(raw_we or "")
        if w_start is None or w_end is None or w_end < w_start or (w_end - w_start).days > 400:
            raise ValueError("Invalid --window-start / --window-end range (expected YYYY-MM-DD, <= 400 days)")
        with storage.FileLock("feeds", shared=True):
            feeds = storage._read_json(config.FEEDS_FILE, [])
        base = existing_cache if isinstance(existing_cache, dict) else {}
        cache = _cache_mod._rebuild_cache(
            feeds,
            tz_name,
            holidays_enabled=bool(base.get("_holidays_enabled", False)),
            holidays_region=str(base.get("_holidays_region", "")),
            astro_enabled=bool(base.get("_astro_enabled", False)),
            existing_cache=base,
            astro_lunar=bool(base.get("_astro_lunar", True)),
            astro_seasons=bool(base.get("_astro_seasons", True)),
            extra_tz_names=extra_tzs,
            range_start=w_start,
            range_end=w_end,
        )
        _attach_live_runtime_state(cache, tz_name, extra_tzs, is_custom_window=True)
        utils._output_json(cache)
        return

    if _cache_window_stale(existing_cache):
        with storage.FileLock("feeds", shared=True):
            feeds = storage._read_json(config.FEEDS_FILE, [])
        base = existing_cache if isinstance(existing_cache, dict) else {}
        h_enabled = bool(base.get("_holidays_enabled", False))
        h_region = str(base.get("_holidays_region", ""))
        a_enabled = bool(base.get("_astro_enabled", False))
        a_lunar = bool(base.get("_astro_lunar", True))
        a_seasons = bool(base.get("_astro_seasons", True))
        cache = _cache_mod._rebuild_cache(
            feeds,
            tz_name,
            holidays_enabled=h_enabled,
            holidays_region=h_region,
            astro_enabled=a_enabled,
            existing_cache=base,
            astro_lunar=a_lunar,
            astro_seasons=a_seasons,
            extra_tz_names=extra_tzs,
        )
        cache["_holidays_enabled"] = h_enabled
        cache["_holidays_region"] = h_region
        cache["_astro_enabled"] = a_enabled
        cache["_astro_lunar"] = a_lunar
        cache["_astro_seasons"] = a_seasons
        with storage.FileLock("cache"):
            storage._atomic_write_json(config.CACHE_FILE, cache)
    else:
        cache = existing_cache

    _attach_live_runtime_state(cache, tz_name, extra_tzs, is_custom_window=False)
    utils._output_json(cache)


def cmd_list_feeds(args: argparse.Namespace) -> None:
    """Print feeds.json merged with sync status metadata to stdout."""
    with storage.FileLock("feeds", shared=True):
        feeds = storage._read_json(config.FEEDS_FILE, [])
    utils._output_json(_cache_mod._merge_feeds_with_status(feeds))


def cmd_sync(args: argparse.Namespace) -> None:
    """Sync ICS feeds and rebuild the cache."""
    feed_id = getattr(args, "feed_id", None)
    due_only = getattr(args, "due_only", False)
    tz_name = getattr(args, "timezone", None)
    extra_tzs = _parse_tz_list_arg(args)
    holidays_enabled = getattr(args, "holidays_enabled", None)
    holidays_region = getattr(args, "holidays_region", None) or ""
    astro_enabled = getattr(args, "astro_enabled", None)
    astro_lunar = getattr(args, "astro_lunar", None)
    astro_seasons = getattr(args, "astro_seasons", None)

    with storage.FileLock("feeds"):
        feeds = storage._read_json(config.FEEDS_FILE, [])
    with storage.FileLock("cache"):
        existing_cache = storage._read_json(config.CACHE_FILE, {})

    feeds_status = existing_cache.get("feeds_status", {})
    now = utils._now_epoch()

    # Determine which feeds to sync
    feeds_to_sync: list[dict[str, Any]] = []
    for feed in feeds:
        if not feed.get("enabled", True):
            continue
        fid = feed.get("id", "")
        if feed_id and fid != feed_id:
            continue
        if due_only:
            auto_min = feed.get("auto_minutes", 0)
            if auto_min <= 0:
                continue
            status = feeds_status.get(fid, {})
            last_sync_epoch = status.get("last_sync_epoch", 0)
            if now - last_sync_epoch < auto_min * 60:
                continue
        feeds_to_sync.append(feed)

    # Sync each feed
    for feed in feeds_to_sync:
        fid = feed.get("id", "")
        url = feed.get("url", "")
        etag = feed.get("etag", "")
        last_modified = feed.get("last_modified", "")

        if not url:
            continue

        dest = config.FEEDS_DIR / f"{fid}.ics"

        def _do_download() -> tuple[bool, str, str, str]:
            return fetcher._download_ics(url, dest, etag, last_modified)

        changed, new_etag, new_lm, error = _do_download()

        # Retry once in --due-only mode on failure
        if error and due_only:
            utils._stderr(f"Sync failed for '{feed.get('name', fid)}', retrying in {config.DUE_RETRY_WAIT}s...")
            time.sleep(config.DUE_RETRY_WAIT)
            changed, new_etag, new_lm, error = _do_download()

        # Update feed metadata
        with storage.FileLock("feeds"):
            feeds = storage._read_json(config.FEEDS_FILE, [])
            for f in feeds:
                if f.get("id") == fid:
                    if new_etag:
                        f["etag"] = new_etag
                    if new_lm:
                        f["last_modified"] = new_lm
                    break
            storage._atomic_write_json(config.FEEDS_FILE, feeds)

        # Count events from this feed's ICS file
        event_count = 0
        if dest.is_file():
            try:
                with open(dest, "r", encoding="utf-8", errors="replace") as fh:
                    raw = parser.parse_ics_file(fh.read())
                    event_count = len(raw)
            except (OSError, IOError):
                pass

        # Update feed status
        if error:
            if dest.is_file():
                # Retain previously cached events while offline
                feeds_status[fid] = {
                    "last_sync": utils._fmt_short_timestamp(),
                    "last_sync_epoch": now,
                    "status": "offline_cached",
                    "count": event_count,
                    "error": error,
                }
            else:
                feeds_status[fid] = {
                    "last_sync": utils._fmt_short_timestamp(),
                    "last_sync_epoch": now,
                    "status": "error",
                    "count": 0,
                    "error": error,
                }
            utils._stderr(f"Warning: Feed '{feed.get('name', fid)}': {error}")
        else:
            feeds_status[fid] = {
                "last_sync": utils._fmt_short_timestamp(),
                "last_sync_epoch": now,
                "status": "ok",
                "count": event_count,
                "error": "",
            }

    # Merge explicit CLI flags with previously persisted cache flags
    h_enabled = holidays_enabled == "1" if holidays_enabled is not None else existing_cache.get("_holidays_enabled", False)
    h_region = holidays_region if holidays_region else existing_cache.get("_holidays_region", "")
    a_enabled = astro_enabled == "1" if astro_enabled is not None else existing_cache.get("_astro_enabled", False)
    a_lunar = astro_lunar == "1" if astro_lunar is not None else existing_cache.get("_astro_lunar", True)
    a_seasons = astro_seasons == "1" if astro_seasons is not None else existing_cache.get("_astro_seasons", True)

    # Re-read feeds (may have been updated with etags)
    with storage.FileLock("feeds"):
        feeds = storage._read_json(config.FEEDS_FILE, [])

    # Rebuild cache
    cache = _cache_mod._rebuild_cache(
        feeds,
        tz_name,
        h_enabled,
        h_region,
        a_enabled,
        existing_cache,
        astro_lunar=a_lunar,
        astro_seasons=a_seasons,
        extra_tz_names=extra_tzs,
    )
    cache["feeds_status"] = feeds_status
    cache["_holidays_enabled"] = h_enabled
    cache["_holidays_region"] = h_region
    cache["_astro_enabled"] = a_enabled
    cache["_astro_lunar"] = a_lunar
    cache["_astro_seasons"] = a_seasons

    with storage.FileLock("cache"):
        storage._atomic_write_json(config.CACHE_FILE, cache)

    utils._output_json(cache)


def cmd_add_feed(args: argparse.Namespace) -> None:
    """Add a new ICS feed to feeds.json."""
    name = str(args.name or "").strip()
    if not name:
        raise ValueError("Feed name cannot be empty.")
    url = utils._validate_feed_source(args.url)
    color = args.color
    auto_minutes = max(0, int(getattr(args, "auto_minutes", 0) or 0))

    # Parse notifications JSON list
    notif_raw = getattr(args, "notifications", None) or "[]"
    try:
        notifications = json.loads(notif_raw)
        if not isinstance(notifications, list):
            notifications = []
    except json.JSONDecodeError:
        notifications = []

    feed_id = utils._hex_id(url)

    with storage.FileLock("feeds"):
        feeds = storage._read_json(config.FEEDS_FILE, [])

        # Check for duplicate
        for f in feeds:
            if f.get("id") == feed_id:
                utils._stderr(f"Feed already exists with ID {feed_id}")
                utils._output_json(_cache_mod._merge_feeds_with_status(feeds))
                return

        feed = {
            "id": feed_id,
            "name": name,
            "url": url,
            "color": color,
            "enabled": True,
            "auto_minutes": auto_minutes,
            "notifications": notifications,
            "etag": "",
            "last_modified": "",
        }
        feeds.append(feed)
        storage._atomic_write_json(config.FEEDS_FILE, feeds)

    utils._output_json(_cache_mod._merge_feeds_with_status(feeds))


def cmd_update_feed(args: argparse.Namespace) -> None:
    """Update an existing feed in feeds.json and refresh cached metadata."""
    feed_id = args.feed_id
    should_rebuild = False

    with storage.FileLock("feeds"):
        feeds = storage._read_json(config.FEEDS_FILE, [])
        found = False
        for feed in feeds:
            if feed.get("id") == feed_id:
                found = True
                if args.name is not None:
                    feed["name"] = args.name
                    should_rebuild = True
                if args.color is not None:
                    feed["color"] = args.color
                    should_rebuild = True
                if args.auto_minutes is not None:
                    feed["auto_minutes"] = max(0, int(args.auto_minutes))
                if args.enabled is not None:
                    feed["enabled"] = args.enabled == "1"
                    should_rebuild = True
                if args.notifications is not None:
                    try:
                        parsed_notifs = json.loads(args.notifications)
                        if isinstance(parsed_notifs, list):
                            feed["notifications"] = [int(x) for x in parsed_notifs]
                            should_rebuild = True
                    except (json.JSONDecodeError, TypeError, ValueError):
                        pass
                break

        if not found:
            utils._stderr(f"Feed '{feed_id}' not found.")
            utils._output_json(_cache_mod._merge_feeds_with_status(feeds))
            return

        storage._atomic_write_json(config.FEEDS_FILE, feeds)

    if should_rebuild and config.CACHE_FILE.is_file():
        _cache_mod._rebuild_and_write_cache()

    utils._output_json(_cache_mod._merge_feeds_with_status(feeds))


def cmd_remove_feed(args: argparse.Namespace) -> None:
    """Remove a feed from feeds.json and delete its cached ICS file."""
    feed_id = args.feed_id

    with storage.FileLock("feeds"):
        feeds = storage._read_json(config.FEEDS_FILE, [])
        feeds = [f for f in feeds if f.get("id") != feed_id]
        storage._atomic_write_json(config.FEEDS_FILE, feeds)

    # Delete cached .ics file
    ics_path = config.FEEDS_DIR / f"{feed_id}.ics"
    try:
        ics_path.unlink(missing_ok=True)
    except OSError:
        pass

    # Remove events from cache
    with storage.FileLock("cache"):
        cache = storage._read_json(config.CACHE_FILE, {})
        if "events" in cache:
            cache["events"] = [e for e in cache["events"] if e.get("feed_id") != feed_id]
        if "feeds_status" in cache:
            cache["feeds_status"].pop(feed_id, None)
        storage._atomic_write_json(config.CACHE_FILE, cache)

    utils._output_json(_cache_mod._merge_feeds_with_status(feeds, cache))


def cmd_add_event(args: argparse.Namespace) -> None:
    """Add a local event or alarm (--target local|alarms, supports --b64 JSON or CLI flags)."""
    payload: dict[str, Any] = {}
    if getattr(args, "b64", None):
        raw_payload = utils._decode_b64_json(args.b64)
        if not isinstance(raw_payload, dict):
            raise ValueError("--b64 payload must be a JSON object")
        payload = raw_payload

    target = getattr(args, "target", "local") or "local"
    if payload.get("target") == "alarms":
        target = "alarms"

    if target == "alarms":
        uid = f"alarm-{utils._random_hex_id(12)}@io.github.arbiter1617.lightcalendar"
    else:
        uid = f"local:{utils._random_hex_id()}"

    if payload:
        title = str(payload.get("title", payload.get("summary", "")) or "").strip()
        if not title:
            title = "Alarm" if target == "alarms" else "Untitled Event"
        color = str(payload.get("color", "#1565c0") or "#1565c0")
        date_val = str(payload.get("date", "") or "")
        if not date_val:
            raise ValueError("Missing required 'date' field")
        repeat_freq = str(payload.get("repeat_freq", payload.get("rrule_freq", "")) or "")
        repeats = bool(payload.get("repeats")) or bool(repeat_freq)
        all_day = bool(payload.get("all_day", payload.get("is_all_day", False)))
        start = str(payload.get("start", payload.get("start_time", payload.get("raw_start", "00:00"))) or "00:00")
        end = str(payload.get("end", payload.get("end_time", payload.get("raw_end", "00:00"))) or "00:00")
        join_link = str(payload.get("join_link", "") or "")
        location = str(payload.get("location", "") or "")
        description = str(payload.get("description", "") or "")
        attachments = parser._normalize_attachments(payload.get("attachments", []))
        notifs_raw = payload.get("notifications", [])
        notifications = [int(x) for x in notifs_raw] if isinstance(notifs_raw, list) else []
    else:
        if not args.title or not args.color or not args.date:
            raise ValueError("--title, --color, and --date are required when --b64 is not used")
        title = args.title
        color = args.color
        date_val = args.date
        repeats = args.repeats == "1"
        repeat_freq = getattr(args, "repeat_freq", "") or ""
        all_day = args.all_day == "1"
        start = getattr(args, "start", "00:00") or "00:00"
        end = getattr(args, "end", "00:00") or "00:00"
        join_link = getattr(args, "join_link", "") or ""
        location = getattr(args, "location", "") or ""
        description = getattr(args, "description", "") or ""
        attachments = parser._normalize_attachments(storage._parse_json_list(getattr(args, "attachments", None) or "[]"))
        notifications = storage._parse_json_list(getattr(args, "notifications", None) or "[]")

    event = {
        "uid": uid,
        "title": title,
        "color": color,
        "date": date_val,
        "repeats": repeats,
        "repeat_freq": repeat_freq.upper() if repeat_freq else "",
        "all_day": all_day,
        "is_all_day": all_day,
        "start": start,
        "raw_start": start,
        "end": end,
        "raw_end": end,
        "join_link": join_link,
        "location": location,
        "description": description,
        "attachments": attachments,
        "notifications": notifications,
        "exdates": [],
    }

    if target == "alarms":
        with storage.FileLock("alarms"):
            existing = _alarms_mod._load_alarm_events()
            existing.append(event)
            _alarms_mod._write_alarms_ics(existing)
    else:
        with storage.FileLock("local_events"):
            local_events = storage._read_json(config.LOCAL_EVENTS_FILE, [])
            local_events.append(event)
            storage._atomic_write_json(config.LOCAL_EVENTS_FILE, local_events)

    tz_name = getattr(args, "timezone", None)
    _cache_mod._rebuild_and_write_cache(tz_name)

    with storage.FileLock("cache", shared=True):
        cache = storage._read_json(config.CACHE_FILE, {})
    utils._output_json(cache)


def cmd_edit_event(args: argparse.Namespace) -> None:
    """Edit an existing local event or alarm (--target local|alarms, supports --b64 JSON or CLI flags)."""
    payload: dict[str, Any] = {}
    if getattr(args, "b64", None):
        raw_payload = utils._decode_b64_json(args.b64)
        if not isinstance(raw_payload, dict):
            raise ValueError("--b64 payload must be a JSON object")
        payload = raw_payload

    master_uid = args.uid or str(payload.get("master_uid") or payload.get("uid") or "")
    if not master_uid:
        raise ValueError("--uid (or 'uid' inside --b64) is required")

    target = getattr(args, "target", "local") or "local"
    if payload.get("target") == "alarms":
        target = "alarms"

    def _apply_fields(ev: dict) -> None:
        if payload:
            if "title" in payload or "summary" in payload:
                t = str(payload.get("title", payload.get("summary", "")) or "").strip()
                if t:
                    ev["title"] = t
            if "color" in payload and payload["color"] is not None:
                ev["color"] = str(payload["color"])
            if "date" in payload and payload["date"]:
                ev["date"] = str(payload["date"])
            if "rrule_freq" in payload or "repeat_freq" in payload or "repeats" in payload:
                rf = str(payload.get("repeat_freq", payload.get("rrule_freq", "")) or "")
                rep = bool(payload.get("repeats")) if "repeats" in payload else bool(rf)
                ev["repeats"] = rep
                ev["repeat_freq"] = rf.upper() if rep and rf else ""
            if "all_day" in payload or "is_all_day" in payload:
                ad = bool(payload.get("all_day", payload.get("is_all_day", False)))
                ev["all_day"] = ad
                ev["is_all_day"] = ad
            if "start" in payload or "start_time" in payload or "raw_start" in payload:
                st = str(payload.get("start", payload.get("start_time", payload.get("raw_start", "00:00"))) or "00:00")
                ev["start"] = st
                ev["raw_start"] = st
            if "end" in payload or "end_time" in payload or "raw_end" in payload:
                et = str(payload.get("end", payload.get("end_time", payload.get("raw_end", "00:00"))) or "00:00")
                ev["end"] = et
                ev["raw_end"] = et
            if "join_link" in payload and payload["join_link"] is not None:
                ev["join_link"] = str(payload["join_link"])
            if "location" in payload and payload["location"] is not None:
                ev["location"] = str(payload["location"])
            if "description" in payload and payload["description"] is not None:
                ev["description"] = str(payload["description"])
            if "attachments" in payload and payload["attachments"] is not None:
                ev["attachments"] = parser._normalize_attachments(payload["attachments"])
            if "notifications" in payload and payload["notifications"] is not None:
                ev["notifications"] = [int(x) for x in payload["notifications"]]
        else:
            if args.title is not None:       ev["title"] = args.title
            if args.color is not None:       ev["color"] = args.color
            if args.date is not None:        ev["date"] = args.date
            if args.repeats is not None:     ev["repeats"] = args.repeats == "1"
            if args.repeat_freq is not None: ev["repeat_freq"] = args.repeat_freq
            if args.all_day is not None:
                ev["all_day"] = args.all_day == "1"
                ev["is_all_day"] = args.all_day == "1"
            if args.start is not None:
                ev["start"] = args.start
                ev["raw_start"] = args.start
            if args.end is not None:
                ev["end"] = args.end
                ev["raw_end"] = args.end
            if args.join_link is not None:   ev["join_link"] = args.join_link
            if args.location is not None:    ev["location"] = args.location
            if args.description is not None: ev["description"] = args.description
            if args.attachments is not None:
                ev["attachments"] = parser._normalize_attachments(storage._parse_json_list(args.attachments))
            if args.notifications is not None:
                ev["notifications"] = storage._parse_json_list(args.notifications)

    if target == "alarms":
        with storage.FileLock("alarms"):
            alarms = _alarms_mod._load_alarm_events()
            found = any(utils._matches_uid(ev, master_uid) for ev in alarms)
            if not found:
                utils._stderr(f"Alarm '{master_uid}' not found.")
                utils._output_json({})
                return
            for ev in alarms:
                if utils._matches_uid(ev, master_uid):
                    _apply_fields(ev)
                    break
            _alarms_mod._write_alarms_ics(alarms)
    else:
        with storage.FileLock("local_events"):
            local_events = storage._read_json(config.LOCAL_EVENTS_FILE, [])
            found = any(utils._matches_uid(ev, master_uid) for ev in local_events)
            if not found:
                utils._stderr(f"Event '{master_uid}' not found.")
                utils._output_json({})
                return
            for ev in local_events:
                if utils._matches_uid(ev, master_uid):
                    _apply_fields(ev)
                    break
            storage._atomic_write_json(config.LOCAL_EVENTS_FILE, local_events)

    tz_name = getattr(args, "timezone", None)
    _cache_mod._rebuild_and_write_cache(tz_name)
    with storage.FileLock("cache", shared=True):
        cache = storage._read_json(config.CACHE_FILE, {})
    utils._output_json(cache)


def cmd_delete_event(args: argparse.Namespace) -> None:
    """Delete a local event or alarm (--target local|alarms), optionally just one occurrence."""
    if getattr(args, "uid_b64", None):
        master_uid = utils._decode_b64_str(args.uid_b64)
    else:
        master_uid = args.uid or ""
    if not master_uid:
        raise ValueError("--uid or --uid-b64 is required")

    occurrence_date = getattr(args, "occurrence_date", None)
    target = getattr(args, "target", "local") or "local"

    if target == "alarms":
        with storage.FileLock("alarms"):
            alarms = _alarms_mod._load_alarm_events()
            if occurrence_date:
                for ev in alarms:
                    if utils._matches_uid(ev, master_uid):
                        exdates = ev.get("exdates", [])
                        if occurrence_date not in exdates:
                            exdates.append(occurrence_date)
                        ev["exdates"] = exdates
                        break
            else:
                alarms = [ev for ev in alarms if not utils._matches_uid(ev, master_uid)]
            _alarms_mod._write_alarms_ics(alarms)
    else:
        with storage.FileLock("local_events"):
            local_events = storage._read_json(config.LOCAL_EVENTS_FILE, [])
            if occurrence_date:
                for ev in local_events:
                    if utils._matches_uid(ev, master_uid):
                        exdates = ev.get("exdates", [])
                        if occurrence_date not in exdates:
                            exdates.append(occurrence_date)
                        ev["exdates"] = exdates
                        break
            else:
                local_events = [ev for ev in local_events if not utils._matches_uid(ev, master_uid)]
            storage._atomic_write_json(config.LOCAL_EVENTS_FILE, local_events)

    tz_name = getattr(args, "timezone", None)
    _cache_mod._rebuild_and_write_cache(tz_name)
    with storage.FileLock("cache", shared=True):
        cache = storage._read_json(config.CACHE_FILE, {})
    utils._output_json(cache)


def _send_desktop_notification(
    title: str,
    body: str,
    *,
    icon: str = "office-calendar",
    urgency: str = "normal",
) -> None:
    """Send a sanitized desktop notification via notify-send without using a shell."""
    safe_title = utils._sanitize_notify(title)
    safe_body = utils._sanitize_notify(body)
    notify_bin = shutil.which("notify-send") or "/usr/bin/notify-send"
    cmd = [
        notify_bin,
        "-a", "Light Calendar",
        "-i", icon,
    ]
    if urgency in ("low", "normal", "critical"):
        cmd.extend(["-u", urgency])
    cmd.extend(["--", safe_title, safe_body])
    try:
        subprocess.run(
            cmd,
            shell=False,
            check=False,
            timeout=10,
            capture_output=True,
        )
    except (FileNotFoundError, OSError, subprocess.TimeoutExpired) as e:
        utils._stderr(f"notify-send failed: {e}")


def cmd_mark_alert_fired(args: argparse.Namespace) -> None:
    """Record a fired alert (deduplicated) and invoke notify-send."""
    if getattr(args, "alert_key_b64", None):
        alert_key = utils._decode_b64_str(args.alert_key_b64)
    else:
        alert_key = args.alert_key or ""
    if not alert_key:
        raise ValueError("--alert-key or --alert-key-b64 is required")

    uid = utils._decode_b64_str(args.uid_b64) if getattr(args, "uid_b64", None) else ""
    if getattr(args, "title_b64", None):
        title = utils._decode_b64_str(args.title_b64)
        body = utils._decode_b64_str(args.body_b64) if getattr(args, "body_b64", None) else ""
    elif getattr(args, "title", None) is not None and getattr(args, "body", None) is not None:
        title = args.title
        body = args.body
    else:
        summary = utils._decode_b64_str(args.summary_b64) if getattr(args, "summary_b64", None) else "Event"
        mins = getattr(args, "minutes", 0)
        mins = 0 if mins is None else int(mins)
        title = summary
        if mins == 0:
            body = "Starting now"
        elif mins == 1:
            body = "In 1 minute"
        else:
            body = f"In {mins} minutes"

    also_keys: list[str] = []
    if getattr(args, "also_keys_b64", None):
        raw_extra = utils._decode_b64_json(args.also_keys_b64)
        if isinstance(raw_extra, list):
            also_keys = [str(k) for k in raw_extra if k]

    now_ts = utils._now_epoch()
    with storage.FileLock("alerts"):
        fired_file = storage._read_json(config.FIRED_ALERTS_FILE, {})
        if not isinstance(fired_file, dict):
            fired_file = {}
        if alert_key in fired_file:
            utils._output_json({
                "action": "alert-fired",
                "status": "already_fired",
                "alert_key": alert_key,
                "uid": uid,
            })
            return
        fired_file[alert_key] = now_ts
        for extra_k in also_keys:
            fired_file.setdefault(extra_k, now_ts)
        storage._atomic_write_json(config.FIRED_ALERTS_FILE, fired_file)

    with storage.FileLock("cache"):
        cache = storage._read_json(config.CACHE_FILE, {})
        fired = cache.get("fired_alerts", {})
        fired[alert_key] = now_ts
        for extra_k in also_keys:
            fired.setdefault(extra_k, now_ts)
        cache["fired_alerts"] = fired
        storage._atomic_write_json(config.CACHE_FILE, cache)

    _send_desktop_notification(title, body, icon="office-calendar", urgency="normal")

    utils._output_json({
        "action": "alert-fired",
        "status": "fired",
        "alert_key": alert_key,
        "uid": uid,
        "fired_alerts": cache.get("fired_alerts", {}),
    })


def cmd_list_timezones(args: argparse.Namespace) -> None:
    """List available timezones."""
    utils._output_json(holidays._list_timezones())


def cmd_save_timers(args: argparse.Namespace) -> None:
    """Persist the timers array atomically via base64-encoded JSON payload."""
    try:
        payload = json.loads(base64.b64decode(args.payload_b64).decode("utf-8"))
    except Exception as e:
        utils._stderr(f"save-timers: bad payload: {e}")
        sys.exit(1)
    if not isinstance(payload, list):
        utils._stderr("save-timers: payload must be a JSON list")
        sys.exit(1)
    with storage.FileLock("timers"):
        storage._atomic_write_json(config.TIMERS_FILE, payload)
    utils._output_json({"action": "timers-saved", "count": len(payload)})


def cmd_claim_timer_alert(args: argparse.Namespace) -> None:
    """
    Fire a timer-completion desktop notification with multi-monitor deduplication.

    --tid must match ^[0-9a-f]{16}$ (validated before any shell use).
    The timer label is read from timers.json (never from CLI args) so it
    cannot be used for shell injection.
    """
    tid = args.tid
    if not config._TIMER_ID_RE.match(tid):
        utils._stderr(f"claim-timer-alert: invalid --tid '{tid}' (must be 16 hex chars)")
        sys.exit(1)

    with storage.FileLock("alerts"):
        # Read fired alerts
        fired = storage._read_json(config.FIRED_ALERTS_FILE, {})
        if not isinstance(fired, dict):
            fired = {}
        alert_key = f"timer:{tid}"
        if alert_key in fired:
            # Already claimed by another monitor instance
            utils._output_json({"action": "timer-alert-claimed", "status": "already_fired", "tid": tid})
            return

        # Read timers to get the label (acquire timers lock inside or read directly)
        with storage.FileLock("timers"):
            timers: list[dict[str, Any]] = storage._read_json(config.TIMERS_FILE, [])
            if not isinstance(timers, list):
                timers = []
            label = ""
            for t in timers:
                if t.get("id") == tid:
                    label = t.get("label", "")
                    break

            # Remove the finished timer
            timers = [t for t in timers if t.get("id") != tid]
            storage._atomic_write_json(config.TIMERS_FILE, timers)

        # Record as fired
        fired[alert_key] = utils._now_epoch()
        storage._atomic_write_json(config.FIRED_ALERTS_FILE, fired)

    # Pass raw label so _send_desktop_notification sanitizes markup once
    display_label = label or "Timer"
    _send_desktop_notification(
        f"Timer Finished: {display_label}",
        "Your countdown timer has ended.",
        icon="chronometer",
        urgency="critical",
    )

    utils._output_json({"action": "timer-alert-claimed", "status": "fired", "tid": tid, "label": label})


def cmd_notify_pomodoro(args: argparse.Namespace) -> None:
    """Fire a desktop notification when a Pomodoro focus or break phase finishes."""
    phase = args.phase
    next_phase = args.next_phase
    completed = max(0, int(args.completed))
    auto_started = args.auto_started == "1"

    next_label = {
        "focus": "Focus session",
        "short_break": "Short break",
        "long_break": "Long break",
    }[next_phase]

    if phase == "focus":
        title = f"Focus Session #{completed} Complete" if completed > 0 else "Focus Session Complete"
        body = f"{next_label} started." if auto_started else f"Time for your {next_label.lower()}."
    elif phase == "short_break":
        title = "Short Break Complete"
        body = f"{next_label} started." if auto_started else "Ready to start your next focus session."
    else:
        title = "Long Break Complete"
        body = f"{next_label} started." if auto_started else "Ready to begin a new focus cycle."

    _send_desktop_notification(title, body, icon="view-calendar-time-spent", urgency="critical")
    utils._output_json({
        "action": "pomodoro-notified",
        "phase": phase,
        "next_phase": next_phase,
        "completed": completed,
        "auto_started": auto_started,
    })


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="ics_sync",
        description="CLI back-end for Light Calendar (KDE Plasma 6)",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    # read-cache
    p_rc = sub.add_parser("read-cache", help="Print the events cache.")
    p_rc.add_argument("--timezone", "--tz", dest="timezone", type=str, default=None)
    p_rc.add_argument("--tz-list", dest="tz_list", type=str, default=None)
    p_rc.add_argument("--window-start", dest="window_start", type=str, default=None)
    p_rc.add_argument("--window-end", dest="window_end", type=str, default=None)

    # list-feeds
    p_lf = sub.add_parser("list-feeds", help="Print feeds.json.")
    p_lf.add_argument("--json", action="store_true", default=False)

    # sync
    p_sync = sub.add_parser("sync", help="Sync ICS feeds and rebuild cache.")
    p_sync.add_argument("--feed-id", "--feed", dest="feed_id", type=str, default=None)
    p_sync.add_argument("--due-only", action="store_true", default=False)
    p_sync.add_argument("--timezone", "--tz", dest="timezone", type=str, default=None)
    p_sync.add_argument("--tz-list", dest="tz_list", type=str, default=None)
    p_sync.add_argument("--holidays-enabled", type=str, default=None, choices=["0", "1"])
    p_sync.add_argument("--holidays-region", type=str, default=None)
    p_sync.add_argument("--astro-enabled", type=str, default=None, choices=["0", "1"])
    p_sync.add_argument("--astro-lunar", type=str, default=None, choices=["0", "1"])
    p_sync.add_argument("--astro-seasons", type=str, default=None, choices=["0", "1"])

    # add-feed
    p_af = sub.add_parser("add-feed", help="Add a new ICS feed.")
    p_af.add_argument("--name", type=str, required=True)
    p_af.add_argument("--url", type=str, required=True)
    p_af.add_argument("--color", type=str, required=True)
    p_af.add_argument("--auto-minutes", type=int, default=0)
    p_af.add_argument("--notifications", type=str, default="[]")

    # update-feed
    p_uf = sub.add_parser("update-feed", help="Update an existing feed.")
    p_uf.add_argument("--feed-id", type=str, required=True)
    p_uf.add_argument("--name", type=str, default=None)
    p_uf.add_argument("--color", type=str, default=None)
    p_uf.add_argument("--auto-minutes", type=int, default=None)
    p_uf.add_argument("--notifications", type=str, default=None)
    p_uf.add_argument("--enabled", type=str, default=None, choices=["0", "1"])

    # remove-feed
    p_rf = sub.add_parser("remove-feed", help="Remove a feed.")
    p_rf.add_argument("--feed-id", type=str, required=True)

    # add-event
    p_ae = sub.add_parser("add-event", help="Add a local event or alarm.")
    p_ae.add_argument("--b64", type=str, default=None)
    p_ae.add_argument("--title", type=str, default=None)
    p_ae.add_argument("--color", type=str, default=None)
    p_ae.add_argument("--date", type=str, default=None)
    p_ae.add_argument("--repeats", type=str, default="0", choices=["0", "1"])
    p_ae.add_argument("--repeat-freq", type=str, default="")
    p_ae.add_argument("--all-day", type=str, default="0", choices=["0", "1"])
    p_ae.add_argument("--start", type=str, default="00:00")
    p_ae.add_argument("--end", type=str, default="00:00")
    p_ae.add_argument("--join-link", type=str, default="")
    p_ae.add_argument("--location", type=str, default="")
    p_ae.add_argument("--description", type=str, default="")
    p_ae.add_argument("--attachments", type=str, default="[]")
    p_ae.add_argument("--notifications", type=str, default="[]")
    p_ae.add_argument("--target", type=str, default="local", choices=["local", "alarms"])
    p_ae.add_argument("--timezone", "--tz", dest="timezone", type=str, default=None)

    # edit-event
    p_ee = sub.add_parser("edit-event", help="Edit a local event or alarm.")
    p_ee.add_argument("--b64", type=str, default=None)
    p_ee.add_argument("--uid", type=str, default=None)
    p_ee.add_argument("--title", type=str, default=None)
    p_ee.add_argument("--color", type=str, default=None)
    p_ee.add_argument("--date", type=str, default=None)
    p_ee.add_argument("--repeats", type=str, default=None, choices=["0", "1"])
    p_ee.add_argument("--repeat-freq", type=str, default=None)
    p_ee.add_argument("--all-day", type=str, default=None, choices=["0", "1"])
    p_ee.add_argument("--start", type=str, default=None)
    p_ee.add_argument("--end", type=str, default=None)
    p_ee.add_argument("--join-link", type=str, default=None)
    p_ee.add_argument("--location", type=str, default=None)
    p_ee.add_argument("--description", type=str, default=None)
    p_ee.add_argument("--attachments", type=str, default=None)
    p_ee.add_argument("--notifications", type=str, default=None)
    p_ee.add_argument("--target", type=str, default="local", choices=["local", "alarms"])
    p_ee.add_argument("--timezone", "--tz", dest="timezone", type=str, default=None)

    # delete-event
    p_de = sub.add_parser("delete-event", help="Delete a local event or alarm.")
    p_de.add_argument("--uid", type=str, default=None)
    p_de.add_argument("--uid-b64", type=str, default=None)
    p_de.add_argument("--occurrence-date", "--occurrence", dest="occurrence_date", type=str, default=None)
    p_de.add_argument("--target", type=str, default="local", choices=["local", "alarms"])
    p_de.add_argument("--timezone", "--tz", dest="timezone", type=str, default=None)

    # mark-alert-fired
    p_maf = sub.add_parser("mark-alert-fired", help="Record a fired alert notification.")
    p_maf.add_argument("--alert-key", type=str, default=None)
    p_maf.add_argument("--alert-key-b64", type=str, default=None)
    p_maf.add_argument("--also-keys-b64", type=str, default=None)
    p_maf.add_argument("--title", type=str, default=None)
    p_maf.add_argument("--title-b64", type=str, default=None)
    p_maf.add_argument("--body", type=str, default=None)
    p_maf.add_argument("--body-b64", type=str, default=None)
    p_maf.add_argument("--uid-b64", type=str, default=None)
    p_maf.add_argument("--summary-b64", type=str, default=None)
    p_maf.add_argument("--minutes", type=int, default=0)

    # list-timezones
    p_lt = sub.add_parser("list-timezones", help="List available timezones.")
    p_lt.add_argument("--json", action="store_true", default=False)

    # save-timers
    p_st = sub.add_parser("save-timers", help="Persist the timers list atomically.")
    p_st.add_argument("--payload-b64", type=str, required=True,
                      help="Base64-encoded JSON array of timer objects.")

    # claim-timer-alert
    p_cta = sub.add_parser("claim-timer-alert", help="Fire a timer completion notification (deduplicated).")
    p_cta.add_argument("--tid", type=str, required=True,
                       help="16-character lowercase hex timer ID.")

    # notify-pomodoro
    p_np = sub.add_parser("notify-pomodoro", help="Fire a Pomodoro phase completion notification.")
    p_np.add_argument("--phase", type=str, required=True, choices=["focus", "short_break", "long_break"])
    p_np.add_argument("--next-phase", type=str, required=True, choices=["focus", "short_break", "long_break"])
    p_np.add_argument("--completed", type=int, default=0)
    p_np.add_argument("--auto-started", type=str, default="0", choices=["0", "1"])

    return parser


# Main dispatch

_DISPATCH: dict[str, Any] = {
    "read-cache": cmd_read_cache,
    "list-feeds": cmd_list_feeds,
    "sync": cmd_sync,
    "add-feed": cmd_add_feed,
    "update-feed": cmd_update_feed,
    "remove-feed": cmd_remove_feed,
    "add-event": cmd_add_event,
    "edit-event": cmd_edit_event,
    "delete-event": cmd_delete_event,
    "mark-alert-fired": cmd_mark_alert_fired,
    "list-timezones": cmd_list_timezones,
    "save-timers": cmd_save_timers,
    "claim-timer-alert": cmd_claim_timer_alert,
    "notify-pomodoro": cmd_notify_pomodoro,
}


def main() -> None:
    parser = build_parser()
    args = parser.parse_args()
    storage._ensure_dirs()
    handler = _DISPATCH.get(args.command)
    if handler is None:
        parser.print_help(sys.stderr)
        sys.exit(1)
    try:
        handler(args)
    except BrokenPipeError:
        # stdout closed prematurely: exit silently
        devnull = os.open(os.devnull, os.O_WRONLY)
        os.dup2(devnull, sys.stdout.fileno())
        sys.exit(0)
    except Exception as exc:
        utils._stderr(f"Error: {exc}")
        sys.exit(1)
    sys.exit(0)

