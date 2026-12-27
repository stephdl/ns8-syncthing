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
import ldap3
import pytest

SCRIPT = pathlib.Path(__file__).resolve().parents[3] / "imageroot/bin/syncthing-apply-config"
GUI = "/rest/config/gui"
LDAP = "/rest/config/ldap"
CLOSED = "127.0.0.1:1"
DOMAIN_CONF = {
    "host": "127.0.0.1", "port": "20004", "schema": "rfc2307", "base_dn": "dc=example,dc=org",
    "bind_dn": "cn=svc,dc=example,dc=org", "bind_password": "s3cret",
}
OPEN_LDAP = {
    "address": "accountprovider:20004",
    "bindDN": "uid=%s,ou=People,dc=example,dc=org",
    "searchBaseDN": "cn=syncthing-users,ou=Groups,dc=example,dc=org",
    "searchFilter": "(&(objectClass=posixGroup)(memberUid=%s))",
}
HASH = "$2a$10$hash"


class Syncthing:
    """The GUI and LDAP sections of Syncthing, behind sm.request, and the environment file of the module."""

    def __init__(self):
        self.gui = {"user": "admin", "password": HASH, "authMode": "static"}
        self.ldap = {"address": "", "bindDN": "", "searchBaseDN": "", "searchFilter": ""}
        self.patches = []
        self.restarts = 0
        self.env = {}

    def request(self, method, path, data=None, **kwargs):
        section = {GUI: self.gui, LDAP: self.ldap}[path]
        if method == "GET":
            return dict(section)
        assert method == "PATCH"
        self.patches.append(data)
        section |= data
        return None

    def restart(self):
        self.restarts += 1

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
    monkeypatch.setattr(sm, "restart", fake.restart)
    monkeypatch.setattr(agent, "set_env", fake.set_env, raising=False)
    for name in ["AUTH_MODE", "USER_DOMAIN", "ALLOWED_GROUP", "ADMIN_PASSWORD_SET"]:
        monkeypatch.delenv(name, raising=False)
    os.mkdir("secrets")
    return fake


@pytest.fixture
def domains(script, monkeypatch):
    """The user domains of the cluster, for an instance in domain mode."""
    known = {}

    class Ldapproxy:
        def get_domain(self, name):
            return known.get(name)

    monkeypatch.setattr(script, "Ldapproxy", Ldapproxy)
    monkeypatch.setenv("AUTH_MODE", "ldap")
    monkeypatch.setenv("USER_DOMAIN", "example.org")
    monkeypatch.setenv("ALLOWED_GROUP", "syncthing-users")
    return known


def apply_login(script, check=True):
    return script.apply_auth(script.apply_admin_password(), check=check)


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


def test_ldap_domain_missing_leaves_the_login(script, syncthing, domains):
    syncthing.gui["authMode"] = "ldap"
    assert apply_login(script) is False
    assert syncthing.patches == []
    assert syncthing.env == {}


@pytest.mark.parametrize("current", ["static", "ldap"])
def test_ldap_directory_down_leaves_the_login(script, syncthing, domains, directory, current):
    domains["example.org"] = DOMAIN_CONF
    directory.connect_error = ldap3.core.exceptions.LDAPSocketOpenError("refused")
    syncthing.gui["authMode"] = current
    assert apply_login(script) is False
    assert syncthing.patches == []
    assert syncthing.restarts == 0


# --no-check: a copy or a domain event

@pytest.mark.parametrize("known", [None, "True"], ids=["no known password", "known password"])
@pytest.mark.parametrize("current", ["static", "ldap"])
def test_no_check_domain_missing_closes_the_login(script, syncthing, domains, monkeypatch, current, known):
    if known:
        monkeypatch.setenv("ADMIN_PASSWORD_SET", known)
    syncthing.gui["authMode"] = current
    syncthing.ldap |= OPEN_LDAP
    assert apply_login(script, check=False) is True
    assert syncthing.gui == {"user": "admin", "password": HASH, "authMode": "ldap"}
    # The filter stays: it tells the group when the domain comes back
    assert {k: syncthing.ldap[k] for k in OPEN_LDAP} == OPEN_LDAP | {"address": CLOSED}
    assert syncthing.restarts == 1
    # The address is closed before the mode changes
    assert "address" in syncthing.patches[0]
    assert syncthing.env == {}


def test_no_check_closed_twice_changes_nothing(script, syncthing, domains):
    apply_login(script, check=False)
    syncthing.patches.clear()
    assert apply_login(script, check=False) is True
    assert syncthing.patches == []
    assert syncthing.restarts == 1


def test_no_check_domain_back_opens_the_login(script, syncthing, domains):
    apply_login(script, check=False)
    domains["example.org"] = DOMAIN_CONF
    assert apply_login(script, check=False) is True
    assert {k: syncthing.ldap[k] for k in OPEN_LDAP} == OPEN_LDAP
    assert syncthing.gui["authMode"] == "ldap"
    assert syncthing.restarts == 2


def test_no_check_directory_down_writes_the_settings(script, syncthing, domains, directory):
    domains["example.org"] = DOMAIN_CONF
    directory.connect_error = ldap3.core.exceptions.LDAPSocketOpenError("refused")
    assert apply_login(script, check=False) is True
    assert {k: syncthing.ldap[k] for k in OPEN_LDAP} == OPEN_LDAP
    assert syncthing.gui["authMode"] == "ldap"


def test_no_check_healthy_instance_is_not_touched(script, syncthing, domains):
    domains["example.org"] = DOMAIN_CONF
    syncthing.gui["authMode"] = "ldap"
    syncthing.ldap |= OPEN_LDAP
    assert apply_login(script, check=False) is True
    assert syncthing.patches == []
    assert syncthing.restarts == 0


def test_no_check_local_no_known_password_closes_the_login(script, syncthing, monkeypatch):
    monkeypatch.setenv("AUTH_MODE", "local")
    assert apply_login(script, check=False) is True
    assert syncthing.gui["authMode"] == "static"
    assert syncthing.gui["password"] != HASH
    assert syncthing.env == {}


@pytest.mark.parametrize("argv, check", [([], True), (["--no-check"], False)], ids=["default", "no check"])
def test_option_reaches_the_login(sm, script, monkeypatch, argv, check):
    seen = []
    monkeypatch.setattr(script.sys, "argv", ["syncthing-apply-config"] + argv)
    monkeypatch.setattr(sm, "wait_ready", lambda: None)
    monkeypatch.setattr(sm, "request", lambda *args: None)
    monkeypatch.setattr(script, "apply_options", lambda: None)
    monkeypatch.setattr(script, "apply_admin_password", lambda: True)
    monkeypatch.setattr(script, "apply_auth", lambda known, check: seen.append(check) or True)
    assert script.main() == 0
    assert seen == [check]
