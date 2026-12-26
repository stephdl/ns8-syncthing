*** Settings ***
Library    SSHLibrary
Resource    syncthing.resource

*** Variables ***
# Empty until the move and the clone succeed, for the cases that need them
${moved_id}    ${EMPTY}
${waiting_id}    ${EMPTY}

*** Keywords ***
The restore has run
    # Without it the checks below would pass against the old instance
    Should Be True    ${restored}    the restore did not complete

Run the backup
    Run task    cluster/run-backup    {"id":${backup_id}}
    ${snapshots} =    Run task    cluster/read-backup-snapshots
    ...    {"repository":"${repository}","path":"syncthing/${module_uuid}"}
    Should Not Be Empty    ${snapshots}
    ${sorted} =    Evaluate    sorted($snapshots, key=lambda s: s['timestamp'])
    RETURN    ${sorted}[-1][id]

Files in the last snapshot
    ${out}    ${rc} =    Execute Command    runagent -m ${module_id} restic-wrapper --backup ${backup_id} ls latest
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}    0    ${out}
    RETURN    ${out}

The copy is restored
    Should Not Be Empty    ${copy_id}    the restore next to the source did not complete

The clone is made
    Should Not Be Empty    ${clone_id}    the clone did not complete

The clone is moved
    Should Not Be Empty    ${moved_id}    the move did not complete

An instance waits for its password
    Should Not Be Empty    ${waiting_id}    no instance waits for its password

Installed instances
    ${out} =    Execute Command    redis-cli hkeys cluster/module_uuid
    ${instances} =    Evaluate    $out.split()
    RETURN    ${instances}

Syncthing listens on its own ports only
    [Arguments]    ${instance}
    ${config} =    Get configuration    ${instance}
    ${status} =    Instance API    GET    /rest/system/status    instance=${instance}
    ${listeners} =    Evaluate    {k: v['error'] for k, v in $status['connectionServiceStatus'].items()}
    ${expected} =    Evaluate
    ...    {'tcp://0.0.0.0:${config}[sync_tcp_port]': None, 'quic://0.0.0.0:${config}[sync_udp_port]': None}
    Should Be Equal    ${listeners}    ${expected}

Route is gone
    [Arguments]    ${instance}
    ${traefik} =    Execute Command    redis-cli get node/${module_node}/default_instance/traefik
    ${routes} =    Run task    module/${traefik.strip()}/list-routes    {"expand_list":false}
    Should Not Contain    ${routes}    ${instance}

Services are active
    [Arguments]    ${instance}
    # With several units, is-active succeeds as soon as one is active
    FOR    ${unit}    IN    syncthing.service    syncthing-app.service
        ${rc} =    Execute Command    runagent -m ${instance} systemctl --user is-active ${unit}
        ...    return_rc=True    return_stdout=False
        Should Be Equal As Integers    ${rc}    0    ${unit} is not active on ${instance}
    END

Instance is like its source
    [Arguments]    ${instance}    ${expected_file}
    ${config} =    Get configuration    ${instance}
    Should Be Equal    ${config}[host]    ${TEST_HOST}
    Should Be Equal    ${config}[auth_mode]    local
    Should Be True    ${config}[admin_password_set]
    Should Be True    ${config}[route_configured]
    Should Not Be True    ${config}[lets_encrypt]
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Syncthing is running    ${instance}
    ${status} =    Get sync status    ${instance}
    Should Be Equal    ${status}[device_id]    ${device_id}
    ${out} =    Instance file    /var/syncthing/data/robot/backup.txt    ${instance}
    Should Be Equal    ${out}    ${expected_file}
    Direct login should give    ${instance}    admin    ${ADMIN_PASSWORD}    204
    Direct login should give    ${instance}    admin    Wrong,Pass1    403

Instance waits for a new password
    [Arguments]    ${instance}
    ${config} =    Get configuration    ${instance}
    Should Be Equal    ${config}[auth_mode]    local
    Should Be Equal    ${config}[admin_password_set]    ${FALSE}
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Syncthing is running    ${instance}
    Services are active    ${instance}
    ${port} =    Module environment    TCP_PORT    ${instance}
    ${code} =    Execute Command
    ...    curl -s --max-time 20 -o /dev/null -w '\%{http_code}' http://127.0.0.1:${port}/rest/system/status
    Should Be Equal    ${code}    403
    # The old password still works if no new random one replaced it
    Direct login should give    ${instance}    admin    ${ADMIN_PASSWORD}    403
    # The admin is refused in domain mode too: only this shows that the domain login is off
    Direct login should give    ${instance}    u1    ${password}    403

Source is left as it was
    [Arguments]    ${copy}
    ${config} =    Get configuration
    Should Be Equal    ${config}    ${source_config}
    Services are active    ${module_id}
    Syncthing is running
    ${out} =    Instance file    /var/syncthing/data/robot/backup.txt
    Should Be Equal    ${out}    after-backup
    Direct login should give    ${module_id}    admin    ${ADMIN_PASSWORD}    204
    ${copy_config} =    Get configuration    ${copy}
    Should Not Be Equal    ${copy_config}[sync_tcp_port]    ${config}[sync_tcp_port]
    Should Not Be Equal    ${copy_config}[sync_udp_port]    ${config}[sync_udp_port]
    FOR    ${instance}    IN    ${module_id}    ${copy}
        Wait Until Keyword Succeeds    30 seconds    3 seconds    Syncthing listens on its own ports only    ${instance}
    END

Remove the instances added since
    [Arguments]    ${instances_before}
    # A failed restore or clone gives no id but leaves an instance: find it by its host name
    ${instances} =    Installed instances
    ${new} =    Evaluate    sorted(set($instances) - set($instances_before) - {$module_id})
    FOR    ${instance}    IN    @{new}
        ${host} =    Module environment    TRAEFIK_HOST    ${instance}
        IF    '${host}' != '${TEST_HOST}'    CONTINUE
        ${rc} =    Execute Command    remove-module --no-preserve ${instance}
        ...    return_rc=True    return_stdout=False
        Should Be Equal As Integers    ${rc}    0
        # Traefik drops the route after remove-module returns
        Wait Until Keyword Succeeds    60 seconds    3 seconds    Route is gone    ${instance}
    END
    Login should give    admin    ${ADMIN_PASSWORD}    204

*** Test Cases ***
Record the instance before the backup
    Write instance file    /var/syncthing/data/robot/backup.txt    before-backup
    ${status} =    Get sync status
    ${uuid} =    Execute Command    runagent -m ${module_id} printenv MODULE_UUID
    ${node} =    Execute Command    runagent -m ${module_id} printenv NODE_ID
    Set Suite Variable    ${device_id}    ${status}[device_id]
    Set Suite Variable    ${module_uuid}    ${uuid.strip()}
    Set Suite Variable    ${module_node}    ${node.strip()}
    Set Suite Variable    ${old_module_id}    ${module_id}
    Set Suite Variable    ${restored}    ${FALSE}

Use the node local backup repository
    # A repository URL must be unique: reuse the node's one if it exists
    ${ip} =    Execute Command    redis-cli hget node/${module_node}/vpn ip_address
    ${url} =    Set Variable    webdav:http://${ip.strip()}:4694
    ${repos} =    Run task    cluster/list-backup-repositories    {}
    ${found} =    Evaluate    [r['id'] for r in $repos['repositories'] if r['url'] == $url]
    IF    ${found}
        Set Suite Variable    ${repository}    ${found}[0]
        Set Suite Variable    ${repository_created}    ${FALSE}
    ELSE
        ${out} =    Run task    cluster/add-backup-repository
        ...    {"provider":"cluster","name":"syncthing-test","url":"${url}","password":"","parameters":{}}
        Set Suite Variable    ${repository}    ${out}[id]
        Set Suite Variable    ${repository_created}    ${TRUE}
    END
    # run-backup skips a disabled backup, so enable it on a far schedule
    ${bid} =    Run task    cluster/add-backup
    ...    {"name":"syncthing-test","instances":["${module_id}"],"repository":"${repository}","schedule":"*-12-31 03:17:00","retention":3,"enabled":true}
    Set Suite Variable    ${backup_id}    ${bid}

Check if the backup leaves out the files when asked
    Configure local login    admin_password=${EMPTY}    backup_data=false
    Run the backup
    ${files} =    Files in the last snapshot
    Should Contain    ${files}    /volumes/syncthing-config/key.pem
    Should Contain    ${files}    /volumes/syncthing-config/config.xml
    Should Contain    ${files}    /state/secrets/syncthing.env
    Should Not Contain    ${files}    /volumes/syncthing-data/robot/backup.txt
    Should Not Contain    ${files}    index-v2

Back up syncthing with its files
    Configure local login    admin_password=${EMPTY}    backup_data=true
    ${snapshot} =    Run the backup
    Set Suite Variable    ${snapshot}    ${snapshot}
    ${files} =    Files in the last snapshot
    Should Contain    ${files}    /volumes/syncthing-data/robot/backup.txt
    Should Not Contain    ${files}    index-v2
    # Changed after the backup: the restore must bring back the old state
    Write instance file    /var/syncthing/data/robot/backup.txt    after-backup

Restore syncthing next to its source
    Set Suite Variable    ${copy_id}    ${EMPTY}
    ${instances} =    Installed instances
    Set Suite Variable    ${instances_before_copy}    ${instances}
    ${config} =    Get configuration
    Set Suite Variable    ${source_config}    ${config}
    ${out} =    Run task    cluster/restore-module
    ...    {"repository":"${repository}","path":"syncthing/${module_uuid}","snapshot":"${snapshot}","node":${module_node},"replace":false}
    Set Suite Variable    ${copy_id}    ${out}[module_id]
    Should Not Be Equal    ${copy_id}    ${module_id}
    # With the UUID of the source, the restore in place would remove the copy too
    Should Not Be Equal    ${out}[module_uuid]    ${module_uuid}

Check if the copy is like its source
    [Setup]    The copy is restored
    Instance is like its source    ${copy_id}    before-backup

Check if the source is left as it was
    [Setup]    The copy is restored
    Source is left as it was    ${copy_id}

Remove the copy
    Remove the instances added since    ${instances_before_copy}

Clone syncthing on the same node
    Set Suite Variable    ${clone_id}    ${EMPTY}
    ${instances} =    Installed instances
    Set Suite Variable    ${instances_before_clone}    ${instances}
    ${config} =    Get configuration
    Set Suite Variable    ${source_config}    ${config}
    ${out} =    Run task    cluster/clone-module
    ...    {"module":"${module_id}","node":${module_node},"replace":false}
    Set Suite Variable    ${clone_id}    ${out}[module_id]
    Set Suite Variable    ${clone_uuid}    ${out}[module_uuid]
    Should Not Be Equal    ${clone_id}    ${module_id}
    Should Not Be Equal    ${clone_uuid}    ${module_uuid}

Check if the clone is like its source
    [Setup]    The clone is made
    Instance is like its source    ${clone_id}    after-backup
    Services are active    ${clone_id}

Check if the source is left as it was after the clone
    [Setup]    The clone is made
    # The copy stops the source for a while
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Syncthing is running
    Source is left as it was    ${clone_id}

Move the clone
    [Setup]    The clone is made
    ${out} =    Run task    cluster/clone-module
    ...    {"module":"${clone_id}","node":${module_node},"replace":true}
    Should Not Be Equal    ${out}[module_id]    ${clone_id}
    Should Be Equal    ${out}[module_uuid]    ${clone_uuid}
    Set Suite Variable    ${moved_id}    ${out}[module_id]
    ${rc} =    Execute Command    runagent -m ${clone_id} true
    ...    return_rc=True    return_stdout=False
    Should Not Be Equal As Integers    ${rc}    0    ${clone_id} must be gone after a replace
    Instance is like its source    ${out}[module_id]    after-backup
    Services are active    ${out}[module_id]

Move an instance without its user domain
    [Setup]    The clone is moved
    Configure domain login    instance=${moved_id}
    Wait Until Keyword Succeeds    30 seconds    3 seconds
    ...    Direct login should give    ${moved_id}    u1    ${password}    204
    # The other suites still need the real domain, so only this instance loses it
    ${rc} =    Execute Command
    ...    runagent -m ${moved_id} python3 -c "import agent; agent.mset_env({'USER_DOMAIN': 'missing.ns8-ci.test', 'ADMIN_PASSWORD_SET': ''})"
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    ${out} =    Run task    cluster/clone-module
    ...    {"module":"${moved_id}","node":${module_node},"replace":true}
    Set Suite Variable    ${waiting_id}    ${out}[module_id]
    Instance waits for a new password    ${waiting_id}

Clone an instance that waits for its password
    [Setup]    An instance waits for its password
    ${out} =    Run task    cluster/clone-module
    ...    {"module":"${waiting_id}","node":${module_node},"replace":false}
    Should Not Be Equal    ${out}[module_id]    ${waiting_id}
    Set Suite Variable    ${waiting_id}    ${out}[module_id]
    Instance waits for a new password    ${waiting_id}

Check if a waiting instance asks for a password
    [Setup]    An instance waits for its password
    Task should fail validation    module/${waiting_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"auth_mode":"local","user_domain":"","allowed_group":"","global_discovery":false,"relays":false,"backup_data":true}
    ...    admin_password_required
    Configure local login    instance=${waiting_id}
    ${config} =    Get configuration    ${waiting_id}
    Should Be Equal    ${config}[admin_password_set]    ${TRUE}
    Wait Until Keyword Succeeds    30 seconds    3 seconds
    ...    Direct login should give    ${waiting_id}    admin    ${ADMIN_PASSWORD}    204

Remove the clone
    Remove the instances added since    ${instances_before_clone}

Restore syncthing in place
    ${out} =    Run task    cluster/restore-module
    ...    {"repository":"${repository}","path":"syncthing/${module_uuid}","snapshot":"${snapshot}","node":${module_node},"replace":true}
    Should Be Equal    ${out}[module_uuid]    ${module_uuid}
    Should Not Be Equal    ${out}[module_id]    ${old_module_id}
    Set Global Variable    ${module_id}    ${out}[module_id]
    Set Suite Variable    ${restored}    ${TRUE}
    ${rc} =    Execute Command    runagent -m ${old_module_id} true
    ...    return_rc=True    return_stdout=False
    Should Not Be Equal As Integers    ${rc}    0    ${old_module_id} must be gone after a replace

Check if the settings survive the restore
    [Setup]    The restore has run
    ${config} =    Get configuration
    Should Be Equal    ${config}[host]    ${TEST_HOST}
    Should Be Equal    ${config}[auth_mode]    local
    Should Be True    ${config}[admin_password_set]
    Should Be True    ${config}[backup_data]
    Should Be True    ${config}[route_configured]
    Should Not Be True    ${config}[lets_encrypt]

Check if the device and the files survive the restore
    [Setup]    The restore has run
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Syncthing is running
    ${status} =    Get sync status
    Should Be Equal    ${status}[device_id]    ${device_id}
    # The robot folder, plus the update folder from 10_install
    Should Be Equal As Integers    ${status}[folders]    2
    ${out} =    Instance file    /var/syncthing/data/robot/backup.txt
    Should Be Equal    ${out}    before-backup
    ${out} =    Instance file    /var/syncthing/data/robot/client.txt
    Should Be Equal    ${out}    from-client

Check if the restored instance logs in
    [Setup]    The restore has run
    Login should give    admin    ${ADMIN_PASSWORD}    204
    Login should give    admin    Wrong,Pass1    403

Check if the restored instance opens its sync ports
    [Setup]    The restore has run
    ${config} =    Get configuration
    ${out} =    Execute Command    firewall-cmd --info-service=${module_id}
    Should Contain    ${out}    ${config}[sync_tcp_port]/tcp
    Should Contain    ${out}    ${config}[sync_udp_port]/udp

Remove the test backup
    Run task    cluster/remove-backup    {"id":${backup_id}}
    IF    ${repository_created}
        Run task    cluster/remove-backup-repository    {"id":"${repository}"}
    END
