#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

"""The checks of configure-module: skipped for a copy, kept for Settings."""

import agent
import agent.ldapproxy
import pytest

HOST_STEP = "actions/configure-module/01validate_host"
AUTH_STEP = "actions/configure-module/02validate_auth"
BIND_STEP = "actions/configure-module/30bind_user_domains"
LOCAL = {"host": "sync.example.org", "auth_mode": "local", "user_domain": "", "allowed_group": ""}
LDAP = LOCAL | {"auth_mode": "ldap", "user_domain": "gone.org", "allowed_group": "syncthing-users"}


@pytest.fixture
def status(monkeypatch):
    """The status the step sets. Any other agent call fails the test."""
    seen = []
    monkeypatch.setenv("MODULE_ID", "syncthing9")
    monkeypatch.delenv("ADMIN_PASSWORD_SET", raising=False)
    monkeypatch.setattr(agent, "set_weight", lambda *args: None)
    monkeypatch.setattr(agent, "set_status", seen.append)
    return seen


@pytest.fixture
def used_host(monkeypatch):
    monkeypatch.setattr(agent, "get_route", lambda name: {})
    monkeypatch.setattr(agent, "http_route_in_use", lambda domain: True)


@pytest.fixture
def no_domain(monkeypatch):
    class Ldapproxy:
        def get_domains_list(self):
            return ["other.org"]

    monkeypatch.setattr(agent.ldapproxy, "Ldapproxy", Ldapproxy)


def refused(field, value, error):
    return 2, [{"field": field, "parameter": field, "value": value, "error": error}]


@pytest.mark.parametrize("step", [HOST_STEP, AUTH_STEP])
@pytest.mark.parametrize("data", [LOCAL, LDAP], ids=["local", "ldap"])
def test_copy_passes_with_no_check(run_step, status, step, data):
    assert run_step(step, data | {"copy": True}) == (0, None)
    assert status == []


@pytest.mark.parametrize("extra", [{}, {"copy": False}], ids=["absent", "false"])
def test_used_host_is_refused(run_step, status, used_host, extra):
    assert run_step(HOST_STEP, LOCAL | extra) == refused("host", "sync.example.org", "domain_already_used_in_traefik")
    assert status == ["validation-failed"]


def test_own_host_is_accepted(run_step, status, used_host, monkeypatch):
    monkeypatch.setattr(agent, "get_route", lambda name: {"host": "sync.example.org"})
    assert run_step(HOST_STEP, LOCAL) == (0, None)


@pytest.mark.parametrize("extra", [{}, {"copy": False}], ids=["absent", "false"])
def test_unknown_domain_is_refused(run_step, status, no_domain, extra):
    assert run_step(AUTH_STEP, LDAP | extra) == refused("user_domain", "gone.org", "user_domain_not_found")
    assert status == ["validation-failed"]


@pytest.mark.parametrize("extra", [{}, {"copy": False}], ids=["absent", "false"])
def test_missing_password_is_refused(run_step, status, extra):
    assert run_step(AUTH_STEP, LOCAL | extra) == refused("admin_password", "", "admin_password_required")
    assert status == ["validation-failed"]


@pytest.mark.parametrize("extra, check", [({}, True), ({"copy": False}, True), ({"copy": True}, False)],
                         ids=["absent", "false", "copy"])
def test_only_a_copy_accepts_a_failed_link(run_step, monkeypatch, extra, check):
    calls = []
    monkeypatch.setenv("USER_DOMAIN", "gone.org")
    monkeypatch.setattr(agent, "bind_user_domains", lambda domains, check: calls.append((domains, check)))
    assert run_step(BIND_STEP, LDAP | extra) == (0, None)
    assert calls == [(["gone.org"], check)]
