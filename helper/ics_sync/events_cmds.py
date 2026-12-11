"""CLI handlers for local event and alarm CRUD and fired-alert pruning."""

from __future__ import annotations

import argparse
from typing import Any

from . import alarms as _alarms_mod, cache as _cache_mod, config, parser, storage, utils


def _resolve_event_target(args: argparse.Namespace, payload: dict[str, Any] | None = None) -> str:
    target = getattr(args, "target", "local") or "local"
    if payload and payload.get("target") == "alarms":
        return "alarms"
    return "alarms" if target == "alarms" else "local"


def _normalize_event_payload(args: argparse.Namespace, *, is_edit: bool) -> dict[str, Any]:
    """Build a uniform event/alarm payload dict from --b64 JSON or discrete CLI flags."""
    if getattr(args, "b64", None):
        raw_payload = utils._decode_b64_json(args.b64)
        if not isinstance(raw_payload, dict):
            raise ValueError("--b64 payload must be a JSON object")
        return raw_payload

    payload: dict[str, Any] = {}
    if not is_edit:
        if not args.title or not args.color or not args.date:
            raise ValueError("--title, --color, and --date are required when --b64 is not used")
    else:
        if args.uid is not None:
            payload["uid"] = args.uid

    simple_keys = ("title", "color", "date", "repeat_freq", "start", "end", "join_link", "location", "description")
    for key in simple_keys:
        val = getattr(args, key, None)
        if val is not None:
            payload[key] = val
    if getattr(args, "repeats", None) is not None:
        payload["repeats"] = args.repeats == "1"
    if getattr(args, "all_day", None) is not None:
        payload["all_day"] = args.all_day == "1"
    if getattr(args, "attachments", None) is not None:
        payload["attachments"] = storage._parse_json_list(args.attachments)
    if getattr(args, "notifications", None) is not None:
        payload["notifications"] = storage._parse_json_list(args.notifications)
    return payload


def _mutate_event_store(target: str, mutator: Any) -> Any:
    """Lock the target store ('alarms' or 'local'), load items, invoke mutator, and persist if modified."""
    lock_name = "alarms" if target == "alarms" else "local_events"
    with storage.FileLock(lock_name):
        items = _alarms_mod._load_alarm_events() if target == "alarms" else storage._read_json(config.LOCAL_EVENTS_FILE, [])
        if not isinstance(items, list):
            items = []
        updated_items, result = mutator(items)
        if updated_items is not None:
            if target == "alarms":
                _alarms_mod._write_alarms_ics(updated_items)
            else:
                storage._atomic_write_json(config.LOCAL_EVENTS_FILE, updated_items)
        return result


def _prune_fired_alerts_for_uid(master_uid: str, occurrence_date: str | None = None) -> None:
    """Remove stale fired-alert deduplication keys when an event or alarm is edited or deleted."""
    if not master_uid:
        return

    def _matches(key: str) -> bool:
        if occurrence_date:
            return key.startswith(f"{master_uid}:{occurrence_date}_")
        return key.startswith(f"{master_uid}_") or key.startswith(f"{master_uid}:")

    with storage.FileLock("alerts"):
        fired = storage._read_json(config.FIRED_ALERTS_FILE, {})
        if isinstance(fired, dict):
            kept = {k: v for k, v in fired.items() if not _matches(str(k))}
            if len(kept) != len(fired):
                storage._atomic_write_json(config.FIRED_ALERTS_FILE, kept)


def _finish_event_mutation(args: argparse.Namespace, action: str) -> None:
    """Rebuild cache with active timezone list and emit action JSON."""
    cache = _cache_mod._rebuild_and_write_cache(getattr(args, "timezone", None), utils._parse_tz_list_arg(args))
    cache["action"] = action
    utils._output_json(cache)


def cmd_add_event(args: argparse.Namespace) -> None:
    """Add a local event or alarm (--target local|alarms, supports --b64 JSON or CLI flags)."""
    payload = _normalize_event_payload(args, is_edit=False)
    target = _resolve_event_target(args, payload)
    uid = (
        f"alarm-{utils._random_hex_id(12)}@io.github.arbiter1617.lightcalendar"
        if target == "alarms"
        else f"local:{utils._random_hex_id()}"
    )

    title = str(payload.get("title", payload.get("summary", "")) or "").strip() or (
        "Alarm" if target == "alarms" else "Untitled Event"
    )
    date_val = str(payload.get("date", "") or "")
    if not date_val:
        raise ValueError("Missing required 'date' field")
    repeat_freq = str(payload.get("repeat_freq", payload.get("rrule_freq", "")) or "")
    repeats = bool(payload.get("repeats")) or bool(repeat_freq)
    all_day = bool(payload.get("all_day", payload.get("is_all_day", False)))
    start = str(payload.get("start", payload.get("start_time", payload.get("raw_start", "00:00"))) or "00:00")
    end = str(payload.get("end", payload.get("end_time", payload.get("raw_end", "00:00"))) or "00:00")
    notifs_raw = payload.get("notifications", [])

    event = {
        "uid": uid,
        "title": title,
        "color": str(payload.get("color", "#1565c0") or "#1565c0"),
        "date": date_val,
        "repeats": repeats,
        "repeat_freq": repeat_freq.upper() if repeat_freq else "",
        "all_day": all_day,
        "is_all_day": all_day,
        "start": start,
        "raw_start": start,
        "end": end,
        "raw_end": end,
        "join_link": str(payload.get("join_link", "") or ""),
        "location": str(payload.get("location", "") or ""),
        "description": str(payload.get("description", "") or ""),
        "attachments": parser._normalize_attachments(payload.get("attachments", [])),
        "notifications": [int(x) for x in notifs_raw] if isinstance(notifs_raw, list) else [],
        "exdates": [],
    }

    _mutate_event_store(target, lambda items: ([*items, event], True))
    _finish_event_mutation(args, "event-added")


def cmd_edit_event(args: argparse.Namespace) -> None:
    """Edit an existing local event or alarm (--target local|alarms, supports --b64 JSON or CLI flags)."""
    payload = _normalize_event_payload(args, is_edit=True)
    master_uid = getattr(args, "uid", None) or str(payload.get("master_uid") or payload.get("uid") or "")
    if not master_uid:
        raise ValueError("--uid (or 'uid' inside --b64) is required")
    target = _resolve_event_target(args, payload)

    def _apply_fields(ev: dict[str, Any]) -> None:
        if "title" in payload or "summary" in payload:
            t = str(payload.get("title", payload.get("summary", "")) or "").strip()
            if t:
                ev["title"] = t
        for key in ("color", "date", "join_link", "location", "description"):
            if key in payload and payload[key] is not None and (key != "date" or payload[key]):
                ev[key] = str(payload[key])
        if "rrule_freq" in payload or "repeat_freq" in payload or "repeats" in payload:
            rf = str(payload.get("repeat_freq", payload.get("rrule_freq", "")) or "")
            rep = bool(payload.get("repeats")) if "repeats" in payload else bool(rf)
            ev["repeats"] = rep
            ev["repeat_freq"] = rf.upper() if rep and rf else ""
        if "all_day" in payload or "is_all_day" in payload:
            ad = bool(payload.get("all_day", payload.get("is_all_day", False)))
            ev["all_day"] = ad
            ev["is_all_day"] = ad
        for pair, keys in ((("start", "raw_start"), ("start", "start_time", "raw_start")),
                           (("end", "raw_end"), ("end", "end_time", "raw_end"))):
            if any(k in payload for k in keys):
                val = str(next((payload[k] for k in keys if k in payload and payload[k] is not None), "00:00") or "00:00")
                ev[pair[0]] = val
                ev[pair[1]] = val
        if "attachments" in payload and payload["attachments"] is not None:
            ev["attachments"] = parser._normalize_attachments(payload["attachments"])
        if "notifications" in payload and payload["notifications"] is not None:
            ev["notifications"] = [int(x) for x in payload["notifications"]]

    def _edit_mutator(items: list[dict[str, Any]]) -> tuple[list[dict[str, Any]] | None, bool]:
        for ev in items:
            if utils._matches_uid(ev, master_uid):
                _apply_fields(ev)
                return items, True
        return None, False

    if not _mutate_event_store(target, _edit_mutator):
        label = "Alarm" if target == "alarms" else "Event"
        utils._stderr(f"{label} '{master_uid}' not found.")
        utils._output_json({})
        return

    _prune_fired_alerts_for_uid(master_uid)
    _finish_event_mutation(args, "event-edited")


def cmd_delete_event(args: argparse.Namespace) -> None:
    """Delete a local event or alarm (--target local|alarms), optionally just one occurrence."""
    master_uid = utils._decode_b64_opt(args, "uid_b64") or getattr(args, "uid", None) or ""
    if not master_uid:
        raise ValueError("--uid or --uid-b64 is required")

    occurrence_date = getattr(args, "occurrence_date", None)
    target = _resolve_event_target(args)

    def _delete_mutator(items: list[dict[str, Any]]) -> tuple[list[dict[str, Any]], bool]:
        if occurrence_date:
            for ev in items:
                if utils._matches_uid(ev, master_uid):
                    exdates = ev.get("exdates", [])
                    if occurrence_date not in exdates:
                        exdates.append(occurrence_date)
                    ev["exdates"] = exdates
                    break
            return items, True
        return [ev for ev in items if not utils._matches_uid(ev, master_uid)], True

    _mutate_event_store(target, _delete_mutator)
    _prune_fired_alerts_for_uid(master_uid, occurrence_date)
    _finish_event_mutation(args, "event-deleted")
