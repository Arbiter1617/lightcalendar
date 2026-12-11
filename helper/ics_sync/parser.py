"""ICS parsing, escaping, RRULE expansion, and cache event normalization."""

from __future__ import annotations

import calendar
import datetime
import os
import pathlib
import re
import urllib.parse
import zoneinfo
from typing import Any

from . import config, utils

def _unfold_ics(text: str) -> str:
    """Unfold continuation lines per RFC 5545 §3.1."""
    return re.sub(r"\r?\n[ \t]", "", text)


def _ics_unescape(value: str) -> str:
    """Un-escape ICS text values."""
    value = value.replace("\\n", "\n").replace("\\N", "\n")
    value = value.replace("\\,", ",").replace("\\;", ";")
    value = value.replace("\\\\", "\\")
    return value


def _ics_escape(value: str) -> str:
    """Escape text values per RFC 5545 §3.3.11."""
    if not value:
        return ""
    value = value.replace("\\", "\\\\")
    value = value.replace(";", "\\;").replace(",", "\\,")
    value = value.replace("\r\n", "\\n").replace("\n", "\\n").replace("\r", "\\n")
    return value


def _normalize_attachments(atts: Any) -> list[dict[str, str]]:
    """Normalize attachment items (paths, file:// URIs, or dicts) into [{path, name}]."""
    if not isinstance(atts, list):
        return []
    out: list[dict[str, str]] = []
    for item in atts:
        if isinstance(item, dict):
            raw_path = str(item.get("path", "")).strip()
            raw_name = str(item.get("name", "")).strip()
        else:
            raw_path = str(item).strip()
            raw_name = ""
        if not raw_path:
            continue
        if raw_path.startswith("file://"):
            parsed = urllib.parse.urlparse(raw_path)
            clean_path = urllib.parse.unquote(parsed.path) if parsed.path else raw_path[7:]
        else:
            clean_path = raw_path
        name = raw_name or os.path.basename(clean_path) or clean_path
        out.append({"path": clean_path, "name": name})
    return out


def _parse_attach_line(prop_line: str) -> str:
    """Extract a local path or URL from an RFC 5545 ATTACH property line."""
    if ":" not in prop_line:
        return ""
    _, _, val = prop_line.partition(":")
    val = val.strip()
    if val.startswith("file://"):
        parsed = urllib.parse.urlparse(val)
        return urllib.parse.unquote(parsed.path) if parsed.path else val[7:]
    return val


_WINDOWS_TO_IANA: dict[str, str] = {
    "aus central standard time": "Australia/Darwin",
    "aus eastern standard time": "Australia/Sydney",
    "alaskan standard time": "America/Anchorage",
    "arab standard time": "Asia/Riyadh",
    "arabian standard time": "Asia/Dubai",
    "atlantic standard time": "America/Halifax",
    "canada central standard time": "America/Regina",
    "cen. australia standard time": "Australia/Adelaide",
    "central america standard time": "America/Guatemala",
    "central asia standard time": "Asia/Almaty",
    "central brazilian standard time": "America/Cuiaba",
    "central europe standard time": "Europe/Budapest",
    "central european standard time": "Europe/Warsaw",
    "central pacific standard time": "Pacific/Guadalcanal",
    "central standard time": "America/Chicago",
    "china standard time": "Asia/Shanghai",
    "coordinated universal time": "UTC",
    "e. africa standard time": "Africa/Nairobi",
    "e. australia standard time": "Australia/Brisbane",
    "e. europe standard time": "Europe/Chisinau",
    "e. south america standard time": "America/Sao_Paulo",
    "eastern standard time": "America/New_York",
    "egypt standard time": "Africa/Cairo",
    "fle standard time": "Europe/Kiev",
    "gmt standard time": "Europe/London",
    "greenwich standard time": "Atlantic/Reykjavik",
    "gtb standard time": "Europe/Bucharest",
    "hawaiian standard time": "Pacific/Honolulu",
    "india standard time": "Asia/Kolkata",
    "iran standard time": "Asia/Tehran",
    "israel standard time": "Asia/Jerusalem",
    "korea standard time": "Asia/Seoul",
    "mountain standard time": "America/Denver",
    "new zealand standard time": "Pacific/Auckland",
    "pacific sa standard time": "America/Santiago",
    "pacific standard time": "America/Los_Angeles",
    "pakistan standard time": "Asia/Karachi",
    "romance standard time": "Europe/Paris",
    "russian standard time": "Europe/Moscow",
    "sa eastern standard time": "America/Cayenne",
    "sa pacific standard time": "America/Bogota",
    "sa western standard time": "America/La_Paz",
    "se asia standard time": "Asia/Bangkok",
    "singapore standard time": "Asia/Singapore",
    "south africa standard time": "Africa/Johannesburg",
    "sri lanka standard time": "Asia/Colombo",
    "taipei standard time": "Asia/Taipei",
    "tokyo standard time": "Asia/Tokyo",
    "turkey standard time": "Europe/Istanbul",
    "us eastern standard time": "America/Indiana/Indianapolis",
    "us mountain standard time": "America/Phoenix",
    "utc": "UTC",
    "w. australia standard time": "Australia/Perth",
    "w. central africa standard time": "Africa/Lagos",
    "w. europe standard time": "Europe/Berlin",
}

_MEETING_URL_RE = re.compile(
    r"https://(?:[a-z0-9\-]+\.)?(?:teams\.microsoft\.com/l/meetup-join|teams\.live\.com/meet|meet\.google\.com|zoom\.us/[jw])[^\s<>\"'\\]+",
    re.I,
)


def _parse_utc_offset_tz(offset_str: str) -> datetime.tzinfo | None:
    """Parse an ICS TZOFFSETTO/TZOFFSETFROM string like '+0530' or '-0400'."""
    m = re.fullmatch(r"([+-])(\d{2})(\d{2})(?:\d{2})?", offset_str.strip())
    if not m:
        return None
    sign = -1 if m.group(1) == "-" else 1
    delta = datetime.timedelta(hours=int(m.group(2)), minutes=int(m.group(3)))
    return datetime.timezone(sign * delta)


def _resolve_ics_tz(tzid: str, vtz_offsets: dict[str, datetime.tzinfo] | None = None) -> datetime.tzinfo:
    """Resolve an ICS TZID (IANA, Windows display name, or VTIMEZONE offset) to tzinfo."""
    clean = tzid.strip().strip('"').strip("'")
    if not clean:
        return datetime.timezone.utc
    mapped = _WINDOWS_TO_IANA.get(clean.lower(), clean)
    try:
        return zoneinfo.ZoneInfo(mapped)
    except (KeyError, Exception):
        pass
    if vtz_offsets:
        if clean in vtz_offsets:
            return vtz_offsets[clean]
        lower_clean = clean.lower()
        for k, zi in vtz_offsets.items():
            if k.lower() == lower_clean:
                return zi
    return datetime.timezone.utc


def _extract_meeting_url(text: str) -> str:
    """Extract a Teams, Google Meet, or Zoom HTTPS join link from free text if present."""
    if not text:
        return ""
    m = _MEETING_URL_RE.search(text)
    return m.group(0).rstrip(".,;)") if m else ""


def _parse_hhmm(raw: str) -> tuple[int, int]:
    """Parse 'HH:MM' into clamped (hour, minute), defaulting to (0, 0)."""
    parts = str(raw or "").split(":")
    if len(parts) == 2:
        try:
            h = max(0, min(23, int(parts[0])))
            m = max(0, min(59, int(parts[1])))
            return h, m
        except ValueError:
            pass
    return 0, 0


class BaseCalendarEvent:
    """Common cache-projection template shared by ICS, alarm, local, holiday, and astro events."""

    source_type: str = "ics"
    default_feed_id: str = ""
    default_feed_name: str = ""
    default_color: str = "#1565c0"
    default_all_day: bool = False

    __slots__ = (
        "master_uid",
        "occ_date_str",
        "title",
        "color",
        "feed_id",
        "feed_name",
        "is_all_day",
        "start_utc",
        "end_utc",
        "repeats",
        "repeat_freq",
        "join_link",
        "location",
        "description",
        "attachments",
        "notifications",
        "uid",
    )

    def __init__(
        self,
        *,
        master_uid: str,
        occ_date_str: str,
        title: str,
        color: str = "",
        feed_id: str | None = None,
        feed_name: str | None = None,
        is_all_day: bool | None = None,
        start_utc: int | None = None,
        end_utc: int | None = None,
        repeats: bool = False,
        repeat_freq: str = "",
        join_link: str = "",
        location: str = "",
        description: str = "",
        attachments: list[dict[str, str]] | None = None,
        notifications: list[int] | None = None,
        uid: str | None = None,
    ) -> None:
        self.master_uid = master_uid
        self.occ_date_str = occ_date_str
        self.title = title
        self.color = color or self.default_color
        self.feed_id = self.default_feed_id if feed_id is None else feed_id
        self.feed_name = self.default_feed_name if feed_name is None else feed_name
        self.is_all_day = self.default_all_day if is_all_day is None else is_all_day
        self.start_utc = start_utc
        self.end_utc = end_utc
        self.repeats = repeats
        self.repeat_freq = repeat_freq
        self.join_link = join_link
        self.location = location
        self.description = description
        self.attachments = attachments if attachments is not None else []
        self.notifications = notifications if notifications is not None else []
        self.uid = uid or (f"{master_uid}:{occ_date_str}" if repeats else master_uid)

    def to_cache_dict(self, tz_name: str | None = None) -> dict[str, Any]:
        """Project this event occurrence into the compact IPC cache dictionary."""
        if self.is_all_day or self.start_utc is None or self.end_utc is None:
            s_utc, e_utc = None, None
            start_time, end_time = "", ""
            raw_start, raw_end, sort_key = "00:00", "00:00", "00:00"
        else:
            s_utc, e_utc = self.start_utc, self.end_utc
            start_time, raw_start, sort_key = utils._epoch_to_display(s_utc, tz_name)
            end_time, raw_end, _ = utils._epoch_to_display(e_utc, tz_name)

        return {
            "uid": self.uid,
            "master_uid": self.master_uid,
            "source_type": self.source_type,
            "feed_id": self.feed_id,
            "feed_name": self.feed_name,
            "color": self.color,
            "title": self.title,
            "date": self.occ_date_str,
            "start_utc": s_utc,
            "end_utc": e_utc,
            "start_time": start_time,
            "end_time": end_time,
            "raw_start": raw_start,
            "raw_end": raw_end,
            "sort_key": sort_key,
            "is_all_day": self.is_all_day,
            "repeats": self.repeats,
            "repeat_freq": self.repeat_freq,
            "join_link": self.join_link,
            "location": self.location,
            "description": self.description,
            "attachments": self.attachments,
            "notifications": self.notifications,
        }


class ICSEvent(BaseCalendarEvent):
    """Remote or imported iCalendar event occurrence."""

    source_type = "ics"


class AlarmEvent(ICSEvent):
    """User-configured alarm backed by alarms.ics."""

    source_type = "alarm"
    default_feed_id = "alarms"
    default_feed_name = "Alarms"
    default_color = "#c62828"


class LocalEvent(BaseCalendarEvent):
    """User-created local calendar event stored in local_events.json."""

    source_type = "local"
    default_feed_id = "local"
    default_feed_name = "Local"


def _parse_ics_datetime_ext(
    prop_line: str,
    vtz_offsets: dict[str, datetime.tzinfo] | None = None,
) -> tuple[datetime.datetime | None, bool, bool]:
    """
    Parse a DTSTART / DTEND / EXDATE property line.

    Returns (datetime_utc_or_naive, is_all_day, is_floating).
    - VALUE=DATE  -> (naive date at midnight, True, False)
    - TZID=...    -> (UTC datetime, False, False)
    - trailing Z  -> (UTC datetime, False, False)
    - bare        -> (naive wall-clock datetime, False, True)
    """
    if ":" not in prop_line:
        return None, False, False
    head, _, value = prop_line.partition(":")
    value = value.strip()

    params_raw = head.split(";")[1:]  # skip property name
    params: dict[str, str] = {}
    for p in params_raw:
        if "=" in p:
            k, _, v = p.partition("=")
            params[k.upper()] = v.strip().strip('"')

    # VALUE=DATE -> all-day, floating
    if params.get("VALUE", "").upper() == "DATE" or (len(value) == 8 and value.isdigit()):
        try:
            d = datetime.date(int(value[:4]), int(value[4:6]), int(value[6:8]))
            return datetime.datetime(d.year, d.month, d.day), True, False
        except (ValueError, IndexError):
            return None, False, False

    # Parse date-time: 20261027T133000 or 20261027T133000Z
    dt_str = value.replace("Z", "")
    try:
        if "T" in dt_str:
            dt = datetime.datetime(
                int(dt_str[:4]), int(dt_str[4:6]), int(dt_str[6:8]),
                int(dt_str[9:11]), int(dt_str[11:13]), int(dt_str[13:15]) if len(dt_str) > 13 else 0,
            )
        else:
            dt = datetime.datetime(int(dt_str[:4]), int(dt_str[4:6]), int(dt_str[6:8]))
    except (ValueError, IndexError):
        return None, False, False

    if value.endswith("Z"):
        return dt.replace(tzinfo=datetime.timezone.utc), False, False

    tzid = params.get("TZID", "")
    if tzid:
        zi = _resolve_ics_tz(tzid, vtz_offsets)
        return dt.replace(tzinfo=zi).astimezone(datetime.timezone.utc), False, False

    # Bare (no Z, no TZID): floating wall-clock time
    return dt, False, True


def _parse_ics_datetime(
    prop_line: str,
    vtz_offsets: dict[str, datetime.tzinfo] | None = None,
) -> tuple[datetime.datetime | None, bool]:
    """
    Parse a DTSTART / DTEND / EXDATE property line.

    Returns (datetime_utc_or_naive, is_all_day).
    """
    dt, is_all_day, is_floating = _parse_ics_datetime_ext(prop_line, vtz_offsets)
    if dt is not None and is_floating and dt.tzinfo is None:
        return dt.replace(tzinfo=datetime.timezone.utc), is_all_day
    return dt, is_all_day


def _parse_duration(dur_str: str) -> int:
    """Parse an RFC 5545 DURATION value and return seconds (signed)."""
    sign = -1 if dur_str.startswith("-") else 1
    dur_str = dur_str.lstrip("+-")
    if not dur_str.startswith("P"):
        return 0
    dur_str = dur_str[1:]  # strip P

    total = 0
    # Date part (before T)
    time_part = ""
    if "T" in dur_str:
        date_part, time_part = dur_str.split("T", 1)
    else:
        date_part = dur_str

    for m in re.finditer(r"(\d+)([WDHMSP])", date_part + ("T" + time_part if time_part else ""), re.I):
        val, unit = int(m.group(1)), m.group(2).upper()
        if unit == "W":
            total += val * 7 * 86400
        elif unit == "D":
            total += val * 86400
        elif unit == "H":
            total += val * 3600
        elif unit == "M":
            total += val * 60
        elif unit == "S":
            total += val

    return sign * total


def _parse_trigger(line: str) -> int | None:
    """
    Parse a VALARM TRIGGER line, return minutes-before as a positive int.
    e.g. "TRIGGER:-PT15M" → 15, "TRIGGER:-PT1H" → 60
    """
    if ":" not in line:
        return None
    _, _, value = line.partition(":")
    value = value.strip()
    secs = _parse_duration(value)
    if secs < 0:
        return abs(secs) // 60
    elif secs == 0:
        return 0
    else:
        return None  # Positive triggers after an event start do not apply to pre-alerts.


def _parse_rrule(rrule_str: str) -> dict[str, Any]:
    """Parse RRULE:FREQ=WEEKLY;COUNT=10;UNTIL=20261231T000000Z into a dict."""
    result: dict[str, Any] = {}
    for part in rrule_str.split(";"):
        if "=" in part:
            k, _, v = part.partition("=")
            k = k.upper()
            if k == "FREQ":
                result["freq"] = v.upper()
            elif k == "COUNT":
                try:
                    result["count"] = int(v)
                except ValueError:
                    pass
            elif k == "UNTIL":
                dt, _ = _parse_ics_datetime(f"X:{v}")
                if dt:
                    result["until"] = dt
            elif k == "INTERVAL":
                try:
                    result["interval"] = int(v)
                except ValueError:
                    result["interval"] = 1
            elif k == "BYDAY":
                result["byday"] = v.split(",")
            elif k == "BYMONTH":
                try:
                    result["bymonth"] = [int(x) for x in v.split(",")]
                except ValueError:
                    pass
            elif k == "BYMONTHDAY":
                try:
                    result["bymonthday"] = [int(x) for x in v.split(",")]
                except ValueError:
                    pass
    return result


def _expand_rrule(
    dtstart: datetime.datetime,
    is_all_day: bool,
    rrule: dict[str, Any],
    exdates: set[str],
    range_start: datetime.date,
    range_end: datetime.date,
) -> list[datetime.datetime]:
    """
    Expand a recurrence rule into a list of occurrence start datetimes
    within the given range.  Handles DAILY, WEEKLY, MONTHLY, YEARLY with
    COUNT, UNTIL, and INTERVAL.
    """
    freq = rrule.get("freq", "")
    count = rrule.get("count")
    until_dt = rrule.get("until")
    interval = rrule.get("interval", 1)
    if interval < 1:
        interval = 1

    occurrences: list[datetime.datetime] = []
    max_iterations = 5000  # safety cap
    current = dtstart
    n = 0
    generated = 0

    while generated < max_iterations:
        if n > 0:
            if freq == "DAILY":
                current = dtstart + datetime.timedelta(days=interval * n)
            elif freq == "WEEKLY":
                current = dtstart + datetime.timedelta(weeks=interval * n)
            elif freq == "MONTHLY":
                month = dtstart.month - 1 + interval * n
                year = dtstart.year + month // 12
                month = month % 12 + 1
                day = min(dtstart.day, calendar.monthrange(year, month)[1])
                current = dtstart.replace(year=year, month=month, day=day)
            elif freq == "YEARLY":
                year = dtstart.year + interval * n
                try:
                    current = dtstart.replace(year=year)
                except ValueError:
                    # Feb 29 in a non-leap year
                    current = dtstart.replace(year=year, month=2, day=28)
            else:
                break

        n += 1

        # Check UNTIL
        if until_dt is not None:
            until_aware = until_dt
            if until_aware.tzinfo is None:
                until_aware = until_aware.replace(tzinfo=datetime.timezone.utc)
            cur_aware = current
            if cur_aware.tzinfo is None:
                cur_aware = cur_aware.replace(tzinfo=datetime.timezone.utc)
            if cur_aware > until_aware:
                break

        # Check COUNT
        if count is not None and generated >= count:
            break

        cur_date = current.date() if hasattr(current, "date") else current
        date_str = cur_date.isoformat()

        # Past range end: stop expanding
        if cur_date > range_end:
            break

        # In range and not excluded
        if cur_date >= range_start and date_str not in exdates:
            occurrences.append(current)

        generated += 1

    return occurrences


def parse_ics_file(ics_text: str) -> list[dict[str, Any]]:
    """
    Parse an ICS file body and return a list of raw event dicts.
    Handles VEVENT, RRULE, EXDATE, RECURRENCE-ID, VALARM, and VTIMEZONE offsets.
    """
    ics_text = _unfold_ics(ics_text)
    lines = ics_text.splitlines()

    events: list[dict[str, Any]] = []
    vtz_offsets: dict[str, datetime.tzinfo] = {}
    in_vtimezone = False
    vtz_id = ""
    vtz_sub = ""
    vtz_std_offset: datetime.tzinfo | None = None
    in_vevent = False
    in_valarm = False
    current: dict[str, Any] = {}
    alarms: list[int] = []

    for line in lines:
        stripped = line.strip()
        upper = stripped.upper()

        if upper == "BEGIN:VTIMEZONE":
            in_vtimezone = True
            vtz_id = ""
            vtz_sub = ""
            vtz_std_offset = None
            continue
        if upper == "END:VTIMEZONE":
            if vtz_id and vtz_std_offset is not None:
                vtz_offsets[vtz_id] = vtz_std_offset
            in_vtimezone = False
            continue
        if in_vtimezone and not in_vevent:
            if upper in ("BEGIN:STANDARD", "BEGIN:DAYLIGHT"):
                vtz_sub = upper[6:]
                continue
            if upper in ("END:STANDARD", "END:DAYLIGHT"):
                vtz_sub = ""
                continue
            prop_vtz = upper.split(":")[0].split(";")[0]
            if prop_vtz == "TZID" and not vtz_sub:
                _, _, val = stripped.partition(":")
                vtz_id = val.strip().strip('"')
            elif prop_vtz == "TZOFFSETTO" and (vtz_sub == "STANDARD" or vtz_std_offset is None):
                _, _, val = stripped.partition(":")
                parsed_off = _parse_utc_offset_tz(val)
                if parsed_off is not None:
                    vtz_std_offset = parsed_off
            continue

        if upper == "BEGIN:VEVENT":
            in_vevent = True
            current = {}
            alarms = []
            continue
        if upper == "END:VEVENT":
            in_vevent = False
            current["alarms"] = alarms
            if not current.get("url"):
                found_url = _extract_meeting_url(current.get("location", "")) or _extract_meeting_url(current.get("description", ""))
                if found_url:
                    current["url"] = found_url
            events.append(current)
            current = {}
            alarms = []
            continue
        if upper == "BEGIN:VALARM":
            in_valarm = True
            continue
        if upper == "END:VALARM":
            in_valarm = False
            continue

        if not in_vevent:
            continue

        if in_valarm:
            if upper.startswith("TRIGGER"):
                mins = _parse_trigger(stripped)
                if mins is not None:
                    alarms.append(mins)
            continue

        # Property extraction
        prop_upper = upper.split(":")[0].split(";")[0]

        if prop_upper == "DTSTART":
            dt, is_allday, is_floating = _parse_ics_datetime_ext(stripped, vtz_offsets)
            if dt is not None and is_floating and dt.tzinfo is None:
                dt = dt.replace(tzinfo=datetime.timezone.utc)
            current["dtstart"] = dt
            current["is_all_day"] = is_allday
            current["is_floating"] = is_floating
        elif prop_upper == "DTEND":
            dt, _, is_floating_end = _parse_ics_datetime_ext(stripped, vtz_offsets)
            if dt is not None and is_floating_end and dt.tzinfo is None:
                dt = dt.replace(tzinfo=datetime.timezone.utc)
            current["dtend"] = dt
            current["is_floating_end"] = is_floating_end
        elif prop_upper == "SUMMARY":
            _, _, val = stripped.partition(":")
            current["summary"] = _ics_unescape(val)
        elif prop_upper == "DESCRIPTION":
            _, _, val = stripped.partition(":")
            current["description"] = _ics_unescape(val)
        elif prop_upper == "LOCATION":
            _, _, val = stripped.partition(":")
            current["location"] = _ics_unescape(val)
        elif prop_upper == "URL":
            _, _, val = stripped.partition(":")
            current["url"] = val.strip()
        elif prop_upper == "X-MICROSOFT-SKYPETEAMSMEETINGURL" and not current.get("url"):
            _, _, val = stripped.partition(":")
            if val.strip():
                current["url"] = val.strip()
        elif prop_upper == "COLOR":
            _, _, val = stripped.partition(":")
            current["color"] = val.strip()
        elif prop_upper == "ATTACH":
            att = _parse_attach_line(stripped)
            if att:
                current.setdefault("attachments", []).append(att)
        elif prop_upper == "UID":
            _, _, val = stripped.partition(":")
            current["uid"] = val.strip()
        elif prop_upper == "RRULE":
            _, _, val = stripped.partition(":")
            current["rrule"] = _parse_rrule(val)
            current["rrule_raw"] = val
        elif prop_upper == "EXDATE":
            dt, _ = _parse_ics_datetime(stripped, vtz_offsets)
            if dt:
                current.setdefault("exdates", []).append(dt.date().isoformat() if hasattr(dt, "date") else "")
        elif prop_upper == "RECURRENCE-ID":
            dt, _ = _parse_ics_datetime(stripped, vtz_offsets)
            current["recurrence_id"] = dt

    return events


# ICS to cache-event conversion

def _to_utc_epoch(
    dt: datetime.datetime,
    is_floating: bool,
    floating_as_local: bool,
    tz_name: str | None,
) -> int:
    """Convert an ICS naive/aware datetime to a UTC epoch timestamp."""
    if floating_as_local and is_floating:
        aware = dt.replace(tzinfo=utils._resolve_tzinfo(tz_name)).astimezone(datetime.timezone.utc)
    else:
        aware = dt if dt.tzinfo is not None else dt.replace(tzinfo=datetime.timezone.utc)
    return int(aware.timestamp())


def _ics_events_to_cache(
    raw_events: list[dict[str, Any]],
    feed_id: str,
    feed_name: str,
    color: str,
    tz_name: str | None,
    floating_as_local: bool = False,
    range_start: datetime.date | None = None,
    range_end: datetime.date | None = None,
    event_cls: type[BaseCalendarEvent] = ICSEvent,
) -> list[dict[str, Any]]:
    """Convert parsed ICS events to cache-format dicts, expanding recurrences."""
    def_start, def_end = config.default_window()
    range_start = range_start or def_start
    range_end = range_end or def_end

    # First pass: collect RECURRENCE-ID overrides keyed by (uid, date)
    overrides: dict[tuple[str, str], dict[str, Any]] = {}
    masters: list[dict[str, Any]] = []
    for ev in raw_events:
        if "recurrence_id" in ev and ev.get("recurrence_id"):
            rec_dt = ev["recurrence_id"]
            rec_date = rec_dt.date().isoformat() if hasattr(rec_dt, "date") else ""
            uid = ev.get("uid", "")
            overrides[(uid, rec_date)] = ev
        else:
            masters.append(ev)

    result: list[dict[str, Any]] = []

    for ev in masters:
        uid = ev.get("uid", utils._random_hex_id())
        dtstart = ev.get("dtstart")
        if dtstart is None:
            continue
        dtend = ev.get("dtend")
        is_all_day = ev.get("is_all_day", False)
        is_floating = ev.get("is_floating", False)
        summary = ev.get("summary", "(No title)")
        description = ev.get("description", "")
        location = ev.get("location", "")
        url = ev.get("url", "")
        ev_color = ev.get("color") or color
        attachments = _normalize_attachments(ev.get("attachments", []))
        rrule = ev.get("rrule")
        exdates = set(ev.get("exdates", []))
        alarms = ev.get("alarms", [])

        duration_secs = 0
        if dtstart and dtend:
            d1 = dtstart if dtstart.tzinfo else dtstart.replace(tzinfo=datetime.timezone.utc)
            d2 = dtend if dtend.tzinfo else dtend.replace(tzinfo=datetime.timezone.utc)
            duration_secs = max(0, int((d2 - d1).total_seconds()))

        if rrule and rrule.get("freq"):
            occurrences = _expand_rrule(dtstart, is_all_day, rrule, exdates, range_start, range_end)
        else:
            ev_date = dtstart.date() if hasattr(dtstart, "date") else dtstart
            occurrences = [dtstart] if (range_start <= ev_date <= range_end and ev_date.isoformat() not in exdates) else []

        has_rrule = bool(rrule and rrule.get("freq"))
        repeat_freq = rrule.get("freq", "") if has_rrule else ""

        for occ_dt in occurrences:
            occ_date = occ_dt.date() if hasattr(occ_dt, "date") else occ_dt
            occ_date_str = occ_date.isoformat()

            override = overrides.get((uid, occ_date_str))
            src = override or {}
            occ_dtstart = src.get("dtstart", occ_dt)
            occ_dtend = src.get("dtend")
            occ_floating = src.get("is_floating", is_floating)
            occ_allday = src.get("is_all_day", is_all_day)

            start_utc: int | None = None
            end_utc: int | None = None
            if not occ_allday:
                start_utc = _to_utc_epoch(occ_dtstart, occ_floating, floating_as_local, tz_name)
                if occ_dtend:
                    end_utc = _to_utc_epoch(occ_dtend, occ_floating, floating_as_local, tz_name)
                else:
                    end_utc = start_utc + (duration_secs if dtend is not None else 3600)

            result.append(event_cls(
                master_uid=uid,
                occ_date_str=occ_date_str,
                feed_id=feed_id,
                feed_name=feed_name,
                color=src.get("color") or ev_color,
                title=src.get("summary", summary),
                is_all_day=occ_allday,
                start_utc=start_utc,
                end_utc=end_utc,
                repeats=has_rrule,
                repeat_freq=repeat_freq,
                join_link=src.get("url", url),
                location=src.get("location", location),
                description=src.get("description", description),
                attachments=(_normalize_attachments(src.get("attachments", [])) if override else attachments) or attachments,
                notifications=src.get("alarms", alarms) or [],
            ).to_cache_dict(tz_name))

    return result


# Local events to cache-event conversion

def _local_events_to_cache(
    local_events: list[dict[str, Any]],
    tz_name: str | None,
    range_start: datetime.date | None = None,
    range_end: datetime.date | None = None,
) -> list[dict[str, Any]]:
    """Expand local events (with optional recurrence) into cache format."""
    def_start, def_end = config.default_window()
    range_start = range_start or def_start
    range_end = range_end or def_end
    result: list[dict[str, Any]] = []
    local_zi = utils._resolve_tzinfo(tz_name)

    for ev in local_events:
        master_uid = ev.get("uid", "")
        date_str = ev.get("date", "")
        base_date = utils._parse_date(date_str)
        if base_date is None:
            continue

        repeats = ev.get("repeats", False)
        repeat_freq = ev.get("repeat_freq", ev.get("rrule_freq", ""))
        is_all_day = ev.get("all_day", ev.get("is_all_day", False))
        exdates = set(ev.get("exdates", []))

        h_s, m_s = (0, 0) if is_all_day else _parse_hhmm(ev.get("start", ev.get("raw_start", "00:00")))
        h_e, m_e = (0, 0) if is_all_day else _parse_hhmm(ev.get("end", ev.get("raw_end", "00:00")))

        base_dt = datetime.datetime(base_date.year, base_date.month, base_date.day, h_s, m_s)
        if repeats and repeat_freq:
            occ_dts = _expand_rrule(base_dt, is_all_day, {"freq": repeat_freq.upper(), "interval": 1}, exdates, range_start, range_end)
        elif range_start <= base_date <= range_end and date_str not in exdates:
            occ_dts = [base_dt]
        else:
            occ_dts = []

        attachments = _normalize_attachments(ev.get("attachments", []))
        notifications = ev.get("notifications", [])

        for occ_dt in occ_dts:
            occ_date = occ_dt.date()
            start_utc: int | None = None
            end_utc: int | None = None
            if not is_all_day:
                start_local = datetime.datetime(occ_date.year, occ_date.month, occ_date.day, h_s, m_s, tzinfo=local_zi)
                end_local = datetime.datetime(occ_date.year, occ_date.month, occ_date.day, h_e, m_e, tzinfo=local_zi)
                start_utc = int(start_local.astimezone(datetime.timezone.utc).timestamp())
                end_utc = int(end_local.astimezone(datetime.timezone.utc).timestamp())

            result.append(LocalEvent(
                master_uid=master_uid,
                occ_date_str=occ_date.isoformat(),
                color=ev.get("color", "#1565c0"),
                title=ev.get("title", ev.get("summary", "")),
                is_all_day=is_all_day,
                start_utc=start_utc,
                end_utc=end_utc,
                repeats=repeats,
                repeat_freq=repeat_freq.upper() if repeat_freq else "",
                join_link=ev.get("join_link", ""),
                location=ev.get("location", ""),
                description=ev.get("description", ""),
                attachments=attachments,
                notifications=notifications,
            ).to_cache_dict(tz_name))

    return result
