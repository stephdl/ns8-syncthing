#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

"""Sync health counters of the get-sync-status action."""

import datetime
import posixpath
import subprocess
import sys
import time
import urllib.parse

import agent
import syncthing_module as sm

# A field stays None when it is unknown
NULLS = {
    "folder_states": None,
    "folders_outside_data": None,
    "data": None,
    "disk": None,
    "devices_never_connected": None,
    "last_device_seen": None,
    "pending_devices": None,
    "pending_folders": None,
    "listening": None,
}
# Seconds for all the folder calls together
FOLDERS_BUDGET = 10
# Home of Syncthing in the container, what "~" stands for
HOME = "/var/syncthing"
EPOCH = datetime.datetime(1970, 1, 1, tzinfo=datetime.timezone.utc)


def health(system, config):
    """Return the health fields. A source that fails leaves only its own fields unknown."""
    fields = dict(NULLS)
    for label, read in [
        ("listeners", lambda: _listening(system)),
        ("folder paths", lambda: _outside_data(config)),
        ("devices", lambda: _devices(system, config)),
        ("pending devices", lambda: _pending("devices")),
        ("pending folders", lambda: _pending("folders")),
        ("disk", _disk),
        ("folder states", lambda: _folders(config)),
    ]:
        try:
            fields.update(read())
        except Exception as ex:
            _warn(label, ex)
    return fields


def _warn(label, ex, detail=""):
    # Never the message of the error: it can hold a folder ID, a path or an address
    print(agent.SD_WARNING + f"Sync health: {label} unknown ({type(ex).__name__}){detail}", file=sys.stderr)


def _get(path, timeout=3):
    # No retry: it sleeps, and Syncthing has just answered
    return sm.request("GET", path, timeout=timeout, retries=0)


def _listening(system):
    # A relay alone does not count
    return {"listening": any(
        address.startswith(("tcp", "quic")) and listener["error"] is None
        for address, listener in system["connectionServiceStatus"].items()
    )}


def _outside_data(config):
    outside = 0
    for folder in config["folders"]:
        path = folder["path"]
        if path == "~" or path.startswith("~/"):
            path = HOME + path[1:]
        # The container starts in "/"; normpath alone keeps a leading "//"
        path = posixpath.normpath("/" + path.lstrip("/"))
        if path != sm.DATA_PATH and not path.startswith(sm.DATA_PATH + "/"):
            outside += 1
    return {"folders_outside_data": outside}


def _devices(system, config):
    stats = _get("/rest/stats/device")
    never = 0
    latest = None
    for device in config["devices"]:
        if device["deviceID"] == system["myID"]:
            continue
        seen = datetime.datetime.fromisoformat(stats[device["deviceID"]]["lastSeen"])
        # Syncthing gives 1970, in local time, for a device never seen
        if seen <= EPOCH:
            never += not device["paused"]
        elif latest is None or seen > latest:
            latest = seen
    return {
        "devices_never_connected": never,
        "last_device_seen": latest.astimezone(datetime.timezone.utc).isoformat() if latest else "",
    }


def _pending(kind):
    # One key per device or folder, however many devices offer it
    return {f"pending_{kind}": len(_get(f"/rest/cluster/pending/{kind}"))}


def _disk():
    df = subprocess.run(["podman", "exec", "syncthing-app", "df", "-P", "-k", sm.DATA_PATH],
                        capture_output=True, text=True, timeout=5, check=True)
    columns = df.stdout.splitlines()[-1].split()
    return {"disk": {"free": int(columns[3]) * 1024, "size": int(columns[1]) * 1024}}


def _folder_state(status):
    # An empty state is a folder not running yet: its zeros mean nothing
    if not status["state"]:
        raise ValueError("folder not running yet")
    if status["state"] == "error" or status["error"] or status["errors"] > 0:
        return "error"
    if status["needTotalItems"] > 0 or status["state"] in ("sync-waiting", "sync-preparing", "syncing"):
        return "incomplete"
    return "up_to_date"


def _folders(config):
    states = {"up_to_date": 0, "incomplete": 0, "error": 0, "paused": 0}
    data = {"files": 0, "bytes": 0}
    deadline = time.monotonic() + FOLDERS_BUDGET
    done = 0
    try:
        for folder in config["folders"]:
            if folder["paused"]:
                states["paused"] += 1
                continue
            left = deadline - time.monotonic()
            if left <= 0:
                raise TimeoutError("folder time limit")
            # The time left is the timeout: a slow call cannot pass the deadline
            status = _get("/rest/db/status?" + urllib.parse.urlencode({"folder": folder["id"]}), timeout=left)
            states[_folder_state(status)] += 1
            data["files"] += status["localFiles"]
            data["bytes"] += status["localBytes"]
            done += 1
    except Exception as ex:
        # A partial sum would be wrong: both fields stay unknown
        _warn("folder states", ex, f" after {done} folders")
        return {}
    return {"folder_states": states, "data": data}
