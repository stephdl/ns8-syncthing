#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import agent
import pytest

SOURCE_UUID = "8d257122-0a7f-49c7-a620-08961a68cfa0"
OTHER_UUID = "1f0c5f0e-6a55-4d0e-9d6c-2f6b1f7f3c11"
HOST = "sync.example.org"


class Cluster:
    """The instances of the cluster and the routes of the local Traefik."""

    def __init__(self):
        self.uuids = {"syncthing9": "the-copy"}
        self.routes = {}

    def add(self, module_id, module_uuid, host=None):
        self.uuids[module_id] = module_uuid
        if host:
            self.routes[module_id] = {"instance": module_id, "host": host}

    def hgetall(self, key):
        assert key == "cluster/module_uuid"
        return dict(self.uuids)


@pytest.fixture
def cluster(monkeypatch):
    fake = Cluster()
    monkeypatch.setenv("MODULE_ID", "syncthing9")
    monkeypatch.setattr(agent, "redis_connect", lambda **kwargs: fake)
    monkeypatch.setattr(agent, "get_route", lambda module_id: fake.routes.get(module_id, {}))
    return fake


def test_source_has_the_host(sm, cluster):
    cluster.add("syncthing1", SOURCE_UUID, HOST)
    assert sm.source_has_host(SOURCE_UUID, HOST) is True


def test_host_in_another_case(sm, cluster):
    cluster.add("syncthing1", SOURCE_UUID, HOST)
    assert sm.source_has_host(SOURCE_UUID, "Sync.Example.ORG") is True


@pytest.mark.parametrize("host", ["other.example.org", None], ids=["other host", "no route"])
def test_source_does_not_have_the_host(sm, cluster, host):
    cluster.add("syncthing1", SOURCE_UUID, host)
    cluster.add("nextcloud1", OTHER_UUID, HOST)
    assert sm.source_has_host(SOURCE_UUID, HOST) is False


def test_only_another_instance_has_the_host(sm, cluster):
    cluster.add("syncthing2", OTHER_UUID, HOST)
    assert sm.source_has_host(SOURCE_UUID, HOST) is False


def test_current_instance_is_not_the_source(sm, cluster):
    cluster.add("syncthing9", SOURCE_UUID, HOST)
    assert sm.source_has_host(SOURCE_UUID, HOST) is False


@pytest.mark.parametrize("module_uuid", [None, ""])
def test_no_uuid_in_the_backup(sm, cluster, module_uuid):
    cluster.add("syncthing1", SOURCE_UUID, HOST)
    # An instance without UUID must not match a backup without UUID
    cluster.add("syncthing2", "", HOST)
    assert sm.source_has_host(module_uuid, HOST) is False
