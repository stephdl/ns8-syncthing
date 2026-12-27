//
// Copyright (C) 2026 Nethesis S.r.l.
// SPDX-License-Identifier: GPL-3.0-or-later
//

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { hostState, knownDevices } from "../../../ui/src/lib/hostLock.js";

const host = "sync.example.org";
const running = (devices, connected_devices = 0) => ({
  running: true,
  devices,
  connected_devices,
});
const stopped = { running: false, devices: 0 };

for (const [name, saved, status, isUnlocked, expected] of [
  ["no saved host, no answer", "", null, false, "free"],
  ["no saved host, stopped", "", stopped, false, "free"],
  ["no saved host, 2 devices", "", running(2), false, "free"],
  ["no device", host, running(0), false, "free"],
  ["no device after an unlock", host, running(0), true, "free"],
  ["device not connected", host, running(1), false, "locked"],
  ["device connected", host, running(1, 1), false, "locked"],
  ["stopped with 0 devices", host, stopped, false, "locked"],
  ["no answer", host, null, false, "locked"],
  ["unlocked with 2 devices", host, running(2), true, "unlocked"],
  ["unlocked while stopped", host, stopped, true, "unlocked"],
  ["unlocked without answer", host, null, true, "unlocked"],
]) {
  test(`host state: ${name}`, () => {
    assert.equal(hostState(saved, status, isUnlocked), expected);
  });
}

for (const [
  name,
  saved,
  status,
  isUnlocked,
  isReading,
  isCounting,
  expected,
] of [
  ["read without saved host", "", null, false, true, false, "loading"],
  ["read with saved host", host, null, false, true, false, "loading"],
  ["read with an old answer", host, running(0), false, true, false, "loading"],
  ["count running", host, null, false, false, true, "loading"],
  ["host refused during count", host, null, true, false, true, "unlocked"],
  ["count without answer", host, null, false, false, false, "locked"],
  ["count of 0 devices", host, running(0), false, false, false, "free"],
  ["count of 1 device", host, running(1), false, false, false, "locked"],
]) {
  test(`host state: ${name}`, () => {
    assert.equal(
      hostState(saved, status, isUnlocked, isReading, isCounting),
      expected
    );
  });
}

test("known devices", () => {
  assert.equal(knownDevices(running(0)), 0);
  assert.equal(knownDevices(running(2)), 2);
  assert.equal(knownDevices(stopped), null);
  assert.equal(knownDevices(null), null);
});

const i18n = new URL("../../../ui/public/i18n/", import.meta.url);
const read = (language) =>
  JSON.parse(readFileSync(new URL(`${language}/translation.json`, i18n)));
const keys = (node, prefix = "") =>
  Object.entries(node).flatMap(([key, value]) =>
    typeof value === "object"
      ? keys(value, `${prefix}${key}.`)
      : [prefix + key]
  );

for (const language of readdirSync(i18n)) {
  test(`translations: ${language}`, () => {
    const texts = read(language);
    assert.deepEqual(keys(texts).sort(), keys(read("en")).sort());
    for (const key of [
      "devices_know_server_title",
      "devices_know_server_description",
    ]) {
      assert.equal(texts.settings[key].split(" | ").length, 2, key);
    }
  });
}
