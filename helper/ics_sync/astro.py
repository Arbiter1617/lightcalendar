"""Astronomical event calculations (lunar phases, equinoxes, and solstices)."""

from __future__ import annotations

import datetime
import math
from typing import Any

from . import config, parser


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

    JDE = (
        2451550.09766
        + 29.530588861 * k
        + 0.00015437 * T2
        - 0.000000150 * T3
        + 0.00000000073 * T4
    )

    M = math.radians(2.5534 + 29.10535670 * k - 0.0000014 * T2 - 0.00000011 * T3)
    Mp = math.radians(
        201.5643
        + 385.81693528 * k
        + 0.0107582 * T2
        + 0.00001238 * T3
        - 0.000000058 * T4
    )
    F = math.radians(
        160.7108
        + 390.67050284 * k
        - 0.0016118 * T2
        - 0.00000227 * T3
        + 0.000000011 * T4
    )
    Omega = math.radians(124.7746 - 1.56375588 * k + 0.0020672 * T2 + 0.00000215 * T3)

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

    if quarter in (0, 2):
        # New Moon (0) and Full Moon (2) share 18 trailing terms, differing only in leading coefficients.
        c0, c1, c2, c3, c4, c5, c6 = (
            (-0.40720, 0.17241, 0.01608, 0.01039, 0.00739, -0.00514, 0.00208)
            if quarter == 0 else
            (-0.40614, 0.17302, 0.01614, 0.01043, 0.00734, -0.00515, 0.00209)
        )
        corr = (
            c0 * math.sin(Mp)
            + c1 * E * math.sin(M)
            + c2 * math.sin(2 * Mp)
            + c3 * math.sin(2 * F)
            + c4 * E * math.sin(Mp - M)
            + c5 * E * math.sin(Mp + M)
            + c6 * E * E * math.sin(2 * M)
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
    else:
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
        W = (
            0.00306
            - 0.00038 * E * math.cos(M)
            + 0.00026 * math.cos(Mp)
            - 0.00002 * math.cos(Mp - M)
            + 0.00002 * math.cos(Mp + M)
            + 0.00002 * math.cos(2 * F)
        )
        if quarter == 3:
            W = -W
        corr += W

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


class AstroEvent(parser.BaseCalendarEvent):
    """Astronomical event occurrence (lunar phase, equinox, or solstice)."""

    source_type = "astronomical"
    default_feed_id = "astronomical"
    default_feed_name = "Astronomical"
    default_all_day = True

    def __init__(self, kind: str, idx: int, color: str, title: str, dt: datetime.datetime) -> None:
        date_str = dt.date().isoformat()
        uid = f"astro:{kind}:{idx}:{date_str}"
        super().__init__(
            master_uid=uid,
            occ_date_str=date_str,
            title=title,
            color=color,
            description=f"{title} at ~{dt.strftime('%H:%M')} UTC",
        )


def _compute_lunar_phases(range_start: datetime.date, range_end: datetime.date) -> list[dict[str, Any]]:
    """Compute all lunar phases (New, Q1, Full, Q3) in the date range."""
    phases: list[dict[str, Any]] = []
    phase_names = {0: "New Moon", 1: "First Quarter", 2: "Full Moon", 3: "Last Quarter"}

    start_year = range_start.year + (range_start.timetuple().tm_yday / 365.25) - 0.1
    end_year = range_end.year + (range_end.timetuple().tm_yday / 365.25) + 0.1

    year = start_year - 0.05
    while year < end_year + 0.1:
        for q in range(4):
            dt = _jde_to_datetime(_moon_phase_jde(year, q))
            if range_start <= dt.date() <= range_end:
                phases.append(AstroEvent("lunar", q, "#546e7a", phase_names[q], dt).to_cache_dict())
        year += 1.0 / 12.3685

    seen: set[str] = set()
    return [p for p in phases if not (p["uid"] in seen or seen.add(p["uid"]))]


def _equinox_solstice_jde(year: int, season: int) -> float:
    """Compute the JDE of an equinox or solstice (0=Mar, 1=Jun, 2=Sep, 3=Dec)."""
    Y = (year - 2000) / 1000.0
    coeffs = (
        (2451623.80984, 365242.37404, 0.05169, -0.00411, -0.00057),
        (2451716.56767, 365241.62603, 0.00325, 0.00888, -0.00030),
        (2451810.21715, 365242.01767, -0.11575, 0.00337, 0.00078),
        (2451900.05952, 365242.74049, -0.06223, -0.00823, 0.00032),
    )[season]
    JDE0 = coeffs[0] + coeffs[1] * Y + coeffs[2] * Y**2 + coeffs[3] * Y**3 + coeffs[4] * Y**4

    T = (JDE0 - 2451545.0) / 36525.0
    W = math.radians(35999.373 * T - 2.47)
    delta_lambda = 1 + 0.0334 * math.cos(W) + 0.0007 * math.cos(2 * W)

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
    S = sum(A_coeff * math.cos(math.radians(B_deg + C_deg * T)) for A_coeff, B_deg, C_deg in _terms)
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
            dt = _jde_to_datetime(_equinox_solstice_jde(year, s))
            if range_start <= dt.date() <= range_end:
                events.append(AstroEvent("season", s, "#e67e22", season_names[s], dt).to_cache_dict())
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
