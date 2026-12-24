#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import os

import pytest

# Written by hand: a change of the list must show up here
INDEX_AND_LOCK = "volumes/syncthing-config/index-v2\nvolumes/syncthing-config/syncthing.lock\n"
DATA = "volumes/syncthing-data/*\n"


@pytest.fixture
def install_dir(sm, tmp_path, monkeypatch):
    (tmp_path / "etc").mkdir()
    monkeypatch.setenv("AGENT_INSTALL_DIR", str(tmp_path))
    return tmp_path / "etc"


def test_data_included_in_backup(sm, install_dir):
    sm.write_state_exclude(True)
    assert (install_dir / "state-exclude.conf").read_text() == INDEX_AND_LOCK


def test_data_left_out_of_backup(sm, install_dir):
    sm.write_state_exclude(False)
    assert (install_dir / "state-exclude.conf").read_text() == INDEX_AND_LOCK + DATA


def test_explicit_path(sm, tmp_path):
    path = tmp_path / "custom.conf"
    sm.write_state_exclude(False, str(path))
    assert path.read_text() == INDEX_AND_LOCK + DATA


def test_second_call_gives_the_same_file(sm, install_dir):
    for backup_data, expected in [(False, INDEX_AND_LOCK + DATA), (True, INDEX_AND_LOCK)]:
        sm.write_state_exclude(backup_data)
        first = (install_dir / "state-exclude.conf").read_text()
        sm.write_state_exclude(backup_data)
        assert (install_dir / "state-exclude.conf").read_text() == first == expected


def test_change_of_choice_replaces_the_file(sm, install_dir):
    sm.write_state_exclude(False)
    sm.write_state_exclude(True)
    assert (install_dir / "state-exclude.conf").read_text() == INDEX_AND_LOCK
    sm.write_state_exclude(False)
    assert (install_dir / "state-exclude.conf").read_text() == INDEX_AND_LOCK + DATA


def test_old_content_does_not_stay(sm, install_dir):
    (install_dir / "state-exclude.conf").write_text("old line\n" * 20)
    sm.write_state_exclude(True)
    assert (install_dir / "state-exclude.conf").read_text() == INDEX_AND_LOCK


def test_no_temporary_file_left(sm, install_dir):
    sm.write_state_exclude(False)
    assert os.listdir(install_dir) == ["state-exclude.conf"]
