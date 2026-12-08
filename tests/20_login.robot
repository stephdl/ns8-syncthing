*** Settings ***
Library    SSHLibrary
Resource    syncthing.resource

*** Test Cases ***
Check if the web interface needs a login
    ${code} =    Execute Command    ${CURL} -o /dev/null -w '\%{http_code}' https://${TEST_HOST}/rest/system/status
    Should Be Equal    ${code}    403

Check if HTTP goes to HTTPS
    ${code} =    Execute Command    curl -s --max-time 20 -o /dev/null -w '\%{http_code}' -H 'Host: ${TEST_HOST}' http://127.0.0.1/
    Should Match Regexp    ${code}    ^30[178]$

Check if the local admin logs in
    Login should give    admin    ${ADMIN_PASSWORD}    204

Check if a wrong password is refused
    Login should give    admin    Wrong,Pass1    403

Check if a domain user is refused in local mode
    Login should give    u1    ${password}    403

Check if a new admin password applies
    Configure local login    admin_password=Ns8,Sync-Test2
    Login should give    admin    Ns8,Sync-Test2    204
    Login should give    admin    ${ADMIN_PASSWORD}    403
    Configure local login

Switch to the domain login
    Configure domain login
    ${config} =    Get configuration
    Should Be Equal    ${config}[auth_mode]    ldap
    Should Be Equal    ${config}[allowed_group]    g1

Check if a group member logs in
    Wait Until Keyword Succeeds    30 seconds    3 seconds    Login should give    u1    ${password}    204

Check if a user outside the group is refused
    Login should give    u2    ${password}    403

Check if a wrong domain password is refused
    Login should give    u1    Wrong,Pass1    403

Check if the local admin is refused in domain mode
    Login should give    admin    ${ADMIN_PASSWORD}    403

Check if a directory outage keeps the login closed
    ${provider} =    Execute Command    redis-cli get node/1/default_instance/ldapproxy
    ${provider} =    Set Variable    ${provider.strip()}
    Execute Command    runagent -m ${provider} systemctl --user stop ldapproxy.service
    ${code} =    Login code    u1    ${password}
    ${status} =    Execute Command    ${CURL} -o /dev/null -w '\%{http_code}' https://${TEST_HOST}/rest/system/status
    Execute Command    runagent -m ${provider} systemctl --user start ldapproxy.service
    Should Be Equal    ${code}    403
    Should Be Equal    ${status}    403
    Wait Until Keyword Succeeds    30 seconds    3 seconds    Login should give    u1    ${password}    204

Switch back to the local login
    # The admin password was kept in domain mode
    Configure local login    admin_password=${EMPTY}
    Login should give    admin    ${ADMIN_PASSWORD}    204
    Login should give    u1    ${password}    403
