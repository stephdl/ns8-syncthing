*** Settings ***
Library    SSHLibrary
Resource    syncthing.resource

*** Variables ***
${CLUSTER_USER}      admin
${CLUSTER_PASSWORD}  Nethesis,1234
${SCREENSHOTS}       ${OUTPUT DIR}/browser/screenshot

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
    Take Screenshot    filename=${SCREENSHOTS}/2._Settings.png
    # The domain login shows the domain and group fields
    Click    iframe >>> text="Members of a group of a user domain"
    Take Screenshot    filename=${SCREENSHOTS}/3._Settings_domain_login.png
    Open the module page    about    About
    Take Screenshot    filename=${SCREENSHOTS}/4._About.png
    Close Browser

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
