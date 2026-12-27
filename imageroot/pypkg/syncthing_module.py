#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

"""Helpers shared by the actions, events and scripts of the Syncthing module."""

import json
import os
import re
import secrets
import sys
import time
import urllib.error
import urllib.request

import agent
import ldap3

SECRETS_FILE = "secrets/syncthing.env"
ADMIN_PASSWORD_FILE = "secrets/admin_password"
ADMIN_USER = "admin"
# Inside the pod: synchronized folders live on the data volume, offered for an additional disk
DATA_PATH = "/var/syncthing/data"
# The SQLite index keeps writing during the backup, Syncthing rebuilds it with a scan
STATE_EXCLUDE_ALWAYS = [
    "volumes/syncthing-config/index-v2",
    "volumes/syncthing-config/syncthing.lock",
]
DATA_EXCLUDE = "volumes/syncthing-data/*"
# The matching rule of Active Directory that follows nested groups
AD_NESTED = "1.2.840.113556.1.4.1941"
# Nothing listens there in the pod: Syncthing refuses a login when the connection fails
CLOSED_ADDRESS = "127.0.0.1:1"


class SyncthingError(Exception):
    pass


def api_key():
    with open(SECRETS_FILE) as f:
        for line in f:
            if line.startswith("STGUIAPIKEY="):
                return line.strip().split("=", 1)[1]
    raise SyncthingError(f"STGUIAPIKEY missing in {SECRETS_FILE}")


def sync_ports():
    """Return the TCP and UDP sync ports: the GUI takes the first TCP port."""
    tcp_ports = os.environ["TCP_PORTS"].split(",")
    return int(tcp_ports[1]), int(os.environ["UDP_PORT"])


def password_is_strong(password):
    """Same rules as the NsPasswordInput strength meter in the UI."""
    # Syncthing hashes with bcrypt, which refuses more than 72 bytes
    return bool(
        len(password) >= 8
        and len(password.encode()) <= 72
        and re.search(r"[a-z]", password)
        and re.search(r"[A-Z]", password)
        and re.search(r"[0-9]", password)
        and re.search(r"[^A-Za-z0-9]", password)
    )


def random_password():
    """A password that passes password_is_strong(), for a login nobody knows yet."""
    return secrets.token_urlsafe(24) + "aA1,"


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


_opener = urllib.request.build_opener(_NoRedirect)


def request(method, path, data=None, timeout=10, retries=5):
    """Call the Syncthing REST API on the GUI port, with the API key."""
    url = f"http://127.0.0.1:{os.environ['TCP_PORT']}{path}"
    body = json.dumps(data).encode() if data is not None else None
    req = urllib.request.Request(url, data=body, method=method, headers={
        "X-API-Key": api_key(),
        "Content-Type": "application/json",
    })
    # A change of the GUI settings restarts its HTTP server: retry while it comes back
    for attempt in range(retries + 1):
        try:
            with _opener.open(req, timeout=timeout) as resp:
                payload = resp.read()
            return json.loads(payload) if payload else None
        except urllib.error.HTTPError as ex:
            raise SyncthingError(f"{method} {path}: HTTP {ex.code} {ex.read().decode(errors='replace').strip()}")
        except (urllib.error.URLError, OSError) as ex:
            if attempt == retries:
                raise SyncthingError(f"{method} {path}: {ex}")
            time.sleep(2)


def wait_ready(timeout=90):
    """Wait until Syncthing answers on its health endpoint."""
    deadline = time.monotonic() + timeout
    last_error = None
    while time.monotonic() < deadline:
        try:
            if request("GET", "/rest/noauth/health", timeout=3, retries=0).get("status") == "OK":
                return
        except SyncthingError as ex:
            last_error = ex
        time.sleep(2)
    raise SyncthingError(f"Syncthing did not answer within {timeout}s: {last_error}")


def restart():
    """Ask Syncthing to restart, then wait until it answers again."""
    try:
        # No retry: a second POST would restart it twice
        request("POST", "/rest/system/restart", retries=0)
    except SyncthingError as ex:
        # The socket may close before the answer: wait_ready() tells if it came back
        print(f"Restart request: {ex}", file=sys.stderr)
    time.sleep(2)
    wait_ready()


def write_state_exclude(backup_data, path=None):
    """Write the exclude list the core reads right after module-dump-state."""
    path = path or os.path.join(os.environ["AGENT_INSTALL_DIR"], "etc", "state-exclude.conf")
    lines = list(STATE_EXCLUDE_ALWAYS)
    if not backup_data:
        lines.append(DATA_EXCLUDE)
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write("\n".join(lines) + "\n")
    os.replace(tmp, path)


def copy_settings(env):
    """Return the configure-module input for a restore, a clone or a move: the settings of the source, as they are."""
    return {
        "host": env["TRAEFIK_HOST"],
        # Never request a certificate for a copy: the admin enables it again in Settings
        "lets_encrypt": False,
        "auth_mode": env.get("AUTH_MODE") or "local",
        "user_domain": env.get("USER_DOMAIN", ""),
        "allowed_group": env.get("ALLOWED_GROUP", ""),
        "global_discovery": env.get("GLOBAL_DISCOVERY", "True") == "True",
        "relays": env.get("RELAYS_ENABLED", "True") == "True",
        "backup_data": env.get("BACKUP_DATA", "True") == "True",
        "copy": True,
    }


def ldap_settings(domain_conf, group, current=None):
    """Build the Syncthing LDAP section for a NS8 user domain, restricted to one group.

    Syncthing binds as the user, then accepts the login only when its search returns one entry.
    With current, the LDAP section Syncthing has now, a missing group or a directory that does
    not answer is not an error."""
    port = int(domain_conf["port"])
    base_dn = domain_conf["base_dn"]
    if domain_conf["schema"] == "ad":
        if current is None:
            search_filter = _ad_filter(_find_ad_group_dn(domain_conf, group))
        else:
            search_filter = _ad_filter_no_check(domain_conf, group, current)
        realm = _ad_realm(base_dn)
        return {
            "bindDN": f"%s@{realm}",
            "searchBaseDN": base_dn,
            "searchFilter": search_filter,
            # ldapproxy listens on the node loopback, the pod reaches it as accountprovider
            "address": f"accountprovider:{port}",
        }
    group_dn = f"cn={ldap3.utils.dn.escape_rdn(group)},ou=Groups,{base_dn}"
    if current is None:
        _check_entry(domain_conf, group_dn, "(objectClass=posixGroup)")
    # NS8 OpenLDAP has no memberOf: search the group entry itself for the user
    return {
        "bindDN": f"uid=%s,ou=People,{base_dn}",
        "searchBaseDN": group_dn,
        "searchFilter": "(&(objectClass=posixGroup)(memberUid=%s))",
        "address": f"accountprovider:{port}",
    }


def _ad_filter(group_dn):
    # Nested groups count too, like in the Windows tools
    return (f"(&(objectClass=user)(sAMAccountName=%s)"
            f"(memberOf:{AD_NESTED}:={ldap3.utils.conv.escape_filter_chars(group_dn)}))")


def _ad_realm(base_dn):
    return ".".join(rdn.split("=", 1)[1] for rdn in base_dn.split(",") if rdn.strip().lower().startswith("dc="))


def _connect(domain_conf):
    server = ldap3.Server(domain_conf["host"], port=int(domain_conf["port"]), connect_timeout=5)
    return ldap3.Connection(server, user=domain_conf["bind_dn"] or None,
                            password=domain_conf["bind_password"] or None,
                            auto_bind=True, raise_exceptions=True, receive_timeout=10)


def _find_ad_group_dn(domain_conf, group):
    conn = _connect(domain_conf)
    try:
        esc = ldap3.utils.conv.escape_filter_chars(group)
        conn.search(domain_conf["base_dn"], f"(&(objectClass=group)(sAMAccountName={esc}))",
                    attributes=["distinguishedName"])
        if len(conn.entries) != 1:
            raise SyncthingError(f"Group {group} not found in the user domain")
        return conn.entries[0].entry_dn
    finally:
        conn.unbind()


def _ad_filter_no_check(domain_conf, group, current, timeout=30):
    """Return the filter for the group, even when the directory is away or does not have the group."""
    base_dn = domain_conf["base_dn"]
    current_filter = current.get("searchFilter") or ""
    deadline = time.monotonic() + timeout
    while True:
        try:
            return _ad_filter(_find_ad_group_dn(domain_conf, group))
        except SyncthingError as ex:
            error = ex
            break
        except Exception as ex:
            error = ex
        # ldapproxy reloads after its event: the directory can be away for a moment
        if time.monotonic() >= deadline:
            # An outage must not replace a filter in use. An empty one would let every user in.
            if (current.get("searchBaseDN") == base_dn and current.get("address") != CLOSED_ADDRESS
                    and AD_NESTED in current_filter):
                print(agent.SD_WARNING + f"Cannot read group {group}: {error}. Current filter kept", file=sys.stderr)
                return current_filter
            break
        time.sleep(3)
    group_dn = _current_ad_group_dn(current, base_dn, group) or f"CN={ldap3.utils.dn.escape_rdn(group)},CN=Users,{base_dn}"
    print(agent.SD_WARNING + f"Cannot read group {group}: {error}. Using {group_dn}", file=sys.stderr)
    return _ad_filter(group_dn)


def _current_ad_group_dn(current, base_dn, group):
    """Return the group DN of the current Syncthing filter, or None when it is for another group or domain."""
    found = re.search(re.escape(AD_NESTED) + r":=(.*)\)\)$", current.get("searchFilter") or "")
    if not found or current.get("searchBaseDN") != base_dn:
        return None
    group_dn = _unescape(found[1])
    name = re.match(r"CN=((?:\\.|[^,\\])+),", group_dn, re.IGNORECASE)
    if name and _unescape(name[1]).lower() == group.lower():
        return group_dn
    return None


def _unescape(text):
    """Undo the escapes of an LDAP filter or of a DN: a backslash, then two hex digits or one character."""
    def char(found):
        return bytes.fromhex(found[1].decode()) if found[1] else found[2]
    return re.sub(rb"\\(?:([0-9a-fA-F]{2})|(.))", char, text.encode()).decode(errors="replace")


def _check_entry(domain_conf, dn, lfilter):
    conn = _connect(domain_conf)
    try:
        try:
            conn.search(dn, lfilter, search_scope=ldap3.BASE)
        except ldap3.core.exceptions.LDAPNoSuchObjectResult:
            raise SyncthingError(f"Group entry {dn} not found in the user domain")
        if len(conn.entries) != 1:
            raise SyncthingError(f"Group entry {dn} not found in the user domain")
    finally:
        conn.unbind()
