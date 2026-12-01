#!/usr/bin/env python3
"""Unit tests for helper/ics_sync.py (Tests 1-12 covering core & Clock Tools)."""

from __future__ import annotations

import base64
import datetime
import io
import json
import os
import pathlib
import stat
import sys
import tempfile
import threading
import unittest
from contextlib import redirect_stderr, redirect_stdout
from unittest import mock

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
HELPER_DIR = REPO_ROOT / "helper"
sys.path.insert(0, str(HELPER_DIR))

import ics_sync  # noqa: E402


def _b64_str(s: str) -> str:
    return base64.b64encode(s.encode("utf-8")).decode("ascii")


def _b64_json(obj: object) -> str:
    return _b64_str(json.dumps(obj))


class TempDataDirMixin:
    """Redirect ics_sync module paths into an isolated TemporaryDirectory."""

    def setUp(self) -> None:
        super().setUp()
        self._tmp = tempfile.TemporaryDirectory()
        self.data_dir = pathlib.Path(self._tmp.name) / "lightcalendar"
        self._patches = [
            mock.patch.object(ics_sync.config, "DATA_DIR", self.data_dir),
            mock.patch.object(ics_sync.config, "FEEDS_FILE", self.data_dir / "feeds.json"),
            mock.patch.object(ics_sync.config, "LOCAL_EVENTS_FILE", self.data_dir / "local_events.json"),
            mock.patch.object(ics_sync.config, "ALARMS_ICS_FILE", self.data_dir / "alarms.ics"),
            mock.patch.object(ics_sync.config, "TIMERS_FILE", self.data_dir / "timers.json"),
            mock.patch.object(ics_sync.config, "FIRED_ALERTS_FILE", self.data_dir / "fired_alerts.json"),
            mock.patch.object(ics_sync.config, "CACHE_FILE", self.data_dir / "events_cache.json"),
            mock.patch.object(ics_sync.config, "FEEDS_DIR", self.data_dir / "feeds"),
            mock.patch.object(ics_sync.config, "LOCKS_DIR", self.data_dir / "locks"),
        ]
        for p in self._patches:
            p.start()

    def tearDown(self) -> None:
        for p in reversed(self._patches):
            p.stop()
        self._tmp.cleanup()
        super().tearDown()

    def run_cli(self, argv: list[str]) -> tuple[int, dict | list | None]:
        """Run ics_sync.main() with custom argv and return (exit_code, parsed_json)."""
        buf = io.StringIO()
        err_buf = io.StringIO()
        code = 0
        with mock.patch.object(sys, "argv", ["ics_sync.py", *argv]), redirect_stdout(buf), redirect_stderr(err_buf):
            try:
                ics_sync.main()
            except SystemExit as exc:
                code = exc.code if isinstance(exc.code, int) else 1
        out = buf.getvalue().strip()
        parsed = json.loads(out) if out else None
        return code, parsed

