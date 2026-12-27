#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import io
import json
import os
import pathlib
import runpy
import socket
import subprocess
import sys
import urllib.request

import ldap3
import pytest

ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path[:0] = [str(ROOT / "tests/unit/stubs"), str(ROOT / "imageroot/pypkg")]

import agent  # noqa: E402,F401
import syncthing_health  # noqa: E402
import syncthing_module  # noqa: E402

MODULE_ENV = ["TCP_PORT", "TCP_PORTS", "UDP_PORT", "AGENT_INSTALL_DIR"]


def not_faked(*args, **kwargs):
    # pytest.fail is not an Exception: the module cannot swallow it
    pytest.fail(f"call not faked by this test: {args} {kwargs}")


@pytest.fixture(autouse=True)
def guards(monkeypatch):
    """No real command, no real HTTP request and no real network connection, in any test."""
    monkeypatch.setattr(subprocess, "run", not_faked)
    monkeypatch.setattr(subprocess, "Popen", not_faked)
    monkeypatch.setattr(os, "system", not_faked)
    monkeypatch.setattr(urllib.request, "urlopen", not_faked)
    monkeypatch.setattr(urllib.request.OpenerDirector, "open", not_faked)
    for name in ["connect", "connect_ex", "sendto"]:
        monkeypatch.setattr(socket.socket, name, not_faked)
    monkeypatch.setattr(socket, "getaddrinfo", not_faked)


@pytest.fixture
def sm(tmp_path, monkeypatch):
    """The module library, in an empty directory and without the variables of a configured module."""
    for key in MODULE_ENV:
        monkeypatch.delenv(key, raising=False)
    # The secrets and the state paths of the module are relative to its state directory
    monkeypatch.chdir(tmp_path)
    return syncthing_module


@pytest.fixture
def run_step(sm, monkeypatch, capsys):
    """Run a Python step of an action or an event. Return its exit code and its JSON output."""
    def run(path, data):
        monkeypatch.setattr(sys, "stdin", io.StringIO(json.dumps(data)))
        capsys.readouterr()
        try:
            runpy.run_path(str(ROOT / "imageroot" / path), run_name="__main__")
            code = 0
        except SystemExit as ex:
            code = ex.code or 0
        out = capsys.readouterr().out
        return code, json.loads(out) if out else None
    return run


@pytest.fixture
def health(sm):
    """The sync health library, on top of the module library."""
    return syncthing_health


class Directory:
    """An in-memory LDAP server behind _connect. The bind checks the password, like the real one."""

    def __init__(self, sm, monkeypatch):
        self.entries = {}
        self.connections = []
        self.connect_error = None
        self.search_error = None
        monkeypatch.setattr(sm, "_connect", self.connect)

    def add(self, dn, **attrs):
        self.entries[dn] = attrs

    def connect(self, domain_conf):
        if self.connect_error:
            raise self.connect_error
        server = ldap3.Server(domain_conf["host"], port=int(domain_conf["port"]))
        conn = ldap3.Connection(server, user=domain_conf["bind_dn"] or None,
                                password=domain_conf["bind_password"] or None,
                                client_strategy=ldap3.MOCK_SYNC, raise_exceptions=True)
        for dn, attrs in self.entries.items():
            conn.strategy.add_entry(dn, attrs)
        conn.bind()
        search = conn.search

        def failing_search(*args, **kwargs):
            if self.search_error:
                raise self.search_error
            return search(*args, **kwargs)

        conn.search = failing_search
        self.connections.append(conn)
        return conn


@pytest.fixture
def directory(sm, monkeypatch):
    return Directory(sm, monkeypatch)
