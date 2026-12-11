"""Tests for ICS parsing and RRULE expansion."""

from __future__ import annotations

import datetime
import json
import stat
import threading
import unittest
from unittest import mock

from helpers import TempDataDirMixin, _b64_json, _b64_str, ics_sync


class TestParser(TempDataDirMixin, unittest.TestCase):
    def test_02_parse_ics_basic_folded_and_valarm(self) -> None:
        ics = (
            "BEGIN:VCALENDAR\r\n"
            "VERSION:2.0\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:evt-100@example.com\r\n"
            "SUMMARY:Design\\, Review\\; Session\r\n"
            " and Follow-up\r\n"
            "DESCRIPTION:Line1\\nLine2\r\n"
            "DTSTART;TZID=UTC:20261129T100000\r\n"
            "DTEND;TZID=UTC:20261129T113000\r\n"
            "COLOR:#33b679\r\n"
            "ATTACH:file:///tmp/agenda.pdf\r\n"
            "BEGIN:VALARM\r\n"
            "ACTION:DISPLAY\r\n"
            "TRIGGER:-PT15M\r\n"
            "END:VALARM\r\n"
            "BEGIN:VALARM\r\n"
            "ACTION:DISPLAY\r\n"
            "TRIGGER:-PT0M\r\n"
            "END:VALARM\r\n"
            "END:VEVENT\r\n"
            "END:VCALENDAR\r\n"
        )
        events = ics_sync.parse_ics_file(ics)
        self.assertEqual(len(events), 1)
        ev = events[0]
        self.assertEqual(ev["uid"], "evt-100@example.com")
        self.assertEqual(ev["summary"], "Design, Review; Sessionand Follow-up")
        self.assertEqual(ev["description"], "Line1\nLine2")
        self.assertEqual(ev["color"], "#33b679")
        self.assertEqual(ev["attachments"], ["/tmp/agenda.pdf"])
        self.assertEqual(ev["alarms"], [15, 0])
        self.assertFalse(ev["is_all_day"])
        self.assertEqual(ev["dtstart"], datetime.datetime(2026, 11, 29, 10, 0, tzinfo=datetime.timezone.utc))
        self.assertEqual(ev["dtend"], datetime.datetime(2026, 11, 29, 11, 30, tzinfo=datetime.timezone.utc))


    def test_03_rrule_expansion_exdate_and_recurrence_override(self) -> None:
        base_day = datetime.date.today()
        day1 = base_day.strftime("%Y%m%d")
        day2 = (base_day + datetime.timedelta(days=1)).strftime("%Y%m%d")
        day3 = (base_day + datetime.timedelta(days=2)).strftime("%Y%m%d")
        ics = (
            "BEGIN:VCALENDAR\r\n"
            "VERSION:2.0\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:rec-1@example.com\r\n"
            "SUMMARY:Daily Standup\r\n"
            f"DTSTART:{day1}T090000Z\r\n"
            f"DTEND:{day1}T091500Z\r\n"
            "RRULE:FREQ=DAILY;COUNT=3\r\n"
            f"EXDATE;VALUE=DATE:{day2}\r\n"
            "END:VEVENT\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:rec-1@example.com\r\n"
            f"RECURRENCE-ID:{day3}T090000Z\r\n"
            "SUMMARY:Extended Standup\r\n"
            f"DTSTART:{day3}T093000Z\r\n"
            f"DTEND:{day3}T100000Z\r\n"
            "END:VEVENT\r\n"
            "END:VCALENDAR\r\n"
        )
        raw = ics_sync.parse_ics_file(ics)
        expanded = ics_sync._ics_events_to_cache(raw, "feed1", "Work", "#4285f4", "UTC")
        # 3 occurrences minus 1 EXDATE = 2
        self.assertEqual(len(expanded), 2)
        self.assertEqual(expanded[0]["title"], "Daily Standup")
        self.assertEqual(expanded[0]["date"], base_day.isoformat())
        self.assertEqual(expanded[1]["title"], "Extended Standup")
        self.assertEqual(expanded[1]["date"], (base_day + datetime.timedelta(days=2)).isoformat())
        self.assertEqual(expanded[1]["master_uid"], "rec-1@example.com")
        self.assertTrue(expanded[1]["uid"].startswith("rec-1@example.com:"))

    def test_13_teams_windows_tzid_vtimezone_and_join_urls(self) -> None:
        ics = (
            "BEGIN:VCALENDAR\r\n"
            "VERSION:2.0\r\n"
            "BEGIN:VTIMEZONE\r\n"
            "TZID:X-Custom-Plus3\r\n"
            "BEGIN:STANDARD\r\n"
            "TZOFFSETFROM:+0300\r\n"
            "TZOFFSETTO:+0300\r\n"
            "END:STANDARD\r\n"
            "END:VTIMEZONE\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:teams-win-tz@example.com\r\n"
            "SUMMARY:Teams Architecture Sync\r\n"
            'DTSTART;TZID="India Standard Time":20261201T093000\r\n'
            'DTEND;TZID="India Standard Time":20261201T103000\r\n'
            "X-MICROSOFT-SKYPETEAMSMEETINGURL:https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc\r\n"
            "END:VEVENT\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:custom-vtz-meet@example.com\r\n"
            "SUMMARY:Design Review\r\n"
            "DTSTART;TZID=X-Custom-Plus3:20261201T120000\r\n"
            "DTEND;TZID=X-Custom-Plus3:20261201T130000\r\n"
            "DESCRIPTION:Join via https://meet.google.com/abc-defg-hij.\\n\r\n"
            "END:VEVENT\r\n"
            "END:VCALENDAR\r\n"
        )
        events = ics_sync.parse_ics_file(ics)
        by_uid = {ev["uid"]: ev for ev in events}

        teams_ev = by_uid["teams-win-tz@example.com"]
        expected_ist = datetime.datetime(2026, 12, 1, 4, 0, tzinfo=datetime.timezone.utc)
        self.assertEqual(teams_ev["dtstart"], expected_ist)
        self.assertEqual(
            teams_ev["url"],
            "https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc",
        )

        meet_ev = by_uid["custom-vtz-meet@example.com"]
        expected_plus3 = datetime.datetime(2026, 12, 1, 9, 0, tzinfo=datetime.timezone.utc)
        self.assertEqual(meet_ev["dtstart"], expected_plus3)
        self.assertEqual(meet_ev["url"], "https://meet.google.com/abc-defg-hij")

        cached = ics_sync._ics_events_to_cache(
            events,
            "f1",
            "Teams",
            "#6264a7",
            "UTC",
            range_start=datetime.date(2026, 11, 25),
            range_end=datetime.date(2026, 12, 10),
        )
        by_cached_uid = {ev["uid"]: ev for ev in cached}
        self.assertEqual(by_cached_uid["teams-win-tz@example.com"]["start_utc"], int(expected_ist.timestamp()))
        self.assertEqual(
            by_cached_uid["teams-win-tz@example.com"]["join_link"],
            "https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc",
        )
        self.assertEqual(by_cached_uid["custom-vtz-meet@example.com"]["start_utc"], int(expected_plus3.timestamp()))
        self.assertEqual(
            by_cached_uid["custom-vtz-meet@example.com"]["join_link"],
            "https://meet.google.com/abc-defg-hij",
        )

