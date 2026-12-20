"""CLI handlers for ICS feed subscription CRUD, sync, and cache reading."""

from __future__ import annotations

import argparse
import datetime
import json
import pathlib
import time
from typing import Any

from . import cache as _cache_mod, config, fetcher, holidays, parser, storage, utils


def _cache_window_stale(cache: dict[str, Any] | None) -> bool:
    """Return True if cache lacks window bounds or has drifted past the 6-month sliding threshold."""
    if not isinstance(cache, dict):
        return True
    ws = utils._parse_date(str(cache.get("window_start", "")))
    we = utils._parse_date(str(cache.get("window_end", "")))
    if ws is None or we is None:
        return True
    today = datetime.date.today()
    return ws > (today - datetime.timedelta(days=14)) or we < (today + datetime.timedelta(days=120))


def cmd_read_cache(args: argparse.Namespace) -> None:
    """Print events_cache.json or expand a custom date window from local files on demand."""
    tz_name = getattr(args, "timezone", None)
    extra_tzs = utils._parse_tz_list_arg(args)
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
        flags = _cache_mod._extract_builtin_flags(base)
        cache = _cache_mod._rebuild_cache(
            feeds,
            tz_name,
            astro_enabled=flags[0],
            existing_cache=base,
            astro_lunar=flags[1],
            astro_seasons=flags[2],
            extra_tz_names=extra_tzs,
            range_start=w_start,
            range_end=w_end,
        )
        cache["action"] = "cache-read"
        utils._output_json(cache)
        return

    if _cache_window_stale(existing_cache):
        cache = _cache_mod._rebuild_and_write_cache(tz_name, extra_tzs)
    else:
        cache = _cache_mod._attach_live_runtime_state(
            dict(existing_cache), tz_name, extra_tzs, is_custom_window=False
        )
    cache["action"] = "cache-read"
    utils._output_json(cache)


def cmd_list_feeds(args: argparse.Namespace) -> None:
    """Print feeds.json merged with sync status metadata to stdout."""
    with storage.FileLock("feeds", shared=True):
        feeds = storage._read_json(config.FEEDS_FILE, [])
    utils._output_json(_cache_mod._merge_feeds_with_status(feeds))


def _sync_single_feed(
    feed: dict[str, Any],
    now: int,
    *,
    due_only: bool = False,
) -> tuple[str, str, str, dict[str, Any]]:
    """Fetch/copy one ICS feed and return (feed_id, new_etag, new_last_modified, status_entry)."""
    fid = feed.get("id", "")
    url = feed.get("url", "")
    etag = feed.get("etag", "")
    last_modified = feed.get("last_modified", "")
    dest = config.FEEDS_DIR / f"{fid}.ics"

    _, new_etag, new_lm, error = fetcher._download_ics(url, dest, etag, last_modified)
    if error and due_only:
        utils._stderr(f"Sync failed for '{feed.get('name', fid)}', retrying in {config.DUE_RETRY_WAIT}s...")
        time.sleep(config.DUE_RETRY_WAIT)
        _, new_etag, new_lm, error = fetcher._download_ics(url, dest, etag, last_modified)

    event_count = 0
    if dest.is_file():
        try:
            with open(dest, "r", encoding="utf-8", errors="replace") as fh:
                event_count = len(parser.parse_ics_file(fh.read()))
        except (OSError, IOError):
            pass

    if error:
        status_entry = {
            "last_sync": utils._fmt_short_timestamp(),
            "last_sync_epoch": now,
            "status": "offline_cached" if dest.is_file() else "error",
            "count": event_count if dest.is_file() else 0,
            "error": error,
        }
        utils._stderr(f"Warning: Feed '{feed.get('name', fid)}': {error}")
    else:
        status_entry = {
            "last_sync": utils._fmt_short_timestamp(),
            "last_sync_epoch": now,
            "status": "ok",
            "count": event_count,
            "error": "",
        }
    return fid, new_etag, new_lm, status_entry


def _parse_bool_flag_opt(raw: str | None) -> bool | None:
    if raw is None:
        return None
    return raw == "1"


def _sync_and_rebuild(
    *,
    feed_id: str | None = None,
    due_only: bool = False,
    tz_name: str | None = None,
    extra_tzs: list[str] | None = None,
    astro_enabled: bool | None = None,
    astro_lunar: bool | None = None,
    astro_seasons: bool | None = None,
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Sync matching feeds, update ETags/status, rebuild compact cache, and return (feeds, cache)."""
    with storage.FileLock("feeds", shared=True):
        feeds = storage._read_json(config.FEEDS_FILE, [])
    with storage.FileLock("cache", shared=True):
        existing_cache = storage._read_json(config.CACHE_FILE, {})

    feeds_status = dict(existing_cache.get("feeds_status", {})) if isinstance(existing_cache, dict) else {}
    now = utils._now_epoch()

    feeds_to_sync: list[dict[str, Any]] = []
    for feed in feeds:
        if not feed.get("enabled", True):
            continue
        fid = feed.get("id", "")
        if feed_id and fid != feed_id:
            continue
        if not feed.get("url"):
            continue
        if due_only:
            auto_min = feed.get("auto_minutes", 0)
            if auto_min <= 0:
                continue
            last_sync_epoch = feeds_status.get(fid, {}).get("last_sync_epoch", 0)
            if now - last_sync_epoch < auto_min * 60:
                continue
        feeds_to_sync.append(feed)

    etag_updates: dict[str, tuple[str, str]] = {}
    for feed in feeds_to_sync:
        fid, new_etag, new_lm, status_entry = _sync_single_feed(feed, now, due_only=due_only)
        feeds_status[fid] = status_entry
        if new_etag or new_lm:
            etag_updates[fid] = (new_etag, new_lm)

    with storage.FileLock("feeds"):
        feeds = storage._read_json(config.FEEDS_FILE, [])
        if etag_updates:
            for f in feeds:
                upd = etag_updates.get(f.get("id", ""))
                if upd:
                    if upd[0]:
                        f["etag"] = upd[0]
                    if upd[1]:
                        f["last_modified"] = upd[1]
            storage._atomic_write_json(config.FEEDS_FILE, feeds)

    with storage.FileLock("cache"):
        latest_existing = storage._read_json(config.CACHE_FILE, {})
        if not isinstance(latest_existing, dict):
            latest_existing = {}
        flags = _cache_mod._extract_builtin_flags(
            latest_existing,
            astro_enabled=astro_enabled,
            astro_lunar=astro_lunar,
            astro_seasons=astro_seasons,
        )
        merged_status = dict(latest_existing.get("feeds_status", {}))
        merged_status.update(feeds_status)
        latest_existing["feeds_status"] = merged_status

        cache = _cache_mod._rebuild_cache(
            feeds,
            tz_name,
            flags[0],
            latest_existing,
            astro_lunar=flags[1],
            astro_seasons=flags[2],
            extra_tz_names=extra_tzs,
        )
        cache["feeds_status"] = merged_status
        _cache_mod._apply_builtin_flags(cache, flags)
        _cache_mod._write_cache_snapshot(cache)

    return feeds, cache


def cmd_sync(args: argparse.Namespace) -> None:
    """Sync ICS feeds and rebuild the cache."""
    _, cache = _sync_and_rebuild(
        feed_id=getattr(args, "feed_id", None),
        due_only=getattr(args, "due_only", False),
        tz_name=getattr(args, "timezone", None),
        extra_tzs=utils._parse_tz_list_arg(args),
        astro_enabled=_parse_bool_flag_opt(getattr(args, "astro_enabled", None)),
        astro_lunar=_parse_bool_flag_opt(getattr(args, "astro_lunar", None)),
        astro_seasons=_parse_bool_flag_opt(getattr(args, "astro_seasons", None)),
    )
    cache["action"] = "synced"
    utils._output_json(cache)


def _insert_feed_entry(
    name: str,
    url: str,
    color: str,
    auto_minutes: int,
    notifications: list[int],
    *,
    do_sync: bool = False,
) -> None:
    """Persist a new feed in feeds.json, sync if requested, and print the updated feed list."""
    feed_id = utils._hex_id(url)
    if url.startswith("/"):
        _, copy_err = fetcher._copy_local_ics(pathlib.Path(url), config.FEEDS_DIR / f"{feed_id}.ics")
        if copy_err:
            raise ValueError(copy_err)

    with storage.FileLock("feeds"):
        feeds = storage._read_json(config.FEEDS_FILE, [])
        if any(f.get("id") == feed_id for f in feeds):
            utils._stderr(f"Feed already exists with ID {feed_id}")
        else:
            feeds.append({
                "id": feed_id,
                "name": name,
                "url": url,
                "color": color,
                "enabled": True,
                "auto_minutes": auto_minutes,
                "notifications": notifications,
                "etag": "",
                "last_modified": "",
            })
            storage._atomic_write_json(config.FEEDS_FILE, feeds)

    if do_sync:
        synced_feeds, synced_cache = _sync_and_rebuild(feed_id=feed_id)
        utils._output_json({
            "action": "feed-added",
            "feed_id": feed_id,
            "feeds": _cache_mod._merge_feeds_with_status(synced_feeds, synced_cache),
        })
        return

    utils._output_json(_cache_mod._merge_feeds_with_status(feeds))


def cmd_add_feed(args: argparse.Namespace) -> None:
    """Add a new ICS feed to feeds.json, copying local files immediately and optionally syncing."""
    name = (utils._decode_b64_opt(args, "name_b64") or str(getattr(args, "name", "") or "")).strip()
    if not name:
        raise ValueError("Feed name cannot be empty.")

    raw_url = utils._decode_b64_opt(args, "url_b64") or str(getattr(args, "url", "") or "")
    url = utils._validate_feed_source(raw_url)
    notif_raw = utils._decode_b64_opt(args, "notifications_b64") or getattr(args, "notifications", None) or "[]"
    _insert_feed_entry(
        name=name,
        url=url,
        color=args.color,
        auto_minutes=max(0, int(getattr(args, "auto_minutes", 0) or 0)),
        notifications=storage._parse_json_list(notif_raw),
        do_sync=(getattr(args, "sync", False) is True),
    )


def cmd_add_holiday_feed(args: argparse.Namespace) -> None:
    """Add a Google Public Holiday preset ICS calendar as a standard subscription feed."""
    region = (getattr(args, "region", "auto") or "auto").strip()
    if region.lower() == "none":
        feeds = storage._read_json(config.FEEDS_FILE, [])
        utils._output_json({
            "action": "none",
            "feeds": _cache_mod._merge_feeds_with_status(feeds),
        })
        return
    tz_name = getattr(args, "timezone", None)
    country, name, candidate_urls = holidays._resolve_holiday_preset(region, tz_name)
    if not country or not candidate_urls:
        raise ValueError("Could not determine country from timezone. Select a country from the list.")

    chosen_url = candidate_urls[0]
    if len(candidate_urls) > 1:
        for cand in candidate_urls:
            probe_dest = config.FEEDS_DIR / f"{utils._hex_id(cand)}.ics"
            _, _, _, err = fetcher._download_ics(cand, probe_dest)
            if not err:
                chosen_url = cand
                break

    _insert_feed_entry(
        name=name,
        url=chosen_url,
        color=getattr(args, "color", "#2e7d32") or "#2e7d32",
        auto_minutes=max(0, int(getattr(args, "auto_minutes", 1440) or 1440)),
        notifications=[],
        do_sync=True,
    )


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
                notif_raw_b64 = utils._decode_b64_opt(args, "notifications_b64")
                notif_str = notif_raw_b64 if notif_raw_b64 else args.notifications
                if notif_str is not None:
                    try:
                        parsed_notifs = json.loads(notif_str)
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
    """Remove a feed from feeds.json, delete its cached ICS, and rebuild the cache."""
    feed_id = args.feed_id
    with storage.FileLock("feeds"):
        feeds = storage._read_json(config.FEEDS_FILE, [])
        new_feeds = [f for f in feeds if f.get("id") != feed_id]
        storage._atomic_write_json(config.FEEDS_FILE, new_feeds)

    ics_path = config.FEEDS_DIR / f"{feed_id}.ics"
    try:
        if ics_path.is_file():
            ics_path.unlink()
    except OSError:
        pass

    if config.CACHE_FILE.is_file():
        _cache_mod._rebuild_and_write_cache()
    utils._output_json(_cache_mod._merge_feeds_with_status(new_feeds))
