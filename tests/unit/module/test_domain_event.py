#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

"""The handler of the events that tell a change of a user domain."""

import pathlib
import types

import agent
import agent.ldapproxy
import pytest

ROOT = pathlib.Path(__file__).resolve().parents[3]
USER_EVENT = "events/user-domain-changed/10apply_config"
SERVICE_EVENT = "events/service-ldap-changed/10apply_config"
DOMAIN = "example.org"
APPLY = ("flock", "apply-config.lock", "runagent", "syncthing-apply-config", "--no-check")


class Node:
    """The domains, the links and the services that the handler sees."""

    def __init__(self):
        self.domains = {DOMAIN: {"port": "20004"}}
        self.bound = [DOMAIN]
        self.active = True
        self.links = []
        self.link_works = True
        self.applied = 0

    def bind_user_domains(self, domains):
        self.links.append(domains)
        return self.link_works

    def run_helper(self, *args):
        if args[0] == "systemctl":
            assert args == ("systemctl", "--user", "-q", "is-active", "syncthing-app.service")
            return types.SimpleNamespace(returncode=0 if self.active else 3)
        assert args == APPLY
        self.applied += 1
        return types.SimpleNamespace(returncode=0)


@pytest.fixture
def node(monkeypatch):
    fake = Node()

    class Ldapproxy:
        def get_domains_list(self):
            return list(fake.domains)

        def get_domain(self, name):
            return fake.domains.get(name)

    monkeypatch.setattr(agent.ldapproxy, "Ldapproxy", Ldapproxy)
    monkeypatch.setattr(agent, "redis_connect", lambda use_replica: "rdb")
    monkeypatch.setattr(agent, "get_bound_domain_list", lambda rdb: fake.bound)
    monkeypatch.setattr(agent, "bind_user_domains", fake.bind_user_domains)
    monkeypatch.setattr(agent, "run_helper", fake.run_helper)
    monkeypatch.setenv("AUTH_MODE", "ldap")
    monkeypatch.setenv("USER_DOMAIN", DOMAIN)
    return fake


@pytest.mark.parametrize("path, event", [
    (USER_EVENT, {"domain": DOMAIN}),
    (USER_EVENT, {"node_id": 1, "domain": "other.org", "domains": ["other.org", DOMAIN]}),
    (SERVICE_EVENT, {"domain": DOMAIN, "node": 1, "key": "module/openldap1/srv/tcp/ldap"}),
], ids=["domain", "domains", "service"])
def test_own_domain_applies_the_settings(run_step, node, path, event):
    assert run_step(path, event) == (0, None)
    assert node.applied == 1
    # The link exists: no new one
    assert node.links == []


def test_other_domain_is_ignored(run_step, node):
    node.bound = []
    assert run_step(USER_EVENT, {"domain": "other.org", "domains": ["other.org"]}) == (0, None)
    assert (node.links, node.applied) == ([], 0)


@pytest.mark.parametrize("mode", ["local", None])
def test_local_mode_is_ignored(run_step, node, monkeypatch, mode):
    if mode:
        monkeypatch.setenv("AUTH_MODE", mode)
    else:
        monkeypatch.delenv("AUTH_MODE")
    node.bound = []
    assert run_step(USER_EVENT, {"domains": [DOMAIN]}) == (0, None)
    assert (node.links, node.applied) == ([], 0)


def test_missing_domain_changes_nothing(run_step, node):
    node.domains = {}
    node.bound = []
    assert run_step(USER_EVENT, {"domains": [DOMAIN]}) == (0, None)
    assert (node.links, node.applied) == ([], 0)


@pytest.mark.parametrize("link_works", [True, False])
def test_missing_link_is_made_again(run_step, node, link_works):
    node.bound = []
    node.link_works = link_works
    assert run_step(USER_EVENT, {"domains": [DOMAIN]}) == (0, None)
    assert (node.links, node.applied) == ([[DOMAIN]], 1)


def test_stopped_instance_gets_only_the_link(run_step, node):
    node.bound = []
    node.active = False
    assert run_step(USER_EVENT, {"domains": [DOMAIN]}) == (0, None)
    assert (node.links, node.applied) == ([[DOMAIN]], 0)


def test_domain_without_a_port_gets_only_the_link(run_step, node):
    # The script would close the login of a domain that has no port yet
    node.bound = []
    node.domains = {DOMAIN: None}
    assert run_step(SERVICE_EVENT, {"domain": DOMAIN}) == (0, None)
    assert (node.links, node.applied) == ([[DOMAIN]], 0)


def test_both_events_share_one_handler():
    link = ROOT / "imageroot" / SERVICE_EVENT
    assert link.is_symlink()
    assert link.resolve() == ROOT / "imageroot" / USER_EVENT
