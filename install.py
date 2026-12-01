#!/usr/bin/env python3
"""
install.py - Installer / uninstaller for Light Calendar
           (io.github.arbiter1617.lightcalendar, KDE Plasma 6)

Usage:
    python3 install.py             # Install
    python3 install.py --uninstall # Uninstall
    python3 install.py --help      # Show help
"""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import shutil
import subprocess
import sys

REPO_DIR = pathlib.Path(__file__).resolve().parent
PLASMOID_SRC = REPO_DIR / "plasmoid"
HELPER_SRC = REPO_DIR / "helper" / "ics_sync.py"
HELPER_PKG_SRC = REPO_DIR / "helper" / "ics_sync"

APPLET_ID = "io.github.arbiter1617.lightcalendar"
LEGACY_APPLET_ID = "com.nobara.lightcalendar"
_XDG_DATA_HOME = pathlib.Path(os.environ.get("XDG_DATA_HOME") or (pathlib.Path.home() / ".local" / "share"))
DATA_DIR = _XDG_DATA_HOME / "lightcalendar"
LEGACY_DATA_DIR = _XDG_DATA_HOME / "nobara-lightcalendar"
HELPER_DEST = DATA_DIR / "ics_sync.py"
HELPER_PKG_DEST = DATA_DIR / "ics_sync"
PLASMOIDS_DIR = _XDG_DATA_HOME / "plasma" / "plasmoids"
PLASMOID_DEST = PLASMOIDS_DIR / APPLET_ID
LEGACY_PLASMOID_DEST = PLASMOIDS_DIR / LEGACY_APPLET_ID

DIR_PERMS = 0o700
FILE_PERMS = 0o600


def _run(cmd: list[str], *, check: bool = True) -> subprocess.CompletedProcess:
    """Run a command, printing it first."""
    print("  $", " ".join(str(c) for c in cmd))
    return subprocess.run(cmd, check=check, text=True, capture_output=False)


def _ensure_dir(path: pathlib.Path) -> None:
    path.mkdir(parents=True, exist_ok=True)
    try:
        path.chmod(DIR_PERMS)
    except OSError:
        pass


def _copy_file(src: pathlib.Path, dest: pathlib.Path, *, mode: int = FILE_PERMS) -> None:
    shutil.copy2(src, dest)
    try:
        dest.chmod(mode)
    except OSError:
        pass


def _kpackagetool() -> str | None:
    """Return the path to kpackagetool6 (or kpackagetool5 as a fallback)."""
    for name in ("kpackagetool6", "kpackagetool5"):
        found = shutil.which(name)
        if found:
            return found
    return None


def install() -> None:
    print("\nLight Calendar - Installer\n")

    if not PLASMOID_SRC.is_dir():
        sys.exit(
            f"ERROR: plasmoid/ directory not found at {PLASMOID_SRC}\n"
            "Please run this script from the repository root."
        )
    if not HELPER_SRC.is_file() or not HELPER_PKG_SRC.is_dir():
        sys.exit(f"ERROR: helper/ics_sync.py or helper/ics_sync/ not found in {REPO_DIR / 'helper'}")

    print("Step 1: Creating data directory")
    if LEGACY_DATA_DIR.is_dir() and not DATA_DIR.exists():
        print(f"  Migrating data from {LEGACY_DATA_DIR} -> {DATA_DIR}")
        shutil.copytree(
            LEGACY_DATA_DIR,
            DATA_DIR,
            ignore=shutil.ignore_patterns("locks", "*.tmp", "__pycache__"),
        )
    _ensure_dir(DATA_DIR)
    for root_str, dirs, files in os.walk(DATA_DIR):
        root_p = pathlib.Path(root_str)
        try:
            root_p.chmod(DIR_PERMS)
        except OSError:
            pass
        for fname in files:
            try:
                (root_p / fname).chmod(FILE_PERMS)
            except OSError:
                pass
    _ensure_dir(DATA_DIR / "feeds")
    _ensure_dir(DATA_DIR / "locks")
    print(f"  [ok] {DATA_DIR}")

    print("\nStep 2: Installing Python helper")
    _copy_file(HELPER_SRC, HELPER_DEST, mode=0o700)
    if HELPER_PKG_DEST.exists():
        shutil.rmtree(HELPER_PKG_DEST)
    shutil.copytree(
        HELPER_PKG_SRC,
        HELPER_PKG_DEST,
        ignore=shutil.ignore_patterns("__pycache__", "*.pyc"),
    )
    _ensure_dir(HELPER_PKG_DEST)
    for py_file in HELPER_PKG_DEST.glob("*.py"):
        try:
            py_file.chmod(FILE_PERMS)
        except OSError:
            pass
    print(f"  [ok] {HELPER_DEST} + {HELPER_PKG_DEST}")

    print("\nStep 3: Installing Plasma applet")
    tool = _kpackagetool()

    if tool:
        subprocess.run(
            [tool, "--type", "Plasma/Applet", "--remove", APPLET_ID],
            check=False,
            capture_output=True,
        )
        result = _run(
            [tool, "--type", "Plasma/Applet", "--install", str(PLASMOID_SRC)],
            check=False,
        )
        if result.returncode != 0:
            print("  (Trying --upgrade ...)")
            _run([tool, "--type", "Plasma/Applet", "--upgrade", str(PLASMOID_SRC)])
        print(f"  [ok] Installed via {tool}")
    else:
        print("  kpackagetool6 not found: copying plasmoid files directly.")
        _ensure_dir(PLASMOIDS_DIR)
        if PLASMOID_DEST.exists():
            shutil.rmtree(PLASMOID_DEST)
        shutil.copytree(PLASMOID_SRC, PLASMOID_DEST)
        print(f"  [ok] Copied to {PLASMOID_DEST}")

    print("\nStep 4: Verifying helper and compact cache window")
    help_res = subprocess.run(
        [sys.executable, str(HELPER_DEST), "--help"],
        check=False,
        capture_output=True,
        text=True,
    )
    if help_res.returncode != 0:
        sys.exit(f"ERROR: Installed helper failed verification:\n{help_res.stderr}")
    cache_file = DATA_DIR / "events_cache.json"
    if not cache_file.is_file():
        res = subprocess.run(
            [sys.executable, str(HELPER_DEST), "read-cache"],
            check=False,
            capture_output=True,
            text=True,
        )
        if res.returncode == 0:
            print("  [ok] Helper verified; initialized 6-month sliding cache (-1mo .. +5mo)")
        else:
            print("  [ok] Helper verified (cache will initialize on first widget load)")
    else:
        try:
            with open(cache_file, "r", encoding="utf-8") as fh:
                existing_cache = json.load(fh)
            has_window = isinstance(existing_cache, dict) and bool(existing_cache.get("window_start"))
        except (OSError, ValueError):
            has_window = False
        if has_window:
            print("  [ok] Helper verified; 6-month sliding cache window is active")
        else:
            print("  [ok] Helper verified; existing cache will auto-compact to 6 months on Plasma reload")

    legacy_notice = ""
    if LEGACY_PLASMOID_DEST.exists():
        legacy_notice = (
            f"\nNote: Legacy applet '{LEGACY_APPLET_ID}' is still installed.\n"
            f"After adding 'Light Calendar' to your panel, you can remove the old package with:\n"
            f"  python3 install.py --uninstall-legacy\n"
        )

    print(
        "\nInstallation complete.\n"
        "To add the widget:\n"
        "  1. Right-click your KDE taskbar\n"
        "  2. Click 'Add or Manage Widgets...'\n"
        "  3. Search for 'Light Calendar' and drag it onto your panel\n"
        "If updating an already-active panel widget, reload Plasma Shell:\n"
        "  systemctl --user restart plasma-plasmashell\n"
        f"To preview standalone: plasmawindowed {APPLET_ID}\n"
        f"{legacy_notice}"
    )


def uninstall_legacy() -> None:
    print(f"\nRemoving legacy applet ({LEGACY_APPLET_ID})...\n")
    tool = _kpackagetool()
    if tool:
        _run([tool, "--type", "Plasma/Applet", "--remove", LEGACY_APPLET_ID], check=False)
    if LEGACY_PLASMOID_DEST.exists():
        shutil.rmtree(LEGACY_PLASMOID_DEST)
        print(f"  [ok] Removed {LEGACY_PLASMOID_DEST}")
    print("\n[ok] Legacy package cleanup finished.\n")


def uninstall() -> None:
    print("\nLight Calendar - Uninstaller\n")

    print("Step 1: Removing Plasma applet")
    tool = _kpackagetool()
    removed_via_tool = False

    if tool:
        result = _run(
            [tool, "--type", "Plasma/Applet", "--remove", APPLET_ID],
            check=False,
        )
        if result.returncode == 0:
            removed_via_tool = True
            print(f"  [ok] Removed via {tool}")
        else:
            print("  (kpackagetool6 reported an error; trying manual removal)")

    if not removed_via_tool:
        if PLASMOID_DEST.exists():
            shutil.rmtree(PLASMOID_DEST)
            print(f"  [ok] Removed {PLASMOID_DEST}")
        else:
            print("  (plasmoid directory not found; already uninstalled?)")

    print(f"\nStep 2: Data directory ({DATA_DIR})")
    if DATA_DIR.exists():
        answer = input("  Remove all calendar data and cache? [y/N] ").strip().lower()
        if answer == "y":
            shutil.rmtree(DATA_DIR)
            print(f"  [ok] Removed {DATA_DIR}")
        else:
            print("  Kept (your feeds, local events, and cache are preserved).")
    else:
        print("  Data directory not found; nothing to remove.")

    print("\n[ok] Uninstall complete.\n")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Installer / uninstaller for Light Calendar (KDE Plasma 6)",
    )
    parser.add_argument(
        "--uninstall",
        action="store_true",
        default=False,
        help="Remove the widget and optionally its data files",
    )
    parser.add_argument(
        "--uninstall-legacy",
        action="store_true",
        default=False,
        help="Remove the old com.nobara.lightcalendar plasmoid package",
    )
    args = parser.parse_args()

    if args.uninstall:
        uninstall()
    elif args.uninstall_legacy:
        uninstall_legacy()
    else:
        install()


if __name__ == "__main__":
    main()
