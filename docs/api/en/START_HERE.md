# Integration agent start here

1. Obtain the customer's installation origin, approved network route and a service key with the required project scope from the customer administrator. The administrator creates and controls this key. Keep it in a secret store.
2. Read [the API guide](PCB_KARTOTEKA_API_CLIENT_GUIDE_EN.md) and [the OpenAPI contract](../customer-openapi.json). The contract lists 30 read-only GET operations.
3. From docs/api, set PCB_KARTOTEKA_BASE_URL to the customer's origin and pass the key to PCB_KARTOTEKA_API_TOKEN. Run python pcb_client.py get /projects limit=1 offset=0. On POSIX use python3. Verify HTTP 200, JSON and api_version v1.
4. Iterate accessible projects with python pcb_client.py pages /projects. Store typed UUIDs with the installation identity. Read revisions and executions separately and preserve each composition occurrence and quantity.
5. Where Used returns direct parents. Follow parents to traverse further, with cycle and depth protection. Preserve unknown quantities and unspecified selections.
6. Treat empty or inaccessible results according to the guide. Pace requests, respect Retry-After and report sanitized failures to the administrator. Never place secrets in logs or source code.

Use validated HTTPS for network connections. The included [Python client](../pcb_client.py) also supports approved loopback HTTP. For a customer-approved HTTP-only internal network, use an appropriate client for that network.

For direct access on an authorized customer LAN, set `PCB_KARTOTEKA_BASE_URL` to the Compose server origin, for example `http://192.168.1.20:18003`. The curl example reads the header from standard input.

```sh
printf 'Authorization: Bearer %s\n' "$PCB_KARTOTEKA_API_TOKEN" |
  curl --fail --header @- --header 'Accept: application/json' \
    "${PCB_KARTOTEKA_BASE_URL}/api/integration/v1/projects?limit=1"
```
