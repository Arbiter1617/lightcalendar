"""Built-in and KDE kholidays national holiday event generation."""

from __future__ import annotations

import datetime
import pathlib
import re
from typing import Any

from . import config, parser, utils
from .astro import _compute_astronomical_events  # noqa: F401
from .timezones import _list_timezones, _parse_iso6709_coord  # noqa: F401

_BUILTIN_HOLIDAYS: dict[str, list[tuple[int, int, str]]] = {
    "US": [
        (1, 1, "New Year's Day"),
        (6, 19, "Juneteenth"),
        (7, 4, "Independence Day"),
        (11, 11, "Veterans Day"),
        (12, 25, "Christmas Day"),
    ],
    "IN": [
        (1, 1, "New Year's Day"),
        (1, 26, "Republic Day"),
        (8, 15, "Independence Day"),
        (10, 2, "Gandhi Jayanti"),
        (12, 25, "Christmas Day"),
    ],
    "GB": [
        (1, 1, "New Year's Day"),
        (12, 25, "Christmas Day"),
        (12, 26, "Boxing Day"),
    ],
    "DE": [
        (1, 1, "Neujahr"),
        (5, 1, "Tag der Arbeit"),
        (10, 3, "Tag der Deutschen Einheit"),
        (12, 25, "1. Weihnachtstag"),
        (12, 26, "2. Weihnachtstag"),
    ],
    "CA": [
        (1, 1, "New Year's Day"),
        (7, 1, "Canada Day"),
        (12, 25, "Christmas Day"),
        (12, 26, "Boxing Day"),
    ],
    "AU": [
        (1, 1, "New Year's Day"),
        (1, 26, "Australia Day"),
        (4, 25, "Anzac Day"),
        (12, 25, "Christmas Day"),
        (12, 26, "Boxing Day"),
    ],
    "JP": [
        (1, 1, "元日 (New Year's Day)"),
        (2, 11, "建国記念の日 (National Foundation Day)"),
        (2, 23, "天皇誕生日 (Emperor's Birthday)"),
        (4, 29, "昭和の日 (Shōwa Day)"),
        (5, 3, "憲法記念日 (Constitution Day)"),
        (5, 4, "みどりの日 (Greenery Day)"),
        (5, 5, "こどもの日 (Children's Day)"),
        (8, 11, "山の日 (Mountain Day)"),
        (11, 3, "文化の日 (Culture Day)"),
        (11, 23, "勤労感謝の日 (Labour Thanksgiving Day)"),
    ],
    "FR": [
        (1, 1, "Jour de l'An"),
        (5, 1, "Fête du Travail"),
        (5, 8, "Victoire 1945"),
        (7, 14, "Fête nationale"),
        (8, 15, "Assomption"),
        (11, 1, "Toussaint"),
        (11, 11, "Armistice"),
        (12, 25, "Noël"),
    ],
}


def _easter_date(year: int) -> datetime.date:
    """Compute Easter Sunday using the Anonymous Gregorian algorithm."""
    a = year % 19
    b = year // 100
    c = year % 100
    d = b // 4
    e = b % 4
    f = (b + 8) // 25
    g = (b - f + 1) // 3
    h = (19 * a + b - d - g + 15) % 30
    i = c // 4
    k = c % 4
    l = (32 + 2 * e + 2 * i - h - k) % 7
    m = (a + 11 * h + 22 * l) // 451
    month = (h + l - 7 * m + 114) // 31
    day = ((h + l - 7 * m + 114) % 31) + 1
    return datetime.date(year, month, day)


def _nth_weekday_of_month(year: int, month: int, weekday: int, nth: int) -> datetime.date:
    """Return the nth occurrence (1-based) of *weekday* (0=Mon..6=Sun) in a month."""
    first = datetime.date(year, month, 1)
    first_match = first + datetime.timedelta(days=(weekday - first.weekday()) % 7)
    return first_match + datetime.timedelta(weeks=nth - 1)


def _last_weekday_of_month(year: int, month: int, weekday: int) -> datetime.date:
    """Return the last occurrence of *weekday* (0=Mon..6=Sun) in a month."""
    next_month = datetime.date(year + 1, 1, 1) if month == 12 else datetime.date(year, month + 1, 1)
    last_day = next_month - datetime.timedelta(days=1)
    return last_day - datetime.timedelta(days=(last_day.weekday() - weekday) % 7)


def _floating_holidays_us(year: int) -> list[tuple[datetime.date, str]]:
    """Compute US floating holidays."""
    return [
        (_nth_weekday_of_month(year, 1, 0, 3), "Martin Luther King Jr. Day"),
        (_nth_weekday_of_month(year, 2, 0, 3), "Presidents' Day"),
        (_last_weekday_of_month(year, 5, 0), "Memorial Day"),
        (_nth_weekday_of_month(year, 9, 0, 1), "Labor Day"),
        (_nth_weekday_of_month(year, 10, 0, 2), "Columbus Day"),
        (_nth_weekday_of_month(year, 11, 3, 4), "Thanksgiving Day"),
    ]


def _easter_holidays(year: int, country: str) -> list[tuple[datetime.date, str]]:
    """Compute Easter-related holidays for supported countries."""
    easter = _easter_date(year)
    results: list[tuple[datetime.date, str]] = []

    if country in ("US", "GB", "CA", "AU", "DE", "FR"):
        results.append((easter - datetime.timedelta(days=2), "Good Friday"))
        results.append((easter, "Easter Sunday"))
        results.append((easter + datetime.timedelta(days=1), "Easter Monday"))

    if country in ("DE", "FR"):
        results.append((easter + datetime.timedelta(days=39), "Ascension Day"))
        results.append((easter + datetime.timedelta(days=49), "Whit Sunday"))
        results.append((easter + datetime.timedelta(days=50), "Whit Monday"))

    return results


def _parse_kholidays_file(filepath: pathlib.Path) -> list[tuple[int, int, str]]:
    """Parse a KDE kholidays plan2 file for fixed-date M/D holidays."""
    holidays: list[tuple[int, int, str]] = []
    try:
        with open(filepath, "r", encoding="utf-8", errors="replace") as fh:
            for line in fh:
                line = line.strip()
                if not line or line.startswith("#") or line.startswith(":"):
                    continue
                m = re.match(r'^"?(\d{1,2})[/\-](\d{1,2})"?\s+(.+)', line)
                if m:
                    month_val = int(m.group(1))
                    day_val = int(m.group(2))
                    name = m.group(3).strip().strip('"')
                    if 1 <= month_val <= 12 and 1 <= day_val <= 31:
                        holidays.append((month_val, day_val, name))
    except (OSError, IOError):
        pass
    return holidays


def _load_holidays(country: str) -> list[tuple[int, int, str]]:
    """Load holidays for a country from KDE kholidays plan2 files or built-in definitions."""
    kholidays_dir = pathlib.Path("/usr/share/kf6/kholidays/plan2/")
    country_upper = country.upper()
    prefix = f"holiday_{country_upper.lower()}_"

    if kholidays_dir.is_dir():
        matches = [
            f for f in sorted(kholidays_dir.iterdir())
            if f.is_file() and f.name.lower().startswith(prefix)
        ]
        matches.sort(key=lambda p: (0 if "_en" in p.name.lower() else 1, p.name.lower()))
        for f in matches:
            parsed = _parse_kholidays_file(f)
            if parsed:
                return parsed

    return _BUILTIN_HOLIDAYS.get(country_upper, [])


class HolidayEvent(parser.BaseCalendarEvent):
    """National holiday occurrence generated from kholidays or built-in dates."""

    source_type = "holiday"
    default_feed_id = "holiday"
    default_color = "#2e7d32"
    default_all_day = True

    def __init__(self, uid: str, name: str, d: datetime.date, country: str) -> None:
        code = country.upper()
        super().__init__(
            master_uid=uid,
            occ_date_str=d.isoformat(),
            title=name,
            feed_name=f"Holidays ({code})",
            description=f"National holiday ({code})",
        )


def _compute_holiday_events(
    country: str,
    range_start: datetime.date | None = None,
    range_end: datetime.date | None = None,
) -> list[dict[str, Any]]:
    """Generate holiday events for the expansion window."""
    def_start, def_end = config.default_window()
    r_start = range_start or def_start
    r_end = range_end or def_end

    fixed_holidays = _load_holidays(country)
    country_upper = country.upper()
    events: list[dict[str, Any]] = []
    seen_uids: set[str] = set()

    for year in range(r_start.year, r_end.year + 1):
        candidates: list[tuple[datetime.date, str]] = []
        for month, day, name in fixed_holidays:
            try:
                candidates.append((datetime.date(year, month, day), name))
            except ValueError:
                continue
        if country_upper == "US":
            candidates.extend(_floating_holidays_us(year))
        candidates.extend(_easter_holidays(year, country_upper))

        for d, name in candidates:
            if r_start <= d <= r_end:
                uid = f"holiday:{country}:{d.isoformat()}:{utils._hex_id(name, 6)}"
                if uid not in seen_uids:
                    seen_uids.add(uid)
                    events.append(HolidayEvent(uid, name, d, country).to_cache_dict())

    return events
