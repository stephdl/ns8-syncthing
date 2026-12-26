//
// Copyright (C) 2026 Nethesis S.r.l.
// SPDX-License-Identifier: GPL-3.0-or-later
//

import { test } from "node:test";
import assert from "node:assert/strict";
import { servicesState } from "../../../ui/src/lib/services.js";

const unit = (name, extra) => ({
  name,
  active: true,
  failed: false,
  enabled: true,
  ...extra,
});

const app = unit("syncthing-app", { enabled: false });
const pod = unit("syncthing");
const appDown = unit("syncthing-app", { active: false, enabled: false });
const podDown = unit("syncthing", { active: false });

const state = ({ loading = {}, error = {}, ...answers } = {}) =>
  servicesState({
    loading,
    error,
    host: "sync.example.org",
    running: true,
    services: [app, pod],
    ...answers,
  });

const expect = (result, name, services = []) =>
  assert.deepEqual(result, { state: name, services });

for (const call of ["getConfiguration", "getStatus", "getSyncStatus"]) {
  test(`loading while ${call} runs`, () => {
    expect(state({ loading: { [call]: true } }), "loading");
  });
}

test("never configured", () => {
  const services = [appDown, podDown];
  expect(state({ host: "", running: false, services }), "not_configured");
});

for (const call of ["getStatus", "getSyncStatus"]) {
  test(`never configured with ${call} in error`, () => {
    expect(state({ host: "", error: { [call]: "x" } }), "not_configured");
  });
}

test("clean stop", () => {
  const services = [appDown, podDown];
  expect(state({ running: false, services }), "not_answering", services);
});

test("crash loop with both units active", () => {
  expect(state({ running: false }), "not_answering");
});

test("not answering and get-status in error", () => {
  const error = { getStatus: "x" };
  expect(state({ running: false, error, services: [] }), "not_answering");
});

test("get-sync-status in error, units active", () => {
  const error = { getSyncStatus: "x" };
  expect(state({ running: false, error }), "unknown");
});

test("get-sync-status in error, one unit inactive", () => {
  const error = { getSyncStatus: "x" };
  const services = [appDown, pod];
  expect(state({ running: false, error, services }), "stopped", [appDown]);
});

test("get-configuration in error", () => {
  const error = { getConfiguration: "x" };
  expect(state({ host: "", error }), "unknown");
});

test("get-status in error, syncthing answers", () => {
  expect(state({ error: { getStatus: "x" }, services: [] }), "unknown");
});

test("running with one unit inactive", () => {
  expect(state({ services: [appDown, pod] }), "stopped", [appDown]);
});

test("running with one unit failed", () => {
  const failed = unit("syncthing", { failed: true });
  expect(state({ services: [app, failed] }), "stopped", [failed]);
});

test("running with no unit", () => {
  expect(state({ services: [] }), "no_services");
});

test("healthy, syncthing-app not enabled", () => {
  expect(state(), "running");
});
