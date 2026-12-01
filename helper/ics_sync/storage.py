"""Atomic file I/O, directory initialization, and file locking."""

from __future__ import annotations

import fcntl
import json
import os
import pathlib
import shutil
from typing import Any

from . import config, utils


def _migrate_legacy_data_dir() -> None:
    """Copy user data from legacy nobara-lightcalendar folder once when upgrading."""
    legacy_dir = config.DATA_DIR.parent / config.LEGACY_DATA_DIR_NAME
    if config.DATA_DIR.exists() or not legacy_dir.is_dir():
        return
    try:
        shutil.copytree(
            legacy_dir,
            config.DATA_DIR,
            ignore=shutil.ignore_patterns("locks", "*.tmp", "__pycache__"),
        )
        for root, dirs, files in os.walk(config.DATA_DIR):
            root_path = pathlib.Path(root)
            try:
                root_path.chmod(config.DIR_PERMS)
            except OSError:
                pass
            for dname in dirs:
                try:
                    (root_path / dname).chmod(config.DIR_PERMS)
                except OSError:
                    pass
            for fname in files:
                try:
                    (root_path / fname).chmod(config.FILE_PERMS)
                except OSError:
                    pass
    except OSError as exc:
        utils._stderr(f"Legacy data migration warning: {exc}")


def _ensure_dirs() -> None:
    """Create data directories with secure permissions, pre-create alarms.ics and timers.json."""
    _migrate_legacy_data_dir()
    for d in (config.DATA_DIR, config.FEEDS_DIR, config.LOCKS_DIR):
        d.mkdir(parents=True, exist_ok=True)
        try:
            d.chmod(config.DIR_PERMS)
        except OSError:
            pass

    # Pre-create alarms.ics with an empty VCALENDAR if it doesn't exist
    if not config.ALARMS_ICS_FILE.exists():
        _atomic_write_text(
            config.ALARMS_ICS_FILE,
            "BEGIN:VCALENDAR\r\nVERSION:2.0\r\n"
            "PRODID:-//Light Calendar//Alarms//EN\r\n"
            "END:VCALENDAR\r\n",
        )

    # Pre-create timers.json as empty list if it doesn't exist
    if not config.TIMERS_FILE.exists():
        _atomic_write_json(config.TIMERS_FILE, [])

    # Pre-create fired_alerts.json as empty dict if it doesn't exist
    if not config.FIRED_ALERTS_FILE.exists():
        _atomic_write_json(config.FIRED_ALERTS_FILE, {})


def _atomic_write_json(path: pathlib.Path, data: Any) -> None:
    """Write JSON atomically: write .tmp then rename."""
    tmp = path.with_suffix(".tmp")
    payload = json.dumps(data, ensure_ascii=False, indent=2)
    fd = os.open(str(tmp), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, config.FILE_PERMS)
    try:
        os.write(fd, payload.encode("utf-8"))
        os.fsync(fd)
    finally:
        os.close(fd)
    os.rename(str(tmp), str(path))


def _atomic_write_text(path: pathlib.Path, text: str) -> None:
    """Write a plain-text file atomically with secure permissions."""
    tmp = path.with_suffix(".tmp")
    fd = os.open(str(tmp), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, config.FILE_PERMS)
    try:
        os.write(fd, text.encode("utf-8"))
        os.fsync(fd)
    finally:
        os.close(fd)
    os.rename(str(tmp), str(path))


def _read_json(path: pathlib.Path, default: Any = None) -> Any:
    """Read a JSON file, returning *default* if missing / corrupt."""
    try:
        with open(path, "r", encoding="utf-8") as fh:
            return json.load(fh)
    except (FileNotFoundError, json.JSONDecodeError, OSError):
        return default


class FileLock:
    """
    Context-manager wrapper around ``fcntl.flock``.
    Ensures safe concurrent access from dual-monitor / multi-process usage.
    """

    def __init__(self, name: str, shared: bool = False):
        _ensure_dirs()
        self._path = config.LOCKS_DIR / f"{name}.lock"
        self._fd: int | None = None
        self._shared = shared

    def __enter__(self) -> "FileLock":
        self._fd = os.open(str(self._path), os.O_RDWR | os.O_CREAT, config.FILE_PERMS)
        op = fcntl.LOCK_SH if self._shared else fcntl.LOCK_EX
        fcntl.flock(self._fd, op)
        return self

    def __exit__(self, *exc: object) -> None:
        if self._fd is not None:
            fcntl.flock(self._fd, fcntl.LOCK_UN)
            os.close(self._fd)
            self._fd = None


def _parse_json_list(raw: str) -> list:
    """Safely parse a JSON list string, returning [] on failure."""
    try:
        result = json.loads(raw)
        return result if isinstance(result, list) else []
    except (json.JSONDecodeError, TypeError):
        return []
