*** Settings ***
Library    SSHLibrary
Resource    syncthing.resource

*** Keywords ***
Firewall ports
    ${out} =    Execute Command    firewall-cmd --info-service=${module_id}
    RETURN    ${out}

*** Test Cases ***
Create the user domain
    Configure LDAP user domain

Check if syncthing is installed correctly
    ${output}  ${rc} =    Execute Command    add-module ${IMAGE_URL} 1
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    &{output} =    Evaluate    ${output}
    Set Global Variable    ${module_id}    ${output.module_id}

Check if the sync ports are open
    ${config} =    Get configuration
    Set Global Variable    ${sync_tcp}    ${config}[sync_tcp_port]
    ${out} =    Firewall ports
    Should Contain    ${out}    ${config}[sync_tcp_port]/tcp
    Should Contain    ${out}    ${config}[sync_udp_port]/udp

Check if a first configuration needs a password
    Task should fail validation    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"auth_mode":"local","user_domain":"","allowed_group":"","global_discovery":false,"relays":false,"backup_data":true}
    ...    admin_password_required

Check if a weak password is refused
    Task should fail validation    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"auth_mode":"local","admin_password":"onlylowercase","user_domain":"","allowed_group":"","global_discovery":false,"relays":false,"backup_data":true}
    ...    admin_password_too_weak

Check if an unknown user domain is refused
    Task should fail validation    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"auth_mode":"ldap","user_domain":"missing.ns8-ci.test","allowed_group":"g1","global_discovery":false,"relays":false,"backup_data":true}
    ...    user_domain_not_found

Check if an unknown group is refused
    Task should fail validation    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"auth_mode":"ldap","user_domain":"${user_domain}","allowed_group":"missing-group","global_discovery":false,"relays":false,"backup_data":true}
    ...    allowed_group_not_found

Check if syncthing can be configured
    Configure local login
    ${config} =    Get configuration
    Should Be Equal    ${config}[host]    ${TEST_HOST}
    Should Be Equal    ${config}[auth_mode]    local
    Should Be True    ${config}[admin_password_set]
    Should Be True    ${config}[route_configured]
    Should Not Be True    ${config}[global_discovery]
    Should Not Be True    ${config}[relays]

Check if the services are running
    ${rc} =    Execute Command    runagent -m ${module_id} systemctl --user is-active syncthing.service syncthing-app.service
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Syncthing is running

Check if the settings reach syncthing
    ${options} =    Instance API    GET    /rest/config/options
    Should Not Be True    ${options}[globalAnnounceEnabled]
    Should Not Be True    ${options}[relaysEnabled]
    Should Not Be True    ${options}[localAnnounceEnabled]
    Should Contain    ${options}[listenAddresses]    tcp://0.0.0.0:${sync_tcp}
    ${defaults} =    Instance API    GET    /rest/config/defaults/folder
    Should Be Equal    ${defaults}[path]    /var/syncthing/data
