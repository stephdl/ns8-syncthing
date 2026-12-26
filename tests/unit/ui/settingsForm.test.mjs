//
// Copyright (C) 2026 Nethesis S.r.l.
// SPDX-License-Identifier: GPL-3.0-or-later
//

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { loginChanged, sortErrors } from "../../../ui/src/lib/settingsForm.js";

const local = {
  host: "sync.example.org",
  auth_mode: "local",
  admin_password_set: true,
  user_domain: "",
  allowed_group: "",
};
const ldap = {
  ...local,
  auth_mode: "ldap",
  user_domain: "example.org",
  allowed_group: "staff",
};

const form = (saved, changes) => ({
  auth_mode: saved.auth_mode,
  admin_password: "",
  user_domain: saved.user_domain,
  allowed_group: saved.allowed_group,
  ...changes,
});
const changed = (saved, changes) => loginChanged(saved, form(saved, changes));

test("no change on a first configuration", () => {
  const first = { ...local, host: "", admin_password_set: false };
  assert.equal(changed(first, { admin_password: "Secret,Pass1" }), false);
});

test("no change before the configuration loads", () => {
  assert.equal(loginChanged(null, form(local)), false);
});

test("nothing changed", () => {
  assert.equal(changed(local), false);
  assert.equal(changed(ldap), false);
});

test("login mode changed, then set back", () => {
  assert.equal(changed(local, { auth_mode: "ldap" }), true);
  assert.equal(changed(local, { auth_mode: "local" }), false);
});

test("a password counts in local mode only", () => {
  assert.equal(changed(local, { admin_password: "Secret,Pass1" }), true);
  assert.equal(changed(ldap, { admin_password: "Secret,Pass1" }), false);
});

test("other domain, other group", () => {
  assert.equal(changed(ldap, { user_domain: "other.org" }), true);
  assert.equal(changed(ldap, { allowed_group: "admins" }), true);
});

test("a deleted domain loads empty fields", () => {
  assert.equal(changed(ldap, { user_domain: "", allowed_group: "" }), false);
});

test("a copy that waits for its password", () => {
  const copy = { ...local, admin_password_set: false };
  assert.equal(changed(copy, { admin_password: "Secret,Pass1" }), true);
});

const error = (parameter, code, details) => ({
  field: parameter,
  parameter,
  error: code,
  value: "",
  ...(details === undefined ? {} : { details }),
});

const en = JSON.parse(
  readFileSync(
    new URL("../../../ui/public/i18n/en/translation.json", import.meta.url)
  )
);
const text = (key) => key.split(".").reduce((node, part) => node?.[part], en);

for (const [parameter, code] of [
  ["host", "host_format"],
  ["host", "host_pattern"],
  ["host", "host_is_not_valid_not_localhost"],
  ["host", "domain_already_used_in_traefik"],
  ["admin_password", "admin_password_string_gte"],
  ["admin_password", "admin_password_string_lte"],
  ["admin_password", "admin_password_too_weak"],
  ["admin_password", "admin_password_required"],
  ["user_domain", "user_domain_string_gte"],
  ["user_domain", "user_domain_not_found"],
  ["allowed_group", "allowed_group_string_gte"],
  ["allowed_group", "allowed_group_not_found"],
]) {
  test(`${code} has a text`, () => {
    const { fields, first, other } = sortErrors([error(parameter, code)]);
    assert.equal(fields[0].name, parameter);
    assert.notEqual(fields[0].message, "error.validation_error");
    assert.ok(text(fields[0].message), fields[0].message);
    assert.equal(first, parameter);
    assert.equal(other, false);
  });
}

test("errors come out in page order", () => {
  const { fields, first } = sortErrors([
    error("allowed_group", "allowed_group_not_found"),
    error("user_domain", "user_domain_not_found"),
    error("host", "host_pattern"),
  ]);
  assert.deepEqual(
    fields.map((field) => field.name),
    ["host", "user_domain", "allowed_group"]
  );
  assert.equal(first, "host");
});

test("two errors on the host give one text", () => {
  const { fields } = sortErrors([
    error("host", "host_something_new"),
    error("host", "host_format"),
    error("host", "host_pattern"),
  ]);
  assert.deepEqual(fields, [{ name: "host", message: "settings.host_format" }]);
});

test("certificate with and without details", () => {
  const detailed = sortErrors([
    error("names", "newcert_acme_error", "one\n\ntwo\n"),
  ]);
  assert.deepEqual(detailed.certificate, { details: ["one", "two"] });
  assert.equal(detailed.first, "lets_encrypt");
  assert.equal(detailed.other, false);
  const bare = sortErrors([error("names", "newcert_acme_error")]);
  assert.deepEqual(bare.certificate, { details: [] });
});

test("unknown error on a known field", () => {
  const { fields } = sortErrors([error("host", "host_something_new")]);
  assert.equal(fields[0].message, "error.validation_error");
  assert.ok(text(fields[0].message));
});

test("unknown field alone", () => {
  const result = sortErrors([error("(root)", "required")]);
  assert.deepEqual(result.fields, []);
  assert.equal(result.first, "");
  assert.equal(result.other, true);
});

test("unknown field next to a field error", () => {
  const result = sortErrors([
    error("(root)", "required"),
    error("host", "host_format"),
  ]);
  assert.equal(result.other, false);
});
