*** Settings ***
Library    SSHLibrary
Resource    api.resource

*** Variables ***
${TEST_HOST}         syncthing.ns8-ci.test
${ADMIN_PASSWORD}    Ns8,Sync-Test1

*** Test Cases ***
Check if syncthing is installed correctly
    ${output}  ${rc} =    Execute Command    add-module ${IMAGE_URL} 1
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    &{output} =    Evaluate    ${output}
    Set Suite Variable    ${module_id}    ${output.module_id}

Check if syncthing can be configured
    ${rc} =    Execute Command    api-cli run module/${module_id}/configure-module --data '{"host":"${TEST_HOST}","lets_encrypt":false,"auth_mode":"local","admin_password":"${ADMIN_PASSWORD}","user_domain":"","allowed_group":"","global_discovery":false,"relays":false,"backup_data":true}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

Check if syncthing works as expected
    ${rc} =    Execute Command    runagent -m ${module_id} systemctl --user is-active syncthing-app.service
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${code} =    Execute Command    curl -sk -o /dev/null -w "\%{http_code}" -H "Host: ${TEST_HOST}" https://127.0.0.1/rest/system/status
    Should Be Equal    ${code}    403
    ${code} =    Execute Command    curl -sk -o /dev/null -w "\%{http_code}" -H "Host: ${TEST_HOST}" -H "Content-Type: application/json" -d '{"username":"admin","password":"${ADMIN_PASSWORD}"}' https://127.0.0.1/rest/noauth/auth/password
    Should Be Equal    ${code}    204

Check if syncthing is removed correctly
    ${rc} =    Execute Command    remove-module --no-preserve ${module_id}
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
