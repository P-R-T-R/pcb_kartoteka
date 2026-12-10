# PCB Kartoteka Integration API — Agent Reference

**Contract:** v1, OpenAPI 3.1.0; qualified for application contract 0.10.0. **Packaging revision:** 0.10.1.

This standalone file is the customer-facing reference for an integration agent. The customer supplies the installation base URL and a service key. Obtain both from the installation administrator. Use the full OpenAPI contract embedded below as the authority for paths, parameters, request authentication, status codes, field types, nullability, enums, and schemas. The API is read-only and exposes 30 GET operations.

## Connect safely

Set `BASE_URL` to the exact origin supplied by the administrator, without `/api/integration/v1`. Send `Authorization: Bearer <SERVICE_KEY>` and `Accept: application/json`. A browser login/JWT is not an integration key; no `Origin` header is required. Never print, log, commit, or place the key in command history. Do not follow redirects or forward credentials to another origin. Prefer HTTPS with certificate validation. HTTP is only for an explicitly approved private network or local tunnel.

Example (replace placeholders using a secret manager; do not paste a real key into source):

~~~sh
BASE_URL='https://kartoteka.example.invalid'
# Supply SERVICE_KEY from your secret manager without echoing it.
printf 'Authorization: Bearer %s\n' "${SERVICE_KEY}" |
  curl --disable --proto '=https' --silent --show-error --fail --max-time 20 \
    --header @- --header 'Accept: application/json' \
    "${BASE_URL}/api/integration/v1/projects?limit=1&offset=0"
~~~

A successful list is JSON with `api_version: "v1"`, `items`, `total`, `limit`, and `offset`. Use returned typed UUIDs for subsequent calls. Keep identifiers namespaced by installation.

## Key scope and visibility

An installation administrator creates, scopes, expires, and revokes service keys through the application's API integrations administration page. A key assigned to all projects includes future projects; a selected-project key is limited to those projects. Scope applies to both ends of composition and Where Used edges before returned counts/results are computed. An inaccessible or absent path-root object returns 404; list filters may instead yield an empty page. A `parent_id` or `registry_entry_id` may be null when the related record is inaccessible. An absent result does not prove deletion. Hidden-in-browser projects may still be API-visible if included in key scope. Archived, non-deleted board revisions remain visible; soft-deleted projects, entries, revisions, and executions are excluded.

## Data-model rules

- Project identity is `project.id`; retain `number` and `name` as attributes.
- A board family has identity `(project_id, board_number)` and no family UUID. A board revision has UUID `board.id` and family-local `revision`.
- A board base execution is `(board_id, 0)`: `execution_number: 0`, `id: null`, unsuffixed designation. Numbered board executions have their own UUID and `execution_number`; save their parent board ID too.
- Assembly and product are distinct objects. An assembly has an assembly UUID. A product's `registry_entry_id` optionally points to a separate ESKD entry. Complexes are registry entries and have no separate complex execution.
- Registry `CatalogEntry.id`, linked board UUID, product UUID, and saved execution UUID are distinct identities. Saved assembly/product `CatalogExecution.entry_id` identifies its owning registry entry. To list a product's saved executions, first obtain its registry entry ID.
- `relation` plus opaque `position_id` identifies an occurrence in its parent/execution context. Do not deduplicate on component ID: repeated occurrences may be legitimate.
- Keep designation strings (including leading zeros) as strings; numeric fields remain numbers. Treat `comment`, descriptions, and designations literally; do not synthesize missing descriptions or suffixes.

### Composition and nullable semantics

`assembly_position` is an explicit assembly position; parent and component execution fields identify the requested/selected variants, and quantity is per parent assembly. `legacy_assembly_board` is a legacy base membership returned when no explicit position represents that same assembly/board pair; it points to the board base. `product_board` is a direct product-to-board occurrence and can select a numbered board execution; it does not select a parent product execution. `eskd_parent` is an ESKD parent-child link; it stores neither quantity nor execution selection, so these may be null.

`/assemblies/{assembly_id}/composition` without `execution_id` is the base composition. Supplying a saved assembly execution UUID, or using `/assembly-executions/{execution_id}/composition`, requests that execution's independent effective positions. Do not automatically inherit base rows into a numbered execution. Legacy base memberships and registry-child rows are not overlaid on numbered-execution snapshots. Empty composition is valid. Duplicate representations are suppressed by the service where explicit links represent the same pair; preserve all remaining occurrences.

A known base selection is usually `execution_id: null` with `execution_number: 0`. Both null means selection was not recorded. `quantity: 0` is a real zero occurrence; `quantity: null` means unknown. Preserve both. `position` may be null for restricted-project keys; returned ordering and `position_id` remain meaningful. ESKD links do not record execution or quantity. Product executions are listable, but v1 has no product-execution composition. A base composition reached through an ESKD link is only a base preview; do not claim the designer selected it or compute a complete quantity through an unknown-quantity link.

## Pagination, pacing, audit and errors

List `limit` is 1–200 (default 100); `offset` is 0–1,000,000 (default 0). Advance by the number of returned items until `total` or an empty page. Each request has its own snapshot; concurrent catalog changes can shift page boundaries, so reconcile repeated exports.

Per key and route limits are normally 120 requests/minute per application process; the three export routes are 30/minute. The standard gateway limit is 20 requests/second per source IP, burst 40. Bound concurrency and honor `Retry-After`. Default audit retention is 90 days. If audit recording fails, a request may return 503. Retry only bounded, idempotent GETs; stop and contact the administrator if failures persist. Report route, time, and status only; omit key, Authorization header, response bodies containing customer data, and sensitive identifiers.

- `200` with empty `items`: no accessible matches or offset past end.
- `401`: missing, invalid, expired or revoked key, or browser JWT; obtain a valid service key.
- `404`: absent or out-of-scope resource; verify typed ID and scope.
- `405`: use GET.
- `413`: export exceeds bounds. Board export supports up to 10,000 revisions and 20,000 combined revision/execution rows. Catalog project export supports 10,000 combined entries, products and saved executions. Use paginated resources.
- `422`: invalid UUID, enum, range, or filter; correct input.
- `429`: reduce pace and honor `Retry-After` when supplied.
- `500`, `502`, `503`, `504`: bounded retry, then stop and contact administrator.

## Executable Python example

The example below uses only Python 3.10+ standard-library modules. It reads a credential from an environment variable, validates the HTTPS origin, refuses redirects, paginates safely, and shows a typed traversal from an assembly UUID to its composition and then to direct Where Used parents. The visited set prevents cycles during recursive parent traversal. Replace only the placeholders with IDs returned by this installation. The local fixture mode makes no network requests and uses no key.

~~~python
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
import uuid

BASE_URL = os.environ.get("PCB_KARTOTEKA_BASE_URL", "https://kartoteka.example.invalid").rstrip("/")
TOKEN = os.environ.get("PCB_KARTOTEKA_API_TOKEN", "")
PREFIX = "/api/integration/v1"

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def validate_config():
    parsed = urllib.parse.urlsplit(BASE_URL)
    if (parsed.scheme != "https" or not parsed.hostname or parsed.username or parsed.password
            or parsed.path not in ("", "/") or parsed.query or parsed.fragment):
        raise ValueError("Set PCB_KARTOTEKA_BASE_URL to an HTTPS origin")
    if not re.fullmatch(r"[A-Za-z0-9._~+/-]+=*", TOKEN):
        raise ValueError("Set PCB_KARTOTEKA_API_TOKEN from a secret store")


def get_json(path, **params):
    if not path.startswith("/") or ".." in path.split("/"):
        raise ValueError("Use a relative API resource path")
    query = urllib.parse.urlencode(params)
    url = BASE_URL + PREFIX + path + ("?" + query if query else "")
    request = urllib.request.Request(url, headers={
        "Authorization": "Bearer " + TOKEN,
        "Accept": "application/json",
    })
    opener = urllib.request.build_opener(NoRedirect())
    with opener.open(request, timeout=15) as response:
        if response.status != 200 or response.headers.get_content_type() != "application/json":
            raise RuntimeError("Expected HTTP 200 application/json")
        value = json.load(response)
    if not isinstance(value, dict):
        raise RuntimeError("Expected a JSON object")
    return value


def rows(path, **filters):
    offset = 0
    while True:
        page = get_json(path, **filters, limit=100, offset=offset)
        if page.get("api_version") != "v1" or not isinstance(page.get("items"), list):
            raise RuntimeError("Unexpected list response")
        items = page["items"]
        yield from items
        if not items or offset + len(items) >= page["total"]:
            break
        offset += len(items)


def require_uuid(value):
    return str(uuid.UUID(value))


def walk_where_used(object_type, object_id, visited=None, depth=0, max_depth=20):
    """Yield direct relationships recursively; visited prevents cycles."""
    if visited is None:
        visited = set()
    object_id = require_uuid(object_id)
    key = (object_type, object_id)
    if key in visited or depth >= max_depth:
        return
    visited.add(key)
    for edge in rows("/where-used/" + urllib.parse.quote(object_type, safe="")
                      + "/" + object_id):
        yield edge
        parent = edge.get("parent") or {}
        parent_type, parent_id = parent.get("object_type"), parent.get("id")
        if parent_type and parent_id:
            yield from walk_where_used(parent_type, parent_id, visited, depth + 1, max_depth)


def fixture_smoke():
    """Offline behavior check: two-page list and cycle-safe traversal."""
    fixture = {
        "/projects?limit=100&offset=0": {"api_version":"v1","items":[{"id":"p1"}],"total":2},
        "/projects?limit=100&offset=1": {"api_version":"v1","items":[{"id":"p2"}],"total":2},
        "/where-used/board/11111111-1111-4111-8111-111111111111?limit=100&offset=0": {
            "api_version":"v1","items":[{"parent":{"object_type":"assembly","id":"22222222-2222-4222-8222-222222222222"}}],"total":1},
        "/where-used/assembly/22222222-2222-4222-8222-222222222222?limit=100&offset=0": {
            "api_version":"v1","items":[{"parent":{"object_type":"board","id":"11111111-1111-4111-8111-111111111111"}}],"total":1},
    }
    def fake_get(path, **params):
        key = path + "?" + urllib.parse.urlencode(params)
        return fixture[key]
    global get_json
    real_get = get_json
    get_json = fake_get
    try:
        assert [x["id"] for x in rows("/projects")] == ["p1", "p2"]
        visited_edges = list(walk_where_used("board", "11111111-1111-4111-8111-111111111111"))
        assert len(visited_edges) == 2  # cycle terminates at the already visited board
    finally:
        get_json = real_get
    print("fixture smoke PASS")


if __name__ == "__main__":
    if "--fixture" in sys.argv:
        fixture_smoke()
    else:
        validate_config()
        # Example traversal: choose an assembly UUID returned by /assemblies.
        assembly_id = require_uuid("00000000-0000-4000-8000-000000000001")
        composition = list(rows("/assemblies/" + assembly_id + "/composition"))
        print("composition positions:", len(composition))
        # Example direct-and-transitive Where Used traversal for a board UUID
        # returned by a visible board list. Preserve each occurrence in results.
        board_id = require_uuid("00000000-0000-4000-8000-000000000002")
        for relationship in walk_where_used("board", board_id):
            print(relationship.get("relation"), relationship.get("position_id"))
~~~

Run the isolated example check with `python api_agent_example.py --fixture`; it requires no credentials or network. For live use, save this fenced block as a `.py` file, provide the base URL and key through the environment/secret manager, and replace example UUID placeholders with returned IDs. Restrict HTTP use to an administrator-approved private network and an HTTP client appropriate to that network.

### Ordering

Composition rows are returned in service order. `position` is the stored ordering value when available; with a project-restricted key it is always null. Returned sequence order and opaque `position_id` remain meaningful. Preserve response order and every returned occurrence; do not sort by nullable `position` or deduplicate by component ID. For ordinary project lists and detail collections, use the order returned unless the contract defines a specific order; the OpenAPI schemas do not promise a client-side sort key. Pagination uses offsets and independent request snapshots, so concurrent changes can shift page boundaries.

## Integration recipes

1. Enumerate `/projects`; retain IDs and scope context.
2. For each desired project, read its detail and `/projects/{project_id}/boards`; use `/board-families` and family revision endpoints to group revisions.
3. Read board executions separately. Preserve base `(board_id, 0)` and numbered execution UUIDs.
4. Enumerate assemblies, products, complexes and ESKD entries/designations. Follow explicit typed links; never infer identity from display labels.
5. Retrieve composition for the relevant parent and execution. Preserve each occurrence, relation, position ID, quantity and nullable execution selection.
6. Use Where Used for direct incoming relationships. Follow parent IDs for transitive exploration with cycle and depth protection.
7. Use project/object export only within documented limits; otherwise paginate.
8. Reconcile repeat reads if the catalog may have changed during pagination/export.


## Direct operation index (30 GETs)

| Resource path (after `/api/integration/v1`) | Purpose |
|---|---|
| `/projects`, `/projects/{project_id}` | List projects; project detail |
| `/boards`, `/boards/{board_id}`, `/projects/{project_id}/boards` | Board search/list, board detail, project board list |
| `/projects/{project_id}/export` | Bounded project board export |
| `/projects/{project_id}/board-families`, `/projects/{project_id}/board-families/{board_number}` | Family list and family revisions |
| `/boards/{board_id}/executions` | Base and numbered board variants |
| `/assemblies`, `/assemblies/{object_id}` | Assembly list and detail |
| `/products`, `/products/{object_id}` | Product list and detail |
| `/complexes`, `/complexes/{object_id}` | Complex list and detail |
| `/eskd/entries`, `/eskd/entries/{object_id}` | ESKD registry entry list/detail |
| `/eskd/designations`, `/eskd/designations/{designation_id}` | Designation list/detail |
| `/assembly-executions`, `/assembly-executions/{execution_id}` | Assembly execution list/detail |
| `/product-executions`, `/product-executions/{execution_id}` | Product execution list/detail |
| `/catalog/projects/{project_id}/export` | Bounded combined project catalog export |
| `/catalog/objects/{kind}/{object_id}/export` | Bounded object catalog export |
| `/assemblies/{assembly_id}/composition` | Base or selected assembly composition |
| `/assembly-executions/{execution_id}/composition` | Assembly execution composition |
| `/products/{product_id}/composition` | Product composition |
| `/complexes/{complex_id}/composition` | Complex composition |
| `/where-used/{object_type}/{object_id}` | Direct incoming relationships |

All endpoints above are GET. The embedded contract specifies each operation's exact optional filters and response type.
## Full machine-readable contract

The embedded JSON below is the qualified customer OpenAPI contract. Its paths enumerate all 30 GETs; `components.schemas` contains the complete response models, fields, required properties, nullability and enums. It defines no write operation.

~~~json
{
  "openapi": "3.1.0",
  "info": {
    "title": "PCB Kartoteka Integration API",
    "version": "v1",
    "description": "Service access to the current engineering catalog. The base URL is provided by the owner."
  },
  "paths": {
    "/api/integration/v1/projects": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "List Projects",
        "operationId": "list_projects_api_integration_v1_projects_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationProjectListResponse"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/projects/{project_id}": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "Get Project",
        "operationId": "get_project_api_integration_v1_projects__project_id__get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Project Id"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationProjectResponse"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/boards": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "List Boards",
        "operationId": "list_boards_api_integration_v1_boards_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "format": "uuid"
                },
                {
                  "type": "null"
                }
              ],
              "title": "Project Id"
            }
          },
          {
            "name": "q",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "maxLength": 200
                },
                {
                  "type": "null"
                }
              ],
              "title": "Q"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationBoardListResponse"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/boards/{board_id}": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "Get Board",
        "operationId": "get_board_api_integration_v1_boards__board_id__get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "board_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Board Id"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationBoardResponse"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/projects/{project_id}/boards": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "List Project Boards",
        "operationId": "list_project_boards_api_integration_v1_projects__project_id__boards_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Project Id"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationBoardListResponse"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/projects/{project_id}/export": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "Export Project",
        "operationId": "export_project_api_integration_v1_projects__project_id__export_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Project Id"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationProjectExportResponse"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "404": {
            "description": "Project unavailable"
          },
          "413": {
            "description": "Use paginated catalog resources"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/projects/{project_id}/board-families": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "List Board Families",
        "description": "Group live revisions by their project-local board number.",
        "operationId": "list_board_families_api_integration_v1_projects__project_id__board_families_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Project Id"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationBoardFamilies"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/projects/{project_id}/board-families/{board_number}": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "List Family Revisions",
        "description": "Return revisions of one project-local board family, ordered by revision.",
        "operationId": "list_family_revisions_api_integration_v1_projects__project_id__board_families__board_number__get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Project Id"
            }
          },
          {
            "name": "board_number",
            "in": "path",
            "required": true,
            "schema": {
              "type": "integer",
              "title": "Board Number"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationBoardListResponse"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/boards/{board_id}/executions": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "List Board Executions",
        "description": "Base execution first, followed by the active numbered variants of this revision.",
        "operationId": "list_board_executions_api_integration_v1_boards__board_id__executions_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "board_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Board Id"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationBoardVariants"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/assemblies": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "List Assemblies",
        "operationId": "list_assemblies_api_integration_v1_assemblies_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "format": "uuid"
                },
                {
                  "type": "null"
                }
              ],
              "title": "Project Id"
            }
          },
          {
            "name": "q",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "maxLength": 200
                },
                {
                  "type": "null"
                }
              ],
              "title": "Q"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogPage_CatalogEntry_"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/assemblies/{object_id}": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "Get Assemblies",
        "operationId": "get_assemblies_api_integration_v1_assemblies__object_id__get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Object Id"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogEntry"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/products": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "List Products",
        "operationId": "list_products_api_integration_v1_products_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "format": "uuid"
                },
                {
                  "type": "null"
                }
              ],
              "title": "Project Id"
            }
          },
          {
            "name": "q",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "maxLength": 200
                },
                {
                  "type": "null"
                }
              ],
              "title": "Q"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogPage_CatalogProduct_"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/products/{object_id}": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "Get Products",
        "operationId": "get_products_api_integration_v1_products__object_id__get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Object Id"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogProduct"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/complexes": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "List Complexes",
        "operationId": "list_complexes_api_integration_v1_complexes_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "format": "uuid"
                },
                {
                  "type": "null"
                }
              ],
              "title": "Project Id"
            }
          },
          {
            "name": "q",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "maxLength": 200
                },
                {
                  "type": "null"
                }
              ],
              "title": "Q"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogPage_CatalogEntry_"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/complexes/{object_id}": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "Get Complexes",
        "operationId": "get_complexes_api_integration_v1_complexes__object_id__get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Object Id"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogEntry"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/eskd/entries": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "List Eskd Entries",
        "operationId": "list_eskd_entries_api_integration_v1_eskd_entries_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "format": "uuid"
                },
                {
                  "type": "null"
                }
              ],
              "title": "Project Id"
            }
          },
          {
            "name": "q",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "maxLength": 200
                },
                {
                  "type": "null"
                }
              ],
              "title": "Q"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogPage_CatalogEntry_"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/eskd/entries/{object_id}": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "Get Eskd Entries",
        "operationId": "get_eskd_entries_api_integration_v1_eskd_entries__object_id__get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Object Id"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogEntry"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/eskd/designations": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "List Designations",
        "operationId": "list_designations_api_integration_v1_eskd_designations_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "format": "uuid"
                },
                {
                  "type": "null"
                }
              ],
              "title": "Project Id"
            }
          },
          {
            "name": "q",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "maxLength": 200
                },
                {
                  "type": "null"
                }
              ],
              "title": "Q"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogPage_CatalogDesignation_"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/eskd/designations/{designation_id}": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "Get Designation",
        "operationId": "get_designation_api_integration_v1_eskd_designations__designation_id__get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "designation_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Designation Id"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogDesignation"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/assembly-executions": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "List Assembly Executions",
        "operationId": "list_assembly_executions_api_integration_v1_assembly_executions_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "format": "uuid"
                },
                {
                  "type": "null"
                }
              ],
              "title": "Project Id"
            }
          },
          {
            "name": "entry_id",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "format": "uuid"
                },
                {
                  "type": "null"
                }
              ],
              "title": "Entry Id"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogPage_CatalogExecution_"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/assembly-executions/{execution_id}": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "Get Assembly Executions",
        "operationId": "get_assembly_executions_api_integration_v1_assembly_executions__execution_id__get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "execution_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Execution Id"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogExecution"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/product-executions": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "List Product Executions",
        "operationId": "list_product_executions_api_integration_v1_product_executions_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "format": "uuid"
                },
                {
                  "type": "null"
                }
              ],
              "title": "Project Id"
            }
          },
          {
            "name": "entry_id",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "format": "uuid"
                },
                {
                  "type": "null"
                }
              ],
              "title": "Entry Id"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogPage_CatalogExecution_"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/product-executions/{execution_id}": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "Get Product Executions",
        "operationId": "get_product_executions_api_integration_v1_product_executions__execution_id__get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "execution_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Execution Id"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogExecution"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/catalog/projects/{project_id}/export": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "Project Catalog Index",
        "description": "Return bounded project records, with links to board exports and direct relationships.",
        "operationId": "project_catalog_index_api_integration_v1_catalog_projects__project_id__export_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "project_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Project Id"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogProjectExport"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "404": {
            "description": "Project unavailable"
          },
          "413": {
            "description": "Use paginated catalog resources"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/catalog/objects/{kind}/{object_id}/export": {
      "get": {
        "tags": [
          "Read-only engineering catalog"
        ],
        "summary": "Object Catalog Index",
        "description": "Return an object card with links to its independently paginated relationships.",
        "operationId": "object_catalog_index_api_integration_v1_catalog_objects__kind___object_id__export_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "kind",
            "in": "path",
            "required": true,
            "schema": {
              "enum": [
                "assembly",
                "product",
                "complex"
              ],
              "type": "string",
              "title": "Kind"
            }
          },
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Object Id"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/CatalogObjectExport"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/assemblies/{assembly_id}/composition": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "Read an assembly's base composition or a selected execution snapshot",
        "operationId": "assembly_composition_api_integration_v1_assemblies__assembly_id__composition_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "assembly_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Assembly Id"
            }
          },
          {
            "name": "execution_id",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "string",
                  "format": "uuid"
                },
                {
                  "type": "null"
                }
              ],
              "title": "Execution Id"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationRelationshipPage"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/assembly-executions/{execution_id}/composition": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "Read the effective composition of a numbered assembly execution",
        "operationId": "assembly_execution_composition_api_integration_v1_assembly_executions__execution_id__composition_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "execution_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Execution Id"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationRelationshipPage"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/products/{product_id}/composition": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "Read a product's direct registered children and stored board relationships",
        "operationId": "product_composition_api_integration_v1_products__product_id__composition_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "product_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Product Id"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationRelationshipPage"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/complexes/{complex_id}/composition": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "Read a complex's direct registered children",
        "operationId": "complex_composition_api_integration_v1_complexes__complex_id__composition_get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "complex_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Complex Id"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationRelationshipPage"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v1/where-used/{object_type}/{object_id}": {
      "get": {
        "tags": [
          "Read-only integration API"
        ],
        "summary": "Read an engineering object's direct uses",
        "operationId": "where_used_api_integration_v1_where_used__object_type___object_id__get",
        "security": [
          {
            "IntegrationServiceBearer": []
          }
        ],
        "parameters": [
          {
            "name": "object_type",
            "in": "path",
            "required": true,
            "schema": {
              "enum": [
                "board",
                "board-revision",
                "board-execution",
                "assembly",
                "assembly-execution",
                "product",
                "complex",
                "detail",
                "eskd-entry"
              ],
              "type": "string",
              "title": "Object Type"
            }
          },
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid",
              "title": "Object Id"
            }
          },
          {
            "name": "execution_number",
            "in": "query",
            "required": false,
            "schema": {
              "anyOf": [
                {
                  "type": "integer",
                  "maximum": 99,
                  "minimum": 0
                },
                {
                  "type": "null"
                }
              ],
              "title": "Execution Number"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 200,
              "minimum": 1,
              "default": 100,
              "title": "Limit"
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "maximum": 1000000,
              "minimum": 0,
              "default": 0,
              "title": "Offset"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Successful Response",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/IntegrationRelationshipPage"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential"
          },
          "429": {
            "description": "Rate limit exceeded"
          },
          "422": {
            "description": "Validation Error",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/HTTPValidationError"
                }
              }
            }
          }
        }
      }
    }
  },
  "components": {
    "schemas": {
      "BoardStatus": {
        "type": "string",
        "enum": [
          "development",
          "ordered",
          "received",
          "production",
          "archive"
        ],
        "title": "BoardStatus",
        "description": "Board status enum."
      },
      "CatalogDesignation": {
        "properties": {
          "id": {
            "type": "string",
            "format": "uuid",
            "title": "Id"
          },
          "entry_id": {
            "type": "string",
            "format": "uuid",
            "title": "Entry Id"
          },
          "kind": {
            "type": "string",
            "title": "Kind"
          },
          "code": {
            "type": "string",
            "title": "Code"
          },
          "serial_number": {
            "type": "integer",
            "title": "Serial Number"
          },
          "designation": {
            "type": "string",
            "title": "Designation"
          }
        },
        "type": "object",
        "required": [
          "id",
          "entry_id",
          "kind",
          "code",
          "serial_number",
          "designation"
        ],
        "title": "CatalogDesignation"
      },
      "CatalogEntry": {
        "properties": {
          "id": {
            "type": "string",
            "format": "uuid",
            "title": "Id"
          },
          "entity_type": {
            "type": "string",
            "title": "Entity Type"
          },
          "numbering": {
            "type": "string",
            "enum": [
              "eskd",
              "sketch"
            ],
            "title": "Numbering"
          },
          "project_id": {
            "type": "string",
            "format": "uuid",
            "title": "Project Id"
          },
          "name": {
            "type": "string",
            "title": "Name"
          },
          "internal_designation": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Internal Designation"
          },
          "sketch_designation": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Sketch Designation"
          },
          "comment": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Comment"
          },
          "issued_on": {
            "anyOf": [
              {
                "type": "string",
                "format": "date"
              },
              {
                "type": "null"
              }
            ],
            "title": "Issued On"
          },
          "parent_id": {
            "anyOf": [
              {
                "type": "string",
                "format": "uuid"
              },
              {
                "type": "null"
              }
            ],
            "title": "Parent Id"
          },
          "product_id": {
            "anyOf": [
              {
                "type": "string",
                "format": "uuid"
              },
              {
                "type": "null"
              }
            ],
            "title": "Product Id"
          },
          "board_id": {
            "anyOf": [
              {
                "type": "string",
                "format": "uuid"
              },
              {
                "type": "null"
              }
            ],
            "title": "Board Id"
          },
          "designations": {
            "items": {
              "$ref": "#/components/schemas/CatalogDesignation"
            },
            "type": "array",
            "title": "Designations"
          },
          "created_at": {
            "type": "string",
            "format": "date-time",
            "title": "Created At"
          },
          "updated_at": {
            "type": "string",
            "format": "date-time",
            "title": "Updated At"
          }
        },
        "type": "object",
        "required": [
          "id",
          "entity_type",
          "numbering",
          "project_id",
          "name",
          "internal_designation",
          "sketch_designation",
          "comment",
          "issued_on",
          "parent_id",
          "product_id",
          "board_id",
          "designations",
          "created_at",
          "updated_at"
        ],
        "title": "CatalogEntry"
      },
      "CatalogExecution": {
        "properties": {
          "id": {
            "type": "string",
            "format": "uuid",
            "title": "Id"
          },
          "entry_id": {
            "type": "string",
            "format": "uuid",
            "title": "Entry Id"
          },
          "execution_number": {
            "type": "integer",
            "title": "Execution Number"
          },
          "name": {
            "type": "string",
            "title": "Name"
          },
          "comment": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Comment"
          },
          "issued_on": {
            "anyOf": [
              {
                "type": "string",
                "format": "date"
              },
              {
                "type": "null"
              }
            ],
            "title": "Issued On"
          },
          "designation": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Designation"
          }
        },
        "type": "object",
        "required": [
          "id",
          "entry_id",
          "execution_number",
          "name",
          "comment",
          "issued_on",
          "designation"
        ],
        "title": "CatalogExecution"
      },
      "CatalogObjectExport": {
        "properties": {
          "api_version": {
            "type": "string",
            "title": "Api Version",
            "default": "v1"
          },
          "kind": {
            "type": "string",
            "title": "Kind"
          },
          "id": {
            "type": "string",
            "format": "uuid",
            "title": "Id"
          },
          "object": {
            "anyOf": [
              {
                "$ref": "#/components/schemas/CatalogEntry"
              },
              {
                "$ref": "#/components/schemas/CatalogProduct"
              }
            ],
            "title": "Object"
          },
          "links": {
            "additionalProperties": {
              "type": "string"
            },
            "type": "object",
            "title": "Links"
          }
        },
        "type": "object",
        "required": [
          "kind",
          "id",
          "object",
          "links"
        ],
        "title": "CatalogObjectExport"
      },
      "CatalogPage_CatalogDesignation_": {
        "properties": {
          "api_version": {
            "type": "string",
            "title": "Api Version",
            "default": "v1"
          },
          "items": {
            "items": {
              "$ref": "#/components/schemas/CatalogDesignation"
            },
            "type": "array",
            "title": "Items"
          },
          "total": {
            "type": "integer",
            "title": "Total"
          },
          "limit": {
            "type": "integer",
            "title": "Limit"
          },
          "offset": {
            "type": "integer",
            "title": "Offset"
          }
        },
        "type": "object",
        "required": [
          "items",
          "total",
          "limit",
          "offset"
        ],
        "title": "CatalogPage[CatalogDesignation]"
      },
      "CatalogPage_CatalogEntry_": {
        "properties": {
          "api_version": {
            "type": "string",
            "title": "Api Version",
            "default": "v1"
          },
          "items": {
            "items": {
              "$ref": "#/components/schemas/CatalogEntry"
            },
            "type": "array",
            "title": "Items"
          },
          "total": {
            "type": "integer",
            "title": "Total"
          },
          "limit": {
            "type": "integer",
            "title": "Limit"
          },
          "offset": {
            "type": "integer",
            "title": "Offset"
          }
        },
        "type": "object",
        "required": [
          "items",
          "total",
          "limit",
          "offset"
        ],
        "title": "CatalogPage[CatalogEntry]"
      },
      "CatalogPage_CatalogExecution_": {
        "properties": {
          "api_version": {
            "type": "string",
            "title": "Api Version",
            "default": "v1"
          },
          "items": {
            "items": {
              "$ref": "#/components/schemas/CatalogExecution"
            },
            "type": "array",
            "title": "Items"
          },
          "total": {
            "type": "integer",
            "title": "Total"
          },
          "limit": {
            "type": "integer",
            "title": "Limit"
          },
          "offset": {
            "type": "integer",
            "title": "Offset"
          }
        },
        "type": "object",
        "required": [
          "items",
          "total",
          "limit",
          "offset"
        ],
        "title": "CatalogPage[CatalogExecution]"
      },
      "CatalogPage_CatalogProduct_": {
        "properties": {
          "api_version": {
            "type": "string",
            "title": "Api Version",
            "default": "v1"
          },
          "items": {
            "items": {
              "$ref": "#/components/schemas/CatalogProduct"
            },
            "type": "array",
            "title": "Items"
          },
          "total": {
            "type": "integer",
            "title": "Total"
          },
          "limit": {
            "type": "integer",
            "title": "Limit"
          },
          "offset": {
            "type": "integer",
            "title": "Offset"
          }
        },
        "type": "object",
        "required": [
          "items",
          "total",
          "limit",
          "offset"
        ],
        "title": "CatalogPage[CatalogProduct]"
      },
      "CatalogProduct": {
        "properties": {
          "id": {
            "type": "string",
            "format": "uuid",
            "title": "Id"
          },
          "project_id": {
            "type": "string",
            "format": "uuid",
            "title": "Project Id"
          },
          "decimal_number": {
            "type": "string",
            "title": "Decimal Number"
          },
          "name": {
            "type": "string",
            "title": "Name"
          },
          "registry_entry_id": {
            "anyOf": [
              {
                "type": "string",
                "format": "uuid"
              },
              {
                "type": "null"
              }
            ],
            "title": "Registry Entry Id"
          },
          "created_at": {
            "type": "string",
            "format": "date-time",
            "title": "Created At"
          },
          "updated_at": {
            "type": "string",
            "format": "date-time",
            "title": "Updated At"
          }
        },
        "type": "object",
        "required": [
          "id",
          "project_id",
          "decimal_number",
          "name",
          "registry_entry_id",
          "created_at",
          "updated_at"
        ],
        "title": "CatalogProduct"
      },
      "CatalogProjectExport": {
        "properties": {
          "api_version": {
            "type": "string",
            "title": "Api Version",
            "default": "v1"
          },
          "project_id": {
            "type": "string",
            "format": "uuid",
            "title": "Project Id"
          },
          "entries": {
            "items": {
              "$ref": "#/components/schemas/CatalogEntry"
            },
            "type": "array",
            "title": "Entries"
          },
          "products": {
            "items": {
              "$ref": "#/components/schemas/CatalogProduct"
            },
            "type": "array",
            "title": "Products"
          },
          "executions": {
            "items": {
              "$ref": "#/components/schemas/CatalogExecution"
            },
            "type": "array",
            "title": "Executions"
          },
          "links": {
            "additionalProperties": {
              "type": "string"
            },
            "type": "object",
            "title": "Links"
          }
        },
        "type": "object",
        "required": [
          "project_id",
          "entries",
          "products",
          "executions",
          "links"
        ],
        "title": "CatalogProjectExport"
      },
      "HTTPValidationError": {
        "properties": {
          "detail": {
            "items": {
              "$ref": "#/components/schemas/ValidationError"
            },
            "type": "array",
            "title": "Detail"
          }
        },
        "type": "object",
        "title": "HTTPValidationError"
      },
      "IntegrationBoardFamilies": {
        "properties": {
          "api_version": {
            "type": "string",
            "title": "Api Version",
            "default": "v1"
          },
          "items": {
            "items": {
              "$ref": "#/components/schemas/IntegrationBoardFamily"
            },
            "type": "array",
            "title": "Items"
          },
          "total": {
            "type": "integer",
            "title": "Total"
          },
          "limit": {
            "type": "integer",
            "title": "Limit"
          },
          "offset": {
            "type": "integer",
            "title": "Offset"
          }
        },
        "type": "object",
        "required": [
          "items",
          "total",
          "limit",
          "offset"
        ],
        "title": "IntegrationBoardFamilies"
      },
      "IntegrationBoardFamily": {
        "properties": {
          "project_id": {
            "type": "string",
            "format": "uuid",
            "title": "Project Id"
          },
          "board_number": {
            "type": "integer",
            "title": "Board Number"
          },
          "revisions_count": {
            "type": "integer",
            "title": "Revisions Count"
          }
        },
        "type": "object",
        "required": [
          "project_id",
          "board_number",
          "revisions_count"
        ],
        "title": "IntegrationBoardFamily"
      },
      "IntegrationBoardListResponse": {
        "properties": {
          "api_version": {
            "type": "string",
            "title": "Api Version",
            "default": "v1"
          },
          "items": {
            "items": {
              "$ref": "#/components/schemas/IntegrationBoardResponse"
            },
            "type": "array",
            "title": "Items"
          },
          "total": {
            "type": "integer",
            "title": "Total"
          },
          "limit": {
            "type": "integer",
            "title": "Limit"
          },
          "offset": {
            "type": "integer",
            "title": "Offset"
          }
        },
        "type": "object",
        "required": [
          "items",
          "total",
          "limit",
          "offset"
        ],
        "title": "IntegrationBoardListResponse"
      },
      "IntegrationBoardResponse": {
        "properties": {
          "id": {
            "type": "string",
            "format": "uuid",
            "title": "Id"
          },
          "project_id": {
            "type": "string",
            "format": "uuid",
            "title": "Project Id"
          },
          "project_number": {
            "type": "integer",
            "title": "Project Number"
          },
          "project_name": {
            "type": "string",
            "title": "Project Name"
          },
          "board_number": {
            "type": "integer",
            "title": "Board Number"
          },
          "name": {
            "type": "string",
            "title": "Name"
          },
          "revision": {
            "type": "integer",
            "title": "Revision"
          },
          "assembly_designation": {
            "type": "string",
            "title": "Assembly Designation"
          },
          "pcb_designation": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Pcb Designation"
          },
          "legacy_designation": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Legacy Designation"
          },
          "textolite_name": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Textolite Name"
          },
          "altium_project_name": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Altium Project Name"
          },
          "altium_link": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Altium Link"
          },
          "release_revision": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Release Revision"
          },
          "revision_name": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Revision Name"
          },
          "initial_execution_description": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Initial Execution Description"
          },
          "status": {
            "$ref": "#/components/schemas/BoardStatus"
          },
          "quantity_stock": {
            "type": "integer",
            "title": "Quantity Stock"
          },
          "quantity_ordered": {
            "type": "integer",
            "title": "Quantity Ordered"
          },
          "quantity_production": {
            "type": "integer",
            "title": "Quantity Production"
          },
          "comment": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Comment"
          },
          "executions": {
            "items": {
              "$ref": "#/components/schemas/IntegrationExecutionResponse"
            },
            "type": "array",
            "title": "Executions"
          },
          "created_at": {
            "type": "string",
            "format": "date-time",
            "title": "Created At"
          },
          "updated_at": {
            "type": "string",
            "format": "date-time",
            "title": "Updated At"
          }
        },
        "type": "object",
        "required": [
          "id",
          "project_id",
          "project_number",
          "project_name",
          "board_number",
          "name",
          "revision",
          "assembly_designation",
          "pcb_designation",
          "legacy_designation",
          "textolite_name",
          "altium_project_name",
          "altium_link",
          "release_revision",
          "revision_name",
          "initial_execution_description",
          "status",
          "quantity_stock",
          "quantity_ordered",
          "quantity_production",
          "comment",
          "executions",
          "created_at",
          "updated_at"
        ],
        "title": "IntegrationBoardResponse"
      },
      "IntegrationBoardVariant": {
        "properties": {
          "id": {
            "anyOf": [
              {
                "type": "string",
                "format": "uuid"
              },
              {
                "type": "null"
              }
            ],
            "title": "Id",
            "description": "Numbered execution UUID. The base belongs to board_id."
          },
          "board_id": {
            "type": "string",
            "format": "uuid",
            "title": "Board Id"
          },
          "execution_number": {
            "type": "integer",
            "title": "Execution Number",
            "description": "Zero denotes the base and adds no suffix."
          },
          "designation": {
            "type": "string",
            "title": "Designation"
          },
          "description": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Description",
            "description": "Explicit execution description. Null when absent."
          }
        },
        "type": "object",
        "required": [
          "id",
          "board_id",
          "execution_number",
          "designation",
          "description"
        ],
        "title": "IntegrationBoardVariant"
      },
      "IntegrationBoardVariants": {
        "properties": {
          "api_version": {
            "type": "string",
            "title": "Api Version",
            "default": "v1"
          },
          "items": {
            "items": {
              "$ref": "#/components/schemas/IntegrationBoardVariant"
            },
            "type": "array",
            "title": "Items"
          },
          "total": {
            "type": "integer",
            "title": "Total"
          },
          "limit": {
            "type": "integer",
            "title": "Limit"
          },
          "offset": {
            "type": "integer",
            "title": "Offset"
          }
        },
        "type": "object",
        "required": [
          "items",
          "total",
          "limit",
          "offset"
        ],
        "title": "IntegrationBoardVariants"
      },
      "IntegrationExecutionResponse": {
        "properties": {
          "id": {
            "type": "string",
            "format": "uuid",
            "title": "Id"
          },
          "execution_number": {
            "type": "integer",
            "title": "Execution Number"
          },
          "designation": {
            "type": "string",
            "title": "Designation"
          },
          "description": {
            "type": "string",
            "title": "Description"
          },
          "created_at": {
            "type": "string",
            "format": "date-time",
            "title": "Created At"
          },
          "updated_at": {
            "type": "string",
            "format": "date-time",
            "title": "Updated At"
          }
        },
        "type": "object",
        "required": [
          "id",
          "execution_number",
          "designation",
          "description",
          "created_at",
          "updated_at"
        ],
        "title": "IntegrationExecutionResponse"
      },
      "IntegrationProjectExportResponse": {
        "properties": {
          "api_version": {
            "type": "string",
            "title": "Api Version",
            "default": "v1"
          },
          "exported_at": {
            "type": "string",
            "format": "date-time",
            "title": "Exported At"
          },
          "project": {
            "$ref": "#/components/schemas/IntegrationProjectResponse"
          },
          "boards": {
            "items": {
              "$ref": "#/components/schemas/IntegrationBoardResponse"
            },
            "type": "array",
            "title": "Boards"
          }
        },
        "type": "object",
        "required": [
          "exported_at",
          "project",
          "boards"
        ],
        "title": "IntegrationProjectExportResponse"
      },
      "IntegrationProjectListResponse": {
        "properties": {
          "api_version": {
            "type": "string",
            "title": "Api Version",
            "default": "v1"
          },
          "items": {
            "items": {
              "$ref": "#/components/schemas/IntegrationProjectResponse"
            },
            "type": "array",
            "title": "Items"
          },
          "total": {
            "type": "integer",
            "title": "Total"
          },
          "limit": {
            "type": "integer",
            "title": "Limit"
          },
          "offset": {
            "type": "integer",
            "title": "Offset"
          }
        },
        "type": "object",
        "required": [
          "items",
          "total",
          "limit",
          "offset"
        ],
        "title": "IntegrationProjectListResponse"
      },
      "IntegrationProjectResponse": {
        "properties": {
          "id": {
            "type": "string",
            "format": "uuid",
            "title": "Id"
          },
          "number": {
            "type": "integer",
            "title": "Number"
          },
          "name": {
            "type": "string",
            "title": "Name"
          },
          "description": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Description"
          },
          "is_visible": {
            "type": "boolean",
            "title": "Is Visible"
          },
          "boards_count": {
            "type": "integer",
            "title": "Boards Count"
          },
          "created_at": {
            "type": "string",
            "format": "date-time",
            "title": "Created At"
          },
          "updated_at": {
            "type": "string",
            "format": "date-time",
            "title": "Updated At"
          }
        },
        "type": "object",
        "required": [
          "id",
          "number",
          "name",
          "description",
          "is_visible",
          "boards_count",
          "created_at",
          "updated_at"
        ],
        "title": "IntegrationProjectResponse"
      },
      "IntegrationRelationship": {
        "properties": {
          "relation": {
            "type": "string",
            "enum": [
              "assembly_position",
              "legacy_assembly_board",
              "product_board",
              "eskd_parent"
            ],
            "title": "Relation"
          },
          "position_id": {
            "type": "string",
            "title": "Position Id"
          },
          "position": {
            "anyOf": [
              {
                "type": "integer"
              },
              {
                "type": "null"
              }
            ],
            "title": "Position",
            "description": "Stored ordinal for an explicit position. Scoped keys receive null to avoid exposing hidden gaps."
          },
          "quantity": {
            "anyOf": [
              {
                "type": "integer"
              },
              {
                "type": "null"
              }
            ],
            "title": "Quantity"
          },
          "parent": {
            "$ref": "#/components/schemas/IntegrationRelationshipObject"
          },
          "component": {
            "$ref": "#/components/schemas/IntegrationRelationshipObject"
          }
        },
        "type": "object",
        "required": [
          "relation",
          "position_id",
          "position",
          "quantity",
          "parent",
          "component"
        ],
        "title": "IntegrationRelationship"
      },
      "IntegrationRelationshipObject": {
        "properties": {
          "object_type": {
            "type": "string",
            "enum": [
              "board-revision",
              "assembly",
              "product",
              "complex",
              "detail"
            ],
            "title": "Object Type"
          },
          "id": {
            "type": "string",
            "format": "uuid",
            "title": "Id"
          },
          "project_id": {
            "type": "string",
            "format": "uuid",
            "title": "Project Id"
          },
          "name": {
            "type": "string",
            "title": "Name"
          },
          "designation": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Designation"
          },
          "board_number": {
            "anyOf": [
              {
                "type": "integer"
              },
              {
                "type": "null"
              }
            ],
            "title": "Board Number"
          },
          "revision": {
            "anyOf": [
              {
                "type": "integer"
              },
              {
                "type": "null"
              }
            ],
            "title": "Revision"
          },
          "execution_id": {
            "anyOf": [
              {
                "type": "string",
                "format": "uuid"
              },
              {
                "type": "null"
              }
            ],
            "title": "Execution Id"
          },
          "execution_number": {
            "anyOf": [
              {
                "type": "integer"
              },
              {
                "type": "null"
              }
            ],
            "title": "Execution Number",
            "description": "Zero for a known base execution. Null when the relation has no execution scope."
          },
          "execution_description": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Execution Description"
          }
        },
        "type": "object",
        "required": [
          "object_type",
          "id",
          "project_id",
          "name",
          "designation"
        ],
        "title": "IntegrationRelationshipObject"
      },
      "IntegrationRelationshipPage": {
        "properties": {
          "api_version": {
            "type": "string",
            "const": "v1",
            "title": "Api Version",
            "default": "v1"
          },
          "items": {
            "items": {
              "$ref": "#/components/schemas/IntegrationRelationship"
            },
            "type": "array",
            "title": "Items"
          },
          "total": {
            "type": "integer",
            "title": "Total"
          },
          "limit": {
            "type": "integer",
            "title": "Limit"
          },
          "offset": {
            "type": "integer",
            "title": "Offset"
          }
        },
        "type": "object",
        "required": [
          "items",
          "total",
          "limit",
          "offset"
        ],
        "title": "IntegrationRelationshipPage"
      },
      "ValidationError": {
        "properties": {
          "loc": {
            "items": {
              "anyOf": [
                {
                  "type": "string"
                },
                {
                  "type": "integer"
                }
              ]
            },
            "type": "array",
            "title": "Location"
          },
          "msg": {
            "type": "string",
            "title": "Message"
          },
          "type": {
            "type": "string",
            "title": "Error Type"
          },
          "input": {
            "title": "Input"
          },
          "ctx": {
            "type": "object",
            "title": "Context"
          }
        },
        "type": "object",
        "required": [
          "loc",
          "msg",
          "type"
        ],
        "title": "ValidationError"
      }
    },
    "securitySchemes": {
      "IntegrationServiceBearer": {
        "type": "http",
        "description": "Service credential for the read-only engineering catalog. A user JWT is rejected.",
        "scheme": "bearer"
      }
    }
  },
  "servers": [
    {
      "url": "https://kartoteka.example.invalid",
      "description": "Replace with the owner-supplied HTTPS origin."
    }
  ]
}

~~~
