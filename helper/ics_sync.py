#!/usr/bin/env python3
"""
ics_sync.py - CLI entrypoint shim for io.github.arbiter1617.lightcalendar (KDE Plasma 6).

Delegates to the `ics_sync` package located alongside this file.
"""

from __future__ import annotations

import pathlib
import sys

_HERE = str(pathlib.Path(__file__).resolve().parent)
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)

from ics_sync.cli import main  # noqa: E402

if __name__ == "__main__":
    main()
