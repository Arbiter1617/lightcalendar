"""HTTP/HTTPS and local file ICS feed downloader."""

from __future__ import annotations

import os
import pathlib
import shutil
import urllib.error
import urllib.parse
import urllib.request

from . import config, storage, utils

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
    - changed=False with no error means 304 Not Modified.
    """
    try:
        source = utils._validate_feed_source(url)
    except ValueError as e:
        return False, etag, last_modified, str(e)

    if source.startswith("/"):
        src_path = pathlib.Path(source)
        if not src_path.is_file():
            return False, etag, last_modified, f"Local ICS file not found: {src_path}"
        try:
            data = src_path.read_bytes()
            if len(data) > config.MAX_ICS_BYTES:
                return False, "", "", f"Feed exceeds {config.MAX_ICS_BYTES // (1024*1024)} MB limit"
            tmp = dest.with_suffix(".tmp")
            fd = os.open(str(tmp), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, config.FILE_PERMS)
            try:
                os.write(fd, data)
                os.fsync(fd)
            finally:
                os.close(fd)
            os.rename(str(tmp), str(dest))
            return True, "", "", ""
        except OSError as e:
            return False, etag, last_modified, str(e)

    req = urllib.request.Request(source, method="GET")
    req.add_header("User-Agent", "lightcalendar/1.0")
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

            # Read with size cap
            data = resp.read(config.MAX_ICS_BYTES + 1)
            if len(data) > config.MAX_ICS_BYTES:
                return False, "", "", f"Feed exceeds {config.MAX_ICS_BYTES // (1024*1024)} MB limit"

            # Atomic write
            tmp = dest.with_suffix(".tmp")
            fd = os.open(str(tmp), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, config.FILE_PERMS)
            try:
                os.write(fd, data)
                os.fsync(fd)
            finally:
                os.close(fd)
            os.rename(str(tmp), str(dest))

            return True, new_etag, new_lm, ""

    except urllib.error.HTTPError as e:
        if e.code == 304:
            return False, etag, last_modified, ""
        return False, etag, last_modified, f"HTTP {e.code}: {e.reason}"
    except (urllib.error.URLError, OSError, TimeoutError) as e:
        return False, etag, last_modified, str(e)
