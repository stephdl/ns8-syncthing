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
  // the units can look healthy during a crash loop, so they are not asked here
  if (!error.getConfiguration && !error.getSyncStatus && !running) {
    return result("not_answering", down);
  }
  if (down.length) {
    return result("stopped", down);
  }
  if (CALLS.some((call) => error[call])) {
    return result("unknown");
  }
  return result(services.length ? "running" : "no_services");
}
