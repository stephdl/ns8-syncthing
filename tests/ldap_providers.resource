*** Settings ***
Resource    api.resource

*** Variables ***
${user_domain}    ldap.dom.test
${password}    Nethesis,1234

*** Keywords ***
Configure LDAP user domain
    [Arguments]    ${domain}=${user_domain}
    ${response} =    Run task    cluster/add-internal-provider    {"image":"openldap","node":1}
    ${mid_ldap} =    Set Variable    ${response}[module_id]
    Run task    module/${mid_ldap}/configure-module
    ...    {"domain":"${domain}","admuser":"admin","admpass":"${password}","provision":"new-domain"}
    # u1 is in the allowed group, u2 is not
    Run task    module/${mid_ldap}/add-user    {"user":"u1","display_name":"First User","password":"${password}"}
    Run task    module/${mid_ldap}/add-user    {"user":"u2","display_name":"Second User","password":"${password}"}
    Run task    module/${mid_ldap}/add-group    {"group":"g1","description":"Group One","users":["u1"]}

Remove LDAP user domain
    [Arguments]    ${domain}=${user_domain}
    Run task    cluster/remove-internal-domain    {"domain":"${domain}"}
