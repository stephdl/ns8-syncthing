*** Settings ***
Library    SSHLibrary
Resource    api.resource
Resource    ldap_providers.resource

*** Variables ***
# Nothing resolves this name: curl runs on the node and sends it to Traefik on 127.0.0.1
${TEST_HOST}    syncthing.ns8-ci.test
${CURL}    curl -s -k --max-time 20 --resolve ${TEST_HOST}:443:127.0.0.1
${ADMIN_PASSWORD}    Ns8,Sync-Test1
# install: the image under test on a clean node. update: the forge release, then the image under test
${SCENARIO}    install
${FORGE_URL}    https://forge.de-labrusse.fr/ns8/updates/

*** Keywords ***
Configure local login
    [Arguments]    ${admin_password}=${ADMIN_PASSWORD}    ${backup_data}=true    ${instance}=${module_id}
    ${password_field} =    Set Variable If    '${admin_password}'    "admin_password":"${admin_password}",    ${EMPTY}
    Run task    module/${instance}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"auth_mode":"local",${password_field}"user_domain":"","allowed_group":"","global_discovery":false,"relays":false,"backup_data":${backup_data}}

Configure domain login
    [Arguments]    ${group}=g1    ${instance}=${module_id}    ${domain}=${user_domain}
    Run task    module/${instance}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"auth_mode":"ldap","user_domain":"${domain}","allowed_group":"${group}","global_discovery":false,"relays":false,"backup_data":true}

Get configuration
    [Arguments]    ${instance}=${module_id}
    ${config} =    Run task    module/${instance}/get-configuration    {}
    RETURN    ${config}

Get sync status
    [Arguments]    ${instance}=${module_id}
    ${status} =    Run task    module/${instance}/get-sync-status    {}
    RETURN    ${status}

Syncthing is running
    [Arguments]    ${instance}=${module_id}
    ${status} =    Get sync status    ${instance}
    Should Be True    ${status}[running]

Services are active
    [Arguments]    ${instance}=${module_id}
    # With several units, is-active succeeds as soon as one is active
    FOR    ${unit}    IN    syncthing.service    syncthing-app.service
        ${rc} =    Execute Command    runagent -m ${instance} systemctl --user is-active ${unit}
        ...    return_rc=True    return_stdout=False
        Should Be Equal As Integers    ${rc}    0    ${unit} is not active on ${instance}
    END

Start syncthing again
    ${rc} =    Execute Command    runagent -m ${module_id} systemctl --user start syncthing.service
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Syncthing is running

Login code
    [Documentation]    Post the login form through Traefik. 204 means accepted, 403 refused.
    [Arguments]    ${user}    ${pass}
    ${code} =    Execute Command
    ...    ${CURL} -o /dev/null -w '\%{http_code}' -H 'Content-Type: application/json' -d '{"username":"${user}","password":"${pass}"}' https://${TEST_HOST}/rest/noauth/auth/password
    RETURN    ${code}

Login should give
    [Arguments]    ${user}    ${pass}    ${expected}
    ${code} =    Login code    ${user}    ${pass}
    Should Be Equal    ${code}    ${expected}    login of ${user}

Direct login should give
    [Documentation]    Log in on the port of the instance: two instances may share the host name in Traefik
    [Arguments]    ${instance}    ${user}    ${pass}    ${expected}
    ${port} =    Module environment    TCP_PORT    ${instance}
    ${code} =    Execute Command
    ...    curl -s --max-time 20 -o /dev/null -w '\%{http_code}' -H 'Content-Type: application/json' -d '{"username":"${user}","password":"${pass}"}' http://127.0.0.1:${port}/rest/noauth/auth/password
    Should Be Equal    ${code}    ${expected}    login of ${user} on ${instance}

Instance API
    [Documentation]    Call the REST API of the instance with its own API key
    [Arguments]    ${method}    ${path}    ${data}=${EMPTY}    ${instance}=${module_id}
    Put File    ${CURDIR}/st-api.py    /tmp/st-api.py    mode=0644
    ${arg} =    Set Variable If    '''${data}'''    '${data}'    ${EMPTY}
    ${out}    ${rc} =    Execute Command    runagent -m ${instance} python3 /tmp/st-api.py ${method} ${path} ${arg}
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}    0    ${out}
    ${response} =    Evaluate    json.loads($out)    modules=json
    RETURN    ${response}

Instance file
    [Arguments]    ${path}    ${instance}=${module_id}
    ${out} =    Execute Command    runagent -m ${instance} podman exec syncthing-app cat ${path}
    RETURN    ${out}

Module environment
    [Arguments]    ${name}    ${instance}=${module_id}
    ${out} =    Execute Command    runagent -m ${instance} printenv ${name}
    RETURN    ${out.strip()}

Write instance file
    [Arguments]    ${path}    ${content}
    ${rc} =    Execute Command    runagent -m ${module_id} podman exec syncthing-app sh -c 'mkdir -p "$(dirname ${path})" && echo ${content} > ${path}'
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
