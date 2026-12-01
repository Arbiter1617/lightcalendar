"""Tests for storage, alarms, and timers."""

from __future__ import annotations

import datetime
import json
import stat
import threading
import unittest
from unittest import mock

from helpers import TempDataDirMixin, _b64_json, _b64_str, ics_sync


class TestStorageAndAlarms(TempDataDirMixin, unittest.TestCase):
    # Test 1
    def test_01_ensure_dirs_and_permissions(self) -> None:
        ics_sync._ensure_dirs()
        self.assertTrue(ics_sync.config.DATA_DIR.is_dir())
        self.assertTrue(ics_sync.config.FEEDS_DIR.is_dir())
        self.assertTrue(ics_sync.config.LOCKS_DIR.is_dir())
        self.assertEqual(stat.S_IMODE(ics_sync.config.DATA_DIR.stat().st_mode), 0o700)

        for fpath in (ics_sync.config.ALARMS_ICS_FILE, ics_sync.config.TIMERS_FILE, ics_sync.config.FIRED_ALERTS_FILE):
            self.assertTrue(fpath.is_file(), f"Missing {fpath}")
            self.assertEqual(stat.S_IMODE(fpath.stat().st_mode), 0o600)

        self.assertEqual(json.loads(ics_sync.config.TIMERS_FILE.read_text(encoding="utf-8")), [])
        self.assertEqual(json.loads(ics_sync.config.FIRED_ALERTS_FILE.read_text(encoding="utf-8")), {})
        alarms_txt = ics_sync.config.ALARMS_ICS_FILE.read_text(encoding="utf-8")
        self.assertIn("BEGIN:VCALENDAR", alarms_txt)
        self.assertIn("END:VCALENDAR", alarms_txt)


    def test_09_alarms_ics_precreation_and_roundtrip_crud(self) -> None:
        ics_sync._ensure_dirs()
        self.assertTrue(ics_sync.config.ALARMS_ICS_FILE.is_file())
        self.assertEqual(stat.S_IMODE(ics_sync.config.ALARMS_ICS_FILE.stat().st_mode), 0o600)

        day1 = datetime.date.today().isoformat()
        day2 = (datetime.date.today() + datetime.timedelta(days=1)).isoformat()

        # Create repeating alarm via --b64 and --target alarms
        alarm_payload = {
            "title": "Morning Coffee & Stretch",
            "color": "#f4511e",
            "date": day1,
            "repeats": True,
            "repeat_freq": "DAILY",
            "all_day": False,
            "start": "07:30",
            "end": "07:45",
            "notifications": [0],
            "target": "alarms",
        }
        code, cache = self.run_cli(["add-event", "--b64", _b64_json(alarm_payload), "--target", "alarms"])
        self.assertEqual(code, 0)

        ics_text = ics_sync.config.ALARMS_ICS_FILE.read_text(encoding="utf-8")
        self.assertIn("UID:alarm-", ics_text)
        self.assertIn("RRULE:FREQ=DAILY", ics_text)
        self.assertIn("COLOR:#f4511e", ics_text)
        self.assertIn("BEGIN:VALARM", ics_text)
        self.assertIn("TRIGGER:-PT0M", ics_text)
        self.assertIn(f"DTSTART:{day1.replace('-', '')}T073000", ics_text)

        alarms_in_cache = [e for e in cache["events"] if e["source_type"] == "alarm"]
        self.assertGreater(len(alarms_in_cache), 1)
        master_uid = alarms_in_cache[0]["master_uid"]
        self.assertEqual(alarms_in_cache[0]["raw_start"], "07:30")
        self.assertEqual(alarms_in_cache[0]["raw_end"], "07:45")

        # Edit alarm via --b64
        code, cache = self.run_cli([
            "edit-event",
            "--b64", _b64_json({"uid": master_uid, "title": "Updated Alarm", "start": "08:00", "end": "08:15", "color": "#33b679"}),
            "--target", "alarms",
        ])
        self.assertEqual(code, 0)
        edited = [e for e in cache["events"] if e.get("master_uid") == master_uid]
        self.assertEqual(edited[0]["title"], "Updated Alarm")
        self.assertEqual(edited[0]["raw_start"], "08:00")
        self.assertEqual(edited[0]["color"], "#33b679")

        # Delete single occurrence via EXDATE
        code, cache = self.run_cli([
            "delete-event", "--uid-b64", _b64_str(master_uid), "--occurrence-date", day2, "--target", "alarms",
        ])
        self.assertEqual(code, 0)
        self.assertIn(f"EXDATE;VALUE=DATE:{day2.replace('-', '')}", ics_sync.config.ALARMS_ICS_FILE.read_text(encoding="utf-8"))
        dates_remaining = {e["date"] for e in cache["events"] if e.get("master_uid") == master_uid}
        self.assertNotIn(day2, dates_remaining)
        self.assertIn(day1, dates_remaining)

        # Delete whole alarm series (passing occurrence UID should also resolve to master)
        code, cache = self.run_cli([
            "delete-event", "--uid-b64", _b64_str(edited[0]["uid"]), "--target", "alarms",
        ])
        self.assertEqual(code, 0)
        self.assertEqual([e for e in cache["events"] if e["source_type"] == "alarm"], [])


    def test_10_alarms_ics_indexing_and_attachments(self) -> None:
        today_str = datetime.date.today().isoformat()
        code, _ = self.run_cli([
            "add-event",
            "--target", "alarms",
            "--title", "Take Medication",
            "--color", "#33b679",
            "--date", today_str,
            "--start", "21:00",
            "--end", "21:00",
            "--location", "Kitchen",
            "--attachments", json.dumps(["/tmp/dosage chart.pdf"]),
            "--notifications", "[0, 10]",
        ])
        self.assertEqual(code, 0)

        code, cache = self.run_cli(["read-cache"])
        self.assertEqual(code, 0)
        alarms = [e for e in cache["events"] if e.get("source_type") == "alarm"]
        self.assertEqual(len(alarms), 1)
        a = alarms[0]
        self.assertEqual(a["source_type"], "alarm")
        self.assertEqual(a["feed_id"], "alarms")
        self.assertEqual(a["feed_name"], "Alarms")
        self.assertEqual(a["color"], "#33b679")
        self.assertEqual(a["location"], "Kitchen")
        self.assertEqual(a["notifications"], [0, 10])
        self.assertIsNotNone(a["start_utc"])
        self.assertEqual(a["start_utc"], a["end_utc"])
        self.assertEqual(a["attachments"], [{"path": "/tmp/dosage chart.pdf", "name": "dosage chart.pdf"}])


    def test_11_timers_json_persistence_and_fresh_read_cache(self) -> None:
        # First populate events_cache.json with empty timers (simulating prior cache)
        code, initial_cache = self.run_cli(["read-cache"])
        self.assertEqual(code, 0)
        self.assertEqual(initial_cache["timers"], [])

        # Save timers cleanly via save-timers --payload-b64
        timers = [
            {
                "id": "a1b2c3d4e5f60718",
                "label": "Laundry",
                "total_ms": 1800000,
                "end_epoch_ms": 1899999999000,
                "remaining_ms": 1800000,
                "status": "running",
            },
            {
                "id": "1122334455667788",
                "label": "Tea",
                "total_ms": 300000,
                "end_epoch_ms": None,
                "remaining_ms": 120000,
                "status": "paused",
            },
        ]
        code, save_res = self.run_cli(["save-timers", "--payload-b64", _b64_json(timers)])
        self.assertEqual(code, 0)
        self.assertEqual(save_res["count"], 2)
        self.assertEqual(stat.S_IMODE(ics_sync.config.TIMERS_FILE.stat().st_mode), 0o600)

        # Existing events_cache.json MUST still return fresh timers on read-cache
        code, cache = self.run_cli(["read-cache"])
        self.assertEqual(code, 0)
        self.assertEqual(cache["timers"], timers)

        # Non-list payload must fail cleanly
        code, _ = self.run_cli(["save-timers", "--payload-b64", _b64_json({"bad": 1})])
        self.assertNotEqual(code, 0)

    def test_14_legacy_data_dir_migration(self) -> None:
        legacy_dir = self.data_dir.parent / ics_sync.config.LEGACY_DATA_DIR_NAME
        legacy_dir.mkdir(parents=True, exist_ok=True)
        (legacy_dir / "local_events.json").write_text('[{"uid": "legacy-1", "title": "Saved"}]', encoding="utf-8")
        (legacy_dir / "locks").mkdir()
        (legacy_dir / "locks" / "stale.lock").write_text("", encoding="utf-8")

        ics_sync._ensure_dirs()
        self.assertTrue((self.data_dir / "local_events.json").is_file())
        migrated = json.loads((self.data_dir / "local_events.json").read_text(encoding="utf-8"))
        self.assertEqual(migrated[0]["uid"], "legacy-1")
        self.assertFalse((self.data_dir / "locks" / "stale.lock").exists())
        self.assertEqual(stat.S_IMODE((self.data_dir / "local_events.json").stat().st_mode), 0o600)

