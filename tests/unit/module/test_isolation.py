#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

"""A call that a test did not fake must fail it, even where the module catches every Exception."""

import os
import socket
import subprocess
import urllib.request

import pytest


def swallow(call):
    try:
        call()
    except Exception:
        pass


def test_agent_call_not_faked():
    import agent

    with pytest.raises(pytest.fail.Exception, match="agent call not faked"):
        swallow(lambda: agent.set_status("x"))
    with pytest.raises(pytest.fail.Exception, match="agent call not faked"):
        swallow(lambda: agent.tasks.run("module/x", "action"))


def test_dunder_names_stay_attribute_errors():
    import agent

    assert not hasattr(agent, "__wrapped__")
    assert not hasattr(agent.tasks, "__wrapped__")


@pytest.mark.parametrize("call", [
    lambda: subprocess.run(["true"]),
    lambda: subprocess.Popen(["true"]),
    lambda: os.system("true"),
    lambda: urllib.request.urlopen("http://127.0.0.1:9/"),
    lambda: urllib.request.build_opener().open("http://127.0.0.1:9/"),
    lambda: socket.socket().connect(("127.0.0.1", 9)),
    lambda: socket.socket().connect_ex(("127.0.0.1", 9)),
    lambda: socket.socket(socket.AF_INET, socket.SOCK_DGRAM).sendto(b"x", ("127.0.0.1", 9)),
    lambda: socket.getaddrinfo("localhost", 9),
], ids=["run", "Popen", "system", "urlopen", "opener", "connect", "connect_ex", "sendto", "getaddrinfo"])
def test_real_call_not_faked(call):
    with pytest.raises(pytest.fail.Exception, match="call not faked"):
        swallow(call)


def test_module_request_not_faked(sm, monkeypatch):
    monkeypatch.setenv("TCP_PORT", "8384")
    with open("keys.env", "w") as f:
        f.write("STGUIAPIKEY=k\n")
    monkeypatch.setattr(sm, "SECRETS_FILE", "keys.env")
    with pytest.raises(pytest.fail.Exception, match="call not faked"):
        swallow(lambda: sm.request("GET", "/rest/noauth/health", retries=0))
