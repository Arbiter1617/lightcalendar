"""Google Public Holiday preset URL resolution from country codes or IANA timezones."""

from __future__ import annotations

import re
import urllib.parse

from . import timezones, utils
from .astro import _compute_astronomical_events  # noqa: F401
from .timezones import _list_timezones, _parse_iso6709_coord  # noqa: F401

_GOOGLE_HOLIDAY_SLUGS: dict[str, str] = {
    "AE": "en.ae.official",
    "AR": "en.ar.official",
    "AU": "en.australian.official",
    "BR": "en.brazilian.official",
    "CA": "en.canadian.official",
    "CH": "en.ch.official",
    "CN": "en.china.official",
    "DE": "en.german.official",
    "ES": "en.spain.official",
    "FR": "en.french.official",
    "GB": "en.uk.official",
    "ID": "en.indonesian.official",
    "IE": "en.irish.official",
    "IN": "en.indian.official",
    "IT": "en.italian.official",
    "JP": "en.japanese.official",
    "KR": "en.south_korea.official",
    "MX": "en.mexican.official",
    "NL": "en.dutch.official",
    "NO": "en.norwegian.official",
    "NZ": "en.new_zealand.official",
    "PL": "en.polish.official",
    "RU": "en.russian.official",
    "SA": "en.sa.official",
    "SE": "en.swedish.official",
    "SG": "en.singapore.official",
    "TH": "en.th.official",
    "TR": "en.turkish.official",
    "US": "en.usa.official",
    "VN": "en.vietnamese.official",
}


def _resolve_holiday_country(region: str, tz_name: str | None = None) -> str:
    """Resolve an explicit country code or 'auto' (via active/local IANA TZ) to ISO alpha-2."""
    cleaned = (region or "").strip()
    if cleaned and cleaned.lower() != "auto":
        code = cleaned.upper()
        return code if re.fullmatch(r"[A-Z]{2}", code) else ""

    tz_id = (tz_name or "").strip()
    if not tz_id or tz_id.lower() == "local":
        tz_id = utils._get_local_iana_id()
    if not tz_id:
        return ""
    return timezones._tz_country_map().get(tz_id, "")


def _holiday_ics_url(slug: str) -> str:
    """Build the public Google Calendar ICS URL for a Google holiday slug."""
    cid = urllib.parse.quote(f"{slug}#holiday@group.v.calendar.google.com", safe="")
    return f"https://calendar.google.com/calendar/ical/{cid}/public/basic.ics"


def _candidate_holiday_urls(country: str) -> list[str]:
    """Return candidate Google Public Holiday ICS URLs in priority order for *country*."""
    code = country.strip().upper()
    if not re.fullmatch(r"[A-Z]{2}", code):
        return []
    mapped = _GOOGLE_HOLIDAY_SLUGS.get(code)
    if mapped:
        return [_holiday_ics_url(mapped)]

    candidates = [f"en.{code.lower()}.official"]
    country_name = timezones._load_iso3166_countries().get(code, "")
    if country_name:
        slug_name = re.sub(r"[^a-z0-9]+", "_", country_name.lower()).strip("_")
        if slug_name:
            candidates.append(f"en.{slug_name}.official")
    candidates.append(f"en.{code.lower()}")
    urls: list[str] = []
    for slug in candidates:
        url = _holiday_ics_url(slug)
        if url not in urls:
            urls.append(url)
    return urls


def _resolve_holiday_preset(region: str, tz_name: str | None = None) -> tuple[str, str, list[str]]:
    """Return (country_code, feed_display_name, candidate_urls) for a country code or 'auto'."""
    code = _resolve_holiday_country(region, tz_name)
    if not code:
        return "", "", []
    iso_names = timezones._load_iso3166_countries()
    label = timezones._COUNTRY_NAME_OVERRIDES.get(code, iso_names.get(code, code))
    return code, f"Holidays ({label})", _candidate_holiday_urls(code)
