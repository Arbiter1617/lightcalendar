"""Persistent alarms.ics read/write helpers."""

from __future__ import annotations

import datetime
import urllib.parse
from typing import Any

from . import config, parser, storage, utils

def _write_alarms_ics(events: list[dict[str, Any]]) -> None:
    """Serialise alarm event dicts back to RFC 5545 and write alarms.ics atomically."""
    lines: list[str] = [
        "BEGIN:VCALENDAR\r\n",
        "VERSION:2.0\r\n",
        "PRODID:-//Light Calendar//Alarms//EN\r\n",
    ]
    for ev in events:
        lines.append("BEGIN:VEVENT\r\n")
        lines.append(f"UID:{ev.get('uid', '')}\r\n")
        title_val = ev.get("title", ev.get("summary", ""))
        lines.append(f"SUMMARY:{parser._ics_escape(title_val)}\r\n")
        date_str = ev.get("date", "")
        is_all_day = ev.get("is_all_day", ev.get("all_day", False))
        d = date_str.replace("-", "")
        if is_all_day:
            lines.append(f"DTSTART;VALUE=DATE:{d}\r\n")
            lines.append(f"DTEND;VALUE=DATE:{d}\r\n")
        else:
            raw_start = ev.get("raw_start") or ev.get("start") or "00:00"
            raw_end = ev.get("raw_end") or ev.get("end") or "00:00"
            sh, sm = raw_start.split(":")[:2] if ":" in raw_start else ("00", "00")
            eh, em = raw_end.split(":")[:2] if ":" in raw_end else ("00", "00")
            lines.append(f"DTSTART:{d}T{sh.zfill(2)}{sm.zfill(2)}00\r\n")
            lines.append(f"DTEND:{d}T{eh.zfill(2)}{em.zfill(2)}00\r\n")
        if ev.get("description"):
            lines.append(f"DESCRIPTION:{parser._ics_escape(ev['description'])}\r\n")
        if ev.get("location"):
            lines.append(f"LOCATION:{parser._ics_escape(ev['location'])}\r\n")
        if ev.get("join_link"):
            lines.append(f"URL:{ev['join_link']}\r\n")
        if ev.get("color"):
            lines.append(f"COLOR:{ev['color']}\r\n")
        for att in parser._normalize_attachments(ev.get("attachments", [])):
            p = att["path"]
            uri = p if p.startswith(("http://", "https://", "file://")) else f"file://{urllib.parse.quote(p)}"
            lines.append(f"ATTACH:{uri}\r\n")
        repeat_freq = ev.get("repeat_freq") or ev.get("rrule_freq") or ""
        if ev.get("repeats") and repeat_freq:
            lines.append(f"RRULE:FREQ={repeat_freq.upper()}\r\n")
        for exdate in ev.get("exdates", []):
            lines.append(f"EXDATE;VALUE=DATE:{exdate.replace('-', '')}\r\n")
        for mins in ev.get("notifications", []):
            lines.append("BEGIN:VALARM\r\n")
            lines.append("ACTION:DISPLAY\r\n")
            lines.append(f"TRIGGER:-PT{int(mins)}M\r\n")
            lines.append(f"DESCRIPTION:{parser._ics_escape(title_val or 'Alarm')}\r\n")
            lines.append("END:VALARM\r\n")
        lines.append("END:VEVENT\r\n")
    lines.append("END:VCALENDAR\r\n")
    storage._atomic_write_text(config.ALARMS_ICS_FILE, "".join(lines))


def _load_alarm_events() -> list[dict[str, Any]]:
    """Parse alarms.ics and return as alarm event dicts."""
    if not config.ALARMS_ICS_FILE.is_file():
        return []
    with open(config.ALARMS_ICS_FILE, "r", encoding="utf-8", errors="replace") as fh:
        text = fh.read()
    raw = parser.parse_ics_file(text)
    result = []
    local_zi = utils._resolve_tzinfo(None)
    for ev in raw:
        dtstart = ev.get("dtstart")
        dtend = ev.get("dtend")
        is_all_day = ev.get("is_all_day", False)
        is_floating = ev.get("is_floating", True)
        if dtstart and not is_all_day and not is_floating:
            dtstart = dtstart.astimezone(local_zi)
        if dtend and not is_all_day and not ev.get("is_floating_end", is_floating):
            dtend = dtend.astimezone(local_zi)
        date_str = dtstart.date().isoformat() if dtstart else ""
        raw_start = dtstart.strftime("%H:%M") if dtstart and not is_all_day else "00:00"
        raw_end = dtend.strftime("%H:%M") if dtend and not is_all_day else raw_start
        result.append({
            "uid": ev.get("uid", ""),
            "title": ev.get("summary", ""),
            "color": ev.get("color", "#c62828"),
            "date": date_str,
            "all_day": is_all_day,
            "is_all_day": is_all_day,
            "start": raw_start,
            "raw_start": raw_start,
            "end": raw_end,
            "raw_end": raw_end,
            "join_link": ev.get("url", ""),
            "location": ev.get("location", ""),
            "description": ev.get("description", ""),
            "attachments": parser._normalize_attachments(ev.get("attachments", [])),
            "notifications": ev.get("alarms", []),
            "repeats": bool(ev.get("rrule")),
            "repeat_freq": ev.get("rrule", {}).get("freq", "") if ev.get("rrule") else "",
            "exdates": ev.get("exdates", []),
            "source_type": "alarm",
        })
    return result
