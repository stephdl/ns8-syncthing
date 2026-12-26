//
// Copyright (C) 2026 Nethesis S.r.l.
// SPDX-License-Identifier: GPL-3.0-or-later
//

// The fields with a text under them, in page order
const FIELDS = ["host", "admin_password", "user_domain", "allowed_group"];

const MESSAGES = {
  host_format: "settings.host_format",
  host_pattern: "settings.host_pattern",
  host_is_not_valid_not_localhost: "settings.host_format",
  domain_already_used_in_traefik: "settings.domain_already_used_in_traefik",
  admin_password_string_gte: "settings.admin_password_too_weak",
  admin_password_string_lte: "settings.admin_password_too_long",
  admin_password_too_weak: "settings.admin_password_too_weak",
  admin_password_required: "settings.admin_password_required",
  user_domain_string_gte: "common.required",
  user_domain_not_found: "settings.user_domain_not_found",
  allowed_group_string_gte: "common.required",
  allowed_group_not_found: "settings.allowed_group_not_found",
};

const UNKNOWN = "error.validation_error";

// True when saving the form changes who can log in. "saved" is the output of get-configuration
export function loginChanged(saved, form) {
  // no host: first configuration, nobody has a session yet
  if (!saved || !saved.host) {
    return false;
  }
  if (form.auth_mode !== saved.auth_mode) {
    return true;
  }
  if (form.auth_mode === "local") {
    return !!form.admin_password;
  }
  // an empty field is not a choice: a deleted domain loads empty
  return ["user_domain", "allowed_group"].some(
    (name) => !!form[name] && form[name] !== saved[name]
  );
}

// Splits the validation errors of the action by the place where they show
export function sortErrors(errors) {
  const messages = {};
  let certificate = null;
  let isUnplaced = false;

  for (const { parameter, error, details } of errors) {
    // Traefik reports the certificate on the "names" parameter
    if (parameter === "names" || error === "newcert_acme_error") {
      certificate = {
        details: (details || "").split("\n").filter((line) => line.trim()),
      };
    } else if (FIELDS.includes(parameter)) {
      // the schema has no fixed order: a readable text wins over an unknown one
      if (!messages[parameter] || messages[parameter] === UNKNOWN) {
        messages[parameter] = MESSAGES[error] || UNKNOWN;
      }
    } else {
      isUnplaced = true;
    }
  }

  const fields = FIELDS.filter((name) => messages[name]).map((name) => ({
    name,
    message: messages[name],
  }));
  // the certificate shows under the Let's Encrypt toggle, right after the host
  const places = fields.map((field) => field.name);
  if (certificate) {
    places.splice(places[0] === "host" ? 1 : 0, 0, "lets_encrypt");
  }

  return {
    fields,
    certificate,
    first: places[0] || "",
    // the Save bar speaks only when nothing else does
    other: isUnplaced && !places.length,
  };
}
