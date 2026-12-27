*** Settings ***
Library    SSHLibrary
Resource    syncthing.resource

*** Variables ***
${CLUSTER_USER}      admin
${CLUSTER_PASSWORD}  Nethesis,1234
${SCREENSHOTS}       ${OUTPUT DIR}/browser/screenshot
${HOST_FIELD}        input[placeholder="sync.example.org"]
${UNLOCK_BUTTON}     .host-row >> button:has-text("Change host name")
# The title of the warning, with or without a device count
${HOST_WARNING}      text=/knows? this server/

*** Keywords ***
Login to cluster-admin
    New Page    https://${NODE_ADDR}/cluster-admin/
    Fill Text    text="Username"    ${CLUSTER_USER}
    Click    button >> text="Continue"
    Fill Text    text="Password"    ${CLUSTER_PASSWORD}
    Click    button >> text="Log in"
    Wait For Elements State    css=#main-content    visible    timeout=10s

Open cluster-admin in a browser
    Import Library    Browser
    New Browser    chromium    headless=True
    # The module page scrolls inside its iframe: only a tall viewport shows all of it
    New Context    ignoreHTTPSErrors=True    viewport={'width': 1440, 'height': 2200}
    Login to cluster-admin

Open the module page
    [Arguments]    ${page}    ${title}
    Go To    https://${NODE_ADDR}/cluster-admin/#/apps/${module_id}?page=${page}
    Wait For Elements State    iframe >>> h2 >> text="${title}"    visible    timeout=20s
    # The page reads its data through a task: let it fill before the shot
    Sleep    5s

Open the configured Settings page
    Open the module page    settings    Settings
    # The host field shows once the devices are counted, and fills with the configuration
    Wait For Elements State    iframe >>> ${HOST_FIELD}    visible    timeout=30s
    Get Property    iframe >>> ${HOST_FIELD}    value    ==    ${TEST_HOST}

Unlock the host name
    Click    iframe >>> ${UNLOCK_BUTTON}
    Wait For Elements State    iframe >>> ${HOST_FIELD}    enabled

Host name should be locked
    Wait For Elements State    iframe >>> ${HOST_FIELD}    disabled
    Wait For Elements State    iframe >>> ${UNLOCK_BUTTON}    visible
    Get Element Count    iframe >>> ${HOST_WARNING}    ==    0

Host field should have the focus
    # Wait For Elements State refuses "focused" on an iframe selector
    Wait For Condition    Element States    iframe >>> ${HOST_FIELD}    contains    focused    timeout=10s

Button should be under the field
    ${field} =    Get BoundingBox    iframe >>> ${HOST_FIELD}
    ${button} =    Get BoundingBox    iframe >>> ${UNLOCK_BUTTON}
    Should Be True    ${button}[y] >= ${field}[y] + ${field}[height]    field: ${field}, button: ${button}

Put the device back
    [Arguments]    ${device}
    Instance API    PUT    /rest/config/devices/${device}
    ...    {"deviceID":"${device}","name":"client","addresses":["dynamic"]}

Scroll the module page to
    [Arguments]    ${position}
    # The module page scrolls inside its iframe. position: top or end
    ${top} =    Set Variable If    '${position}' == 'top'    0    e.ownerDocument.scrollingElement.scrollHeight
    Evaluate JavaScript    iframe >>> .save-bar
    ...    (e) => e.ownerDocument.scrollingElement.scrollTo({top: ${top}, behavior: 'instant'})

Save bar should be inside the window
    [Arguments]    ${height}
    ${bar} =    Get BoundingBox    iframe >>> .save-bar
    Should Be True    ${bar}[y] >= 0 and ${bar}[y] + ${bar}[height] <= ${height} + 1    Save bar: ${bar}

Element should end above the Save bar
    [Arguments]    ${selector}
    ${box} =    Get BoundingBox    iframe >>> ${selector}
    ${bar} =    Get BoundingBox    iframe >>> .save-bar
    Should Be True    ${box}[y] >= 0 and ${box}[y] + ${box}[height] <= ${bar}[y] + 1
    ...    ${selector}: ${box}, Save bar: ${bar}

Check the Save bar at both ends of the page
    [Arguments]    ${height}
    Scroll the module page to    top
    Save bar should be inside the window    ${height}
    Scroll the module page to    end
    Save bar should be inside the window    ${height}
    Element should end above the Save bar    .settings-section >> nth=3

Hold the answers of the page
    # The core gives each task result as an event of its root: keep these two until a release
    Evaluate JavaScript    ${None}
    ...    () => {
    ...    const root = window.core.$root;
    ...    const emit = root.$emit;
    ...    const answers = { held: { "get-configuration": [], "get-sync-status": [] }, outcome: {} };
    ...    root.heldAnswers = answers;
    ...    root.$emit = function (name, ...args) {
    ...    const found = /^(get-configuration|get-sync-status)-(completed|aborted)-/.exec(name);
    ...    if (!found) return emit.call(this, name, ...args);
    ...    const [prefix, action, received] = found;
    ...    const [context, result] = received === "completed" ? args : [args[1], args[0]];
    ...    const deliver = (outcome) => emit.call(
    ...    this,
    ...    name.replace(prefix, action + "-" + outcome + "-"),
    ...    ...(outcome === "completed" ? [context, result] : [result, context]),
    ...    );
    ...    if (answers.outcome[action]) deliver(answers.outcome[action]);
    ...    else answers.held[action].push(deliver);
    ...    return this;
    ...    };
    ...    }

Release the answer
    [Arguments]    ${action}    ${outcome}
    Wait For Function    () => window.core.$root.heldAnswers.held["${action}"].length > 0
    ...    timeout=30s    message=No answer of ${action} is held
    ${release} =    Create List    ${action}    ${outcome}
    Evaluate JavaScript    ${None}
    ...    ([action, outcome]) => {
    ...    const answers = window.core.$root.heldAnswers;
    ...    answers.outcome[action] = outcome;
    ...    answers.held[action].splice(0).forEach((deliver) => deliver(outcome));
    ...    }
    ...    arg=${release}

Record the states of the host field
    Evaluate JavaScript    iframe >>> .settings-section >> nth=0
    ...    (section) => {
    ...    const view = section.ownerDocument.defaultView;
    ...    const state = () => {
    ...    const row = section.querySelector(".host-row");
    ...    const input = row && row.querySelector("input");
    ...    const button = row && row.querySelector("button");
    ...    if (row && row.querySelector(".host-skeleton")) return input || button ? "other" : "skeleton";
    ...    if (button || (input && input.disabled)) return "locked";
    ...    return input ? "free" : "other";
    ...    };
    ...    view.hostStates = [state()];
    ...    new view.MutationObserver(() => {
    ...    const now = state();
    ...    if (now !== view.hostStates[view.hostStates.length - 1]) view.hostStates.push(now);
    ...    }).observe(section, { subtree: true, childList: true, attributes: true });
    ...    }

States of the host field should be
    [Arguments]    @{expected}
    ${states} =    Evaluate JavaScript    iframe >>> .settings-section >> nth=0
    ...    (section) => section.ownerDocument.defaultView.hostStates
    Should Be Equal    ${states}    ${expected}

Top of the element under the host field
    ${top} =    Get BoundingBox    iframe >>> .host-row + *    y
    RETURN    ${top}

Element under the host field should be at
    [Arguments]    ${top}
    ${now} =    Top of the element under the host field
    Should Be True    abs(${now} - ${top}) <= 1    top with the skeleton: ${top}, then: ${now}

Open the Settings page with the count held
    ${config} =    Get configuration
    Hold the answers of the page
    Open the module page    settings    Settings
    Wait For Elements State    iframe >>> .host-row .host-skeleton    visible
    Record the states of the host field
    Release the answer    get-configuration    completed
    # This text shows that the configuration is applied: only the count is left
    Wait For Elements State    iframe >>> text="Address to use: tcp://${TEST_HOST}:${config}[sync_tcp_port]"    visible
    Wait For Elements State    iframe >>> .host-row .host-skeleton    visible
    Get Element Count    iframe >>> ${HOST_FIELD}    ==    0
    Get Element Count    iframe >>> .host-row >> button    ==    0

*** Test Cases ***
Check the pages of the module and take screenshots
    [Tags]    ui
    Open cluster-admin in a browser
    Open the module page    status    Status
    Wait For Elements State    iframe >>> h4 >> text="Synchronization"    visible    timeout=20s
    Wait For Elements State    iframe >>> h4 >> text="Connect a device"    visible    timeout=20s
    Get Element Count    iframe >>> text="Syncthing device"    ==    0
    # A warning may show a button with the same text: look in the files card only
    Wait For Elements State    iframe >>> .info-card:has-text("Synchronized files") >> button:has-text("Go to settings")    visible    timeout=20s
    Take Screenshot    filename=${SCREENSHOTS}/1._Status.png
    Open the module page    settings    Settings
    FOR    ${section}    IN    Web access    Login to the web interface    Network    Files and backup
        Wait For Elements State    iframe >>> h3 >> text="${section}"    visible
    END
    Take Screenshot    filename=${SCREENSHOTS}/2._Settings.png
    # The domain login shows the domain and group fields
    Click    iframe >>> text="Members of a group of a user domain"
    Wait For Elements State    iframe >>> text="Open sessions stay valid"    visible
    Take Screenshot    filename=${SCREENSHOTS}/3._Settings_domain_login.png
    Open the module page    about    About
    Take Screenshot    filename=${SCREENSHOTS}/4._About.png
    Close Browser

Check the Save bar of the Settings page
    [Tags]    ui
    [Teardown]    Close Browser
    Open cluster-admin in a browser
    Set Viewport Size    1440    800
    Open the configured Settings page
    Check the Save bar at both ends of the page    800
    # Desktop: the section text is on the left of its fields
    ${intro} =    Get BoundingBox    iframe >>> .settings-section >> nth=0 >> .section-intro
    ${body} =    Get BoundingBox    iframe >>> .settings-section >> nth=0 >> .section-body
    Should Be True    ${intro}[x] + ${intro}[width] <= ${body}[x] + 1    text: ${intro}, fields: ${body}
    Set Viewport Size    375    812
    # Phone: the section text is above its fields
    Wait Until Keyword Succeeds    10 seconds    1 second    Check the Save bar at both ends of the page    812
    ${intro} =    Get BoundingBox    iframe >>> .settings-section >> nth=0 >> .section-intro
    ${body} =    Get BoundingBox    iframe >>> .settings-section >> nth=0 >> .section-body
    Should Be True    ${intro}[y] + ${intro}[height] <= ${body}[y] + 1    text: ${intro}, fields: ${body}
    Scroll the module page to    top
    Take Screenshot    filename=${SCREENSHOTS}/6._Settings_phone.png

Check the notices of the Settings page
    [Tags]    ui
    [Teardown]    Close Browser
    ${config} =    Get configuration
    ${address} =    Set Variable    text="Address to use: tcp://${TEST_HOST}:${config}[sync_tcp_port]"
    Open cluster-admin in a browser
    Open the configured Settings page
    Get Element Count    iframe >>> text="Open sessions stay valid"    ==    0
    Click    iframe >>> text="Members of a group of a user domain"
    Wait For Elements State    iframe >>> text="Open sessions stay valid"    visible
    Click    iframe >>> text="Local admin account"
    Wait For Elements State    iframe >>> text="Open sessions stay valid"    detached
    # The instance is saved with discovery and relays off
    Wait For Elements State    iframe >>> ${address}    visible
    # The first toggle of the Network section is global discovery
    Click    iframe >>> .settings-section >> nth=2 >> .bx--toggle__switch >> nth=0
    Wait For Elements State    iframe >>> ${address}    detached
    Click    iframe >>> .settings-section >> nth=2 >> .bx--toggle__switch >> nth=0
    Wait For Elements State    iframe >>> ${address}    visible
    Unlock the host name
    Fill Text    iframe >>> ${HOST_FIELD}    ${EMPTY}
    Wait For Elements State    iframe >>> text=/Address to use:/    detached

Check a bad host name in the Settings page
    [Tags]    ui
    [Teardown]    Close Browser
    ${before} =    Get configuration
    Open cluster-admin in a browser
    Set Viewport Size    375    812
    Open the configured Settings page
    Unlock the host name
    # Refused by the input schema of configure-module: no step runs, nothing is saved
    Fill Text    iframe >>> ${HOST_FIELD}    cloud
    Scroll the module page to    end
    Click    iframe >>> .save-bar >> button:has-text("Save")
    ${error} =    Set Variable    text="Must be a valid fully qualified domain name"
    Wait For Elements State    iframe >>> ${error}    visible    timeout=30s
    Get Element Count    iframe >>> text=/settings\\./    ==    0
    Wait Until Keyword Succeeds    10 seconds    1 second    Element should end above the Save bar    ${error}
    Element should end above the Save bar    ${HOST_FIELD}
    ${focused} =    Evaluate JavaScript    iframe >>> ${HOST_FIELD}    (e) => e.ownerDocument.activeElement === e
    Should Be True    ${focused}    the host field has no focus
    # A refused save keeps the field unlocked
    Wait For Elements State    iframe >>> ${HOST_FIELD}    enabled
    Wait For Elements State    iframe >>> text="1 device knows this server"    visible
    ${after} =    Get configuration
    Should Be Equal    ${after}    ${before}

Check the lock of the host name
    [Tags]    ui
    [Teardown]    Close Browser
    # The client of 30_sync is still known, though it is gone
    ${status} =    Get sync status
    Should Be Equal As Integers    ${status}[devices]    1
    ${before} =    Get configuration
    Open cluster-admin in a browser
    Open the configured Settings page
    Host name should be locked
    ${field} =    Get BoundingBox    iframe >>> ${HOST_FIELD}
    ${button} =    Get BoundingBox    iframe >>> ${UNLOCK_BUTTON}
    Should Be True    ${button}[x] >= ${field}[x] + ${field}[width]    field: ${field}, button: ${button}
    Should Be True    abs(${button}[y] + ${button}[height] - ${field}[y] - ${field}[height]) <= 1
    ...    field: ${field}, button: ${button}
    Unlock the host name
    Host field should have the focus
    Wait For Elements State    iframe >>> ${UNLOCK_BUTTON}    detached
    Wait For Elements State    iframe >>> text="1 device knows this server"    visible
    Wait For Elements State    iframe >>> text="If it uses the old address, it needs the new one."    visible
    Take Screenshot    filename=${SCREENSHOTS}/7._Settings_host_unlocked.png
    # Not saved: a reload locks the field again
    Fill Text    iframe >>> ${HOST_FIELD}    other.ns8-ci.test
    Reload
    # The button shows only once the configuration is loaded
    Wait For Elements State    iframe >>> ${UNLOCK_BUTTON}    visible    timeout=30s
    Get Property    iframe >>> ${HOST_FIELD}    value    ==    ${TEST_HOST}
    Host name should be locked
    ${after} =    Get configuration
    Should Be Equal    ${after}    ${before}
    # Phone: the button is under the field
    Set Viewport Size    375    812
    Wait Until Keyword Succeeds    10 seconds    1 second    Host name should be locked
    Wait Until Keyword Succeeds    10 seconds    1 second    Button should be under the field
    Press Keys    iframe >>> ${UNLOCK_BUTTON}    Enter
    Host field should have the focus

Check the loading of a locked host name
    [Tags]    ui
    [Teardown]    Close Browser
    Open cluster-admin in a browser
    Open the Settings page with the count held
    ${top} =    Top of the element under the host field
    Release the answer    get-sync-status    completed
    Host name should be locked
    States of the host field should be    skeleton    locked
    Element under the host field should be at    ${top}

Check a failed count of the devices
    [Tags]    ui
    [Teardown]    Close Browser
    Open cluster-admin in a browser
    Open the Settings page with the count held
    Release the answer    get-sync-status    aborted
    Host name should be locked
    States of the host field should be    skeleton    locked
    Unlock the host name
    Host field should have the focus

Check the lock of the host name when syncthing is stopped
    [Tags]    ui
    [Teardown]    Run Keywords    Start syncthing again    AND    Close Browser
    ${rc} =    Execute Command    runagent -m ${module_id} systemctl --user stop syncthing.service
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    Open cluster-admin in a browser
    Open the configured Settings page
    Host name should be locked
    Unlock the host name
    Wait For Elements State    iframe >>> text="Devices may know this server"    visible
    Wait For Elements State    iframe >>> text="Those that use the old address need the new one."    visible
    Get Element Count    iframe >>> text=/\\d+ devices? knows? this server/    ==    0

Check the Status page when syncthing is stopped
    [Tags]    ui
    [Teardown]    Run Keywords    Start syncthing again    AND    Close Browser
    ${rc} =    Execute Command    runagent -m ${module_id} systemctl --user stop syncthing.service
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    Open cluster-admin in a browser
    Open the module page    status    Status
    Wait For Elements State    iframe >>> text="Syncthing does not answer"    visible    timeout=30s
    # Services must not repeat the warning, nor look healthy
    Get Element Count    iframe >>> text="Syncthing does not answer"    ==    1
    Get Element Count    iframe >>> text="All services are running"    ==    0
    Take Screenshot    filename=${SCREENSHOTS}/5._Status_stopped.png

Check the host name without a known device
    # Keep this case last: the folder share of the device is lost with it
    [Tags]    ui
    [Teardown]    Run Keywords    Put the device back    ${known}[0]    AND    Close Browser
    ${status} =    Get sync status
    ${devices} =    Instance API    GET    /rest/config/devices
    ${known} =    Evaluate    [d['deviceID'] for d in $devices if d['deviceID'] != $status['device_id']]
    Length Should Be    ${known}    1
    Instance API    DELETE    /rest/config/devices/${known}[0]
    Open cluster-admin in a browser
    Open the Settings page with the count held
    ${top} =    Top of the element under the host field
    Release the answer    get-sync-status    completed
    Wait For Elements State    iframe >>> ${HOST_FIELD}    enabled
    States of the host field should be    skeleton    free
    Element under the host field should be at    ${top}
    Get Property    iframe >>> ${HOST_FIELD}    value    ==    ${TEST_HOST}
    Wait For Elements State    iframe >>> ${UNLOCK_BUTTON}    detached
    Get Element Count    iframe >>> ${HOST_WARNING}    ==    0
