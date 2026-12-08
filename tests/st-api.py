#!/usr/bin/env python3
# Call the REST API of the instance with its API key: run it with runagent -m <module>
import json
import sys
import syncthing_module as sm

method, path = sys.argv[1], sys.argv[2]
data = json.loads(sys.argv[3]) if len(sys.argv) > 3 else None
print(json.dumps(sm.request(method, path, data)))
