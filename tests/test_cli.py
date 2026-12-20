"""Tests for CLI feed, event, alert, and sync commands."""

from __future__ import annotations

import base64
import datetime
import json
import pathlib
import stat
import threading
import unittest
import urllib.error
from unittest import mock

from helpers import TempDataDirMixin, _b64_json, _b64_str, ics_sync


class TestCli(TempDataDirMixin, unittest.TestCase):
    def test_04_feed_management_crud(self) -> None:
        code, feeds = self.run_cli([
            "add-feed", "--name", "Team Cal", "--url", "https://example.com/team.ics",
            "--color", "#33b679", "--auto-minutes", "30", "--notifications", "[10, 5]",
        ])
        self.assertEqual(code, 0)
        self.assertEqual(len(feeds), 1)
        fid = feeds[0]["id"]
        self.assertEqual(feeds[0]["notifications"], [10, 5])

        code, listed = self.run_cli(["list-feeds", "--json"])
        self.assertEqual(code, 0)
        self.assertEqual(len(listed), 1)

        code, updated = self.run_cli([
            "update-feed", "--feed-id", fid, "--name", "Work Cal", "--auto-minutes", "60", "--enabled", "0",
        ])
        self.assertEqual(code, 0)
        self.assertEqual(updated[0]["name"], "Work Cal")
        self.assertEqual(updated[0]["auto_minutes"], 60)
        self.assertFalse(updated[0]["enabled"])

        code, removed = self.run_cli(["remove-feed", "--feed-id", fid])
        self.assertEqual(code, 0)
        self.assertEqual(removed, [])


    def test_05_local_events_crud_cli_and_b64(self) -> None:
        today_str = datetime.date.today().isoformat()
        tomorrow_str = (datetime.date.today() + datetime.timedelta(days=1)).isoformat()

        # Add via --b64
        payload = {
            "summary": "Project Sync",
            "color": "#039be5",
            "date": today_str,
            "repeats": True,
            "repeat_freq": "DAILY",
            "all_day": False,
            "start": "14:00",
            "end": "15:00",
            "location": "Room 4B",
            "notifications": [15],
            "attachments": ["/tmp/slides.pdf"],
        }
        code, cache = self.run_cli(["add-event", "--b64", _b64_json(payload)])
        self.assertEqual(code, 0)
        local_occs = [e for e in cache["events"] if e["source_type"] == "local"]
        self.assertGreater(len(local_occs), 1)
        master_uid = local_occs[0]["master_uid"]
        self.assertEqual(local_occs[0]["title"], "Project Sync")
        self.assertEqual(local_occs[0]["attachments"], [{"path": "/tmp/slides.pdf", "name": "slides.pdf"}])

        # Edit via --b64 using master_uid
        edit_payload = {"uid": master_uid, "summary": "Updated Sync", "color": "#8e24aa"}
        code, cache = self.run_cli(["edit-event", "--b64", _b64_json(edit_payload)])
        self.assertEqual(code, 0)
        edited = [e for e in cache["events"] if e.get("master_uid") == master_uid]
        self.assertEqual(edited[0]["title"], "Updated Sync")
        self.assertEqual(edited[0]["color"], "#8e24aa")

        # Delete single occurrence via EXDATE (--occurrence-date)
        code, cache = self.run_cli([
            "delete-event", "--uid-b64", _b64_str(master_uid), "--occurrence-date", tomorrow_str,
        ])
        self.assertEqual(code, 0)
        dates_left = {e["date"] for e in cache["events"] if e.get("master_uid") == master_uid}
        self.assertNotIn(tomorrow_str, dates_left)
        self.assertIn(today_str, dates_left)

        # Delete all occurrences
        code, cache = self.run_cli(["delete-event", "--uid-b64", _b64_str(master_uid)])
        self.assertEqual(code, 0)
        self.assertEqual([e for e in cache["events"] if e.get("master_uid") == master_uid], [])


    def test_06_mark_alert_fired_dedup_and_sanitization(self) -> None:
        alert_key = "local:abc_0;touch /tmp/pwn"
        summary = "-Urgent <Review> & Demo"
        with mock.patch("subprocess.run") as mock_run:
            code, res1 = self.run_cli([
                "mark-alert-fired",
                "--uid-b64", _b64_str("local:abc"),
                "--alert-key-b64", _b64_str(alert_key),
                "--summary-b64", _b64_str(summary),
                "--minutes", "0",
            ])
            self.assertEqual(code, 0)
            self.assertEqual(res1["status"], "fired")
            self.assertEqual(mock_run.call_count, 1)
            cmd_args = mock_run.call_args.args[0]
            self.assertEqual(mock_run.call_args.kwargs.get("shell"), False)
            self.assertIn("--", cmd_args)
            self.assertIn("-Urgent &lt;Review&gt; &amp; Demo", cmd_args)

            # Second call with same alert key must be deduplicated
            code, res2 = self.run_cli([
                "mark-alert-fired",
                "--uid-b64", _b64_str("local:abc"),
                "--alert-key-b64", _b64_str(alert_key),
                "--summary-b64", _b64_str(summary),
                "--minutes", "0",
            ])
            self.assertEqual(code, 0)
            self.assertEqual(res2["status"], "already_fired")
            self.assertEqual(mock_run.call_count, 1)


    def test_12_claim_timer_alert_security_and_concurrency_dedup(self) -> None:
        tid = "deadbeefcafebabe"
        timers = [
            {
                "id": tid,
                "label": "-Steep <Oolong> & Mint",
                "total_ms": 60000,
                "end_epoch_ms": 1700000000000,
                "remaining_ms": 60000,
                "status": "running",
            },
            {
                "id": "0123456789abcdef",
                "label": "Keep Me",
                "total_ms": 120000,
                "end_epoch_ms": None,
                "remaining_ms": 120000,
                "status": "paused",
            },
        ]
        code, _ = self.run_cli(["save-timers", "--payload-b64", _b64_json(timers)])
        self.assertEqual(code, 0)

        # Reject invalid/injection --tid payloads
        with mock.patch("subprocess.run") as mock_run:
            for bad_tid in ("nothex1234567890", "../etc/passwd", "deadbeef;id", "DEAD1234567890AB", "abc"):
                code, _ = self.run_cli(["claim-timer-alert", "--tid", bad_tid])
                self.assertNotEqual(code, 0, f"Accepted invalid tid: {bad_tid}")
            self.assertEqual(mock_run.call_count, 0)

        # Concurrent execution from 6 simulated monitor instances must fire notify-send strictly ONCE
        mock_lock = threading.Lock()
        notify_calls: list[tuple[list[str], dict]] = []

        def fake_run(cmd, **kwargs):
            with mock_lock:
                notify_calls.append((cmd, kwargs))
            return mock.MagicMock(returncode=0)

        ics_sync._ensure_dirs()
        results: list[dict] = []
        barrier = threading.Barrier(6)

        def collect_output(data):
            with mock_lock:
                results.append(data)

        def worker() -> None:
            barrier.wait()
            ns = mock.MagicMock(tid=tid)
            ics_sync.cmd_claim_timer_alert(ns)

        with mock.patch("subprocess.run", side_effect=fake_run), mock.patch.object(
            ics_sync.utils, "_output_json", side_effect=collect_output
        ):
            threads = [threading.Thread(target=worker) for _ in range(6)]
            for th in threads:
                th.start()
            for th in threads:
                th.join(timeout=10)

        self.assertEqual(len(results), 6)
        fired_count = sum(1 for r in results if r["status"] == "fired")
        already_count = sum(1 for r in results if r["status"] == "already_fired")
        self.assertEqual(fired_count, 1)
        self.assertEqual(already_count, 5)
        self.assertEqual(len(notify_calls), 1)

        cmd_args, cmd_kwargs = notify_calls[0]
        self.assertEqual(cmd_kwargs.get("shell"), False)
        self.assertIn("--", cmd_args)
        dash_idx = cmd_args.index("--")
        self.assertEqual(cmd_args[dash_idx + 1], "Timer Finished: -Steep &lt;Oolong&gt; &amp; Mint")

        # Claimed timer removed, other timer preserved, and alert key persisted
        remaining_timers = json.loads(ics_sync.config.TIMERS_FILE.read_text(encoding="utf-8"))
        self.assertEqual(len(remaining_timers), 1)
        self.assertEqual(remaining_timers[0]["id"], "0123456789abcdef")

        fired_map = json.loads(ics_sync.config.FIRED_ALERTS_FILE.read_text(encoding="utf-8"))
        self.assertIn(f"timer:{tid}", fired_map)


    def test_13_timezone_offsets_feed_sync_status_and_validation(self) -> None:
        today_str = datetime.date.today().strftime("%Y%m%d")
        local_ics = pathlib.Path(self._tmp.name) / "local_team.ics"
        local_ics.write_text(
            "BEGIN:VCALENDAR\r\n"
            "VERSION:2.0\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:local-ics-1\r\n"
            "SUMMARY:Local ICS Sync\r\n"
            f"DTSTART;VALUE=DATE:{today_str}\r\n"
            f"DTEND;VALUE=DATE:{today_str}\r\n"
            "END:VEVENT\r\n"
            "END:VCALENDAR\r\n",
            encoding="utf-8",
        )

        # Invalid URLs should be rejected cleanly
        code, _ = self.run_cli([
            "add-feed", "--name", "Invalid", "--url", "not a valid source", "--color", "#1565c0",
        ])
        self.assertNotEqual(code, 0)

        # Adding and syncing a local .ics file merges event_count & last_sync into list-feeds
        code, feeds = self.run_cli([
            "add-feed", "--name", "Team", "--url", str(local_ics), "--color", "#1565c0", "--auto-minutes", "30",
        ])
        self.assertEqual(code, 0)
        self.assertEqual(len(feeds), 1)

        code, cache = self.run_cli([
            "sync",
            "--astro-enabled", "1",
            "--astro-lunar", "1",
            "--astro-seasons", "0",
            "--tz-list", "Asia/Tokyo,America/New_York",
        ])
        self.assertEqual(code, 0)
        self.assertEqual(cache["tz_offsets"]["Asia/Tokyo"], 32400)
        self.assertIn("America/New_York", cache["tz_offsets"])
        self.assertIn("tz_abbrs", cache)
        self.assertEqual(cache["tz_abbrs"]["Asia/Tokyo"], "JST")
        self.assertIn("America/New_York", cache["tz_abbrs"])
        self.assertTrue(len(cache["tz_abbrs"].get("Local", "")) >= 1)
        self.assertIn("local_tz_id", cache)

        code, fresh_cache = self.run_cli(["read-cache", "--tz-list", "Asia/Tokyo,America/New_York"])
        self.assertEqual(code, 0)
        self.assertEqual(fresh_cache["tz_abbrs"]["Asia/Tokyo"], "JST")
        self.assertIn("local_tz_id", fresh_cache)
        astro_titles = {e["title"] for e in cache["events"] if e["source_type"] == "astronomical"}
        self.assertIn("Full Moon", astro_titles)
        self.assertFalse(any("Solstice" in t for t in astro_titles))

        code, listed = self.run_cli(["list-feeds", "--json"])
        self.assertEqual(code, 0)
        self.assertEqual(listed[0]["event_count"], 1)
        self.assertEqual(listed[0]["status"], "ok")
        self.assertTrue(listed[0]["last_sync"])

        # list-timezones emits both id and tz plus offset_sec
        code, tzs = self.run_cli(["list-timezones", "--json"])
        self.assertEqual(code, 0)
        self.assertIn("id", tzs[0])
        self.assertIn("tz", tzs[0])

    def test_15_notify_pomodoro_cli(self) -> None:
        calls: list[list[str]] = []

        def fake_run(cmd, **kwargs):
            calls.append(cmd)
            return mock.MagicMock(returncode=0)

        with mock.patch("subprocess.run", side_effect=fake_run):
            code, res = self.run_cli([
                "notify-pomodoro",
                "--phase", "focus",
                "--next-phase", "long_break",
                "--completed", "4",
                "--auto-started", "1",
            ])
        self.assertEqual(code, 0)
        self.assertEqual(res["action"], "pomodoro-notified")
        self.assertEqual(res["phase"], "focus")
        self.assertEqual(res["next_phase"], "long_break")
        self.assertTrue(res["auto_started"])
        self.assertEqual(len(calls), 1)
        self.assertIn("Light Calendar", calls[0])
        self.assertIn("Focus Session #4 Complete", calls[0])
        self.assertIn("Long break started.", calls[0])

        code, _ = self.run_cli(["notify-pomodoro", "--phase", "invalid", "--next-phase", "focus"])
        self.assertNotEqual(code, 0)

    def test_16_sliding_window_and_on_demand_range(self) -> None:
        today = datetime.date.today()
        near_day = (today + datetime.timedelta(days=10)).isoformat()
        far_day = (today + datetime.timedelta(days=250)).isoformat()

        code, _ = self.run_cli([
            "add-event",
            "--title", "Near Window Event",
            "--color", "#1565c0",
            "--date", near_day,
            "--start", "09:00",
            "--end", "10:00",
        ])
        self.assertEqual(code, 0)

        code, cache_default = self.run_cli([
            "add-event",
            "--title", "Far Future Event",
            "--color", "#c62828",
            "--date", far_day,
            "--start", "14:00",
            "--end", "15:00",
        ])
        self.assertEqual(code, 0)
        self.assertIn("window_start", cache_default)
        self.assertIn("window_end", cache_default)
        self.assertFalse(cache_default.get("is_custom_window", False))
        default_titles = {e["title"] for e in cache_default["events"]}
        self.assertIn("Near Window Event", default_titles)
        self.assertNotIn("Far Future Event", default_titles)

        w_start = (today + datetime.timedelta(days=235)).isoformat()
        w_end = (today + datetime.timedelta(days=265)).isoformat()
        code, custom_cache = self.run_cli([
            "read-cache",
            "--window-start", w_start,
            "--window-end", w_end,
        ])
        self.assertEqual(code, 0)
        self.assertTrue(custom_cache["is_custom_window"])
        self.assertEqual(custom_cache["window_start"], w_start)
        self.assertEqual(custom_cache["window_end"], w_end)
        custom_titles = {e["title"] for e in custom_cache["events"]}
        self.assertIn("Far Future Event", custom_titles)
        self.assertNotIn("Near Window Event", custom_titles)

        # Custom window fetch must not overwrite compact default events_cache.json
        with open(ics_sync.config.CACHE_FILE, "r", encoding="utf-8") as fh:
            persisted = json.load(fh)
        self.assertEqual(persisted["window_start"], cache_default["window_start"])
        self.assertEqual(persisted["window_end"], cache_default["window_end"])

        # Legacy cache without window metadata auto-compacts while preserving astronomical flags
        persisted.pop("window_start", None)
        persisted.pop("window_end", None)
        persisted["_astro_enabled"] = True
        persisted["_astro_lunar"] = False
        persisted["_astro_seasons"] = True
        ics_sync.storage._atomic_write_json(ics_sync.config.CACHE_FILE, persisted)

        code, compacted = self.run_cli(["read-cache"])
        self.assertEqual(code, 0)
        self.assertFalse(compacted["is_custom_window"])
        self.assertIn("window_start", compacted)
        self.assertTrue(compacted["_astro_enabled"])
        self.assertFalse(compacted["_astro_lunar"])
        self.assertTrue(compacted["_astro_seasons"])

    def test_17_mark_alert_fired_b64_and_also_keys(self) -> None:
        with mock.patch("subprocess.run") as mock_run:
            code, res = self.run_cli([
                "mark-alert-fired",
                "--uid-b64", _b64_str("local:sleep1"),
                "--alert-key-b64", _b64_str("local:sleep1_0"),
                "--title-b64", _b64_str("Missed Reminder: Standup"),
                "--body-b64", _b64_str("Scheduled for 01:00 PM (2h ago)"),
                "--also-keys-b64", _b64_json(["local:sleep1_15", "local:sleep1_30"]),
            ])
            self.assertEqual(code, 0)
            self.assertEqual(res["status"], "fired")
            cmd_args = mock_run.call_args.args[0]
            self.assertIn("Missed Reminder: Standup", cmd_args)
            self.assertIn("Scheduled for 01:00 PM (2h ago)", cmd_args)
            fired = res["fired_alerts"]
            self.assertIn("local:sleep1_0", fired)
            self.assertIn("local:sleep1_15", fired)
            self.assertIn("local:sleep1_30", fired)

            # Suppressed older keys must also be deduplicated on subsequent wake ticks
            code, res_dup = self.run_cli([
                "mark-alert-fired",
                "--uid-b64", _b64_str("local:sleep1"),
                "--alert-key-b64", _b64_str("local:sleep1_15"),
                "--summary-b64", _b64_str("Standup"),
                "--minutes", "15",
            ])
            self.assertEqual(code, 0)
            self.assertEqual(res_dup["status"], "already_fired")
            self.assertEqual(mock_run.call_count, 1)

    def test_18_notification_sound_hints_alarm_kind_and_edit_pruning(self) -> None:
        # 1. Alarm kind uses critical urgency, alarm icon, and alarm-clock-elapsed sound hint
        with mock.patch("subprocess.run", return_value=mock.MagicMock(returncode=0)) as mock_run:
            code, res = self.run_cli([
                "mark-alert-fired",
                "--uid-b64", _b64_str("alarm-1"),
                "--alert-key-b64", _b64_str("alarm-1_0_1700000000"),
                "--summary-b64", _b64_str("Wake Up"),
                "--minutes", "0",
                "--kind", "alarm",
            ])
        self.assertEqual(code, 0)
        self.assertEqual(res["status"], "fired")
        cmd = mock_run.call_args.args[0]
        self.assertIn("critical", cmd)
        self.assertIn("chronometer", cmd)
        self.assertIn("string:sound-name:alarm-clock-elapsed", cmd)

        # 2. --no-sound suppresses sound hints cleanly
        with mock.patch("subprocess.run", return_value=mock.MagicMock(returncode=0)) as mock_run, mock.patch.object(
            ics_sync.alerts_cmds, "_play_direct_sound"
        ) as mock_play:
            code, _ = self.run_cli([
                "test-notification", "--no-sound",
            ])
        self.assertEqual(code, 0)
        cmd = mock_run.call_args.args[0]
        self.assertIn("boolean:suppress-sound:true", cmd)
        self.assertFalse(any(str(a).startswith("string:sound-name:") for a in cmd))
        self.assertEqual(mock_play.call_count, 0)

        # 3. --direct-sound suppresses daemon sound and invokes direct playback fallback once
        with mock.patch("subprocess.run", return_value=mock.MagicMock(returncode=0)) as mock_run, mock.patch.object(
            ics_sync.alerts_cmds, "_play_direct_sound"
        ) as mock_play:
            code, res_dir = self.run_cli([
                "test-notification", "--direct-sound",
            ])
        self.assertEqual(code, 0)
        self.assertTrue(res_dir["direct_sound"])
        cmd = mock_run.call_args.args[0]
        self.assertIn("boolean:suppress-sound:true", cmd)
        mock_play.assert_called_once_with("timer")

        # 4. Editing a local event prunes its stale fired-alert keys so rescheduled alerts fire again
        today_str = datetime.date.today().isoformat()
        code, cache = self.run_cli([
            "add-event",
            "--title", "Dentist",
            "--color", "#1565c0",
            "--date", today_str,
            "--start", "14:00",
            "--end", "15:00",
            "--notifications", "[0]",
        ])
        self.assertEqual(code, 0)
        ev = next(e for e in cache["events"] if e["title"] == "Dentist")
        uid = ev["uid"]
        old_key = f"{uid}_0_{ev['start_utc']}"
        with mock.patch("subprocess.run", return_value=mock.MagicMock(returncode=0)):
            code, res_fire = self.run_cli([
                "mark-alert-fired",
                "--uid-b64", _b64_str(uid),
                "--alert-key-b64", _b64_str(old_key),
                "--summary-b64", _b64_str("Dentist"),
                "--minutes", "0",
            ])
        self.assertEqual(code, 0)
        self.assertIn(old_key, res_fire["fired_alerts"])

        edit_payload = {"uid": uid, "start": "16:00", "end": "17:00"}
        code, edited_cache = self.run_cli(["edit-event", "--b64", _b64_json(edit_payload)])
        self.assertEqual(code, 0)
        self.assertNotIn(old_key, edited_cache["fired_alerts"])
        fired_disk = json.loads(ics_sync.config.FIRED_ALERTS_FILE.read_text(encoding="utf-8"))
        self.assertNotIn(old_key, fired_disk)

    def test_19_google_calendar_urls_html_rejection_and_b64_add_feed(self) -> None:
        # 1. URL normalization for webcal, unencoded '#', /embed?src=, ?cid=, and missing /basic.ics
        self.assertEqual(
            ics_sync.utils._validate_feed_source("webcal://example.com/team.ics"),
            "https://example.com/team.ics",
        )
        self.assertEqual(
            ics_sync.utils._validate_feed_source("webcals://example.com/team.ics"),
            "https://example.com/team.ics",
        )
        self.assertEqual(
            ics_sync.utils._validate_feed_source(
                "https://calendar.google.com/calendar/ical/en.usa#holiday@group.v.calendar.google.com/public/basic.ics"
            ),
            "https://calendar.google.com/calendar/ical/en.usa%23holiday@group.v.calendar.google.com/public/basic.ics",
        )
        self.assertEqual(
            ics_sync.utils._validate_feed_source(
                "https://calendar.google.com/calendar/embed?src=team@example.com&ctz=UTC"
            ),
            "https://calendar.google.com/calendar/ical/team%40example.com/public/basic.ics",
        )
        cid_val = base64.b64encode(b"mycal@group.calendar.google.com").decode("ascii").rstrip("=")
        self.assertEqual(
            ics_sync.utils._validate_feed_source(
                f"https://calendar.google.com/calendar/r?cid={cid_val}"
            ),
            "https://calendar.google.com/calendar/ical/mycal%40group.calendar.google.com/public/basic.ics",
        )
        self.assertEqual(
            ics_sync.utils._validate_feed_source(
                "https://calendar.google.com/calendar/ical/user%40gmail.com/private-abc123/"
            ),
            "https://calendar.google.com/calendar/ical/user%40gmail.com/private-abc123/basic.ics",
        )

        # 2. --name-b64 and --url-b64 preserve shell metacharacters like '$token'
        secret_url = "https://calendar.google.com/calendar/ical/user%40gmail.com/private-$token99/basic.ics"
        code, feeds = self.run_cli([
            "add-feed",
            "--name-b64", _b64_str("My $Work Calendar"),
            "--url-b64", _b64_str(secret_url),
            "--color", "#039be5",
        ])
        self.assertEqual(code, 0)
        self.assertEqual(len(feeds), 1)
        self.assertEqual(feeds[0]["name"], "My $Work Calendar")
        self.assertEqual(feeds[0]["url"], secret_url)

        # 3. Google Calendar 404 hints distinguish /public/ vs /private-.../ URLs
        dest = self.data_dir / "gcal_test.ics"
        public_url = "https://calendar.google.com/calendar/ical/user%40gmail.com/public/basic.ics"
        http_404_pub = urllib.error.HTTPError(public_url, 404, "Not Found", {}, None)
        with mock.patch("urllib.request.urlopen", side_effect=http_404_pub):
            changed_pub, _, _, msg_pub = ics_sync.fetcher._download_ics(public_url, dest)
        http_404_pub.close()
        self.assertFalse(changed_pub)
        self.assertIn("404", msg_pub)
        self.assertIn("Secret address", msg_pub)

        private_url = "https://calendar.google.com/calendar/ical/user%40gmail.com/private-deadbeef/basic.ics"
        http_404_priv = urllib.error.HTTPError(private_url, 404, "Not Found", {}, None)
        with mock.patch("urllib.request.urlopen", side_effect=http_404_priv):
            changed_priv, _, _, msg_priv = ics_sync.fetcher._download_ics(private_url, dest)
        http_404_priv.close()
        self.assertFalse(changed_priv)
        self.assertIn("404", msg_priv)
        self.assertIn("Secret address", msg_priv)
        self.assertIn("/basic.ics", msg_priv)

        # 4. 200 OK HTML response is rejected cleanly without writing dest as .ics
        html_bytes = b"<!DOCTYPE html><html><title>Sign in</title></html>"
        mock_resp = mock.MagicMock()
        mock_resp.status = 200
        mock_resp.getheader.return_value = ""
        mock_resp.read.side_effect = [html_bytes, b""]
        mock_resp.__enter__.return_value = mock_resp
        mock_resp.__exit__.return_value = False
        with mock.patch("urllib.request.urlopen", return_value=mock_resp):
            changed_html, _, _, msg_html = ics_sync.fetcher._download_ics(
                "https://example.com/calendar.ics", dest
            )
        self.assertFalse(changed_html)
        self.assertIn("HTML", msg_html)
        self.assertFalse(dest.exists())

    def test_20_multi_tz_event_crud(self) -> None:
        tz_list = "UTC,Asia/Tokyo,America/New_York"
        today_str = datetime.date.today().isoformat()
        payload = {
            "title": "Multi-TZ Sync",
            "date": today_str,
            "start_time": "10:00",
            "end_time": "11:00",
            "color": "#3daee9",
        }
        code, res = self.run_cli([
            "add-event", "--b64", _b64_json(payload),
            "--timezone", "UTC", "--tz-list", tz_list,
        ])
        self.assertEqual(code, 0)
        for tz in ("UTC", "Asia/Tokyo", "America/New_York"):
            self.assertIn(tz, res["tz_offsets"])
            self.assertIn(tz, res["tz_abbrs"])
        created = [e for e in res["events"] if e.get("title") == "Multi-TZ Sync"]
        self.assertEqual(len(created), 1)
        uid = created[0]["uid"]

        edit_payload = dict(payload, uid=uid, title="Updated Multi-TZ")
        code, res2 = self.run_cli([
            "edit-event", "--b64", _b64_json(edit_payload),
            "--timezone", "UTC", "--tz-list", tz_list,
        ])
        self.assertEqual(code, 0)
        for tz in ("UTC", "Asia/Tokyo", "America/New_York"):
            self.assertIn(tz, res2["tz_offsets"])
        self.assertTrue(any(e.get("title") == "Updated Multi-TZ" for e in res2["events"]))

        code, res3 = self.run_cli([
            "delete-event", "--uid-b64", _b64_str(uid),
            "--timezone", "UTC", "--tz-list", tz_list,
        ])
        self.assertEqual(code, 0)
        for tz in ("UTC", "Asia/Tokyo", "America/New_York"):
            self.assertIn(tz, res3["tz_offsets"])
        self.assertFalse(any(e.get("uid") == uid for e in res3["events"]))

    def test_21_local_ics_snapshot_survives_source_deletion_and_add_sync(self) -> None:
        today_ics = datetime.date.today().strftime("%Y%m%d")
        ics_file = pathlib.Path(self._tmp.name) / "external_source.ics"
        ics_file.write_text(
            "BEGIN:VCALENDAR\r\n"
            "VERSION:2.0\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:local-snap-1@example.com\r\n"
            "SUMMARY:Imported Local Event\r\n"
            f"DTSTART:{today_ics}T090000Z\r\n"
            f"DTEND:{today_ics}T100000Z\r\n"
            "END:VEVENT\r\n"
            "END:VCALENDAR\r\n",
            encoding="utf-8",
        )
        code, added = self.run_cli([
            "add-feed", "--name", "Local Cal", "--url", str(ics_file), "--color", "#33b679", "--sync",
        ])
        self.assertEqual(code, 0)
        self.assertEqual(added["action"], "feed-added")
        fid = added["feed_id"]
        self.assertTrue((ics_sync.config.FEEDS_DIR / f"{fid}.ics").is_file())
        self.assertEqual(added["feeds"][0]["event_count"], 1)

        # Delete the user's original source .ics file and resync
        ics_file.unlink()
        code, synced = self.run_cli(["sync", "--timezone", "UTC"])
        self.assertEqual(code, 0)
        self.assertTrue(any(e.get("uid") == "local-snap-1@example.com" for e in synced["events"]))
        self.assertEqual(synced["feeds_status"][fid]["error"], "")

    def test_22_custom_sound_b64_and_list_slideshow(self) -> None:
        sound_file = pathlib.Path(self._tmp.name) / "custom_chime.ogg"
        sound_file.write_bytes(b"OggS\x00dummy")

        with (
            mock.patch.object(ics_sync.alerts_cmds, "_send_desktop_notification", wraps=ics_sync.alerts_cmds._send_desktop_notification) as wrap_notif,
            mock.patch.object(ics_sync.alerts_cmds, "_play_direct_sound") as mock_play,
            mock.patch("shutil.which", return_value="/usr/bin/notify-send"),
            mock.patch("subprocess.run"),
        ):
            code, res = self.run_cli([
                "test-notification", "--direct-sound",
                "--custom-sound-b64", _b64_str(str(sound_file)),
            ])
            self.assertEqual(code, 0)
            self.assertEqual(res["custom_sound"], str(sound_file))
            wrap_notif.assert_called_once()
            mock_play.assert_called_once_with("timer", str(sound_file))

            code, res_mute = self.run_cli([
                "test-notification", "--no-sound", "--custom-sound-b64", _b64_str(str(sound_file)),
            ])
            self.assertEqual(code, 0)
            self.assertFalse(res_mute["sound_enabled"])
            self.assertEqual(mock_play.call_count, 1)

        img_dir = pathlib.Path(self._tmp.name) / "wallpapers"
        img_dir.mkdir()
        (img_dir / "b.jpg").write_bytes(b"jpg")
        (img_dir / "a.png").write_bytes(b"png")
        (img_dir / "notes.txt").write_text("ignore me", encoding="utf-8")

        code, listed = self.run_cli(["list-slideshow", "--folder-b64", _b64_str(str(img_dir))])
        self.assertEqual(code, 0)
        self.assertEqual(listed["action"], "slideshow-listed")
        self.assertEqual(
            [pathlib.Path(p).name for p in listed["slideshow_files"]],
            ["a.png", "b.jpg"],
        )
