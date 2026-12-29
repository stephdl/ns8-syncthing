//
// Copyright (C) 2026 Nethesis S.r.l.
// SPDX-License-Identifier: GPL-3.0-or-later
//

const WEEK = 7 * 24 * 60 * 60 * 1000;
const DAY = 24 * 60 * 60 * 1000;

// Syncthing answers before its folders run: their states are null for a moment
export function isRestartOver(error, syncStatus) {
  return !error && syncStatus.running && !!syncStatus.folder_states;
}

// The warnings and infos of the Status page, in display order
export function syncNotifications({
  loading,
  error,
  isRestarting,
  config,
  syncStatus,
  now,
}) {
  const hasConfig = !error.getConfiguration;
  if (
    loading.getConfiguration ||
    loading.getSyncStatus ||
    isRestarting ||
    (hasConfig && !config.host)
  ) {
    return [];
  }
  const items = [];
  const add = (id, action, extra, kind = "warning") =>
    items.push({ id, kind, action, ...extra });
  // old values are kept after a failed read, so they are not trusted
  const health = error.getSyncStatus ? {} : syncStatus;

  if (health.running === false) {
    if (hasConfig) {
      add("not_answering", null);
    }
    return items;
  }

  if (health.listening === false) {
    add("not_listening", null);
  }
  if (health.folder_states && health.folder_states.error > 0) {
    add("folder_error", "syncthing", { count: health.folder_states.error });
  }
  if (health.folders_outside_data > 0) {
    add("outside_data", "syncthing", { count: health.folders_outside_data });
  }
  if (health.disk && health.disk.free * 10 < health.disk.size) {
    add("disk", "node", { value: health.disk.free });
  }
  if (health.last_device_seen && health.connected_devices === 0) {
    const age = now - new Date(health.last_device_seen);
    if (age > WEEK) {
      add("no_recent_device", "syncthing", { value: Math.floor(age / DAY) });
    }
  }
  if (hasConfig) {
    if (
      config.auth_mode === "ldap" &&
      !config.user_domains_list.includes(config.user_domain)
    ) {
      add("domain_missing", "settings");
    }
    if (config.auth_mode === "local" && config.admin_password_set === false) {
      add("no_password", "settings");
    }
    if (config.route_configured === false) {
      add("no_route", "settings");
    }
  }
  for (const id of ["pending_devices", "pending_folders"]) {
    if (health[id] > 0) {
      add(id, "syncthing", { count: health[id] }, "info");
    }
  }
  return items;
}
