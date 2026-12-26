#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import subprocess
import urllib.parse

import pytest

ME = "MEMEMEM-0000000"
PEER = "PEERPEE-1111111"
OTHER = "OTHEROT-2222222"
NEVER = "1970-01-01T01:00:00+01:00"
DF = ("Filesystem     1024-blocks    Used Available Capacity Mounted on\n"
      "/dev/vda1           1000000  400000    600000      40% /var/syncthing/data\n")
DISK = {"free": 600000 * 1024, "size": 1000000 * 1024}
ZERO_STATES = {"up_to_date": 0, "incomplete": 0, "error": 0, "paused": 0}


def folder(fid, path=None, paused=False):
    return {"id": fid, "path": path or f"/var/syncthing/data/{fid}", "paused": paused}


def db_status(**kwargs):
    status = {"state": "idle", "error": "", "errors": 0, "needTotalItems": 0, "localFiles": 2, "localBytes": 100}
    status.update(kwargs)
    return status


class Syncthing:
    """The REST API, df and the clock of one instance. A delay moves the fake clock only."""

    def __init__(self, sm):
        self.sm = sm
        self.now = 1000.0
        self.folders = []
        self.statuses = {}
        self.devices = [{"deviceID": ME, "paused": False}]
        self.stats = {}
        self.pending = {"devices": {}, "folders": {}}
        self.listeners = {"tcp://0.0.0.0:22000": {"error": None}}
        self.failing = set()
        self.delays = {}
        self.calls = []
        self.df = subprocess.CompletedProcess([], 0, DF, "")

    def add_folder(self, fid, path=None, paused=False, **status):
        self.folders.append(folder(fid, path, paused))
        self.statuses[fid] = db_status(**status)

    def add_device(self, device_id, last_seen=NEVER, paused=False):
        self.devices.append({"deviceID": device_id, "paused": paused})
        self.stats[device_id] = {"lastSeen": last_seen}

    def monotonic(self):
        return self.now

    def request(self, method, path, data=None, timeout=10, retries=5):
        assert method == "GET"
        self.calls.append((path, timeout, retries))
        url = urllib.parse.urlsplit(path)
        fid = urllib.parse.parse_qs(url.query).get("folder", [None])[0]
        delay = self.delays.get(fid, 0)
        self.now += min(delay, timeout)
        if delay > timeout or url.path in self.failing:
            raise self.sm.SyncthingError(f"{method} {path}: /var/syncthing/data/secret 192.0.2.7")
        if url.path == "/rest/db/status":
            return self.statuses[fid]
        if url.path == "/rest/stats/device":
            return self.stats
        return self.pending[url.path.rsplit("/", 1)[1]]

    def run(self, args, **kwargs):
        assert args == ["podman", "exec", "syncthing-app", "df", "-P", "-k", "/var/syncthing/data"]
        assert kwargs["timeout"] == 5 and kwargs["capture_output"]
        if isinstance(self.df, Exception):
            raise self.df
        if kwargs.get("check"):
            self.df.check_returncode()
        return self.df

    def health(self, module):
        return module.health({"myID": ME, "connectionServiceStatus": self.listeners},
                             {"folders": self.folders, "devices": self.devices})


@pytest.fixture
def st(sm, health, monkeypatch):
    fake = Syncthing(sm)
    monkeypatch.setattr(sm, "request", fake.request)
    monkeypatch.setattr(subprocess, "run", fake.run)
    monkeypatch.setattr(health, "time", fake)
    return fake


def test_no_folder_and_no_device(st, health):
    assert st.health(health) == {
        "folder_states": ZERO_STATES,
        "folders_outside_data": 0,
        "data": {"files": 0, "bytes": 0},
        "disk": DISK,
        "devices_never_connected": 0,
        "last_device_seen": "",
        "pending_devices": 0,
        "pending_folders": 0,
        "listening": True,
    }


@pytest.mark.parametrize("status, expected", [
    ({}, "up_to_date"),
    ({"state": "scanning"}, "up_to_date"),
    ({"state": "cleaning"}, "up_to_date"),
    ({"state": "starting"}, "up_to_date"),
    ({"state": "error"}, "error"),
    ({"error": "folder path missing"}, "error"),
    ({"errors": 1}, "error"),
    ({"errors": 1, "needTotalItems": 3, "state": "syncing"}, "error"),
    ({"needTotalItems": 1}, "incomplete"),
    ({"state": "sync-waiting"}, "incomplete"),
    ({"state": "sync-preparing"}, "incomplete"),
    ({"state": "syncing"}, "incomplete"),
])
def test_folder_state(st, health, status, expected):
    st.add_folder("docs", **status)
    fields = st.health(health)
    assert fields["folder_states"] == {**ZERO_STATES, expected: 1}
    assert fields["data"] == {"files": 2, "bytes": 100}


def test_paused_folder_is_not_read(st, health):
    st.add_folder("docs")
    st.add_folder("old", paused=True, state="error")
    fields = st.health(health)
    assert fields["folder_states"] == {**ZERO_STATES, "up_to_date": 1, "paused": 1}
    assert fields["data"] == {"files": 2, "bytes": 100}
    assert not any("folder=old" in path for path, _, _ in st.calls)


def test_folder_not_running_yet(st, health):
    st.add_folder("docs", state="")
    fields = st.health(health)
    assert fields["folder_states"] is None and fields["data"] is None
    assert fields["disk"] == DISK


@pytest.mark.parametrize("path, outside", [
    ("/var/syncthing/data", 0),
    ("/var/syncthing/data/docs", 0),
    ("/var/syncthing/data/", 0),
    ("//var/syncthing/data/docs", 0),
    ("~/data/x", 0),
    ("~", 1),
    ("/var/syncthing/data2", 1),
    ("/var/syncthing/data/../database", 1),
    ("/var/syncthing/outside", 1),
])
def test_folder_outside_data(st, health, path, outside):
    st.add_folder("docs", path=path)
    assert st.health(health)["folders_outside_data"] == outside


def test_devices_never_connected(st, health):
    st.stats[ME] = {"lastSeen": "2030-01-01T00:00:00Z"}
    st.add_device(PEER)
    st.add_device(OTHER, last_seen="1969-12-31T19:00:00-05:00")
    st.add_device("PAUSEDN-3333333", paused=True)
    fields = st.health(health)
    assert fields["devices_never_connected"] == 2
    assert fields["last_device_seen"] == ""


def test_last_device_seen_compares_dates_not_texts(st, health):
    # The later text is the earlier date
    st.add_device(PEER, last_seen="2026-12-01T12:00:00+05:00")
    st.add_device(OTHER, last_seen="2026-12-01T09:00:00+00:00", paused=True)
    fields = st.health(health)
    assert fields["last_device_seen"] == "2026-12-01T09:00:00+00:00"
    assert fields["devices_never_connected"] == 0


def test_last_device_seen_is_utc(st, health):
    st.add_device(PEER, last_seen="2026-12-01T12:00:00+02:00")
    assert st.health(health)["last_device_seen"] == "2026-12-01T10:00:00+00:00"


def test_device_without_statistics(st, health):
    st.devices.append({"deviceID": PEER, "paused": False})
    fields = st.health(health)
    assert fields["devices_never_connected"] is None and fields["last_device_seen"] is None


def test_pending(st, health):
    st.pending = {"devices": {PEER: {}}, "folders": {"docs": {"offeredBy": {PEER: {}, OTHER: {}}}}}
    fields = st.health(health)
    assert fields["pending_devices"] == 1
    assert fields["pending_folders"] == 1


@pytest.mark.parametrize("listeners, expected", [
    ({"tcp://0.0.0.0:22000": {"error": None}}, True),
    ({"tcp://0.0.0.0:22000": {"error": "in use"}, "quic://0.0.0.0:22000": {"error": None}}, True),
    ({"tcp://0.0.0.0:22000": {"error": "in use"}, "quic://0.0.0.0:22000": {"error": "in use"}}, False),
    ({"dynamic+https://relays.example/endpoint": {"error": None}}, False),
])
def test_listening(st, health, listeners, expected):
    st.listeners = listeners
    assert st.health(health)["listening"] is expected


@pytest.mark.parametrize("df", [
    subprocess.CompletedProcess([], 1, "", "no such container"),
    subprocess.CompletedProcess([], 0, "garbage\n", ""),
    subprocess.CompletedProcess([], 0, "", ""),
    subprocess.TimeoutExpired("podman", 5),
])
def test_disk_unknown(st, health, df):
    st.df = df
    fields = st.health(health)
    assert fields["disk"] is None
    assert fields["folder_states"] == ZERO_STATES


@pytest.mark.parametrize("path, unknown", [
    ("/rest/stats/device", ["devices_never_connected", "last_device_seen"]),
    ("/rest/cluster/pending/devices", ["pending_devices"]),
    ("/rest/cluster/pending/folders", ["pending_folders"]),
    ("/rest/db/status", ["folder_states", "data"]),
])
def test_one_failed_call(st, health, path, unknown):
    st.add_folder("docs")
    st.failing.add(path)
    fields = st.health(health)
    assert sorted(key for key, value in fields.items() if value is None) == sorted(unknown)


def test_bad_system_status_and_config(st, health):
    st.listeners = None
    st.folders = [{"id": "docs"}]
    fields = st.health(health)
    assert fields["listening"] is None and fields["folders_outside_data"] is None
    assert fields["folder_states"] is None
    assert fields["pending_folders"] == 0


@pytest.mark.parametrize("delays, calls", [
    ([3, 3, 3, 3, 3], 4),
    ([0, 60, 0], 2),
], ids=["many slow folders", "one call hangs"])
def test_time_limit(st, health, delays, calls):
    for number, delay in enumerate(delays):
        st.add_folder(f"f{number}")
        st.delays[f"f{number}"] = delay
    start = st.now
    fields = st.health(health)
    assert st.now - start == 10
    assert len([path for path, _, _ in st.calls if "/rest/db/status" in path]) == calls
    assert fields["folder_states"] is None and fields["data"] is None
    assert fields["disk"] == DISK and fields["pending_folders"] == 0


def test_calls_without_retry(st, health):
    st.add_folder("docs")
    st.health(health)
    assert len(st.calls) == 4
    assert all(retries == 0 for _, _, retries in st.calls)


def test_folder_id_is_encoded(st, health):
    st.add_folder("a & b")
    assert st.health(health)["folder_states"]["up_to_date"] == 1
    assert "/rest/db/status?folder=a+%26+b" in [path for path, _, _ in st.calls]


def test_logs_hold_no_error_text(st, health, capsys):
    st.add_folder("secret-id")
    st.failing.update(["/rest/db/status", "/rest/stats/device", "/rest/cluster/pending/folders"])
    st.df = subprocess.CalledProcessError(1, ["podman", "/var/syncthing/data"], "secret", "192.0.2.7")
    st.health(health)
    out, err = capsys.readouterr()
    assert out == ""
    assert "Sync health: folder states unknown (SyncthingError) after 0 folders" in err
    assert len(err.splitlines()) == 4
    for text in ["secret", "/var/", "/rest/", "192.0.2.7"]:
        assert text not in err
