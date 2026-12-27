*** Settings ***
Library    SSHLibrary
Resource    syncthing.resource

*** Variables ***
# Empty until the move and the clone succeed, for the cases that need them
${moved_id}    ${EMPTY}
${waiting_id}    ${EMPTY}
@{without_domain}    @{EMPTY}
${domain_backup_id}    ${EMPTY}
${domain_snapshot}    ${EMPTY}
${TAKEN_HOST}    taken.ns8-ci.test
${TEST_ROUTE}    syncthing-robot-route
${SECOND_DOMAIN}    ldap2.dom.test

*** Keywords ***
The restore has run
    # Without it the checks below would pass against the old instance
    Should Be True    ${restored}    the restore did not complete

Add the backup of
    [Arguments]    ${instance}
    # run-backup skips a disabled backup, so enable it on a far schedule
    ${id} =    Run task    cluster/add-backup
    ...    {"name":"syncthing-test","instances":["${instance}"],"repository":"${repository}","schedule":"*-12-31 03:17:00","retention":3,"enabled":true}
    RETURN    ${id}

Run the backup
    [Arguments]    ${id}=${backup_id}    ${uuid}=${module_uuid}
    Run task    cluster/run-backup    {"id":${id}}
    ${snapshots} =    Run task    cluster/read-backup-snapshots
    ...    {"repository":"${repository}","path":"syncthing/${uuid}"}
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

Instances wait for their user domain
    Should Not Be Empty    ${without_domain}    no copy was made without the user domain

A backup has the domain login
    Should Not Be Empty    ${domain_snapshot}    no backup was made with the domain login

Remove the domain backup
    # Empty when the backup was not added
    IF    $domain_backup_id    Run task    cluster/remove-backup    {"id":${domain_backup_id}}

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

Node traefik
    ${traefik} =    Execute Command    redis-cli get node/${module_node}/default_instance/traefik
    RETURN    ${traefik.strip()}

Route is gone
    [Arguments]    ${instance}
    ${traefik} =    Node traefik
    ${routes} =    Run task    module/${traefik}/list-routes    {"expand_list":false}
    Should Not Contain    ${routes}    ${instance}

Route of
    [Arguments]    ${instance}
    ${traefik} =    Node traefik
    ${route} =    Run task    module/${traefik}/get-route    {"instance":"${instance}"}
    RETURN    ${route}

Instance has its own route
    [Arguments]    ${instance}    ${host}
    ${port} =    Module environment    TCP_PORT    ${instance}
    ${route} =    Route of    ${instance}
    Should Not Be Empty    ${route}    ${instance} has no route
    Should Be Equal    ${route}[host]    ${host}
    Should Be Equal    ${route}[url]    http://127.0.0.1:${port}

Add the test route
    [Documentation]    Play another application that uses the host name
    [Arguments]    ${host}
    ${traefik} =    Node traefik
    # Nothing listens on the target: only the host name matters
    Run task    module/${traefik}/set-route
    ...    {"instance":"${TEST_ROUTE}","url":"http://127.0.0.1:9","host":"${host}","lets_encrypt":false,"http2https":true}
    ${route} =    Route of    ${TEST_ROUTE}
    Should Be Equal    ${route}[host]    ${host}
    RETURN    ${route}

Remove the test route
    ${traefik} =    Node traefik
    Run task    module/${traefik}/delete-route    {"instance":"${TEST_ROUTE}"}
    # Traefik must have dropped it before the next login by host name
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Route is gone    ${TEST_ROUTE}

Give the host name back
    Remove the test route
    Give the setting back    TRAEFIK_HOST    ${TEST_HOST}

Give the setting back
    [Arguments]    ${name}    ${value}
    # No instance to repair when the setup failed
    IF    $moved_id    Set instance environment    ${name}    ${value}    ${moved_id}

Set instance environment
    [Arguments]    ${name}    ${value}    ${instance}
    ${rc} =    Execute Command
    ...    runagent -m ${instance} python3 -c "import agent; agent.set_env('${name}', '${value}')"
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0

Remove the second domain
    ${instances} =    Installed instances
    ${providers} =    Evaluate    sorted(i for i in set($instances) - set($instances_before_clone) if i.startswith('openldap'))
    FOR    ${provider}    IN    @{providers}
        ${domain} =    Execute Command    redis-cli hget module/${provider}/srv/tcp/ldap domain
        IF    $domain.strip()
            Remove LDAP user domain    ${domain.strip()}
        ELSE
            # Its creation failed half way: the provider has no domain yet
            ${rc} =    Execute Command    remove-module --no-preserve ${provider}
            ...    return_rc=True    return_stdout=False
            Should Be Equal As Integers    ${rc}    0
        END
    END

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

Instance keeps its domain settings
    [Arguments]    ${instance}
    ${config} =    Get configuration    ${instance}
    Should Be Equal    ${config}[auth_mode]    ldap
    Should Be Equal    ${config}[user_domain]    ${SECOND_DOMAIN}
    Should Be Equal    ${config}[allowed_group]    g1

Instance waits for its user domain
    [Arguments]    ${instance}
    Instance keeps its domain settings    ${instance}
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Syncthing is running    ${instance}
    Services are active    ${instance}
    Direct login should give    ${instance}    u1    ${password}    403
    # Its password is known: only the login mode keeps the admin out
    Direct login should give    ${instance}    admin    ${ADMIN_PASSWORD}    403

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
        IF    $host not in [$TEST_HOST, $TAKEN_HOST]    CONTINUE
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
    ${bid} =    Add the backup of    ${module_id}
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
    [Teardown]    Remove the test route
    Set Suite Variable    ${copy_id}    ${EMPTY}
    ${instances} =    Installed instances
    Set Suite Variable    ${instances_before_copy}    ${instances}
    ${config} =    Get configuration
    Set Suite Variable    ${source_config}    ${config}
    ${other_route} =    Add the test route    ${TEST_HOST}
    ${out} =    Run task    cluster/restore-module
    ...    {"repository":"${repository}","path":"syncthing/${module_uuid}","snapshot":"${snapshot}","node":${module_node},"replace":false}
    Set Suite Variable    ${copy_id}    ${out}[module_id]
    Should Not Be Equal    ${copy_id}    ${module_id}
    # With the UUID of the source, the restore in place would remove the copy too
    Should Not Be Equal    ${out}[module_uuid]    ${module_uuid}
    Instance has its own route    ${copy_id}    ${TEST_HOST}
    ${route} =    Route of    ${TEST_ROUTE}
    Should Be Equal    ${route}    ${other_route}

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

Clone an instance that waits for its password
    [Setup]    The clone is moved
    [Teardown]    Give the setting back    ADMIN_PASSWORD_SET    True
    # Like a copy made by 0.0.5: a local login, and no password anybody knows
    Set instance environment    ADMIN_PASSWORD_SET    ${EMPTY}    ${moved_id}
    ${out} =    Run task    cluster/clone-module
    ...    {"module":"${moved_id}","node":${module_node},"replace":false}
    Should Not Be Equal    ${out}[module_id]    ${moved_id}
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

Clone an instance whose host name another application uses
    [Setup]    The clone is moved
    [Teardown]    Give the host name back
    ${other_route} =    Add the test route    ${TAKEN_HOST}
    # Settings refuses this host name, so write it without a save: the source has no route for it
    Set instance environment    TRAEFIK_HOST    ${TAKEN_HOST}    ${moved_id}
    ${out} =    Run task    cluster/clone-module
    ...    {"module":"${moved_id}","node":${module_node},"replace":false}
    Should Not Be Equal    ${out}[module_id]    ${moved_id}
    Wait Until Keyword Succeeds    60 seconds    3 seconds    Syncthing is running    ${out}[module_id]
    Services are active    ${out}[module_id]
    Instance has its own route    ${out}[module_id]    ${TAKEN_HOST}
    ${route} =    Route of    ${TEST_ROUTE}
    Should Be Equal    ${route}    ${other_route}

Back up an instance with a domain login
    [Setup]    The clone is moved
    [Teardown]    Remove the domain backup
    # The other suites still need the main domain, so this instance gets its own
    Configure LDAP user domain    ${SECOND_DOMAIN}
    # Ldapproxy serves a new domain a little after its creation
    Wait Until Keyword Succeeds    60 seconds    5 seconds
    ...    Configure domain login    instance=${moved_id}    domain=${SECOND_DOMAIN}
    Wait Until Keyword Succeeds    30 seconds    3 seconds
    ...    Direct login should give    ${moved_id}    u1    ${password}    204
    ${id} =    Add the backup of    ${moved_id}
    Set Suite Variable    ${domain_backup_id}    ${id}
    ${out} =    Run the backup    ${id}    ${clone_uuid}
    Set Suite Variable    ${domain_snapshot}    ${out}

Clone and move an instance without its user domain
    [Setup]    The clone is moved
    [Teardown]    Remove the second domain
    # Created by the case before
    Remove LDAP user domain    ${SECOND_DOMAIN}
    ${out} =    Run task    cluster/clone-module
    ...    {"module":"${moved_id}","node":${module_node},"replace":false}
    Should Not Be Equal    ${out}[module_id]    ${moved_id}
    ${cloned} =    Set Variable    ${out}[module_id]
    Instance waits for its user domain    ${cloned}
    Set Suite Variable    @{without_domain}    ${cloned}
    ${out} =    Run task    cluster/clone-module
    ...    {"module":"${moved_id}","node":${module_node},"replace":true}
    Should Not Be Equal    ${out}[module_id]    ${moved_id}
    ${rc} =    Execute Command    runagent -m ${moved_id} true
    ...    return_rc=True    return_stdout=False
    Should Not Be Equal As Integers    ${rc}    0    ${moved_id} must be gone after a replace
    Instance waits for its user domain    ${out}[module_id]
    Set Suite Variable    @{without_domain}    @{without_domain}    ${out}[module_id]

Restore an instance without its user domain
    [Setup]    A backup has the domain login
    ${out} =    Run task    cluster/restore-module
    ...    {"repository":"${repository}","path":"syncthing/${clone_uuid}","snapshot":"${domain_snapshot}","node":${module_node},"replace":false}
    Instance waits for its user domain    ${out}[module_id]
    # The 403 alone may come from the missing directory: the copy must have closed the login itself
    ${ldap} =    Instance API    GET    /rest/config/ldap    instance=${out}[module_id]
    Should Be Equal    ${ldap}[address]    127.0.0.1:1
    Set Suite Variable    @{without_domain}    @{without_domain}    ${out}[module_id]

Check if the login works again when the user domain comes back
    [Setup]    Instances wait for their user domain
    [Teardown]    Remove the second domain
    Configure LDAP user domain    ${SECOND_DOMAIN}
    FOR    ${instance}    IN    @{without_domain}
        # An event applies the domain, a little after its creation
        Wait Until Keyword Succeeds    120 seconds    3 seconds
        ...    Direct login should give    ${instance}    u1    ${password}    204
        Direct login should give    ${instance}    u2    ${password}    403
        Direct login should give    ${instance}    admin    ${ADMIN_PASSWORD}    403
        ${domains} =    Execute Command    redis-cli hget cluster/module_domains ${instance}
        Should Be Equal    ${domains.strip()}    ${SECOND_DOMAIN}
        Instance keeps its domain settings    ${instance}
    END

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
