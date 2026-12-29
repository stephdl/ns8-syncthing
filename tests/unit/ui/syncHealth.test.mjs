//
// Copyright (C) 2026 Nethesis S.r.l.
// SPDX-License-Identifier: GPL-3.0-or-later
//

import { test } from "node:test";
import assert from "node:assert/strict";
import { isRestartOver, syncNotifications } from "../../../ui/src/lib/syncHealth.js";

const DAY = 24 * 60 * 60 * 1000;
const now = new Date("2026-12-26T12:00:00Z");
const ago = (ms) => new Date(now - ms).toISOString();

const healthyConfig = {
  host: "sync.example.org",
  route_configured: true,
  auth_mode: "local",
  admin_password_set: true,
  user_domain: "",
  user_domains_list: [],
};

const healthyStatus = {
  running: true,
  connected_devices: 1,
  folder_states: { up_to_date: 2, incomplete: 0, error: 0, paused: 0 },
  folders_outside_data: 0,
  disk: { free: 500, size: 1000 },
  devices_never_connected: 0,
  last_device_seen: ago(0),
  pending_devices: 0,
  pending_folders: 0,
  listening: true,
};

const run = ({ config = {}, status = {}, loading = {}, error = {}, ...rest } = {}) =>
  syncNotifications({
    loading,
    error,
    isRestarting: false,
    config: { ...healthyConfig, ...config },
    syncStatus: { ...healthyStatus, ...status },
    now,
    ...rest,
  });

const ids = (answers) => run(answers).map((item) => item.id);

const broken = {
  listening: false,
  connected_devices: 0,
  folder_states: { up_to_date: 0, incomplete: 0, error: 2, paused: 0 },
  folders_outside_data: 1,
  disk: { free: 1, size: 1000 },
  last_device_seen: ago(9 * DAY),
  pending_devices: 1,
  pending_folders: 3,
};
const noLogin = { admin_password_set: false, route_configured: false };

test("healthy", () => {
  assert.deepEqual(run(), []);
});

for (const answers of [
  { loading: { getConfiguration: true } },
  { loading: { getSyncStatus: true } },
  { isRestarting: true },
  { config: { host: "" } },
]) {
  test(`nothing with ${JSON.stringify(answers)}`, () => {
    assert.deepEqual(run({ status: broken, ...answers }), []);
  });
}

test("stopped shows one warning only", () => {
  const answers = { status: { ...broken, running: false }, config: noLogin };
  assert.deepEqual(run(answers), [
    { id: "not_answering", kind: "warning", action: null },
  ]);
});

const warning = (id, action, extra) => ({ id, kind: "warning", action, ...extra });
const info = (id, count) => ({ id, kind: "info", action: "syncthing", count });

for (const [answers, item] of [
  [{ status: { listening: false } }, warning("not_listening", null)],
  [
    { status: { folder_states: broken.folder_states } },
    warning("folder_error", "syncthing", { count: 2 }),
  ],
  [
    { status: { folders_outside_data: 1 } },
    warning("outside_data", "syncthing", { count: 1 }),
  ],
  [
    { status: { disk: { free: 99, size: 1000 } } },
    warning("disk", "node", { value: 99 }),
  ],
  [
    { status: { connected_devices: 0, last_device_seen: ago(9 * DAY) } },
    warning("no_recent_device", "syncthing", { value: 9 }),
  ],
  [
    { config: { auth_mode: "ldap", user_domain: "old.org" } },
    warning("domain_missing", "settings"),
  ],
  [
    { config: { admin_password_set: false } },
    warning("no_password", "settings"),
  ],
  [{ config: { route_configured: false } }, warning("no_route", "settings")],
  [{ status: { pending_devices: 1 } }, info("pending_devices", 1)],
  [{ status: { pending_folders: 2 } }, info("pending_folders", 2)],
]) {
  test(`${item.id} alone`, () => {
    assert.deepEqual(run(answers), [item]);
  });
}

test("all together, in order", () => {
  assert.deepEqual(ids({ status: broken, config: noLogin }), [
    "not_listening",
    "folder_error",
    "outside_data",
    "disk",
    "no_recent_device",
    "no_password",
    "no_route",
    "pending_devices",
    "pending_folders",
  ]);
});

test("every health field null", () => {
  const status = {
    folder_states: null,
    folders_outside_data: null,
    disk: null,
    devices_never_connected: null,
    last_device_seen: null,
    pending_devices: null,
    pending_folders: null,
    listening: null,
    connected_devices: 0,
  };
  assert.deepEqual(run({ status }), []);
});

test("get-sync-status in error keeps login and web address warnings", () => {
  const error = { getSyncStatus: "x" };
  for (const status of [broken, { running: false }]) {
    assert.deepEqual(ids({ error, status, config: noLogin }), [
      "no_password",
      "no_route",
    ]);
  }
});

test("get-configuration in error keeps the sync warnings", () => {
  const error = { getConfiguration: "x" };
  assert.deepEqual(ids({ error, config: noLogin, status: broken }), [
    "not_listening",
    "folder_error",
    "outside_data",
    "disk",
    "no_recent_device",
    "pending_devices",
    "pending_folders",
  ]);
  assert.deepEqual(ids({ error, status: { running: false } }), []);
});

for (const [free, size, expected] of [
  [99, 1000, ["disk"]],
  [100, 1000, []],
  [0, 1000, ["disk"]],
  [0, 0, []],
]) {
  test(`disk ${free} free of ${size}`, () => {
    assert.deepEqual(ids({ status: { disk: { free, size } } }), expected);
  });
}

for (const [name, seen, connected, expected] of [
  ["7 days", ago(7 * DAY), 0, []],
  ["7 days and one second", ago(7 * DAY + 1000), 0, ["no_recent_device"]],
  ["never", "", 0, []],
  ["old with one connected", ago(30 * DAY), 1, []],
]) {
  test(`last device seen: ${name}`, () => {
    const status = { last_device_seen: seen, connected_devices: connected };
    assert.deepEqual(ids({ status }), expected);
  });
}

for (const [name, config, expected] of [
  ["in the list", { auth_mode: "ldap", user_domain: "a.org", user_domains_list: ["a.org"] }, []],
  ["not in the list", { auth_mode: "ldap", user_domain: "b.org", user_domains_list: ["a.org"] }, ["domain_missing"]],
  ["empty list", { auth_mode: "ldap", user_domain: "a.org" }, ["domain_missing"]],
  ["local login with an old name", { user_domain: "b.org" }, []],
]) {
  test(`user domain: ${name}`, () => {
    assert.deepEqual(ids({ config }), expected);
  });
}

test("no password warning in domain mode", () => {
  const config = {
    auth_mode: "ldap",
    admin_password_set: false,
    user_domain: "a.org",
    user_domains_list: ["a.org"],
  };
  assert.deepEqual(run({ config }), []);
});

test("offline or never connected devices give nothing", () => {
  const status = { connected_devices: 0, devices_never_connected: 2 };
  assert.deepEqual(run({ status }), []);
});

for (const [name, error, status, expected] of [
  ["folder states known", "", {}, true],
  ["no folder", "", { folder_states: { up_to_date: 0, incomplete: 0, error: 0, paused: 0 } }, true],
  ["folders not running yet", "", { folder_states: null }, false],
  ["Syncthing stopped", "", { running: false, folder_states: null }, false],
  ["failed read with old values", "HTTP 429", {}, false],
]) {
  test(`restart over: ${name}`, () => {
    assert.equal(isRestartOver(error, { ...healthyStatus, ...status }), expected);
  });
}
