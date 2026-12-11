"""CLI handlers for desktop notifications, sound playback, timers, and Pomodoro alerts."""

from __future__ import annotations

import argparse
import base64
import json
import os
import shutil
import subprocess
import sys
from typing import Any

from . import config, storage, utils

_SOUND_PROFILES: dict[str, dict[str, Any]] = {
    "alarm": {
        "sound_name": "alarm-clock-elapsed",
        "files": [
            "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga",
            "/usr/share/sounds/KDE-Sys-Special.ogg",
            "/usr/share/sounds/freedesktop/stereo/bell.oga",
        ],
    },
    "timer": {
        "sound_name": "alarm-clock-elapsed",
        "files": [
            "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga",
            "/usr/share/sounds/KDE-Sys-Special.ogg",
            "/usr/share/sounds/freedesktop/stereo/bell.oga",
        ],
    },
    "pomodoro": {
        "sound_name": "bell",
        "files": [
            "/usr/share/sounds/freedesktop/stereo/bell.oga",
            "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga",
            "/usr/share/sounds/KDE-Sys-App-Message.ogg",
        ],
    },
    "event": {
        "sound_name": "message-new-instant",
        "files": [
            "/usr/share/sounds/freedesktop/stereo/message-new-instant.oga",
            "/usr/share/sounds/freedesktop/stereo/bell.oga",
            "/usr/share/sounds/freedesktop/stereo/dialog-information.oga",
            "/usr/share/sounds/KDE-Sys-App-Message.ogg",
        ],
    },
}


def _resolve_sound_file(sound_kind: str) -> str:
    """Return the first existing system sound file for a given notification kind."""
    profile = _SOUND_PROFILES.get(sound_kind, _SOUND_PROFILES["event"])
    for cand in profile.get("files", []):
        if os.path.isfile(cand):
            return cand
    return ""


def _play_direct_sound(sound_kind: str, custom_sound: str = "") -> None:
    """Play a non-blocking audio ping using PipeWire, PulseAudio, libcanberra, or media fallback."""
    profile = _SOUND_PROFILES.get(sound_kind, _SOUND_PROFILES["event"])
    valid_custom = custom_sound.strip() if (isinstance(custom_sound, str) and custom_sound.strip() and os.path.isfile(custom_sound.strip())) else ""
    sound_file = valid_custom or _resolve_sound_file(sound_kind)
    sound_name = profile["sound_name"]

    media_candidates = (
        (("mpv", ["--no-video", "--really-quiet", sound_file]),
         ("ffplay", ["-nodisp", "-autoexit", "-loglevel", "quiet", sound_file]))
        if sound_file else ()
    )
    order: list[tuple[str, list[str]]] = []
    if valid_custom.lower().endswith((".mp3", ".m4a", ".aac")):
        order.extend(media_candidates)
    if sound_file:
        order.extend((
            ("pw-play", [sound_file]),
            ("paplay", [sound_file]),
        ))
    order.append(("canberra-gtk-play", ["-f", sound_file] if sound_file else ["-i", sound_name]))
    if sound_file:
        order.append(("aplay", ["-q", sound_file]))
        order.extend(reversed(media_candidates))

    cmd: list[str] | None = None
    for exe, exe_args in order:
        bin_path = shutil.which(exe)
        if bin_path:
            cmd = [bin_path, *exe_args]
            break
    if not cmd:
        return
    try:
        subprocess.Popen(
            cmd,
            shell=False,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    except OSError as e:
        utils._stderr(f"Sound ping playback failed: {e}")


def _send_desktop_notification(
    title: str,
    body: str,
    *,
    icon: str = "office-calendar",
    urgency: str = "normal",
    sound_kind: str = "event",
    category: str = "",
    sound_enabled: bool = True,
    direct_sound: bool = False,
    custom_sound: str = "",
) -> None:
    """Send a sanitized desktop notification via notify-send without using a shell."""
    safe_title = utils._sanitize_notify(title)
    safe_body = utils._sanitize_notify(body)
    notify_bin = shutil.which("notify-send") or "/usr/bin/notify-send"
    cmd = [notify_bin, "-a", "Light Calendar", "-i", icon]
    if urgency in ("low", "normal", "critical"):
        cmd.extend(["-u", urgency])
    if category:
        cmd.extend(["-c", category])

    profile = _SOUND_PROFILES.get(sound_kind, _SOUND_PROFILES["event"])
    valid_custom = custom_sound.strip() if (isinstance(custom_sound, str) and custom_sound.strip() and os.path.isfile(custom_sound.strip())) else ""
    sound_file = _resolve_sound_file(sound_kind)
    use_direct = direct_sound or bool(valid_custom)
    if sound_enabled and not use_direct:
        cmd.extend(["-h", f"string:sound-name:{profile['sound_name']}"])
        if sound_file:
            cmd.extend(["-h", f"string:sound-file:{sound_file}"])
    else:
        cmd.extend(["-h", "boolean:suppress-sound:true"])

    def _play_now() -> None:
        if sound_enabled:
            _play_direct_sound(sound_kind, valid_custom) if valid_custom else _play_direct_sound(sound_kind)

    cmd.extend(["--", safe_title, safe_body])
    try:
        proc = subprocess.run(cmd, shell=False, check=False, timeout=10, capture_output=True)
        rc = getattr(proc, "returncode", 0)
        if isinstance(rc, int) and rc != 0:
            err_msg = getattr(proc, "stderr", b"")
            if isinstance(err_msg, bytes):
                err_msg = err_msg.decode("utf-8", errors="replace")
            utils._stderr(f"notify-send exited {rc}: {str(err_msg).strip()}")
            _play_now()
        elif use_direct:
            _play_now()
    except (FileNotFoundError, OSError, subprocess.TimeoutExpired) as e:
        utils._stderr(f"notify-send failed: {e}")
        _play_now()


def _sound_opts_from_args(args: argparse.Namespace) -> tuple[bool, bool, str]:
    """Return (sound_enabled, direct_sound, custom_sound) safely even with MagicMock namespaces."""
    return (
        getattr(args, "no_sound", False) is not True,
        getattr(args, "direct_sound", False) is True,
        utils._decode_b64_opt(args, "custom_sound_b64"),
    )


class NotificationAlert:
    """Base notification dispatcher; subclasses override styling and message text."""

    icon: str = "office-calendar"
    urgency: str = "normal"
    sound_kind: str = "event"
    category: str = ""

    def __init__(self, args: argparse.Namespace | None = None) -> None:
        self.args = args

    def message(self) -> tuple[str, str]:
        raise NotImplementedError

    def send(self) -> tuple[bool, bool, str]:
        sound_enabled, direct_sound, custom_sound = (
            _sound_opts_from_args(self.args) if self.args is not None else (True, False, "")
        )
        title, body = self.message()
        _send_desktop_notification(
            title,
            body,
            icon=self.icon,
            urgency=self.urgency,
            sound_kind=self.sound_kind,
            category=self.category,
            sound_enabled=sound_enabled,
            direct_sound=direct_sound,
            custom_sound=custom_sound,
        )
        return sound_enabled, direct_sound, custom_sound


class EventAlert(NotificationAlert):
    """Reminder alert for ICS or local calendar events."""

    category = "x-kde.calendar.reminder"

    def __init__(self, title: str, body: str, args: argparse.Namespace | None = None) -> None:
        super().__init__(args)
        self._title = title
        self._body = body

    def message(self) -> tuple[str, str]:
        return self._title, self._body


class AlarmAlert(EventAlert):
    """Critical alert for user-configured alarms."""

    icon = "chronometer"
    urgency = "critical"
    sound_kind = "alarm"
    category = "x-kde.alarm"


class TimerAlert(NotificationAlert):
    """Critical alert emitted when a countdown timer finishes."""

    icon = "chronometer"
    urgency = "critical"
    sound_kind = "timer"
    category = "x-kde.alarm"

    def __init__(self, label: str, args: argparse.Namespace | None = None) -> None:
        super().__init__(args)
        self._label = label

    def message(self) -> tuple[str, str]:
        return f"Timer Finished: {self._label or 'Timer'}", "Your countdown timer has ended."


class PomodoroAlert(NotificationAlert):
    """Critical alert emitted when a Pomodoro focus or break interval ends."""

    icon = "view-calendar-time-spent"
    urgency = "critical"
    sound_kind = "pomodoro"
    category = "x-kde.alarm"

    _PHASE_LABELS = {
        "focus": "Focus session",
        "short_break": "Short break",
        "long_break": "Long break",
    }

    def __init__(
        self,
        phase: str,
        next_phase: str,
        completed: int,
        auto_started: bool,
        args: argparse.Namespace | None = None,
    ) -> None:
        super().__init__(args)
        self._phase = phase
        self._next_phase = next_phase
        self._completed = completed
        self._auto_started = auto_started

    def message(self) -> tuple[str, str]:
        next_label = self._PHASE_LABELS[self._next_phase]
        if self._phase == "focus":
            title = f"Focus Session #{self._completed} Complete" if self._completed > 0 else "Focus Session Complete"
            body = f"{next_label} started." if self._auto_started else f"Time for your {next_label.lower()}."
        elif self._phase == "short_break":
            title = "Short Break Complete"
            body = f"{next_label} started." if self._auto_started else "Ready to start your next focus session."
        else:
            title = "Long Break Complete"
            body = f"{next_label} started." if self._auto_started else "Ready to begin a new focus cycle."
        return title, body


class TestAlert(NotificationAlert):
    """Diagnostic notification triggered from widget settings."""

    sound_kind = "timer"
    category = "x-kde.alarm"

    def message(self) -> tuple[str, str]:
        return "Light Calendar Test Alert", "Notifications and sound ping are active."


def cmd_mark_alert_fired(args: argparse.Namespace) -> None:
    """Record a fired alert (deduplicated) and invoke notify-send."""
    alert_key = utils._decode_b64_opt(args, "alert_key_b64") or getattr(args, "alert_key", None) or ""
    if not alert_key:
        raise ValueError("--alert-key or --alert-key-b64 is required")

    uid = utils._decode_b64_opt(args, "uid_b64")
    title_b64 = utils._decode_b64_opt(args, "title_b64")
    if title_b64:
        title = title_b64
        body = utils._decode_b64_opt(args, "body_b64")
    elif getattr(args, "title", None) is not None and getattr(args, "body", None) is not None:
        title = args.title
        body = args.body
    else:
        summary = utils._decode_b64_opt(args, "summary_b64") or "Event"
        mins_raw = getattr(args, "minutes", 0)
        mins = 0 if mins_raw is None else int(mins_raw)
        title = summary
        body = "Starting now" if mins == 0 else ("In 1 minute" if mins == 1 else f"In {mins} minutes")

    also_keys: list[str] = []
    also_raw_b64 = getattr(args, "also_keys_b64", None)
    if isinstance(also_raw_b64, str) and also_raw_b64:
        raw_extra = utils._decode_b64_json(also_raw_b64)
        if isinstance(raw_extra, list):
            also_keys = [str(k) for k in raw_extra if k]

    now_ts = utils._now_epoch()
    with storage.FileLock("alerts"):
        fired_file = storage._read_json(config.FIRED_ALERTS_FILE, {})
        if not isinstance(fired_file, dict):
            fired_file = {}
        if alert_key in fired_file:
            utils._output_json({
                "action": "alert-fired",
                "status": "already_fired",
                "alert_key": alert_key,
                "uid": uid,
            })
            return
        fired_file[alert_key] = now_ts
        for extra_k in also_keys:
            fired_file.setdefault(extra_k, now_ts)
        storage._atomic_write_json(config.FIRED_ALERTS_FILE, fired_file)

    alert_cls = AlarmAlert if getattr(args, "kind", "event") == "alarm" else EventAlert
    alert_cls(title, body, args).send()

    utils._output_json({
        "action": "alert-fired",
        "status": "fired",
        "alert_key": alert_key,
        "uid": uid,
        "fired_alerts": fired_file,
    })


def cmd_save_timers(args: argparse.Namespace) -> None:
    """Persist the timers array atomically via base64-encoded JSON payload."""
    try:
        payload = json.loads(base64.b64decode(args.payload_b64).decode("utf-8"))
    except Exception as e:
        utils._stderr(f"save-timers: bad payload: {e}")
        sys.exit(1)
    if not isinstance(payload, list):
        utils._stderr("save-timers: payload must be a JSON list")
        sys.exit(1)
    with storage.FileLock("timers"):
        storage._atomic_write_json(config.TIMERS_FILE, payload)
    utils._output_json({"action": "timers-saved", "count": len(payload)})


def cmd_claim_timer_alert(args: argparse.Namespace) -> None:
    """
    Fire a timer-completion desktop notification with multi-monitor deduplication.

    --tid must match ^[0-9a-f]{16}$ and label is read safely from timers.json.
    """
    tid = args.tid
    if not config._TIMER_ID_RE.match(tid):
        utils._stderr(f"claim-timer-alert: invalid --tid '{tid}' (must be 16 hex chars)")
        sys.exit(1)

    with storage.FileLock("alerts"):
        fired = storage._read_json(config.FIRED_ALERTS_FILE, {})
        if not isinstance(fired, dict):
            fired = {}
        alert_key = f"timer:{tid}"
        if alert_key in fired:
            utils._output_json({"action": "timer-alert-claimed", "status": "already_fired", "tid": tid})
            return

        with storage.FileLock("timers"):
            timers: list[dict[str, Any]] = storage._read_json(config.TIMERS_FILE, [])
            if not isinstance(timers, list):
                timers = []
            label = ""
            for t in timers:
                if t.get("id") == tid:
                    label = t.get("label", "")
                    break

            timers = [t for t in timers if t.get("id") != tid]
            storage._atomic_write_json(config.TIMERS_FILE, timers)

        fired[alert_key] = utils._now_epoch()
        storage._atomic_write_json(config.FIRED_ALERTS_FILE, fired)

    TimerAlert(label, args).send()
    utils._output_json({"action": "timer-alert-claimed", "status": "fired", "tid": tid, "label": label})


def cmd_notify_pomodoro(args: argparse.Namespace) -> None:
    """Fire a desktop notification when a Pomodoro focus or break phase finishes."""
    phase = args.phase
    next_phase = args.next_phase
    completed = max(0, int(args.completed))
    auto_started = args.auto_started == "1"

    PomodoroAlert(phase, next_phase, completed, auto_started, args).send()
    utils._output_json({
        "action": "pomodoro-notified",
        "phase": phase,
        "next_phase": next_phase,
        "completed": completed,
        "auto_started": auto_started,
    })


def cmd_test_notification(args: argparse.Namespace) -> None:
    """Send a test desktop notification and optional sound ping for troubleshooting."""
    sound_enabled, direct_sound, custom_sound = TestAlert(args).send()
    utils._output_json({
        "action": "test-notification",
        "status": "sent",
        "sound_enabled": sound_enabled,
        "direct_sound": direct_sound,
        "custom_sound": custom_sound,
    })
