#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

"""The input that a restore, a clone or a move gives to configure-module."""

import json
import pathlib

import agent
import pytest

ROOT = pathlib.Path(__file__).resolve().parents[3]
LOCAL = {
    "TRAEFIK_HOST": "sync.example.org",
    "TRAEFIK_LETS_ENCRYPT": "True",
    "AUTH_MODE": "local",
    "USER_DOMAIN": "",
    "ALLOWED_GROUP": "",
    "GLOBAL_DISCOVERY": "False",
    "RELAYS_ENABLED": "False",
    "BACKUP_DATA": "False",
}
LDAP = LOCAL | {"AUTH_MODE": "ldap", "USER_DOMAIN": "example.org", "ALLOWED_GROUP": "syncthing-users"}
COPY = {
    "host": "sync.example.org",
    "lets_encrypt": False,
    "auth_mode": "local",
    "user_domain": "",
    "allowed_group": "",
    "global_discovery": False,
    "relays": False,
    "backup_data": False,
    "copy": True,
}
LDAP_COPY = COPY | {"auth_mode": "ldap", "user_domain": "example.org", "allowed_group": "syncthing-users"}


def test_domain_login_is_kept(sm):
    # No agent call: the domain is not looked up
    assert sm.copy_settings(LDAP) == LDAP_COPY


@pytest.mark.parametrize("flag", [{}, {"ADMIN_PASSWORD_SET": ""}, {"ADMIN_PASSWORD_SET": "True"}],
                         ids=["absent", "empty", "known"])
def test_local_login_is_kept(sm, flag):
    assert sm.copy_settings(LOCAL | flag) == COPY


def test_defaults_of_missing_variables(sm):
    assert sm.copy_settings({"TRAEFIK_HOST": "sync.example.org"}) == COPY | {
        "global_discovery": True, "relays": True, "backup_data": True}


def test_input_fits_the_schema(sm):
    schema = json.loads((ROOT / "imageroot/actions/configure-module/validate-input.json").read_text())
    data = sm.copy_settings(LDAP)
    assert set(data) <= set(schema["properties"])
    assert set(schema["required"]) <= set(data)


@pytest.mark.parametrize("action", ["restore-module", "clone-module"])
def test_actions_send_the_settings_of_the_source(sm, run_step, monkeypatch, action):
    calls = []
    monkeypatch.setenv("AGENT_ID", "module/syncthing9")
    for name, value in LDAP.items():
        # A restore reads its request, a clone its own environment
        monkeypatch.setenv(name, value if action == "clone-module" else "wrong")
    monkeypatch.setattr(agent.tasks, "run", lambda **kwargs: calls.append(kwargs) or {"exit_code": 0})
    monkeypatch.setattr(agent, "assert_exp", lambda ok, message: None)
    assert run_step(f"actions/{action}/50configure", {"environment": LDAP, "replace": False}) == (0, None)
    assert calls == [{"agent_id": "module/syncthing9", "action": "configure-module", "data": LDAP_COPY}]
