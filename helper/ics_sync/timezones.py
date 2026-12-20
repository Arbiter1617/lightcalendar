"""IANA timezone geolocation, country search indexing, and listing."""

from __future__ import annotations

import datetime
import pathlib
import zoneinfo
from typing import Any


def _parse_iso6709_coord(s: str) -> tuple[float, float]:
    """
    Parse ISO 6709 coordinates like '+2518+05518' or '+404251-0740023'.
    Returns (lat, lon) as decimal degrees.
    """
    second_sign = next((i for i in range(1, len(s)) if s[i] in ("+", "-")), -1)
    if second_sign == -1:
        return 0.0, 0.0

    def _parse_part(part: str, deg_len: int) -> float:
        sign = -1 if part[0] == "-" else 1
        digits = part[1:]
        if len(digits) >= deg_len + 4:
            return sign * (int(digits[:deg_len]) + int(digits[deg_len:deg_len + 2]) / 60.0 + int(digits[deg_len + 2:deg_len + 4]) / 3600.0)
        if len(digits) >= deg_len + 2:
            return sign * (int(digits[:deg_len]) + int(digits[deg_len:deg_len + 2]) / 60.0)
        return sign * float(digits)

    try:
        lat = _parse_part(s[:second_sign], 2)
        lon = _parse_part(s[second_sign:], 3)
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


def _tz_country_map() -> dict[str, str]:
    """Return a map from IANA timezone ID to primary ISO 3166-1 alpha-2 country code."""
    zone_file = pathlib.Path("/usr/share/zoneinfo/zone1970.tab")
    mapping: dict[str, str] = {}
    if not zone_file.is_file():
        return mapping
    try:
        with open(zone_file, "r", encoding="utf-8") as fh:
            for line in fh:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                parts = line.split("\t")
                if len(parts) >= 3:
                    codes = [c.strip().upper() for c in parts[0].split(",") if c.strip()]
                    if codes:
                        mapping[parts[2]] = codes[0]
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
