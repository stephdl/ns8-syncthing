*** Settings ***
Library    SSHLibrary
Resource    syncthing.resource

*** Variables ***
@{HEALTH_FIELDS}    folder_states    folders_outside_data    data    disk    devices_never_connected
...    last_device_seen    pending_devices    pending_folders    listening

*** Keywords ***
Enable the forge
    # The module is published there, not in the default NS8 repositories
    ${rc} =    Execute Command
    ...    api-cli run add-repository --data '{"name":"stephdl","url":"${FORGE_URL}","status":true}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    # A node keeps the repository list for an hour: read it again so the new release is seen
    ${rc} =    Execute Command    api-cli run clean-repositories-cache
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

Firewall ports
    ${out} =    Execute Command    firewall-cmd --info-service=${module_id}
    RETURN    ${out}

Status should have all its fields
    [Arguments]    ${status}
    ${fields} =    Evaluate    sorted($status)
    ${expected} =    Evaluate    sorted(['running', 'device_id', 'version', 'folders', 'devices', 'connected_devices'] + $HEALTH_FIELDS)
    Should Be Equal    ${fields}    ${expected}

Update to the same image
    ${rc} =    Execute Command
    ...    api-cli run update-module --data '{"force":true,"module_url":"${IMAGE_URL}","instances":["${module_id}"]}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

Sync health is complete
    ${status} =    Get sync status
    # The folder states are null while Syncthing starts its folders
    ${total} =    Evaluate    sum($status['folder_states'].values())
    Should Be Equal    ${total}    ${status}[folders]
    Should Be Equal As Integers    ${status}[folders_outside_data]    0
    Should Be True    ${status}[data][files] >= 1
    Should Be True    ${status}[data][bytes] > 0
    Should Be True    ${status}[disk][size] >= ${status}[disk][free] > 0
    Should Be Equal    ${status}[listening]    ${TRUE}
    Should Be Equal    ${status}[pending_devices]    ${0}
    Should Be Equal    ${status}[pending_folders]    ${0}
    Should Be Equal    ${status}[devices_never_connected]    ${0}
    Should Be Equal    ${status}[last_device_seen]    ${EMPTY}

*** Test Cases ***
Create the user domain
    Configure LDAP user domain

Check if syncthing is installed correctly
    # The update scenario starts from the release published in the forge,
    # and moves it to the image under test once it holds data
    IF    '${SCENARIO}' == 'update'
        Enable the forge
        ${image} =    Set Variable    syncthing
    ELSE
        ${image} =    Set Variable    ${IMAGE_URL}
    END
    ${output}  ${rc} =    Execute Command    add-module ${image} 1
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
    Skip If    '${SCENARIO}' == 'update'    the install scenario covers a fresh instance
    Task should fail validation    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"auth_mode":"local","user_domain":"","allowed_group":"","global_discovery":false,"relays":false,"backup_data":true}
    ...    admin_password_required

Check if a weak password is refused
    Skip If    '${SCENARIO}' == 'update'    the install scenario covers a fresh instance
    Task should fail validation    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"auth_mode":"local","admin_password":"onlylowercase","user_domain":"","allowed_group":"","global_discovery":false,"relays":false,"backup_data":true}
    ...    admin_password_too_weak

Check if an unknown user domain is refused
    Skip If    '${SCENARIO}' == 'update'    the install scenario covers a fresh instance
    Task should fail validation    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"auth_mode":"ldap","user_domain":"missing.ns8-ci.test","allowed_group":"g1","global_discovery":false,"relays":false,"backup_data":true}
    ...    user_domain_not_found

Check if an unknown group is refused
    Skip If    '${SCENARIO}' == 'update'    the install scenario covers a fresh instance
    Task should fail validation    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"auth_mode":"ldap","user_domain":"${user_domain}","allowed_group":"missing-group","global_discovery":false,"relays":false,"backup_data":true}
    ...    allowed_group_not_found

Check if a first configuration refused by Traefik can be saved again
    Skip If    '${SCENARIO}' == 'update'    the install scenario covers a fresh instance
    Task should fail validation    module/${module_id}/configure-module
    ...    {"host":"127.0.0.1","lets_encrypt":false,"auth_mode":"local","admin_password":"${ADMIN_PASSWORD}","user_domain":"","allowed_group":"","global_discovery":false,"relays":false,"backup_data":true}
    ...    host_is_not_valid_not_localhost
    ${config} =    Get configuration
    Should Be Empty    ${config}[host]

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
    Services are active
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Syncthing is running

Check if the settings reach syncthing
    ${options} =    Instance API    GET    /rest/config/options
    Should Not Be True    ${options}[globalAnnounceEnabled]
    Should Not Be True    ${options}[relaysEnabled]
    Should Not Be True    ${options}[localAnnounceEnabled]
    Should Contain    ${options}[listenAddresses]    tcp://0.0.0.0:${sync_tcp}
    ${defaults} =    Instance API    GET    /rest/config/defaults/folder
    Should Be Equal    ${defaults}[path]    /var/syncthing/data

Save data before the update
    Write instance file    /var/syncthing/data/update/marker.txt    before-update
    Instance API    PUT    /rest/config/folders/update
    ...    {"id":"update","label":"update","path":"/var/syncthing/data/update"}
    ${status} =    Get sync status
    Set Suite Variable    ${device_id_before_update}    ${status}[device_id]
    ${key} =    Execute Command    runagent -m ${module_id} sha256sum secrets/syncthing.env
    Set Suite Variable    ${api_key_before_update}    ${key.split()}[0]
    ${config} =    Get configuration
    Set Suite Variable    ${config_before_update}    ${config}

Update syncthing to the image under test
    Skip If    '${SCENARIO}' != 'update'    scenario is ${SCENARIO}, nothing to update
    ${before} =    Module environment    IMAGE_URL
    Should Not Be Equal    ${before}    ${IMAGE_URL}    the forge release must differ from the image under test
    ${rc} =    Execute Command
    ...    api-cli run update-module --data '{"force":true,"module_url":"${IMAGE_URL}","instances":["${module_id}"]}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${image} =    Module environment    IMAGE_URL
    Should Be Equal    ${image}    ${IMAGE_URL}

Check if the settings survive the update
    Skip If    '${SCENARIO}' != 'update'    scenario is ${SCENARIO}, nothing to update
    ${config} =    Get configuration
    # Only the keys the release had: a new release may add settings
    ${changed} =    Evaluate    (lambda new, old: [k for k in old if new.get(k) != old[k]])($config, $config_before_update)
    Should Be Empty    ${changed}

Check if the device, the folders and the files survive the update
    # Right after the writes in the install scenario, after the update in the other one
    Services are active
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Syncthing is running
    ${status} =    Get sync status
    Should Be Equal    ${status}[device_id]    ${device_id_before_update}
    ${out} =    Instance file    /var/syncthing/data/update/marker.txt
    Should Be Equal    ${out}    before-update
    ${folders} =    Instance API    GET    /rest/config/folders
    ${ids} =    Evaluate    [f['id'] for f in $folders]
    Should Contain    ${ids}    update
    ${key} =    Execute Command    runagent -m ${module_id} sha256sum secrets/syncthing.env
    Should Be Equal    ${key.split()}[0]    ${api_key_before_update}

Check if the admin logs in after the update
    Login should give    admin    ${ADMIN_PASSWORD}    204
    Login should give    admin    Wrong,Pass1    403

Check if the settings still reach syncthing after the update
    ${options} =    Instance API    GET    /rest/config/options
    Should Not Be True    ${options}[globalAnnounceEnabled]
    Should Not Be True    ${options}[relaysEnabled]
    Should Contain    ${options}[listenAddresses]    tcp://0.0.0.0:${sync_tcp}

Check if an update writes the module settings again
    # A value that differs from the module, like one a new release changes
    Instance API    PATCH    /rest/config/defaults/folder    {"path":"/var/syncthing/old"}
    Update to the same image
    Services are active
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Syncthing is running
    ${defaults} =    Instance API    GET    /rest/config/defaults/folder
    Should Be Equal    ${defaults}[path]    /var/syncthing/data

Check if a stopped instance stays stopped after an update
    [Teardown]    Start syncthing again
    ${rc} =    Execute Command    runagent -m ${module_id} systemctl --user stop syncthing.service
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    Update to the same image
    FOR    ${unit}    IN    syncthing.service    syncthing-app.service
        ${out} =    Execute Command    runagent -m ${module_id} systemctl --user is-active ${unit}
        Should Be Equal    ${out}    inactive    ${unit} runs after the update
    END

Check if no anonymous volume is left
    # Releases before --image-volume=ignore created one at each start
    ${out} =    Execute Command    runagent -m ${module_id} podman volume ls --quiet
    Should Not Match Regexp    ${out}    (?m)^[0-9a-f]{64}$

Check if the status answers when syncthing is stopped
    [Teardown]    Start syncthing again
    ${rc} =    Execute Command    runagent -m ${module_id} systemctl --user stop syncthing.service
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    ${units} =    Run task    module/${module_id}/get-status    null
    ${states} =    Evaluate    sorted((s['name'], s['active'], s['failed']) for s in $units['services'])
    ${expected} =    Evaluate    [('syncthing', False, False), ('syncthing-app', False, False)]
    Should Be Equal    ${states}    ${expected}
    # Timed on the node, so the SSH round trip is not counted
    ${out}    ${rc} =    Execute Command
    ...    start=$(date +%s%3N); out=$(api-cli run module/${module_id}/get-sync-status --data '{}'); rc=$?; echo $(($(date +%s%3N) - start)); echo "$out"; exit $rc
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}    0
    ${elapsed}    ${json} =    Evaluate    $out.split('\\n', 1)
    Should Be True    ${elapsed} < 4000    get-sync-status took ${elapsed} ms
    ${status} =    Evaluate    json.loads($json)    modules=json
    Should Not Be True    ${status}[running]
    Status should have all its fields    ${status}
    FOR    ${field}    IN    @{HEALTH_FIELDS}
        Should Be Equal    ${status}[${field}]    ${None}    ${field} must be null
    END

Check if the status keeps its fields when syncthing runs
    ${status} =    Get sync status
    Status should have all its fields    ${status}
    Should Be True    ${status}[running]
    Should Not Be Empty    ${status}[device_id]
    Should Not Be Empty    ${status}[version]

Check if the status gives the sync health
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Sync health is complete

Check if a host name used by another application is refused
    [Teardown]    Run task    module/${traefik}/delete-route    {"instance":"syncthing-robot-route"}
    ${out} =    Execute Command    redis-cli get node/1/default_instance/traefik
    Set Suite Variable    ${traefik}    ${out.strip()}
    # Nothing listens on the target: the redirect to HTTPS is enough to mark the host as used
    Run task    module/${traefik}/set-route
    ...    {"instance":"syncthing-robot-route","url":"http://127.0.0.1:9","host":"taken.ns8-ci.test","lets_encrypt":false,"http2https":true}
    Task should fail validation    module/${module_id}/configure-module
    ...    {"host":"taken.ns8-ci.test","lets_encrypt":false,"auth_mode":"local","user_domain":"","allowed_group":"","global_discovery":false,"relays":false,"backup_data":true}
    ...    domain_already_used_in_traefik
    ${config} =    Get configuration
    Should Be Equal    ${config}[host]    ${TEST_HOST}

Check if a save refused by Traefik changes nothing
    # Traefik refuses this host name, with no certificate request
    Task should fail validation    module/${module_id}/configure-module
    ...    {"host":"127.0.0.1","lets_encrypt":false,"auth_mode":"local","admin_password":"Other,Pass1","user_domain":"","allowed_group":"","global_discovery":true,"relays":false,"backup_data":true}
    ...    host_is_not_valid_not_localhost
    ${config} =    Get configuration
    Should Be Equal    ${config}[host]    ${TEST_HOST}
    Should Not Be True    ${config}[global_discovery]
    Login should give    admin    ${ADMIN_PASSWORD}    204
