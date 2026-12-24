#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import pytest

# 72 bytes: 4 ASCII characters and 34 accented letters of 2 bytes
ACCENTS_72 = "Aa1!" + "é" * 34


@pytest.mark.parametrize("password", [
    "Abcdef1!",
    "Abcdef1,xyz",
    "aB3$" + "x" * 68,
    ACCENTS_72,
])
def test_strong_password(sm, password):
    assert sm.password_is_strong(password) is True


@pytest.mark.parametrize("password, why", [
    ("", "empty"),
    ("Abcde1!", "7 characters"),
    ("ABCDEF1!", "no lowercase letter"),
    ("abcdef1!", "no uppercase letter"),
    ("Abcdefg!", "no digit"),
    ("Abcdefg1", "no special character"),
    ("12345678", "digits only"),
])
def test_weak_password(sm, password, why):
    assert sm.password_is_strong(password) is False, why


def test_length_limit_counts_characters_at_8(sm):
    assert sm.password_is_strong("Abcde1!x") is True
    assert sm.password_is_strong("Abcde1!") is False


def test_length_limit_counts_bytes_at_72(sm):
    assert len(ACCENTS_72.encode()) == 72
    assert sm.password_is_strong(ACCENTS_72) is True
    assert sm.password_is_strong(ACCENTS_72 + "x") is False
    assert len((ACCENTS_72 + "x").encode()) == 73
    # 73 bytes in fewer than 72 characters
    assert sm.password_is_strong("Aa1!" + "€" * 23) is False
    assert sm.password_is_strong("aB3$" + "x" * 68) is True
    assert sm.password_is_strong("aB3$" + "x" * 69) is False


def has_all_classes(password):
    return (any(c in "abcdefghijklmnopqrstuvwxyz" for c in password)
            and any(c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ" for c in password)
            and any(c in "0123456789" for c in password)
            and any(c in ",-_" for c in password))


def test_random_password_is_strong_and_not_repeated(sm):
    passwords = [sm.random_password() for _ in range(50)]
    for password in passwords:
        assert sm.password_is_strong(password) is True
        assert has_all_classes(password)
        assert 8 <= len(password.encode()) <= 72
    assert len(set(passwords)) == 50


@pytest.mark.parametrize("token", ["1" * 32, "a" * 32, "A" * 32, "-" * 32])
def test_random_password_whatever_the_token(sm, monkeypatch, token):
    monkeypatch.setattr(sm.secrets, "token_urlsafe", lambda nbytes: token)
    assert sm.random_password() == token + "aA1,"
    assert sm.password_is_strong(sm.random_password()) is True


def test_sync_ports(sm, monkeypatch):
    # The GUI takes the first TCP port, the sync port is the second one
    monkeypatch.setenv("TCP_PORTS", "20001,20002")
    monkeypatch.setenv("UDP_PORT", "20003")
    assert sm.sync_ports() == (20002, 20003)
