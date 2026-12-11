"""HTTP/HTTPS and local file ICS feed downloader."""

from __future__ import annotations

import os
import pathlib
import shutil
import urllib.error
import urllib.parse
import urllib.request

from . import config, storage, utils

def _format_http_error(code: int, reason: str, source: str) -> str:
    """Return an informative HTTP error message, with Google Calendar hints on 404."""
    low = source.lower()
    if code == 404 and "calendar.google.com" in low:
        if "/public/" in low:
            return (
                "HTTP 404 (Google Calendar): Public iCal URL requires 'Make available to public' "
                "enabled in Google Calendar settings, or use the 'Secret address in iCal format' "
                "(/private-.../basic.ics)."
            )
        return (
            "HTTP 404 (Google Calendar): Calendar iCal URL not found. Check that you copied the "
            "complete 'Secret address in iCal format' ending in /basic.ics."
        )
    return f"HTTP {code}: {reason}"


def _write_ics_atomic(dest: pathlib.Path, data: bytes) -> None:
    """Atomically write ICS bytes to *dest* with secure permissions."""
    tmp = dest.with_suffix(".tmp")
    fd = os.open(str(tmp), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, config.FILE_PERMS)
    try:
        os.write(fd, data)
        os.fsync(fd)
    finally:
        os.close(fd)
    os.rename(str(tmp), str(dest))


def _copy_local_ics(src_path: pathlib.Path, dest: pathlib.Path) -> tuple[bool, str]:
    """
    Validate and copy a local ICS file into *dest*.
    If *src_path* was removed after an earlier import and *dest* already holds a
    snapshot, retains *dest* cleanly without error. Returns (changed, error_msg).
    """
    if not src_path.is_file():
        if dest.is_file():
            return False, ""
        return False, f"Local ICS file not found: {src_path}"
    try:
        data = src_path.read_bytes()
    except OSError as e:
        return False, str(e)
    if len(data) > config.MAX_ICS_BYTES:
        return False, f"Feed exceeds {config.MAX_ICS_BYTES // (1024*1024)} MB limit"
    if b"begin:vcalendar" not in data.lower():
        return False, "Local file did not contain a valid VCALENDAR payload."
    try:
        if dest.is_file() and dest.read_bytes() == data:
            return False, ""
        _write_ics_atomic(dest, data)
        return True, ""
    except OSError as e:
        return False, str(e)


def _download_ics(
    url: str,
    dest: pathlib.Path,
    etag: str = "",
    last_modified: str = "",
) -> tuple[bool, str, str, str]:
    """
    Fetch an ICS feed from an HTTP/HTTPS URL or local file path.

    Returns (changed, new_etag, new_last_modified, error_msg).
    - changed=True means fresh data was written to *dest*.
    - changed=False with no error means 304 Not Modified (or retained local snapshot).
    """
    try:
        source = utils._validate_feed_source(url)
    except ValueError as e:
        return False, etag, last_modified, str(e)

    if source.startswith("/"):
        changed, err = _copy_local_ics(pathlib.Path(source), dest)
        return changed, "", "", err

    req = urllib.request.Request(source, method="GET")
    req.add_header(
        "User-Agent",
        "Mozilla/5.0 (compatible; LightCalendar/1.0; +https://github.com/Arbiter1617/lightcalendar)",
    )
    req.add_header("Accept", "text/calendar, */*")

    if etag:
        req.add_header("If-None-Match", etag)
    if last_modified:
        req.add_header("If-Modified-Since", last_modified)

    try:
        with urllib.request.urlopen(req, timeout=config.DOWNLOAD_TIMEOUT) as resp:
            status = resp.status
            if status == 304:
                new_etag = resp.getheader("ETag", etag)
                new_lm = resp.getheader("Last-Modified", last_modified)
                return False, new_etag, new_lm, ""

            new_etag = resp.getheader("ETag", "")
            new_lm = resp.getheader("Last-Modified", "")

            data = resp.read(config.MAX_ICS_BYTES + 1)
            if len(data) > config.MAX_ICS_BYTES:
                return False, "", "", f"Feed exceeds {config.MAX_ICS_BYTES // (1024*1024)} MB limit"

            head = data.lstrip()[:256].lower()
            if b"begin:vcalendar" not in data.lower():
                if head.startswith((b"<!doctype html", b"<html")):
                    return False, etag, last_modified, (
                        "Feed URL returned an HTML web page instead of an .ics calendar file. "
                        "Use the iCal (.ics) address from your calendar settings."
                    )
                return False, etag, last_modified, "Feed response did not contain a valid VCALENDAR payload."

            _write_ics_atomic(dest, data)
            return True, new_etag, new_lm, ""

    except urllib.error.HTTPError as e:
        if e.code == 304:
            return False, etag, last_modified, ""
        return False, etag, last_modified, _format_http_error(e.code, str(e.reason), source)
    except (urllib.error.URLError, OSError, TimeoutError) as e:
        return False, etag, last_modified, str(e)
