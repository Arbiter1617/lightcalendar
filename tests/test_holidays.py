"""Tests for holidays, astronomical events, and timezones."""

from __future__ import annotations

import datetime
import json
import pathlib
import stat
import threading
import unittest
from unittest import mock

from helpers import TempDataDirMixin, _b64_json, _b64_str, ics_sync


class TestHolidaysAndTimezones(TempDataDirMixin, unittest.TestCase):
    def test_07_builtin_holidays_and_astronomical(self) -> None:
        year = datetime.date.today().year
        holidays = ics_sync._compute_holiday_events(
            "us",
            range_start=datetime.date(year, 1, 1),
            range_end=datetime.date(year, 12, 31),
        )
        self.assertGreater(len(holidays), 0)
        names = {h["title"] for h in holidays}
        self.assertIn("New Year's Day", names)
        self.assertIn("Christmas Day", names)

        win_start, win_end = ics_sync.config.default_window()
        win_holidays = ics_sync._compute_holiday_events("us")
        for ev in win_holidays:
            ev_d = datetime.date.fromisoformat(ev["date"])
            self.assertGreaterEqual(ev_d, win_start)
            self.assertLessEqual(ev_d, win_end)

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

    def test_09_us_floating_holidays_2026_and_kholidays_prefix(self) -> None:
        floating = {name: dt for dt, name in ics_sync.holidays._floating_holidays_us(2026)}
        self.assertEqual(floating["Martin Luther King Jr. Day"], datetime.date(2026, 1, 19))
        self.assertEqual(floating["Presidents' Day"], datetime.date(2026, 2, 16))
        self.assertEqual(floating["Memorial Day"], datetime.date(2026, 5, 25))
        self.assertEqual(floating["Labor Day"], datetime.date(2026, 9, 7))
        self.assertEqual(floating["Columbus Day"], datetime.date(2026, 10, 12))
        self.assertEqual(floating["Thanksgiving Day"], datetime.date(2026, 11, 26))

        kdir = pathlib.Path(self._tmp.name) / "kholidays_plan2"
        kdir.mkdir()
        (kdir / "holiday_in1_other").write_text("1/1 WrongPrefix\n", encoding="utf-8")
        (kdir / "holiday_in_hi").write_text("1/26 HindiDay\n", encoding="utf-8")
        (kdir / "holiday_in_en-gb").write_text("8/15 Independence Day\n", encoding="utf-8")

        orig_path = ics_sync.holidays.pathlib.Path
        def _fake_path(arg: str):
            if arg == "/usr/share/kf6/kholidays/plan2/":
                return kdir
            return orig_path(arg)

        with mock.patch.object(ics_sync.holidays.pathlib, "Path", side_effect=_fake_path):
            loaded = ics_sync.holidays._load_holidays("in")
        self.assertEqual(loaded, [(8, 15, "Independence Day")])

