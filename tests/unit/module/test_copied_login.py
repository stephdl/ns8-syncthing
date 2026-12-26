#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

"""The login that a restore, a clone or a move gives to configure-module."""

import pytest

DOMAIN = "example.org"
GROUP = "syncthing-users"
LDAP = {"AUTH_MODE": "ldap", "USER_DOMAIN": DOMAIN, "ALLOWED_GROUP": GROUP}
# The flag of an instance whose admin password is not known
UNKNOWN = [{}, {"ADMIN_PASSWORD_SET": ""}, {"ADMIN_PASSWORD_SET": "False"}]
UNKNOWN_IDS = ["absent", "empty", "False"]
KNOWN = {"ADMIN_PASSWORD_SET": "True"}


def local(allow_missing):
    return {
        "auth_mode": "local",
        "user_domain": "",
        "allowed_group": "",
        "allow_missing_admin_password": allow_missing,
    }


@pytest.mark.parametrize("flag", UNKNOWN, ids=UNKNOWN_IDS)
def test_domain_missing_no_known_password(sm, capsys, flag):
    assert sm.copied_login(LDAP | flag, ["other.org"]) == local(True)
    logs = capsys.readouterr().err
    assert f"User domain {DOMAIN} not found" in logs
    assert "Set a new admin password in Settings" in logs


def test_domain_missing_known_password(sm, capsys):
    assert sm.copied_login(LDAP | KNOWN, []) == local(False)
    logs = capsys.readouterr().err
    assert f"User domain {DOMAIN} not found" in logs
    assert "Set a new admin password" not in logs


@pytest.mark.parametrize("flag", UNKNOWN + [KNOWN], ids=UNKNOWN_IDS + ["True"])
def test_domain_present(sm, capsys, flag):
    assert sm.copied_login(LDAP | flag, ["other.org", DOMAIN]) == {
        "auth_mode": "ldap",
        "user_domain": DOMAIN,
        "allowed_group": GROUP,
        "allow_missing_admin_password": False,
    }
    assert capsys.readouterr().err == ""


@pytest.mark.parametrize("flag", UNKNOWN, ids=UNKNOWN_IDS)
@pytest.mark.parametrize("mode", [{"AUTH_MODE": "local"}, {"AUTH_MODE": ""}, {}], ids=["local", "empty", "absent"])
def test_local_no_known_password(sm, capsys, mode, flag):
    assert sm.copied_login(mode | flag, [DOMAIN]) == local(True)
    assert "Set a new admin password in Settings" in capsys.readouterr().err


@pytest.mark.parametrize("mode", [{"AUTH_MODE": "local"}, {"AUTH_MODE": ""}, {}], ids=["local", "empty", "absent"])
def test_local_known_password(sm, capsys, mode):
    assert sm.copied_login(mode | KNOWN, [DOMAIN]) == local(False)
    assert capsys.readouterr().err == ""
