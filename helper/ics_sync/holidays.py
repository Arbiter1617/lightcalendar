"""Astronomical events, built-in/kholidays national holidays, and timezone listing."""

from __future__ import annotations

import datetime
import math
import pathlib
import re
import zoneinfo
from typing import Any

from . import config, utils

def _jde(year: int, month: int, day: float) -> float:
    """Julian Day Number from calendar date (Meeus Ch.7)."""
    if month <= 2:
        year -= 1
        month += 12
    A = year // 100
    B = 2 - A + A // 4
    return int(365.25 * (year + 4716)) + int(30.6001 * (month + 1)) + day + B - 1524.5


def _jde_to_datetime(jd: float) -> datetime.datetime:
    """Convert Julian Day Number back to a UTC datetime."""
    jd = jd + 0.5
    Z = int(jd)
    F = jd - Z
    if Z < 2299161:
        A = Z
    else:
        alpha = int((Z - 1867216.25) / 36524.25)
        A = Z + 1 + alpha - alpha // 4
    B = A + 1524
    C = int((B - 122.1) / 365.25)
    D = int(365.25 * C)
    E = int((B - D) / 30.6001)

    day_frac = B - D - int(30.6001 * E) + F
    day = int(day_frac)
    frac = day_frac - day

    month = E - 1 if E < 14 else E - 13
    year = C - 4716 if month > 2 else C - 4715

    hours = frac * 24.0
    h = int(hours)
    mins = (hours - h) * 60.0
    m = int(mins)
    s = int((mins - m) * 60.0)

    try:
        return datetime.datetime(year, month, day, h, m, s, tzinfo=datetime.timezone.utc)
    except (ValueError, OverflowError):
        return datetime.datetime(year, month, max(1, min(day, 28)), tzinfo=datetime.timezone.utc)


def _moon_phase_jde(year: float, quarter: int) -> float:
    """
    Compute the JDE of a moon phase using Meeus Ch.49.

    *year* is the approximate decimal year, *quarter* is:
      0 = New Moon, 1 = First Quarter, 2 = Full Moon, 3 = Last Quarter.

    Returns the Julian Ephemeris Day of that phase.
    """
    k = math.floor((year - 2000.0) * 12.3685)
    k += quarter / 4.0

    T = k / 1236.85
    T2 = T * T
    T3 = T2 * T
    T4 = T3 * T

    JDE = (2451550.09766 + 29.530588861 * k
           + 0.00015437 * T2
           - 0.000000150 * T3
           + 0.00000000073 * T4)

    # Sun's mean anomaly
    M = math.radians(2.5534 + 29.10535670 * k
                     - 0.0000014 * T2
                     - 0.00000011 * T3)
    # Moon's mean anomaly
    Mp = math.radians(201.5643 + 385.81693528 * k
                      + 0.0107582 * T2
                      + 0.00001238 * T3
                      - 0.000000058 * T4)
    # Moon's argument of latitude
    F = math.radians(160.7108 + 390.67050284 * k
                     - 0.0016118 * T2
                     - 0.00000227 * T3
                     + 0.000000011 * T4)
    # Longitude of ascending node
    Omega = math.radians(124.7746 - 1.56375588 * k
                         + 0.0020672 * T2
                         + 0.00000215 * T3)

    # Planetary arguments
    A1 = math.radians(299.77 + 132.8475848 * k - 0.009173 * T2)
    A2 = math.radians(251.88 + 0.016321 * k)
    A3 = math.radians(251.83 + 26.651886 * k)
    A4 = math.radians(349.42 + 36.412478 * k)
    A5 = math.radians(84.66 + 18.206239 * k)
    A6 = math.radians(141.74 + 53.303771 * k)
    A7 = math.radians(207.14 + 2.453732 * k)
    A8 = math.radians(154.84 + 7.306860 * k)
    A9 = math.radians(34.52 + 27.261239 * k)
    A10 = math.radians(207.19 + 0.121824 * k)
    A11 = math.radians(291.34 + 1.844379 * k)
    A12 = math.radians(161.72 + 24.198154 * k)
    A13 = math.radians(239.56 + 25.513099 * k)
    A14 = math.radians(331.55 + 3.592518 * k)

    E = 1.0 - 0.002516 * T - 0.0000074 * T2

    if quarter == 0:  # New Moon
        corr = (
            -0.40720 * math.sin(Mp)
            + 0.17241 * E * math.sin(M)
            + 0.01608 * math.sin(2 * Mp)
            + 0.01039 * math.sin(2 * F)
            + 0.00739 * E * math.sin(Mp - M)
            - 0.00514 * E * math.sin(Mp + M)
            + 0.00208 * E * E * math.sin(2 * M)
            - 0.00111 * math.sin(Mp - 2 * F)
            - 0.00057 * math.sin(Mp + 2 * F)
            + 0.00056 * E * math.sin(2 * Mp + M)
            - 0.00042 * math.sin(3 * Mp)
            + 0.00042 * E * math.sin(M + 2 * F)
            + 0.00038 * E * math.sin(M - 2 * F)
            - 0.00024 * E * math.sin(2 * Mp - M)
            - 0.00017 * math.sin(Omega)
            - 0.00007 * math.sin(Mp + 2 * M)
            + 0.00004 * math.sin(2 * Mp - 2 * F)
            + 0.00004 * math.sin(3 * M)
            + 0.00003 * math.sin(Mp + M - 2 * F)
            + 0.00003 * math.sin(2 * Mp + 2 * F)
            - 0.00003 * math.sin(Mp + M + 2 * F)
            + 0.00003 * math.sin(Mp - M + 2 * F)
            - 0.00002 * math.sin(Mp - M - 2 * F)
            - 0.00002 * math.sin(3 * Mp + M)
            + 0.00002 * math.sin(4 * Mp)
        )
    elif quarter == 2:  # Full Moon
        corr = (
            -0.40614 * math.sin(Mp)
            + 0.17302 * E * math.sin(M)
            + 0.01614 * math.sin(2 * Mp)
            + 0.01043 * math.sin(2 * F)
            + 0.00734 * E * math.sin(Mp - M)
            - 0.00515 * E * math.sin(Mp + M)
            + 0.00209 * E * E * math.sin(2 * M)
            - 0.00111 * math.sin(Mp - 2 * F)
            - 0.00057 * math.sin(Mp + 2 * F)
            + 0.00056 * E * math.sin(2 * Mp + M)
            - 0.00042 * math.sin(3 * Mp)
            + 0.00042 * E * math.sin(M + 2 * F)
            + 0.00038 * E * math.sin(M - 2 * F)
            - 0.00024 * E * math.sin(2 * Mp - M)
            - 0.00017 * math.sin(Omega)
            - 0.00007 * math.sin(Mp + 2 * M)
            + 0.00004 * math.sin(2 * Mp - 2 * F)
            + 0.00004 * math.sin(3 * M)
            + 0.00003 * math.sin(Mp + M - 2 * F)
            + 0.00003 * math.sin(2 * Mp + 2 * F)
            - 0.00003 * math.sin(Mp + M + 2 * F)
            + 0.00003 * math.sin(Mp - M + 2 * F)
            - 0.00002 * math.sin(Mp - M - 2 * F)
            - 0.00002 * math.sin(3 * Mp + M)
            + 0.00002 * math.sin(4 * Mp)
        )
    else:  # First/Last Quarter
        corr = (
            -0.62801 * math.sin(Mp)
            + 0.17172 * E * math.sin(M)
            - 0.01183 * E * math.sin(Mp + M)
            + 0.00862 * math.sin(2 * Mp)
            + 0.00804 * math.sin(2 * F)
            + 0.00454 * E * math.sin(Mp - M)
            + 0.00204 * E * E * math.sin(2 * M)
            - 0.00180 * math.sin(Mp - 2 * F)
            - 0.00070 * math.sin(Mp + 2 * F)
            - 0.00040 * math.sin(3 * Mp)
            - 0.00034 * E * math.sin(2 * Mp - M)
            + 0.00032 * E * math.sin(M + 2 * F)
            + 0.00032 * E * math.sin(M - 2 * F)
            - 0.00028 * E * E * math.sin(Mp + 2 * M)
            + 0.00027 * E * math.sin(2 * Mp + M)
            - 0.00017 * math.sin(Omega)
            - 0.00005 * math.sin(Mp - M - 2 * F)
            + 0.00004 * math.sin(2 * Mp + 2 * F)
            - 0.00004 * math.sin(Mp + M + 2 * F)
            + 0.00004 * math.sin(Mp - 2 * M)
            + 0.00003 * math.sin(Mp + M - 2 * F)
            + 0.00003 * math.sin(3 * M)
            + 0.00002 * math.sin(2 * Mp - 2 * F)
            + 0.00002 * math.sin(Mp - M + 2 * F)
            - 0.00002 * math.sin(3 * Mp + M)
        )
        W = 0.00306 - 0.00038 * E * math.cos(M) + 0.00026 * math.cos(Mp) \
            - 0.00002 * math.cos(Mp - M) + 0.00002 * math.cos(Mp + M) \
            + 0.00002 * math.cos(2 * F)
        if quarter == 3:
            W = -W
        corr += W

    # Additional corrections
    add_corr = (
        0.000325 * math.sin(A1)
        + 0.000165 * math.sin(A2)
        + 0.000164 * math.sin(A3)
        + 0.000126 * math.sin(A4)
        + 0.000110 * math.sin(A5)
        + 0.000062 * math.sin(A6)
        + 0.000060 * math.sin(A7)
        + 0.000056 * math.sin(A8)
        + 0.000047 * math.sin(A9)
        + 0.000042 * math.sin(A10)
        + 0.000040 * math.sin(A11)
        + 0.000037 * math.sin(A12)
        + 0.000035 * math.sin(A13)
        + 0.000023 * math.sin(A14)
    )

    return JDE + corr + add_corr


def _compute_lunar_phases(range_start: datetime.date, range_end: datetime.date) -> list[dict[str, Any]]:
    """Compute all lunar phases (New, Q1, Full, Q3) in the date range."""
    phases: list[dict[str, Any]] = []
    phase_names = {0: "New Moon", 1: "First Quarter", 2: "Full Moon", 3: "Last Quarter"}

    # Iterate through approximate lunation months
    start_year = range_start.year + (range_start.timetuple().tm_yday / 365.25) - 0.1
    end_year = range_end.year + (range_end.timetuple().tm_yday / 365.25) + 0.1

    year = start_year - 0.05
    while year < end_year + 0.1:
        for q in range(4):
            jd = _moon_phase_jde(year, q)
            dt = _jde_to_datetime(jd)
            d = dt.date()
            if range_start <= d <= range_end:
                phases.append({
                    "uid": f"astro:lunar:{q}:{d.isoformat()}",
                    "master_uid": f"astro:lunar:{q}:{d.isoformat()}",
                    "source_type": "astronomical",
                    "feed_id": "astronomical",
                    "feed_name": "Astronomical",
                    "color": "#546e7a",
                    "title": phase_names[q],
                    "date": d.isoformat(),
                    "start_utc": None,
                    "end_utc": None,
                    "start_time": "",
                    "end_time": "",
                    "raw_start": "00:00",
                    "raw_end": "00:00",
                    "sort_key": "00:00",
                    "is_all_day": True,
                    "repeats": False,
                    "repeat_freq": "",
                    "join_link": "",
                    "location": "",
                    "description": f"{phase_names[q]} at ~{dt.strftime('%H:%M')} UTC",
                    "attachments": [],
                    "notifications": [],
                })
        year += 1.0 / 12.3685  # roughly one lunation


    # Deduplicate by uid (phases near boundaries could double)
    seen: set[str] = set()
    deduped: list[dict[str, Any]] = []
    for p in phases:
        if p["uid"] not in seen:
            seen.add(p["uid"])
            deduped.append(p)
    return deduped


def _equinox_solstice_jde(year: int, season: int) -> float:
    """
    Compute the JDE of an equinox or solstice using Meeus Ch.27.

    season: 0=March equinox, 1=June solstice, 2=September equinox, 3=December solstice
    """
    Y = (year - 2000) / 1000.0

    if season == 0:  # March equinox
        JDE0 = (2451623.80984 + 365242.37404 * Y + 0.05169 * Y**2
                - 0.00411 * Y**3 - 0.00057 * Y**4)
    elif season == 1:  # June solstice
        JDE0 = (2451716.56767 + 365241.62603 * Y + 0.00325 * Y**2
                + 0.00888 * Y**3 - 0.00030 * Y**4)
    elif season == 2:  # September equinox
        JDE0 = (2451810.21715 + 365242.01767 * Y - 0.11575 * Y**2
                + 0.00337 * Y**3 + 0.00078 * Y**4)
    else:  # December solstice
        JDE0 = (2451900.05952 + 365242.74049 * Y - 0.06223 * Y**2
                - 0.00823 * Y**3 + 0.00032 * Y**4)

    T = (JDE0 - 2451545.0) / 36525.0
    W = math.radians(35999.373 * T - 2.47)
    delta_lambda = 1 + 0.0334 * math.cos(W) + 0.0007 * math.cos(2 * W)

    # Table 27.C periodic terms
    S = 0
    _terms = [
        (485, 324.96, 1934.136), (203, 337.23, 32964.467), (199, 342.08, 20.186),
        (182, 27.85, 445267.112), (156, 73.14, 45036.886), (136, 171.52, 22518.443),
        (77, 222.54, 65928.934), (74, 296.72, 3034.906), (70, 243.58, 9037.513),
        (58, 119.81, 33718.147), (52, 297.17, 150.678), (50, 21.02, 2281.226),
        (45, 247.54, 29929.562), (44, 325.15, 31555.956), (29, 60.93, 4443.417),
        (18, 155.12, 67555.328), (17, 288.79, 4562.452), (16, 198.04, 62894.029),
        (14, 199.76, 31436.921), (12, 95.39, 14577.848), (12, 287.11, 31931.756),
        (12, 320.81, 34777.259), (9, 227.73, 1222.114), (8, 15.45, 16859.074),
    ]
    for A_coeff, B_deg, C_deg in _terms:
        S += A_coeff * math.cos(math.radians(B_deg + C_deg * T))

    return JDE0 + (S * 0.00001) / delta_lambda


def _compute_seasons(range_start: datetime.date, range_end: datetime.date) -> list[dict[str, Any]]:
    """Compute solstices and equinoxes in the date range."""
    season_names = {
        0: "Vernal Equinox",
        1: "Summer Solstice",
        2: "Autumnal Equinox",
        3: "Winter Solstice",
    }
    events: list[dict[str, Any]] = []

    for year in range(range_start.year, range_end.year + 1):
        for s in range(4):
            jd = _equinox_solstice_jde(year, s)
            dt = _jde_to_datetime(jd)
            d = dt.date()
            if range_start <= d <= range_end:
                events.append({
                    "uid": f"astro:season:{s}:{d.isoformat()}",
                    "master_uid": f"astro:season:{s}:{d.isoformat()}",
                    "source_type": "astronomical",
                    "feed_id": "astronomical",
                    "feed_name": "Astronomical",
                    "color": "#e67e22",
                    "title": season_names[s],
                    "date": d.isoformat(),
                    "start_utc": None,
                    "end_utc": None,
                    "start_time": "",
                    "end_time": "",
                    "raw_start": "00:00",
                    "raw_end": "00:00",
                    "sort_key": "00:00",
                    "is_all_day": True,
                    "repeats": False,
                    "repeat_freq": "",
                    "join_link": "",
                    "location": "",
                    "description": f"{season_names[s]} at ~{dt.strftime('%H:%M')} UTC",
                    "attachments": [],
                    "notifications": [],
                })
    return events


def _compute_astronomical_events(
    lunar_enabled: bool = True,
    seasons_enabled: bool = True,
    range_start: datetime.date | None = None,
    range_end: datetime.date | None = None,
) -> list[dict[str, Any]]:
    """Compute selected astronomical events (lunar phases and/or seasons)."""
    def_start, def_end = config.default_window()
    r_start = range_start or def_start
    r_end = range_end or def_end
    events: list[dict[str, Any]] = []
    if lunar_enabled:
        events.extend(_compute_lunar_phases(r_start, r_end))
    if seasons_enabled:
        events.extend(_compute_seasons(r_start, r_end))
    return events


# National Holidays

# Built-in holiday definitions for major countries.
# Each entry: (month, day, name).  Fixed-date holidays only for simplicity.
# Easter-based / floating holidays are computed dynamically.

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


def _floating_holidays_us(year: int) -> list[tuple[datetime.date, str]]:
    """Compute US floating holidays."""
    results: list[tuple[datetime.date, str]] = []
    # MLK Day: 3rd Monday of January
    jan1 = datetime.date(year, 1, 1)
    offset = (7 - jan1.weekday()) % 7  # days to first Monday
    if offset == 0:
        offset = 7
    mlk = jan1 + datetime.timedelta(days=offset - 1 + 14)
    # Actually: 3rd Monday = first Monday + 14 days
    first_mon = jan1 + datetime.timedelta(days=(7 - jan1.weekday()) % 7)
    if first_mon.weekday() != 0:
        first_mon = jan1 + datetime.timedelta(days=(0 - jan1.weekday()) % 7)
    mlk = first_mon + datetime.timedelta(weeks=2)
    results.append((mlk, "Martin Luther King Jr. Day"))

    # Presidents' Day: 3rd Monday of February
    feb1 = datetime.date(year, 2, 1)
    first_mon = feb1 + datetime.timedelta(days=(0 - feb1.weekday()) % 7)
    if first_mon < feb1:
        first_mon += datetime.timedelta(weeks=1)
    pres = first_mon + datetime.timedelta(weeks=2)
    results.append((pres, "Presidents' Day"))

    # Memorial Day: last Monday of May
    may31 = datetime.date(year, 5, 31)
    mem = may31 - datetime.timedelta(days=(may31.weekday() - 0) % 7)
    results.append((mem, "Memorial Day"))

    # Labor Day: 1st Monday of September
    sep1 = datetime.date(year, 9, 1)
    first_mon = sep1 + datetime.timedelta(days=(0 - sep1.weekday()) % 7)
    if first_mon < sep1:
        first_mon += datetime.timedelta(weeks=1)
    results.append((first_mon, "Labor Day"))

    # Columbus Day: 2nd Monday of October
    oct1 = datetime.date(year, 10, 1)
    first_mon = oct1 + datetime.timedelta(days=(0 - oct1.weekday()) % 7)
    if first_mon < oct1:
        first_mon += datetime.timedelta(weeks=1)
    col = first_mon + datetime.timedelta(weeks=1)
    results.append((col, "Columbus Day"))

    # Thanksgiving: 4th Thursday of November
    nov1 = datetime.date(year, 11, 1)
    first_thu = nov1 + datetime.timedelta(days=(3 - nov1.weekday()) % 7)
    if first_thu < nov1:
        first_thu += datetime.timedelta(weeks=1)
    thanks = first_thu + datetime.timedelta(weeks=3)
    results.append((thanks, "Thanksgiving Day"))

    return results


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
    """
    Parse a KDE kholidays plan2 file for fixed-date holidays.
    Format: each line like:
      "1/1  New Year's Day"
    or more complex formats.  We handle the simple M/D cases.
    """
    holidays: list[tuple[int, int, str]] = []
    try:
        with open(filepath, "r", encoding="utf-8", errors="replace") as fh:
            for line in fh:
                line = line.strip()
                if not line or line.startswith("#") or line.startswith(":"):
                    continue
                # Try to match  "small"  M/D  "Name"  or  M/D  Name
                # Common format: "1 january"  or  "january 1" or "1/1 Name"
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
    """
    Load holidays for a country.  First tries KDE kholidays plan2 files,
    then falls back to built-in definitions.
    """
    kholidays_dir = pathlib.Path("/usr/share/kf6/kholidays/plan2/")
    country_upper = country.upper()

    # Try kholidays
    if kholidays_dir.is_dir():
        # Look for files matching the country code
        for f in sorted(kholidays_dir.iterdir()):
            fname = f.name.lower()
            if country_upper.lower() in fname and f.is_file():
                parsed = _parse_kholidays_file(f)
                if parsed:
                    return parsed

    # Fallback to built-in
    return _BUILTIN_HOLIDAYS.get(country_upper, [])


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
    events: list[dict[str, Any]] = []
    seen_uids: set[str] = set()

    for year in range(r_start.year, r_end.year + 1):
        # Fixed-date holidays
        for month, day, name in fixed_holidays:
            try:
                d = datetime.date(year, month, day)
            except ValueError:
                continue
            if r_start <= d <= r_end:
                uid = f"holiday:{country}:{d.isoformat()}:{utils._hex_id(name, 6)}"
                if uid not in seen_uids:
                    seen_uids.add(uid)
                    events.append(_make_holiday_event(uid, name, d, country))

        # Floating holidays (US-specific)
        if country.upper() == "US":
            for d, name in _floating_holidays_us(year):
                if r_start <= d <= r_end:
                    uid = f"holiday:{country}:{d.isoformat()}:{utils._hex_id(name, 6)}"
                    if uid not in seen_uids:
                        seen_uids.add(uid)
                        events.append(_make_holiday_event(uid, name, d, country))

        # Easter-related holidays
        for d, name in _easter_holidays(year, country.upper()):
            if r_start <= d <= r_end:
                uid = f"holiday:{country}:{d.isoformat()}:{utils._hex_id(name, 6)}"
                if uid not in seen_uids:
                    seen_uids.add(uid)
                    events.append(_make_holiday_event(uid, name, d, country))

    return events


def _make_holiday_event(uid: str, name: str, d: datetime.date, country: str) -> dict[str, Any]:
    return {
        "uid": uid,
        "master_uid": uid,
        "source_type": "holiday",
        "feed_id": "holiday",
        "feed_name": f"Holidays ({country.upper()})",
        "color": "#2e7d32",
        "title": name,
        "date": d.isoformat(),
        "start_utc": None,
        "end_utc": None,
        "start_time": "",
        "end_time": "",
        "raw_start": "00:00",
        "raw_end": "00:00",
        "sort_key": "00:00",
        "is_all_day": True,
        "repeats": False,
        "repeat_freq": "",
        "join_link": "",
        "location": "",
        "description": f"National holiday ({country.upper()})",
        "attachments": [],
        "notifications": [],
    }


def _parse_iso6709_coord(s: str) -> tuple[float, float]:
    """
    Parse ISO 6709 coordinates like '+2518+05518' or '+404251-0740023'.
    Returns (lat, lon) as decimal degrees.
    """
    # Determine format: ±DDMM±DDDMM or ±DDMMSS±DDDMMSS
    # Find the second sign (start of longitude)
    second_sign = -1
    for i in range(1, len(s)):
        if s[i] in ('+', '-'):
            second_sign = i
            break

    if second_sign == -1:
        return 0.0, 0.0

    lat_str = s[:second_sign]
    lon_str = s[second_sign:]

    def _parse_part(part: str, is_lon: bool) -> float:
        sign = -1 if part[0] == '-' else 1
        digits = part[1:]
        if is_lon:
            # ±DDDMM or ±DDDMMSS
            if len(digits) >= 7:  # DDDMMSS
                return sign * (int(digits[:3]) + int(digits[3:5]) / 60.0 + int(digits[5:7]) / 3600.0)
            elif len(digits) >= 5:  # DDDMM
                return sign * (int(digits[:3]) + int(digits[3:5]) / 60.0)
            else:
                return sign * float(digits)
        else:
            # ±DDMM or ±DDMMSS
            if len(digits) >= 6:  # DDMMSS
                return sign * (int(digits[:2]) + int(digits[2:4]) / 60.0 + int(digits[4:6]) / 3600.0)
            elif len(digits) >= 4:  # DDMM
                return sign * (int(digits[:2]) + int(digits[2:4]) / 60.0)
            else:
                return sign * float(digits)

    try:
        lat = _parse_part(lat_str, False)
        lon = _parse_part(lon_str, True)
        return round(lat, 4), round(lon, 4)
    except (ValueError, IndexError):
        return 0.0, 0.0


_COUNTRY_NAME_OVERRIDES: dict[str, str] = {
    "GB": "United Kingdom",
    "KR": "South Korea",
    "KP": "North Korea",
}

_COUNTRY_ALIASES: dict[str, str] = {
    "AE": "UAE",
    "GB": "UK Britain Great Britain England Scotland Wales",
    "KP": "Korea DPRK",
    "KR": "Korea",
    "RU": "Russian Federation",
    "US": "USA America United States of America",
}


def _load_iso3166_countries() -> dict[str, str]:
    """Load ISO 3166-1 alpha-2 country names from /usr/share/zoneinfo/iso3166.tab."""
    iso_file = pathlib.Path("/usr/share/zoneinfo/iso3166.tab")
    mapping: dict[str, str] = {}
    if not iso_file.is_file():
        return mapping
    try:
        with open(iso_file, "r", encoding="utf-8") as fh:
            for line in fh:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                parts = line.split("\t", 1)
                if len(parts) == 2:
                    mapping[parts[0].strip().upper()] = parts[1].strip()
    except OSError:
        pass
    return mapping


def _list_timezones() -> list[dict[str, Any]]:
    """Parse /usr/share/zoneinfo/zone1970.tab and iso3166.tab into a JSON-friendly list."""
    zone_file = pathlib.Path("/usr/share/zoneinfo/zone1970.tab")
    iso_names = _load_iso3166_countries()
    result: list[dict[str, Any]] = []
    now_utc = datetime.datetime.now(datetime.timezone.utc)

    def _offset_for(tz_key: str) -> int:
        try:
            off = now_utc.astimezone(zoneinfo.ZoneInfo(tz_key)).utcoffset()
            return int(off.total_seconds()) if off is not None else 0
        except (KeyError, Exception):
            return 0

    if not zone_file.is_file():
        try:
            available = sorted(zoneinfo.available_timezones())
            for tz in available:
                parts = tz.split("/", 1)
                region = parts[0] if len(parts) > 1 else ""
                city = parts[1].replace("_", " ") if len(parts) > 1 else parts[0]
                result.append({
                    "id": tz,
                    "tz": tz,
                    "country": "",
                    "country_name": "",
                    "search_terms": "",
                    "region": region,
                    "city": city.split("/")[-1],
                    "lat": 0.0,
                    "lon": 0.0,
                    "offset_sec": _offset_for(tz),
                })
        except Exception:
            pass
        return result

    with open(zone_file, "r", encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split("\t")
            if len(parts) < 3:
                continue
            codes = [c.strip().upper() for c in parts[0].split(",") if c.strip()]
            coords = parts[1]
            tz_name = parts[2]
            comment = parts[3].strip() if len(parts) >= 4 else ""
            country = codes[0] if codes else ""

            primary_raw = iso_names.get(country, country)
            country_name = _COUNTRY_NAME_OVERRIDES.get(country, primary_raw)

            terms: list[str] = []
            for c in codes:
                terms.append(c)
                if c in _COUNTRY_NAME_OVERRIDES:
                    terms.append(_COUNTRY_NAME_OVERRIDES[c])
                if c in iso_names:
                    terms.append(iso_names[c])
                if c in _COUNTRY_ALIASES:
                    terms.append(_COUNTRY_ALIASES[c])
            if comment:
                terms.append(comment)

            lat, lon = _parse_iso6709_coord(coords)
            tz_parts = tz_name.split("/", 1)
            region = tz_parts[0] if len(tz_parts) > 1 else ""
            city = tz_parts[-1].replace("_", " ")

            result.append({
                "id": tz_name,
                "tz": tz_name,
                "country": country,
                "country_name": country_name,
                "search_terms": " ".join(terms),
                "region": region,
                "city": city,
                "lat": lat,
                "lon": lon,
                "offset_sec": _offset_for(tz_name),
            })

    return result
