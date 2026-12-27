#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import ldap3
import pytest

OPENLDAP_BASE = "dc=dir,dc=example,dc=com"
OPENLDAP_BIND = "cn=ldapservice," + OPENLDAP_BASE
AD_BASE = "DC=ad,DC=example,DC=com"
AD_BIND = "CN=svc,CN=Users," + AD_BASE
# The rule of Windows that follows nested groups
AD_NESTED = "1.2.840.113556.1.4.1941"


def domain(schema, **fields):
    conf = {"host": "127.0.0.1", "port": "20004", "schema": schema, "location": "internal"}
    if schema == "ad":
        conf |= {"base_dn": AD_BASE, "bind_dn": AD_BIND, "bind_password": "s3cret"}
    else:
        conf |= {"base_dn": OPENLDAP_BASE, "bind_dn": OPENLDAP_BIND, "bind_password": "s3cret"}
    return conf | fields


@pytest.fixture
def openldap(directory):
    directory.add(OPENLDAP_BIND, objectClass=["person"], userPassword="s3cret")
    directory.add("ou=Groups," + OPENLDAP_BASE, objectClass=["organizationalUnit"])
    directory.add("cn=admins,ou=Groups," + OPENLDAP_BASE, objectClass=["posixGroup"], cn="admins")
    return directory


@pytest.fixture
def ad(directory):
    directory.add(AD_BIND, objectClass=["user"], userPassword="s3cret", sAMAccountName="svc")
    directory.add("CN=Staff,OU=Groups," + AD_BASE, objectClass=["group"], sAMAccountName="Staff")
    return directory


def assert_closed(directory):
    assert len(directory.connections) == 1
    assert directory.connections[0].closed


# OpenLDAP

def test_openldap_settings(sm, openldap):
    assert sm.ldap_settings(domain("rfc2307"), "admins") == {
        "bindDN": "uid=%s,ou=People,dc=dir,dc=example,dc=com",
        "searchBaseDN": "cn=admins,ou=Groups,dc=dir,dc=example,dc=com",
        "searchFilter": "(&(objectClass=posixGroup)(memberUid=%s))",
        "address": "accountprovider:20004",
    }
    assert_closed(openldap)


def test_openldap_port_can_be_a_number(sm, openldap):
    assert sm.ldap_settings(domain("rfc2307", port=20004), "admins")["address"] == "accountprovider:20004"


@pytest.mark.parametrize("group, rdn", [
    ("ops,eu", r"ops\,eu"),
    ("a+b", r"a\+b"),
    ("a=b", r"a\=b"),
    ('say "hi"', r"say \"hi\""),
    ("a;b", r"a\;b"),
    ("a<b>", r"a\<b\>"),
    (r"back\slash", r"back\\slash"),
    ("#first", r"\#first"),
])
def test_openldap_special_characters_in_group_name(sm, openldap, group, rdn):
    openldap.add(f"cn={rdn},ou=Groups,{OPENLDAP_BASE}", objectClass=["posixGroup"], cn=group)
    ldap = sm.ldap_settings(domain("rfc2307"), group)
    assert ldap["searchBaseDN"] == f"cn={rdn},ou=Groups,{OPENLDAP_BASE}"
    # The name is only in the DN: the filter stays the same
    assert ldap["searchFilter"] == "(&(objectClass=posixGroup)(memberUid=%s))"
    assert_closed(openldap)


def test_openldap_group_name_cannot_climb_out_of_groups(sm, openldap):
    # Without the escape, the comma would point at this entry
    openldap.add("cn=x,ou=Other," + OPENLDAP_BASE, objectClass=["posixGroup"], cn="x")
    with pytest.raises(sm.SyncthingError):
        sm.ldap_settings(domain("rfc2307"), "x,ou=Other")
    assert_closed(openldap)


def test_openldap_missing_group(sm, openldap):
    with pytest.raises(sm.SyncthingError) as exc:
        sm.ldap_settings(domain("rfc2307"), "ghosts")
    assert str(exc.value) == "Group entry cn=ghosts,ou=Groups,dc=dir,dc=example,dc=com not found in the user domain"
    assert_closed(openldap)


def test_openldap_entry_that_is_not_a_group(sm, openldap):
    openldap.add("cn=bob,ou=Groups," + OPENLDAP_BASE, objectClass=["inetOrgPerson"], cn="bob")
    with pytest.raises(sm.SyncthingError, match="cn=bob,ou=Groups"):
        sm.ldap_settings(domain("rfc2307"), "bob")
    assert_closed(openldap)


def test_openldap_directory_outage_is_not_a_missing_group(sm, openldap):
    # The caller tells a missing group from an outage by the type of the error
    openldap.search_error = ldap3.core.exceptions.LDAPSocketReceiveError("timed out")
    with pytest.raises(ldap3.core.exceptions.LDAPSocketReceiveError):
        sm.ldap_settings(domain("rfc2307"), "admins")
    assert_closed(openldap)


def test_openldap_bind_refused(sm, openldap):
    with pytest.raises(ldap3.core.exceptions.LDAPInvalidCredentialsResult):
        sm.ldap_settings(domain("rfc2307", bind_password="wrong"), "admins")


def test_openldap_connection_failure(sm, openldap):
    openldap.connect_error = ldap3.core.exceptions.LDAPSocketOpenError("refused")
    with pytest.raises(ldap3.core.exceptions.LDAPSocketOpenError):
        sm.ldap_settings(domain("rfc2307"), "admins")
    assert openldap.connections == []


# Active Directory

def test_ad_settings(sm, ad):
    assert sm.ldap_settings(domain("ad"), "Staff") == {
        "bindDN": "%s@ad.example.com",
        "searchBaseDN": "DC=ad,DC=example,DC=com",
        "searchFilter": "(&(objectClass=user)(sAMAccountName=%s)"
                        "(memberOf:1.2.840.113556.1.4.1941:=CN=Staff,OU=Groups,DC=ad,DC=example,DC=com))",
        "address": "accountprovider:20004",
    }
    assert_closed(ad)


@pytest.mark.parametrize("base_dn, realm", [
    ("DC=ad,DC=example,DC=com", "ad.example.com"),
    ("dc=corp,dc=local", "corp.local"),
    ("DC=Corp,DC=Local", "Corp.Local"),
    ("ou=Site,dc=ad,dc=example", "ad.example"),
    ("dc=lan", "lan"),
])
def test_ad_realm_from_base_dn(sm, directory, base_dn, realm):
    directory.add("CN=svc," + base_dn, objectClass=["user"], userPassword="s3cret")
    directory.add("CN=Staff," + base_dn, objectClass=["group"], sAMAccountName="Staff")
    ldap = sm.ldap_settings(domain("ad", base_dn=base_dn, bind_dn="CN=svc," + base_dn), "Staff")
    assert ldap["bindDN"] == f"%s@{realm}"
    assert ldap["searchBaseDN"] == base_dn


def test_ad_special_characters_in_group_dn(sm, ad):
    # The DN has a protected comma, and the name has a wildcard and parentheses
    ad.add(r"CN=Dev (A)\, East,OU=Groups," + AD_BASE, objectClass=["group"], sAMAccountName="Dev(A)*")
    ldap = sm.ldap_settings(domain("ad"), "Dev(A)*")
    assert ldap["searchFilter"] == (
        "(&(objectClass=user)(sAMAccountName=%s)"
        r"(memberOf:1.2.840.113556.1.4.1941:=CN=Dev \28A\29\5c, East,OU=Groups,DC=ad,DC=example,DC=com))")
    assert_closed(ad)


def test_ad_group_name_is_not_a_filter(sm, ad):
    ad.add("CN=Ops Team,OU=Groups," + AD_BASE, objectClass=["group"], sAMAccountName="OpsTeam")
    # A wildcard must not match the other group
    with pytest.raises(sm.SyncthingError, match=r"Group Ops\* not found"):
        sm.ldap_settings(domain("ad"), "Ops*")
    assert_closed(ad)


def test_ad_group_name_with_wildcard_finds_only_itself(sm, ad):
    ad.add("CN=Ops Team,OU=Groups," + AD_BASE, objectClass=["group"], sAMAccountName="OpsTeam")
    ad.add("CN=Ops star,OU=Groups," + AD_BASE, objectClass=["group"], sAMAccountName="Ops*")
    ldap = sm.ldap_settings(domain("ad"), "Ops*")
    assert "CN=Ops star,OU=Groups" in ldap["searchFilter"]
    assert "Ops Team" not in ldap["searchFilter"]


def test_ad_group_name_cannot_inject_a_filter(sm, ad):
    with pytest.raises(sm.SyncthingError, match="not found"):
        sm.ldap_settings(domain("ad"), "Staff)(objectClass=*")
    assert_closed(ad)


def test_ad_missing_group(sm, ad):
    with pytest.raises(sm.SyncthingError) as exc:
        sm.ldap_settings(domain("ad"), "Ghosts")
    assert str(exc.value) == "Group Ghosts not found in the user domain"
    assert_closed(ad)


def test_ad_user_with_the_name_of_a_group(sm, ad):
    ad.add("CN=Alice,CN=Users," + AD_BASE, objectClass=["user"], sAMAccountName="alice")
    with pytest.raises(sm.SyncthingError, match="Group alice not found"):
        sm.ldap_settings(domain("ad"), "alice")


def test_ad_two_groups_with_the_same_name(sm, ad):
    ad.add("CN=Staff,OU=Other," + AD_BASE, objectClass=["group"], sAMAccountName="Staff")
    with pytest.raises(sm.SyncthingError, match="Group Staff not found"):
        sm.ldap_settings(domain("ad"), "Staff")
    assert_closed(ad)


def test_ad_directory_outage_is_not_a_missing_group(sm, ad):
    ad.search_error = ldap3.core.exceptions.LDAPSocketReceiveError("timed out")
    with pytest.raises(ldap3.core.exceptions.LDAPSocketReceiveError):
        sm.ldap_settings(domain("ad"), "Staff")
    assert_closed(ad)


def test_ad_bind_refused(sm, ad):
    with pytest.raises(ldap3.core.exceptions.LDAPInvalidCredentialsResult):
        sm.ldap_settings(domain("ad", bind_password="wrong"), "Staff")


def test_ad_connection_failure(sm, ad):
    ad.connect_error = ldap3.core.exceptions.LDAPSocketOpenError("refused")
    with pytest.raises(ldap3.core.exceptions.LDAPSocketOpenError):
        sm.ldap_settings(domain("ad"), "Staff")
    assert ad.connections == []


# No check: a copy or a domain event, with the LDAP section Syncthing has now

@pytest.fixture
def clock(sm, monkeypatch):
    """A clock that only sleep moves."""
    class Clock:
        now = 0
        sleeps = 0

        def sleep(self, seconds):
            self.now += seconds
            self.sleeps += 1

    fake = Clock()
    monkeypatch.setattr(sm.time, "monotonic", lambda: fake.now)
    monkeypatch.setattr(sm.time, "sleep", fake.sleep)
    return fake


def ad_section(group_dn, base_dn=AD_BASE, address="accountprovider:20001"):
    return {
        "address": address,
        "searchBaseDN": base_dn,
        "searchFilter": f"(&(objectClass=user)(sAMAccountName=%s)(memberOf:{AD_NESTED}:={group_dn}))",
    }


def ad_filter(group_dn):
    return ad_section(group_dn)["searchFilter"]


def test_no_check_openldap_makes_no_connection(sm, openldap):
    openldap.connect_error = ldap3.core.exceptions.LDAPSocketOpenError("refused")
    ldap = sm.ldap_settings(domain("rfc2307"), "a,b", {})
    assert ldap["searchBaseDN"] == r"cn=a\,b,ou=Groups," + OPENLDAP_BASE
    assert ldap["address"] == "accountprovider:20004"
    assert openldap.connections == []


def test_no_check_ad_group_found(sm, ad, clock):
    # The directory wins over the current filter
    ldap = sm.ldap_settings(domain("ad"), "Staff", ad_section("CN=Staff,OU=Old," + AD_BASE))
    assert ldap == sm.ldap_settings(domain("ad"), "Staff")
    assert clock.sleeps == 0


def test_no_check_ad_answers_after_a_moment(sm, ad, clock, monkeypatch):
    ad.connect_error = ldap3.core.exceptions.LDAPSocketOpenError("refused")

    def sleep(seconds):
        clock.sleep(seconds)
        if clock.sleeps == 2:
            ad.connect_error = None

    monkeypatch.setattr(sm.time, "sleep", sleep)
    ldap = sm.ldap_settings(domain("ad"), "Staff", {})
    assert ldap["searchFilter"] == ad_filter("CN=Staff,OU=Groups," + AD_BASE)
    assert clock.sleeps == 2


@pytest.mark.parametrize("group, current_dn", [
    ("Staff", "CN=Staff,OU=Groups," + AD_BASE),
    ("staff", "cn=STAFF,OU=Groups," + AD_BASE),
    ("Dev (A), East", r"CN=Dev \28A\29\5c, East,OU=Groups," + AD_BASE),
])
@pytest.mark.parametrize("address", ["accountprovider:20001", "127.0.0.1:1"], ids=["in use", "closed"])
def test_no_check_ad_outage_keeps_the_current_group(sm, ad, clock, address, group, current_dn):
    ad.connect_error = ldap3.core.exceptions.LDAPSocketOpenError("refused")
    ldap = sm.ldap_settings(domain("ad"), group, ad_section(current_dn, address=address))
    assert ldap["searchFilter"] == ad_filter(current_dn)
    assert 25 <= clock.now <= 35


def test_no_check_ad_outage_keeps_a_filter_in_use(sm, ad, clock):
    # The sAMAccountName of the group is not its CN
    current = ad_section("CN=All the staff,OU=Groups," + AD_BASE)
    ad.connect_error = ldap3.core.exceptions.LDAPSocketOpenError("refused")
    assert sm.ldap_settings(domain("ad"), "Staff", current) == {
        "address": "accountprovider:20004",
        "bindDN": "%s@ad.example.com",
        "searchBaseDN": AD_BASE,
        "searchFilter": current["searchFilter"],
    }


def test_no_check_ad_missing_group_does_not_keep_the_filter_in_use(sm, directory, clock):
    directory.add(AD_BIND, objectClass=["user"], userPassword="s3cret", sAMAccountName="svc")
    current = ad_section("CN=All the staff,OU=Groups," + AD_BASE)
    ldap = sm.ldap_settings(domain("ad"), "Staff", current)
    assert ldap["searchFilter"] == ad_filter("CN=Staff,CN=Users," + AD_BASE)


def test_no_check_ad_outage_keeps_an_accented_group(sm, ad, clock):
    group_dn = "CN=Équipe,OU=Groups," + AD_BASE
    ad.add(group_dn, objectClass=["group"], sAMAccountName="Équipe")
    good = sm.ldap_settings(domain("ad"), "Équipe")
    ad.connect_error = ldap3.core.exceptions.LDAPSocketOpenError("refused")
    assert sm.ldap_settings(domain("ad"), "Équipe", good) == good


def test_no_check_ad_group_missing_keeps_the_current_group_at_once(sm, directory, clock):
    directory.add(AD_BIND, objectClass=["user"], userPassword="s3cret", sAMAccountName="svc")
    current = ad_section("CN=Staff,OU=Groups," + AD_BASE)
    assert sm.ldap_settings(domain("ad"), "Staff", current)["searchFilter"] == current["searchFilter"]
    assert clock.sleeps == 0


@pytest.mark.parametrize("current", [
    {},
    {"searchBaseDN": "", "searchFilter": ""},
    {"searchBaseDN": AD_BASE, "searchFilter": ""},
    ad_section("CN=Other,OU=Groups," + AD_BASE, address="127.0.0.1:1"),
    ad_section("CN=Staff2,OU=Groups," + AD_BASE, address="127.0.0.1:1"),
    ad_section("CN=Staff,OU=Groups,DC=old,DC=org", "DC=old,DC=org"),
    {"searchBaseDN": AD_BASE, "searchFilter": "(&(objectClass=posixGroup)(memberUid=%s))"},
], ids=["absent", "empty", "empty filter", "closed, other name", "closed, longer name", "other domain", "other schema"])
def test_no_check_ad_default_place(sm, ad, clock, current):
    ad.connect_error = ldap3.core.exceptions.LDAPSocketOpenError("refused")
    ldap = sm.ldap_settings(domain("ad"), "Staff", current)
    assert ldap["searchFilter"] == ad_filter("CN=Staff,CN=Users," + AD_BASE)
    assert ldap["address"] == "accountprovider:20004"


def test_no_check_ad_default_place_escapes_the_name(sm, ad, clock):
    ldap = sm.ldap_settings(domain("ad"), "Dev (A)*, East", {})
    assert ldap["searchFilter"] == ad_filter(r"CN=Dev \28A\29\2a\5c, East,CN=Users," + AD_BASE)


# The real connection factory: the fake above must not hide a login that stops checking the password

class Recorder:
    def __init__(self):
        self.calls = []

    def server(self, *args, **kwargs):
        self.calls.append(("Server", args, kwargs))
        return "the-server"

    def connection(self, *args, **kwargs):
        self.calls.append(("Connection", args, kwargs))
        return "the-connection"


@pytest.fixture
def recorder(sm, monkeypatch):
    rec = Recorder()
    monkeypatch.setattr(ldap3, "Server", rec.server)
    monkeypatch.setattr(ldap3, "Connection", rec.connection)
    return rec


def test_real_connection_arguments(sm, recorder):
    assert sm._connect(domain("rfc2307", host="127.0.0.1", port="20004")) == "the-connection"
    assert recorder.calls == [
        ("Server", ("127.0.0.1",), {"port": 20004, "connect_timeout": 5}),
        ("Connection", ("the-server",), {
            "user": OPENLDAP_BIND, "password": "s3cret",
            "auto_bind": True, "raise_exceptions": True, "receive_timeout": 10}),
    ]


def test_real_connection_without_bind_account(sm, recorder):
    sm._connect(domain("rfc2307", bind_dn="", bind_password=""))
    assert recorder.calls[1][2]["user"] is None
    assert recorder.calls[1][2]["password"] is None
    assert recorder.calls[1][2]["auto_bind"] is True
    assert recorder.calls[1][2]["raise_exceptions"] is True
