"""Tests for holidays, astronomical events, and timezones."""

from __future__ import annotations

import datetime
import json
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

