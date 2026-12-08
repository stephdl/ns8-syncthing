*** Settings ***
Library    SSHLibrary
Resource    syncthing.resource
Suite Teardown    Remove the client

*** Variables ***
# A second Syncthing runs on the node as root, on the host network: it plays a desktop client
${CLIENT}         syncthing-robot-client
${CLIENT_GUI}     127.0.0.1:28399
${CLIENT_KEY}     robot-client-api-key
${CLIENT_DATA}    /root/syncthing-robot-client
${CLIENT_SYNC}    tcp://127.0.0.1:22999

*** Keywords ***
Client API
    [Arguments]    ${method}    ${path}    ${data}=${EMPTY}
    ${body} =    Set Variable If    '''${data}'''    -d '${data}'    ${EMPTY}
    ${out}    ${rc} =    Execute Command
    ...    curl -s -f --max-time 20 -X ${method} -H 'X-API-Key: ${CLIENT_KEY}' -H 'Content-Type: application/json' ${body} http://${CLIENT_GUI}${path}
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}    0    ${method} ${path}: ${out}
    ${response} =    Evaluate    json.loads('''${out}''') if '''${out}'''.strip() else None    modules=json
    RETURN    ${response}

Client answers
    ${status} =    Client API    GET    /rest/system/status
    RETURN    ${status}[myID]

Remove the client
    Execute Command    podman rm -f ${CLIENT}
    Execute Command    podman volume rm -f ${CLIENT}
    Execute Command    rm -rf ${CLIENT_DATA}

Client file is
    [Arguments]    ${name}    ${content}
    ${out} =    Execute Command    cat ${CLIENT_DATA}/robot/${name}
    Should Be Equal    ${out}    ${content}

Instance file is
    [Arguments]    ${name}    ${content}
    ${out} =    Instance file    /var/syncthing/data/robot/${name}
    Should Be Equal    ${out}    ${content}

Client is connected
    ${connections} =    Instance API    GET    /rest/system/connections
    Should Be True    ${connections}[connections][${client_id}][connected]

*** Test Cases ***
Start the client
    ${image} =    Execute Command    runagent -m ${module_id} printenv SYNCTHING_IMAGE
    Execute Command    mkdir -p ${CLIENT_DATA}/robot
    ${rc} =    Execute Command
    ...    podman run -d --name ${CLIENT} --network=host --image-volume=ignore -e PUID=0 -e PGID=0 -e STGUIADDRESS=${CLIENT_GUI} -e STGUIAPIKEY=${CLIENT_KEY} -e STNOUPGRADE=1 -v ${CLIENT}:/var/syncthing/config -v ${CLIENT_DATA}:/var/syncthing/data:Z ${image.strip()} serve --no-browser --no-port-probing
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    ${id} =    Wait Until Keyword Succeeds    60 seconds    3 seconds    Client answers
    Set Suite Variable    ${client_id}    ${id}
    # Stay off the Internet: no discovery, no relays
    Client API    PATCH    /rest/config/options
    ...    {"listenAddresses":["${CLIENT_SYNC}"],"globalAnnounceEnabled":false,"localAnnounceEnabled":false,"relaysEnabled":false,"natEnabled":false,"urAccepted":-1}

Pair the client and the instance
    ${status} =    Get sync status
    Set Suite Variable    ${instance_id}    ${status}[device_id]
    # The client dials the published sync port, like a device on the network
    Client API    PUT    /rest/config/devices/${instance_id}
    ...    {"deviceID":"${instance_id}","name":"ns8","addresses":["tcp://127.0.0.1:${sync_tcp}"]}
    Instance API    PUT    /rest/config/devices/${client_id}
    ...    {"deviceID":"${client_id}","name":"client","addresses":["dynamic"]}
    Instance API    PUT    /rest/config/folders/robot
    ...    {"id":"robot","label":"robot","path":"/var/syncthing/data/robot","devices":[{"deviceID":"${client_id}"}],"rescanIntervalS":5,"fsWatcherEnabled":false}
    Client API    PUT    /rest/config/folders/robot
    ...    {"id":"robot","label":"robot","path":"/var/syncthing/data/robot","devices":[{"deviceID":"${instance_id}"}],"rescanIntervalS":5,"fsWatcherEnabled":false}
    Wait Until Keyword Succeeds    120 seconds    5 seconds    Client is connected

Check if a file goes from the client to the instance
    Execute Command    echo from-client > ${CLIENT_DATA}/robot/client.txt
    Wait Until Keyword Succeeds    120 seconds    5 seconds    Instance file is    client.txt    from-client

Check if a file goes from the instance to the client
    Write instance file    /var/syncthing/data/robot/instance.txt    from-instance
    Wait Until Keyword Succeeds    120 seconds    5 seconds    Client file is    instance.txt    from-instance

Check if the status counts the client
    ${status} =    Get sync status
    # The robot folder, plus the update folder from 10_install
    Should Be Equal As Integers    ${status}[folders]    2
    Should Be Equal As Integers    ${status}[devices]    1
    Should Be Equal As Integers    ${status}[connected_devices]    1
