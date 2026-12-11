"""Shared time, timezone, formatting, encoding, and validation utilities."""

from __future__ import annotations

import base64
import datetime
import hashlib
import json
import os
import pathlib
import re
import sys
import time
import urllib.parse
import zoneinfo
from typing import Any

def _now_epoch() -> int:
    return int(time.time())


def _now_dt() -> datetime.datetime:
    return datetime.datetime.now(tz=datetime.timezone.utc)


def _fmt_timestamp(dt: datetime.datetime | None = None) -> str:
    """Human-readable timestamp for JSON: '2026-10-27 03:10:00 PM'."""
    dt = dt or _now_dt()
    local = dt.astimezone()
    return local.strftime("%Y-%m-%d %I:%M:%S %p")


def _fmt_short_timestamp(dt: datetime.datetime | None = None) -> str:
    """Short timestamp: '2026-10-27 03:10 PM'."""
    dt = dt or _now_dt()
    local = dt.astimezone()
    return local.strftime("%Y-%m-%d %I:%M %p")


def _sanitize_notify(text: str) -> str:
    """Escape < > & for notify-send markup safety."""
    return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def _hex_id(seed: str, length: int = 10) -> str:
    """Deterministic short hex ID from a seed string."""
    return hashlib.sha256(seed.encode("utf-8")).hexdigest()[:length]


def _random_hex_id(length: int = 10) -> str:
    """Random-ish hex ID using current time + os.urandom."""
    blob = f"{time.time_ns()}-{os.urandom(16).hex()}"
    return hashlib.sha256(blob.encode("utf-8")).hexdigest()[:length]


def _parse_date(s: str) -> datetime.date | None:
    """Parse YYYY-MM-DD to date object."""
    try:
        return datetime.date.fromisoformat(s)
    except (ValueError, TypeError):
        return None


def _stderr(msg: str) -> None:
    print(msg, file=sys.stderr, flush=True)


def _output_json(data: Any) -> None:
    """Print compact JSON to stdout and exit(0)."""
    print(json.dumps(data, ensure_ascii=False, separators=(",", ":")), flush=True)


# Timezone formatting helpers

def _epoch_to_display(epoch: int | None, tz_name: str | None) -> tuple[str, str, str]:
    """
    Convert UTC epoch to (start_time, raw_time, sort_key) display strings.

    Returns e.g. ("1:30 PM", "13:30", "13:30").
    """
    if epoch is None:
        return ("", "00:00", "00:00")
    dt = datetime.datetime.fromtimestamp(epoch, tz=datetime.timezone.utc)
    if tz_name:
        try:
            dt = dt.astimezone(zoneinfo.ZoneInfo(tz_name))
        except (KeyError, Exception):
            dt = dt.astimezone()
    else:
        dt = dt.astimezone()
    display = dt.strftime("%I:%M %p").lstrip("0")
    raw = dt.strftime("%H:%M")
    return (display, raw, raw)


def _resolve_tzinfo(tz_name: str | None) -> datetime.tzinfo:
    """Resolve an optional IANA timezone name to a tzinfo (defaults to system local TZ)."""
    if tz_name and tz_name.lower() != "local":
        try:
            return zoneinfo.ZoneInfo(tz_name)
        except (KeyError, Exception):
            pass
    local_tz = datetime.datetime.now().astimezone().tzinfo
    return local_tz if local_tz is not None else datetime.timezone.utc


def _get_tz_offset_seconds(tz_name: str | None) -> int:
    """Return current UTC offset in seconds for *tz_name* or local system time."""
    now_utc = datetime.datetime.now(datetime.timezone.utc)
    zi = _resolve_tzinfo(tz_name)
    offset = now_utc.astimezone(zi).utcoffset()
    return int(offset.total_seconds()) if offset is not None else 0


def _get_local_iana_id() -> str:
    """Best-effort detection of the OS IANA timezone ID (e.g. 'Asia/Kolkata')."""
    env_tz = os.environ.get("TZ", "").strip().lstrip(":")
    if env_tz and "/" in env_tz:
        return env_tz
    try:
        resolved = pathlib.Path("/etc/localtime").resolve()
        zone_root = pathlib.Path("/usr/share/zoneinfo").resolve()
        return str(resolved.relative_to(zone_root))
    except (OSError, ValueError):
        return ""


def _get_tz_abbreviation(tz_name: str | None) -> str:
    """Return current timezone abbreviation (e.g. 'IST', 'EST') for *tz_name* or local time."""
    now_utc = datetime.datetime.now(datetime.timezone.utc)
    zi = _resolve_tzinfo(tz_name)
    abbr = now_utc.astimezone(zi).tzname()
    if abbr:
        return str(abbr)
    if tz_name and "/" in tz_name:
        return tz_name.rsplit("/", 1)[-1].replace("_", " ")
    return "Local"


def _collect_tz_offsets(extra_names: list[str] | None = None) -> dict[str, int]:
    """Build a map of timezone identifier to current UTC offset in seconds."""
    offsets: dict[str, int] = {"": _get_tz_offset_seconds(None), "Local": _get_tz_offset_seconds(None)}
    if extra_names:
        for name in extra_names:
            clean = str(name or "").strip()
            if clean and clean not in offsets:
                offsets[clean] = _get_tz_offset_seconds(clean)
    return offsets


def _collect_tz_abbrs(extra_names: list[str] | None = None) -> dict[str, str]:
    """Build a map of timezone identifier to current short abbreviation."""
    local_abbr = _get_tz_abbreviation(None)
    abbrs: dict[str, str] = {"": local_abbr, "Local": local_abbr}
    if extra_names:
        for name in extra_names:
            clean = str(name or "").strip()
            if clean and clean not in abbrs:
                abbrs[clean] = _get_tz_abbreviation(clean)
    return abbrs


def _normalize_google_calendar_url(raw_url: str) -> str:
    """Normalize common Google Calendar iCal, webcal, embed, and share URL forms."""
    url = raw_url
    # Fix literal '#' inside /calendar/ical/<id>/(public|private-...)/... before urlparse splits fragments
    ical_prefix = "calendar.google.com/calendar/ical/"
    low = url.lower()
    pos = low.find(ical_prefix)
    if pos != -1:
        after = pos + len(ical_prefix)
        for marker in ("/public/", "/private-", "/public", "/private"):
            mpos = low.find(marker, after)
            if mpos != -1 and "#" in url[after:mpos]:
                fixed_id = url[after:mpos].replace("#", "%23")
                url = url[:after] + fixed_id + url[mpos:]
                break

    parsed = urllib.parse.urlparse(url)
    host = (parsed.netloc or "").lower()
    if host not in ("calendar.google.com", "www.calendar.google.com"):
        return url

    path = parsed.path or ""
    # Convert /calendar/embed?src=... or ?cid=... URLs into public iCal URLs
    if "/embed" in path or parsed.query:
        qs = urllib.parse.parse_qs(parsed.query)
        cal_id = ""
        if "src" in qs and qs["src"]:
            cal_id = qs["src"][0].strip()
        elif "cid" in qs and qs["cid"]:
            raw_cid = qs["cid"][0].strip()
            if "@" in raw_cid:
                cal_id = raw_cid
            else:
                try:
                    pad = raw_cid + "=" * (-len(raw_cid) % 4)
                    decoded = base64.urlsafe_b64decode(pad.encode("ascii")).decode("utf-8")
                    if "@" in decoded:
                        cal_id = decoded.strip()
                except Exception:
                    pass
        if cal_id:
            quoted_id = urllib.parse.quote(urllib.parse.unquote(cal_id), safe="")
            return f"https://calendar.google.com/calendar/ical/{quoted_id}/public/basic.ics"

    # Ensure /calendar/ical/<id>/public or /private-<token> ends cleanly with /basic.ics
    trimmed_path = path.rstrip("/")
    if re.fullmatch(r"/calendar/(?:u/\d+/)?ical/[^/]+/(?:public|private-[A-Za-z0-9_-]+)", trimmed_path):
        rebuilt = parsed._replace(path=trimmed_path + "/basic.ics")
        return urllib.parse.urlunparse(rebuilt)

    return url


def _validate_feed_source(source: str) -> str:
    """Normalize and validate an ICS feed URL or local file path."""
    cleaned = str(source or "").strip().strip("'\"")
    if not cleaned:
        raise ValueError("Feed URL or file path cannot be empty.")
    if cleaned.startswith("~"):
        cleaned = str(pathlib.Path(cleaned).expanduser())
    if cleaned.startswith("/"):
        return cleaned
    if "&amp;" in cleaned:
        cleaned = cleaned.replace("&amp;", "&")
    low = cleaned.lower()
    if low.startswith("webcals://"):
        cleaned = "https://" + cleaned[10:]
    elif low.startswith("webcal://"):
        cleaned = "https://" + cleaned[9:]
    cleaned = _normalize_google_calendar_url(cleaned)
    parsed = urllib.parse.urlparse(cleaned)
    scheme = (parsed.scheme or "").lower()
    if scheme in ("http", "https"):
        if not parsed.netloc:
            raise ValueError(f"Invalid feed URL (missing host): {cleaned}")
        return cleaned
    if scheme == "file":
        local_path = urllib.parse.unquote(parsed.path or "")
        if not local_path:
            raise ValueError(f"Invalid file URL: {cleaned}")
        return local_path
    raise ValueError("Feed source must start with https://, http://, webcal://, file://, or be a local path.")


def _decode_b64_str(raw: str) -> str:
    """Decode base64-encoded UTF-8 string."""
    return base64.b64decode(raw).decode("utf-8")


def _decode_b64_json(raw: str) -> Any:
    """Decode base64-encoded JSON payload."""
    return json.loads(_decode_b64_str(raw))


def _matches_uid(ev: dict[str, Any], target_uid: str) -> bool:
    """Check whether stored event dict matches target_uid (master UID or uid:YYYY-MM-DD)."""
    stored = ev.get("uid", "")
    if stored == target_uid:
        return True
    if ":" in target_uid:
        base, _, suffix = target_uid.rpartition(":")
        if re.fullmatch(r"\d{4}-\d{2}-\d{2}", suffix) and stored == base:
            return True
    return False


def _parse_tz_list_arg(args: Any) -> list[str]:
    raw = getattr(args, "tz_list", None) or ""
    if not isinstance(raw, str):
        return []
    return [item.strip() for item in raw.split(",") if item.strip()]


def _decode_b64_opt(args: Any, attr: str) -> str:
    """Safely decode an optional string base64 CLI attribute, tolerating MagicMock args."""
    val = getattr(args, attr, None)
    if isinstance(val, str) and val:
        return _decode_b64_str(val)
    return ""
