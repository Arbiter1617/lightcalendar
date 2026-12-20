"""CLI argument parser, lightweight query handlers, and entrypoint for ics_sync."""

from __future__ import annotations

import argparse
import os
import pathlib
import sys
from typing import Any

from . import alerts_cmds, events_cmds, feeds_cmds, storage, timezones, utils
from .alerts_cmds import (  # noqa: F401
    _play_direct_sound,
    _send_desktop_notification,
    cmd_claim_timer_alert,
    cmd_mark_alert_fired,
    cmd_notify_pomodoro,
    cmd_save_timers,
    cmd_test_notification,
)
from .events_cmds import cmd_add_event, cmd_delete_event, cmd_edit_event  # noqa: F401
from .feeds_cmds import (  # noqa: F401
    cmd_add_feed,
    cmd_add_holiday_feed,
    cmd_list_feeds,
    cmd_read_cache,
    cmd_remove_feed,
    cmd_sync,
    cmd_update_feed,
)


def cmd_list_timezones(args: argparse.Namespace) -> None:
    """List available timezones."""
    utils._output_json(timezones._list_timezones())


def cmd_list_slideshow(args: argparse.Namespace) -> None:
    """Return sorted image file paths from a local slideshow folder."""
    folder = utils._decode_b64_opt(args, "folder_b64") or getattr(args, "folder", None) or ""
    folder_path = pathlib.Path(folder).expanduser()
    if not folder or not folder_path.is_dir():
        raise ValueError(f"Slideshow folder not found: {folder}")
    exts = {".png", ".jpg", ".jpeg", ".bmp", ".webp", ".svg"}
    files = [
        str(p)
        for p in sorted(folder_path.iterdir(), key=lambda x: x.name)
        if p.is_file() and p.suffix.lower() in exts
    ]
    utils._output_json({"action": "slideshow-listed", "slideshow_files": files})


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="ics_sync",
        description="CLI back-end for Light Calendar (KDE Plasma 6)",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    def _add_tz_args(p: argparse.ArgumentParser) -> None:
        p.add_argument("--timezone", "--tz", dest="timezone", type=str, default=None)
        p.add_argument("--tz-list", dest="tz_list", type=str, default=None)

    def _add_sound_args(p: argparse.ArgumentParser) -> None:
        p.add_argument("--no-sound", action="store_true", default=False)
        p.add_argument("--direct-sound", action="store_true", default=False)
        p.add_argument("--custom-sound-b64", type=str, default=None)

    p_rc = sub.add_parser("read-cache", help="Print the events cache.")
    _add_tz_args(p_rc)
    p_rc.add_argument("--window-start", dest="window_start", type=str, default=None)
    p_rc.add_argument("--window-end", dest="window_end", type=str, default=None)

    p_lf = sub.add_parser("list-feeds", help="Print feeds.json.")
    p_lf.add_argument("--json", action="store_true", default=False)

    p_sync = sub.add_parser("sync", help="Sync ICS feeds and rebuild cache.")
    p_sync.add_argument("--feed-id", "--feed", dest="feed_id", type=str, default=None)
    p_sync.add_argument("--due-only", action="store_true", default=False)
    _add_tz_args(p_sync)
    p_sync.add_argument("--astro-enabled", type=str, default=None, choices=["0", "1"])
    p_sync.add_argument("--astro-lunar", type=str, default=None, choices=["0", "1"])
    p_sync.add_argument("--astro-seasons", type=str, default=None, choices=["0", "1"])

    p_af = sub.add_parser("add-feed", help="Add a new ICS feed.")
    p_af.add_argument("--name", type=str, default=None)
    p_af.add_argument("--name-b64", type=str, default=None)
    p_af.add_argument("--url", type=str, default=None)
    p_af.add_argument("--url-b64", type=str, default=None)
    p_af.add_argument("--color", type=str, required=True)
    p_af.add_argument("--auto-minutes", type=int, default=0)
    p_af.add_argument("--notifications", type=str, default="[]")
    p_af.add_argument("--notifications-b64", type=str, default=None)
    p_af.add_argument("--sync", action="store_true", default=False)

    p_ah = sub.add_parser("add-holiday-feed", help="Add a Google Public Holiday preset ICS feed.")
    p_ah.add_argument("--region", type=str, default="auto")
    p_ah.add_argument("--color", type=str, default="#2e7d32")
    p_ah.add_argument("--auto-minutes", type=int, default=1440)
    p_ah.add_argument("--timezone", "--tz", dest="timezone", type=str, default=None)

    p_uf = sub.add_parser("update-feed", help="Update an existing feed.")
    p_uf.add_argument("--feed-id", type=str, required=True)
    p_uf.add_argument("--name", type=str, default=None)
    p_uf.add_argument("--color", type=str, default=None)
    p_uf.add_argument("--auto-minutes", type=int, default=None)
    p_uf.add_argument("--notifications", type=str, default=None)
    p_uf.add_argument("--notifications-b64", type=str, default=None)
    p_uf.add_argument("--enabled", type=str, default=None, choices=["0", "1"])

    p_rf = sub.add_parser("remove-feed", help="Remove a feed.")
    p_rf.add_argument("--feed-id", type=str, required=True)

    p_ae = sub.add_parser("add-event", help="Add a local event or alarm.")
    p_ae.add_argument("--b64", type=str, default=None)
    p_ae.add_argument("--title", type=str, default=None)
    p_ae.add_argument("--color", type=str, default=None)
    p_ae.add_argument("--date", type=str, default=None)
    p_ae.add_argument("--repeats", type=str, default="0", choices=["0", "1"])
    p_ae.add_argument("--repeat-freq", type=str, default="")
    p_ae.add_argument("--all-day", type=str, default="0", choices=["0", "1"])
    p_ae.add_argument("--start", type=str, default="00:00")
    p_ae.add_argument("--end", type=str, default="00:00")
    p_ae.add_argument("--join-link", type=str, default="")
    p_ae.add_argument("--location", type=str, default="")
    p_ae.add_argument("--description", type=str, default="")
    p_ae.add_argument("--attachments", type=str, default="[]")
    p_ae.add_argument("--notifications", type=str, default="[]")
    p_ae.add_argument("--target", type=str, default="local", choices=["local", "alarms"])
    _add_tz_args(p_ae)

    p_ee = sub.add_parser("edit-event", help="Edit a local event or alarm.")
    p_ee.add_argument("--b64", type=str, default=None)
    p_ee.add_argument("--uid", type=str, default=None)
    p_ee.add_argument("--title", type=str, default=None)
    p_ee.add_argument("--color", type=str, default=None)
    p_ee.add_argument("--date", type=str, default=None)
    p_ee.add_argument("--repeats", type=str, default=None, choices=["0", "1"])
    p_ee.add_argument("--repeat-freq", type=str, default=None)
    p_ee.add_argument("--all-day", type=str, default=None, choices=["0", "1"])
    p_ee.add_argument("--start", type=str, default=None)
    p_ee.add_argument("--end", type=str, default=None)
    p_ee.add_argument("--join-link", type=str, default=None)
    p_ee.add_argument("--location", type=str, default=None)
    p_ee.add_argument("--description", type=str, default=None)
    p_ee.add_argument("--attachments", type=str, default=None)
    p_ee.add_argument("--notifications", type=str, default=None)
    p_ee.add_argument("--target", type=str, default="local", choices=["local", "alarms"])
    _add_tz_args(p_ee)

    p_de = sub.add_parser("delete-event", help="Delete a local event or alarm.")
    p_de.add_argument("--uid", type=str, default=None)
    p_de.add_argument("--uid-b64", type=str, default=None)
    p_de.add_argument("--occurrence-date", "--occurrence", dest="occurrence_date", type=str, default=None)
    p_de.add_argument("--target", type=str, default="local", choices=["local", "alarms"])
    _add_tz_args(p_de)

    p_maf = sub.add_parser("mark-alert-fired", help="Record a fired alert notification.")
    p_maf.add_argument("--alert-key", type=str, default=None)
    p_maf.add_argument("--alert-key-b64", type=str, default=None)
    p_maf.add_argument("--also-keys-b64", type=str, default=None)
    p_maf.add_argument("--title", type=str, default=None)
    p_maf.add_argument("--title-b64", type=str, default=None)
    p_maf.add_argument("--body", type=str, default=None)
    p_maf.add_argument("--body-b64", type=str, default=None)
    p_maf.add_argument("--uid-b64", type=str, default=None)
    p_maf.add_argument("--summary-b64", type=str, default=None)
    p_maf.add_argument("--minutes", type=int, default=0)
    p_maf.add_argument("--kind", type=str, default="event", choices=["event", "alarm"])
    _add_sound_args(p_maf)

    p_lt = sub.add_parser("list-timezones", help="List available timezones.")
    p_lt.add_argument("--json", action="store_true", default=False)

    p_ls = sub.add_parser("list-slideshow", help="List images in a slideshow folder.")
    p_ls.add_argument("--folder", type=str, default=None)
    p_ls.add_argument("--folder-b64", type=str, default=None)

    p_st = sub.add_parser("save-timers", help="Persist the timers list atomically.")
    p_st.add_argument("--payload-b64", type=str, required=True, help="Base64-encoded JSON array of timer objects.")

    p_cta = sub.add_parser("claim-timer-alert", help="Fire a timer completion notification (deduplicated).")
    p_cta.add_argument("--tid", type=str, required=True, help="16-character lowercase hex timer ID.")
    _add_sound_args(p_cta)

    p_np = sub.add_parser("notify-pomodoro", help="Fire a Pomodoro phase completion notification.")
    p_np.add_argument("--phase", type=str, required=True, choices=["focus", "short_break", "long_break"])
    p_np.add_argument("--next-phase", type=str, required=True, choices=["focus", "short_break", "long_break"])
    p_np.add_argument("--completed", type=int, default=0)
    p_np.add_argument("--auto-started", type=str, default="0", choices=["0", "1"])
    _add_sound_args(p_np)

    p_tn = sub.add_parser("test-notification", help="Send a test notification and sound ping.")
    _add_sound_args(p_tn)

    return parser


_DISPATCH: dict[str, Any] = {
    "read-cache": feeds_cmds.cmd_read_cache,
    "list-feeds": feeds_cmds.cmd_list_feeds,
    "sync": feeds_cmds.cmd_sync,
    "add-feed": feeds_cmds.cmd_add_feed,
    "add-holiday-feed": feeds_cmds.cmd_add_holiday_feed,
    "update-feed": feeds_cmds.cmd_update_feed,
    "remove-feed": feeds_cmds.cmd_remove_feed,
    "add-event": events_cmds.cmd_add_event,
    "edit-event": events_cmds.cmd_edit_event,
    "delete-event": events_cmds.cmd_delete_event,
    "mark-alert-fired": alerts_cmds.cmd_mark_alert_fired,
    "list-timezones": cmd_list_timezones,
    "list-slideshow": cmd_list_slideshow,
    "save-timers": alerts_cmds.cmd_save_timers,
    "claim-timer-alert": alerts_cmds.cmd_claim_timer_alert,
    "notify-pomodoro": alerts_cmds.cmd_notify_pomodoro,
    "test-notification": alerts_cmds.cmd_test_notification,
}


def main() -> None:
    parser = build_parser()
    args = parser.parse_args()
    storage._ensure_dirs()
    handler = _DISPATCH.get(args.command)
    if handler is None:
        parser.print_help(sys.stderr)
        sys.exit(1)
    try:
        handler(args)
    except BrokenPipeError:
        devnull = os.open(os.devnull, os.O_WRONLY)
        os.dup2(devnull, sys.stdout.fileno())
        sys.exit(0)
    except Exception as exc:
        utils._stderr(f"Error: {exc}")
        sys.exit(1)
    sys.exit(0)
