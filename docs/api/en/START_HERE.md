# PCB Kartoteka Integration API · Start here

Choose the API version that matches the service key issued by your installation administrator.

- **v2** supports permission discovery, field-level reads and authorized writes. Use the [v2 client guide](PCB_KARTOTEKA_API_CLIENT_GUIDE_EN.md), [OpenAPI contract](../customer-openapi-v2.json) and [Altium reference client](../altium_client.py). Run `python altium_client.py` with the supplied origin and key to discover capabilities.
- **v1** preserves the 30 read-only operations for legacy service keys. Follow the first-request example below to identify board revisions, read engineering compositions or trace where a component is used.

| Connection setting | Value |
|---|---|
| Base URL | Installation origin supplied by the owner. Use verified HTTPS by default. |
| API prefix and version | `/api/integration/v1`, version `v1` |
| Request headers | `Authorization: Bearer <API_KEY>` and `Accept: application/json` |

The owner supplies the API key separately and chooses its expiration. The machine API requires only the service key and the documented request headers.

For an isolated, trusted LAN approved by the installation owner, set `PCB_KARTOTEKA_BASE_URL=http://192.168.10.42:8080` to the actual gateway origin and set `PCB_KARTOTEKA_ALLOW_LAN_HTTP=1` for this Python process. The setting is off by default. It accepts literal RFC 1918 IPv4 or IPv6 ULA addresses. HTTP exposes the service key and engineering data in cleartext and provides no server authentication or protection against tampering. Use trusted HTTPS on public or untrusted networks. The reference client connects directly in LAN HTTP mode and rejects redirects.

## Make your first v1 request

Extract the ZIP. From the directory containing [pcb_client.py](../pcb_client.py), set the base URL for this process. Replace `kartoteka.example.invalid` in the examples with the owner-supplied origin. Use Python 3.10 or later. Your secret store can supply `PCB_KARTOTEKA_API_TOKEN` to the process. In an interactive terminal, leaving that variable unset makes the client prompt for the key with input hidden. Keep the key in the secret store.

**PowerShell**
```powershell
$env:PCB_KARTOTEKA_BASE_URL = 'https://kartoteka.example.invalid'
python pcb_client.py get /projects limit=1 offset=0
```

**POSIX shell**
```sh
export PCB_KARTOTEKA_BASE_URL='https://kartoteka.example.invalid'
python3 pcb_client.py get /projects limit=1 offset=0
```

The client sends `GET https://kartoteka.example.invalid/api/integration/v1/projects?limit=1&offset=0`. Expect HTTP 200 and a JSON object with `api_version: "v1"`, `items`, `total`, `limit` and `offset`. To discover **all** projects assigned to the key, run `python pcb_client.py pages /projects` (use `python3` on POSIX). Store each project's UUID from `id`; use `number` and `name` for display. An empty list can be valid.

A full-catalog key includes future projects. A selected-project key exposes only its assignments. Build your integration from the scope returned to your key.

Read the [complete guide](PCB_KARTOTEKA_API_CLIENT_GUIDE_EN.md) for all 30 operations, field meanings, pagination, limits, and worked composition examples. The [OpenAPI 3.1 file](../customer-openapi.json) describes the same customer routes for client generation.
