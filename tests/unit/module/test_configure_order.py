#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

"""configure-module sets the route before it saves anything: Traefik can refuse it."""

import pathlib

ACTION = pathlib.Path(__file__).resolve().parents[3] / "imageroot/actions/configure-module"


def test_route_is_set_before_the_settings_are_saved():
    steps = sorted(path.name for path in ACTION.iterdir())
    route = next(name for name in steps if name.endswith("configure_traefik"))
    settings = next(name for name in steps if name.endswith("configure_environment_vars"))
    checks = [name for name in steps if "validate_" in name]
    assert max(checks) < route < settings
