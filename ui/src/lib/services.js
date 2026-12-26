//
// Copyright (C) 2026 Nethesis S.r.l.
// SPDX-License-Identifier: GPL-3.0-or-later
//

const CALLS = ["getConfiguration", "getStatus", "getSyncStatus"];

// What the Services section of the Status page shows, from the three answers
export function servicesState({ loading, error, host, running, services }) {
  const result = (state, units = []) => ({ state, services: units });
  if (CALLS.some((call) => loading[call])) {
    return result("loading");
  }
  if (!error.getConfiguration && !host) {
    return result("not_configured");
  }
  // "enabled" is ignored: the pod starts syncthing-app, which stays disabled
  const down = error.getStatus
    ? []
    : services.filter((service) => !service.active || service.failed);
  if (down.length) {
    return result("stopped", down);
  }
  // the units can look healthy during a crash loop
  if (CALLS.some((call) => error[call]) || !running) {
    return result("unknown");
  }
  return result(services.length ? "running" : "no_services");
}
