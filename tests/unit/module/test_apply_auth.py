#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

"""The login that syncthing-apply-config gives to Syncthing."""

import importlib.machinery
import importlib.util
import os
import pathlib

import agent
import pytest

SCRIPT = pathlib.Path(__file__).resolve().parents[3] / "imageroot/bin/syncthing-apply-config"
GUI = "/rest/config/gui"
HASH = "$2a$10$hash"


class Syncthing:
    """The GUI section of Syncthing, behind sm.request, and the environment file of the module."""

    def __init__(self):
        self.gui = {"user": "admin", "password": HASH, "authMode": "static"}
        self.patches = []
        self.env = {}

    def request(self, method, path, data=None, **kwargs):
        assert path == GUI
        if method == "GET":
            return dict(self.gui)
        assert method == "PATCH"
        self.patches.append(data)
        self.gui |= data
        return None

    def set_env(self, name, value):
        self.env[name] = value


@pytest.fixture
def script(sm):
    # The script has no .py suffix
    loader = importlib.machinery.SourceFileLoader("syncthing_apply_config", str(SCRIPT))
    module = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
    loader.exec_module(module)
    return module


@pytest.fixture
def syncthing(sm, monkeypatch):
    fake = Syncthing()
    monkeypatch.setattr(sm, "request", fake.request)
    monkeypatch.setattr(agent, "set_env", fake.set_env, raising=False)
    for name in ["AUTH_MODE", "USER_DOMAIN", "ALLOWED_GROUP", "ADMIN_PASSWORD_SET"]:
        monkeypatch.delenv(name, raising=False)
    os.mkdir("secrets")
    return fake


def apply_login(script):
    return script.apply_auth(script.apply_admin_password())


@pytest.mark.parametrize("flag", [None, "", "False"], ids=["absent", "empty", "False"])
@pytest.mark.parametrize("current", ["static", "ldap"])
def test_local_no_known_password_closes_the_login(sm, script, syncthing, monkeypatch, current, flag):
    monkeypatch.setenv("AUTH_MODE", "local")
    if flag is not None:
        monkeypatch.setenv("ADMIN_PASSWORD_SET", flag)
    syncthing.gui["authMode"] = current
    assert apply_login(script) is True
    assert len(syncthing.patches) == 1
    patch = syncthing.patches[0]
    assert set(patch) == {"user", "password", "authMode"}
    assert patch["user"] == "admin"
    assert patch["authMode"] == "static"
    assert sm.password_is_strong(patch["password"]) is True
    assert syncthing.env == {}
    assert not os.path.exists(sm.ADMIN_PASSWORD_FILE)


def test_closing_password_is_never_logged(script, syncthing, monkeypatch, capsys):
    monkeypatch.setenv("AUTH_MODE", "local")
    apply_login(script)
    out = capsys.readouterr()
    assert "the GUI stays closed" in out.err
    assert syncthing.patches[0]["password"] not in out.err + out.out


def test_local_known_password_keeps_it(script, syncthing, monkeypatch):
    monkeypatch.setenv("AUTH_MODE", "local")
    monkeypatch.setenv("ADMIN_PASSWORD_SET", "True")
    syncthing.gui["authMode"] = "ldap"
    assert apply_login(script) is True
    assert syncthing.patches == [{"authMode": "static"}]
    assert syncthing.gui["password"] == HASH
    assert syncthing.env == {}


@pytest.mark.parametrize("current", ["static", "ldap"])
def test_pending_typed_password(sm, script, syncthing, monkeypatch, current):
    monkeypatch.setenv("AUTH_MODE", "local")
    syncthing.gui["authMode"] = current
    with open(sm.ADMIN_PASSWORD_FILE, "w") as f:
        f.write("Typed,Pass1")
    assert apply_login(script) is True
    assert syncthing.gui == {"user": "admin", "password": "Typed,Pass1", "authMode": "static"}
    assert [p["password"] for p in syncthing.patches if "password" in p] == ["Typed,Pass1"]
    assert syncthing.env == {"ADMIN_PASSWORD_SET": "True"}
    assert not os.path.exists(sm.ADMIN_PASSWORD_FILE)


def test_ldap_domain_missing_leaves_the_login(script, syncthing, monkeypatch):
    class NoDomain:
        def get_domain(self, name):
            assert name == "example.org"
            return None

    monkeypatch.setattr(script, "Ldapproxy", NoDomain)
    monkeypatch.setenv("AUTH_MODE", "ldap")
    monkeypatch.setenv("USER_DOMAIN", "example.org")
    monkeypatch.setenv("ALLOWED_GROUP", "syncthing-users")
    syncthing.gui["authMode"] = "ldap"
    assert apply_login(script) is False
    assert syncthing.patches == []
    assert syncthing.env == {}
