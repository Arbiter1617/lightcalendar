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


def _parse_ics_datetime_ext(prop_line: str) -> tuple[datetime.datetime | None, bool, bool]:
    """
    Parse a DTSTART / DTEND / EXDATE property line.

    Returns (datetime_utc_or_naive, is_all_day, is_floating).
    - VALUE=DATE  → (naive date at midnight, True, False)
    - TZID=…      → (UTC datetime, False, False)
    - trailing Z  → (UTC datetime, False, False)
    - bare        → (naive wall-clock datetime, False, True)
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
            params[k.upper()] = v

    # VALUE=DATE → all-day, floating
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
        try:
            zi = zoneinfo.ZoneInfo(tzid)
            dt = dt.replace(tzinfo=zi).astimezone(datetime.timezone.utc)
            return dt, False, False
        except (KeyError, Exception):
            return dt.replace(tzinfo=datetime.timezone.utc), False, False

    # Bare (no Z, no TZID): floating wall-clock time
    return dt, False, True


def _parse_ics_datetime(prop_line: str) -> tuple[datetime.datetime | None, bool]:
    """
    Parse a DTSTART / DTEND / EXDATE property line.

    Returns (datetime_utc_or_naive, is_all_day).
    """
    dt, is_all_day, is_floating = _parse_ics_datetime_ext(prop_line)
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
    Handles VEVENT, RRULE, EXDATE, RECURRENCE-ID, VALARM, and VTIMEZONE awareness.
    """
    ics_text = _unfold_ics(ics_text)
    lines = ics_text.splitlines()

    events: list[dict[str, Any]] = []
    in_vevent = False
    in_valarm = False
    current: dict[str, Any] = {}
    alarms: list[int] = []

    for line in lines:
        stripped = line.strip()
        upper = stripped.upper()

        if upper == "BEGIN:VEVENT":
            in_vevent = True
            current = {}
            alarms = []
            continue
        if upper == "END:VEVENT":
            in_vevent = False
            current["alarms"] = alarms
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
            dt, is_allday, is_floating = _parse_ics_datetime_ext(stripped)
            if dt is not None and is_floating and dt.tzinfo is None:
                dt = dt.replace(tzinfo=datetime.timezone.utc)
            current["dtstart"] = dt
            current["is_all_day"] = is_allday
            current["is_floating"] = is_floating
        elif prop_upper == "DTEND":
            dt, _, is_floating_end = _parse_ics_datetime_ext(stripped)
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
            # URL values may contain colons after the scheme
            current["url"] = val if ":" not in val else stripped.split(":", 1)[1]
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
            dt, _ = _parse_ics_datetime(stripped)
            if dt:
                current.setdefault("exdates", []).append(dt.date().isoformat() if hasattr(dt, "date") else "")
        elif prop_upper == "RECURRENCE-ID":
            dt, _ = _parse_ics_datetime(stripped)
            current["recurrence_id"] = dt

    return events


# ICS to cache-event conversion

def _ics_events_to_cache(
    raw_events: list[dict[str, Any]],
    feed_id: str,
    feed_name: str,
    color: str,
    tz_name: str | None,
    floating_as_local: bool = False,
    range_start: datetime.date | None = None,
    range_end: datetime.date | None = None,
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

        # Duration for recurring events
        duration_secs = 0
        if dtstart and dtend:
            d1 = dtstart if dtstart.tzinfo else dtstart.replace(tzinfo=datetime.timezone.utc)
            d2 = dtend if dtend.tzinfo else dtend.replace(tzinfo=datetime.timezone.utc)
            duration_secs = int((d2 - d1).total_seconds())
        if duration_secs < 0:
            duration_secs = 0

        # Gather occurrence datetimes
        if rrule and rrule.get("freq"):
            occurrences = _expand_rrule(dtstart, is_all_day, rrule, exdates, range_start, range_end)
        else:
            ev_date = dtstart.date() if hasattr(dtstart, "date") else dtstart
            if range_start <= ev_date <= range_end and ev_date.isoformat() not in exdates:
                occurrences = [dtstart]
            else:
                occurrences = []

        for occ_dt in occurrences:
            occ_date = occ_dt.date() if hasattr(occ_dt, "date") else occ_dt
            occ_date_str = occ_date.isoformat()

            # Check if there's a RECURRENCE-ID override for this occurrence
            override = overrides.get((uid, occ_date_str))
            if override:
                occ_ev = override
                occ_dtstart = occ_ev.get("dtstart", occ_dt)
                occ_dtend = occ_ev.get("dtend")
                occ_summary = occ_ev.get("summary", summary)
                occ_desc = occ_ev.get("description", description)
                occ_loc = occ_ev.get("location", location)
                occ_url = occ_ev.get("url", url)
                occ_allday = occ_ev.get("is_all_day", is_all_day)
                occ_floating = occ_ev.get("is_floating", is_floating)
                occ_alarms = occ_ev.get("alarms", alarms)
                occ_color = occ_ev.get("color") or ev_color
                occ_attachments = _normalize_attachments(occ_ev.get("attachments", [])) or attachments
            else:
                occ_dtstart = occ_dt
                occ_dtend = None
                occ_summary = summary
                occ_desc = description
                occ_loc = location
                occ_url = url
                occ_allday = is_all_day
                occ_floating = is_floating
                occ_alarms = alarms
                occ_color = ev_color
                occ_attachments = attachments

            # Compute UTC epochs
            if occ_allday:
                start_utc = None
                end_utc = None
                start_time_display = ""
                end_time_display = ""
                raw_start = "00:00"
                raw_end = "00:00"
                sort_key = "00:00"
            else:
                if floating_as_local and occ_floating:
                    local_zi = utils._resolve_tzinfo(tz_name)
                    occ_aware = occ_dtstart.replace(tzinfo=local_zi).astimezone(datetime.timezone.utc)
                else:
                    occ_aware = occ_dtstart
                    if occ_aware.tzinfo is None:
                        occ_aware = occ_aware.replace(tzinfo=datetime.timezone.utc)
                start_utc = int(occ_aware.timestamp())

                if occ_dtend:
                    if floating_as_local and occ_floating:
                        local_zi = utils._resolve_tzinfo(tz_name)
                        end_aware = occ_dtend.replace(tzinfo=local_zi).astimezone(datetime.timezone.utc)
                    else:
                        end_aware = occ_dtend
                        if end_aware.tzinfo is None:
                            end_aware = end_aware.replace(tzinfo=datetime.timezone.utc)
                    end_utc = int(end_aware.timestamp())
                elif dtend is not None:
                    end_utc = start_utc + duration_secs
                else:
                    end_utc = start_utc + 3600  # default 1h

                start_time_display, raw_start, sort_key = utils._epoch_to_display(start_utc, tz_name)
                end_time_display, raw_end, _ = utils._epoch_to_display(end_utc, tz_name)

            has_rrule = bool(rrule and rrule.get("freq"))
            repeat_freq = rrule.get("freq", "") if has_rrule else ""
            occurrence_uid = f"{uid}:{occ_date_str}" if has_rrule else uid

            result.append({
                "uid": occurrence_uid,
                "master_uid": uid,
                "source_type": "ics",
                "feed_id": feed_id,
                "feed_name": feed_name,
                "color": occ_color,
                "title": occ_summary,
                "date": occ_date_str,
                "start_utc": start_utc,
                "end_utc": end_utc,
                "start_time": start_time_display,
                "end_time": end_time_display,
                "raw_start": raw_start,
                "raw_end": raw_end,
                "sort_key": sort_key,
                "is_all_day": occ_allday,
                "repeats": has_rrule,
                "repeat_freq": repeat_freq,
                "join_link": occ_url,
                "location": occ_loc,
                "description": occ_desc,
                "attachments": occ_attachments,
                "notifications": occ_alarms if occ_alarms else [],
            })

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
        title = ev.get("title", ev.get("summary", ""))
        color = ev.get("color", "#1565c0")
        date_str = ev.get("date", "")
        repeats = ev.get("repeats", False)
        repeat_freq = ev.get("repeat_freq", ev.get("rrule_freq", ""))
        is_all_day = ev.get("all_day", ev.get("is_all_day", False))
        raw_start = ev.get("start", ev.get("raw_start", "00:00"))
        raw_end = ev.get("end", ev.get("raw_end", "00:00"))
        join_link = ev.get("join_link", "")
        location = ev.get("location", "")
        description = ev.get("description", "")
        attachments = _normalize_attachments(ev.get("attachments", []))
        notifications = ev.get("notifications", [])
        exdates = set(ev.get("exdates", []))

        base_date = utils._parse_date(date_str)
        if base_date is None:
            continue

        # Compute occurrences
        if repeats and repeat_freq:
            rrule = {"freq": repeat_freq.upper(), "interval": 1}
            if is_all_day:
                base_dt = datetime.datetime(base_date.year, base_date.month, base_date.day)
            else:
                h, m = 0, 0
                parts = raw_start.split(":")
                if len(parts) == 2:
                    try:
                        h, m = int(parts[0]), int(parts[1])
                    except ValueError:
                        pass
                base_dt = datetime.datetime(base_date.year, base_date.month, base_date.day, h, m)
            occ_dts = _expand_rrule(base_dt, is_all_day, rrule, exdates, range_start, range_end)
        else:
            if range_start <= base_date <= range_end and date_str not in exdates:
                if is_all_day:
                    occ_dts = [datetime.datetime(base_date.year, base_date.month, base_date.day)]
                else:
                    h, m = 0, 0
                    parts = raw_start.split(":")
                    if len(parts) == 2:
                        try:
                            h, m = int(parts[0]), int(parts[1])
                        except ValueError:
                            pass
                    occ_dts = [datetime.datetime(base_date.year, base_date.month, base_date.day, h, m)]
            else:
                occ_dts = []

        for occ_dt in occ_dts:
            occ_date = occ_dt.date()
            occ_date_str = occ_date.isoformat()

            if is_all_day:
                start_utc = None
                end_utc = None
                st_display = ""
                et_display = ""
                sort_key = "00:00"
                r_start = "00:00"
                r_end = "00:00"
            else:
                h_s, m_s = 0, 0
                parts = raw_start.split(":")
                if len(parts) == 2:
                    try:
                        h_s, m_s = int(parts[0]), int(parts[1])
                    except ValueError:
                        pass
                h_e, m_e = 0, 0
                parts = raw_end.split(":")
                if len(parts) == 2:
                    try:
                        h_e, m_e = int(parts[0]), int(parts[1])
                    except ValueError:
                        pass

                start_local = datetime.datetime(occ_date.year, occ_date.month, occ_date.day, h_s, m_s, tzinfo=local_zi)
                end_local = datetime.datetime(occ_date.year, occ_date.month, occ_date.day, h_e, m_e, tzinfo=local_zi)
                start_utc = int(start_local.astimezone(datetime.timezone.utc).timestamp())
                end_utc = int(end_local.astimezone(datetime.timezone.utc).timestamp())

                st_display, r_start, sort_key = utils._epoch_to_display(start_utc, tz_name)
                et_display, r_end, _ = utils._epoch_to_display(end_utc, tz_name)

            occ_uid = f"{master_uid}:{occ_date_str}" if repeats else master_uid

            result.append({
                "uid": occ_uid,
                "master_uid": master_uid,
                "source_type": "local",
                "feed_id": "local",
                "feed_name": "Local",
                "color": color,
                "title": title,
                "date": occ_date_str,
                "start_utc": start_utc,
                "end_utc": end_utc,
                "start_time": st_display if not is_all_day else "",
                "end_time": et_display if not is_all_day else "",
                "raw_start": r_start if not is_all_day else "00:00",
                "raw_end": r_end if not is_all_day else "00:00",
                "sort_key": sort_key,
                "is_all_day": is_all_day,
                "repeats": repeats,
                "repeat_freq": repeat_freq.upper() if repeat_freq else "",
                "join_link": join_link,
                "location": location,
                "description": description,
                "attachments": attachments,
                "notifications": notifications,
            })

    return result
