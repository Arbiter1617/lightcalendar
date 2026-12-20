"""Tests for Google holiday presets, astronomical events, and timezones."""

from __future__ import annotations

import datetime
import unittest
from unittest import mock

from helpers import TempDataDirMixin, ics_sync


class TestHolidaysAndTimezones(TempDataDirMixin, unittest.TestCase):
    def test_07_add_holiday_preset_feed_and_astronomical(self) -> None:
        year = datetime.date.today().year
        cn_ics = (
            "BEGIN:VCALENDAR\r\n"
            "VERSION:2.0\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:cn-ny@google.com\r\n"
            f"DTSTART;VALUE=DATE:{year}0101\r\n"
            f"DTEND;VALUE=DATE:{year}0102\r\n"
            "SUMMARY:New Year's Day\r\n"
            "END:VEVENT\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:cn-qm@google.com\r\n"
            f"DTSTART;VALUE=DATE:{year}0405\r\n"
            f"DTEND;VALUE=DATE:{year}0406\r\n"
            "SUMMARY:Qing Ming Jie\r\n"
            "END:VEVENT\r\n"
            "END:VCALENDAR\r\n"
        )
        with mock.patch.object(
            ics_sync.fetcher,
            "_download_ics",
            side_effect=lambda url, dest, etag="", lm="": (
                dest.write_text(cn_ics, encoding="utf-8") or True, '"h-etag"', "", ""
            ),
        ):
            code, res = self.run_cli(["add-holiday-feed", "--region", "auto", "--timezone", "Asia/Shanghai"])
        self.assertEqual(code, 0)
        self.assertEqual(res["action"], "feed-added")
        self.assertEqual(len(res["feeds"]), 1)
        feed = res["feeds"][0]
        self.assertEqual(feed["name"], "Holidays (China)")
        self.assertIn("en.china.official", feed["url"])
        self.assertEqual(feed["auto_minutes"], 1440)
        self.assertEqual(feed["status"], "ok")

        code, cache = self.run_cli(["read-cache", "--timezone", "Asia/Shanghai"])
        self.assertEqual(code, 0)
        titles = {e["title"] for e in cache["events"] if e["feed_id"] == feed["id"]}
        self.assertTrue(titles.issubset({"New Year's Day", "Qing Ming Jie"}))

        astro = ics_sync._compute_astronomical_events()
        self.assertGreater(len(astro), 0)
        astro_types = {a["source_type"] for a in astro}
        self.assertEqual(astro_types, {"astronomical"})

    def test_08_timezones_iso6709_and_list(self) -> None:
        lat, lon = ics_sync._parse_iso6709_coord("+404251-0740023")
        self.assertAlmostEqual(lat, 40.7142, places=3)
        self.assertAlmostEqual(lon, -74.0064, places=3)

        tzs = ics_sync._list_timezones()
        self.assertGreater(len(tzs), 10)
        self.assertIn("tz", tzs[0])
        self.assertIn("region", tzs[0])
        by_id = {t["id"]: t for t in tzs}
        if "Asia/Kolkata" in by_id:
            self.assertEqual(by_id["Asia/Kolkata"]["country"], "IN")
            self.assertEqual(by_id["Asia/Kolkata"]["country_name"], "India")
        if "Europe/London" in by_id:
            self.assertEqual(by_id["Europe/London"]["country_name"], "United Kingdom")
            self.assertIn("UK", by_id["Europe/London"]["search_terms"])
        if "America/New_York" in by_id:
            self.assertIn("United States", by_id["America/New_York"]["search_terms"])

    def test_09_google_holiday_country_resolution_and_presets(self) -> None:
        self.assertEqual(ics_sync.holidays._resolve_holiday_country("none"), "")
        self.assertEqual(ics_sync.holidays._resolve_holiday_country("in", "America/New_York"), "IN")
        self.assertEqual(ics_sync.holidays._resolve_holiday_country("auto", "Asia/Kolkata"), "IN")
        self.assertEqual(ics_sync.holidays._resolve_holiday_country("auto", "Asia/Tokyo"), "JP")
        with mock.patch.object(ics_sync.utils, "_get_local_iana_id", return_value="America/New_York"):
            self.assertEqual(ics_sync.holidays._resolve_holiday_country("auto", "Local"), "US")

        code_none, res_none = self.run_cli(["add-holiday-feed", "--region", "none"])
        self.assertEqual(code_none, 0)
        self.assertEqual(res_none["action"], "none")
        self.assertEqual(res_none["feeds"], [])

        code, label, urls = ics_sync.holidays._resolve_holiday_preset("IN")
        self.assertEqual(code, "IN")
        self.assertEqual(label, "Holidays (India)")
        self.assertEqual(
            urls,
            ["https://calendar.google.com/calendar/ical/en.indian.official%23holiday%40group.v.calendar.google.com/public/basic.ics"],
        )
