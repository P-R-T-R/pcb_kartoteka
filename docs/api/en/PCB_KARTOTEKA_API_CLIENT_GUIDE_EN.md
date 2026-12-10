# PCB Kartoteka Integration API v1

The read-only API supplies the engineering catalog to a customer integration. The customer administrator creates, scopes, expires and revokes service keys in the application's **API-интеграции** administration page. The token is shown when created and must be retained in the customer's secret store. A key covering all projects includes future projects. A selected-project key exposes only its assignments. Machine requests use Bearer authentication and do not require an Origin header.

[OpenAPI 3.1 contract](../customer-openapi.json) defines the 30 supported GET operations, parameters and response schemas. The [Python client](../pcb_client.py) uses the standard library, validates TLS and rejects redirects. [Start here for an integration agent](START_HERE.md).

For the standard Compose installation, the UI and API share the server origin. On a customer-authorized LAN it can be `http://192.168.1.20:18003`, for example. See [Start here](START_HERE.md) for a direct HTTP example. Use trusted HTTPS for public or untrusted networks.

## Connect

Use the origin supplied by the customer's administrator, without the API prefix. Send Authorization: Bearer followed by the service key and Accept: application/json. A browser session JWT is not a service key.

From the docs/api directory, with the key supplied by a secret store to PCB_KARTOTEKA_API_TOKEN, set PCB_KARTOTEKA_BASE_URL to the installation origin, then run:

    python3 pcb_client.py get /projects limit=1 offset=0
    python3 pcb_client.py pages /projects

Use python on Windows. The client supports HTTPS origins and loopback HTTP. For a customer-approved non-loopback HTTP network, use the same contract with an HTTP client approved for that network. In an interactive terminal, the sample prompts for a key without echo when the token variable is absent. Configure PCB_KARTOTEKA_TIMEOUT to a positive number of seconds (default 15), PCB_KARTOTEKA_PAGE_SIZE to 1–200 (default 100), and PCB_KARTOTEKA_RETRIES to 0–5 (default 2).

    from pcb_client import Client
    client = Client()
    for project in client.rows("/projects"):
        print(project["id"], project["number"], project["name"])

Keep secrets out of code, logs, traces and command-line arguments. The first list returns api_version, items, total, limit and offset. Individual detail responses need not contain api_version. Empty collections can be valid.


### HTTP request from a POSIX shell

The secret store supplies the token to this process. Set the origin to your installation's HTTPS origin. This example passes the credential through standard input. Disable command tracing.

~~~sh
export PCB_KARTOTEKA_BASE_URL='https://kartoteka.example.invalid'
(
  set +x
  LC_ALL=C
  export LC_ALL
  case "${PCB_KARTOTEKA_API_TOKEN-}" in
    ''|*[!A-Za-z0-9._~+/=-]*) printf '%s\n' 'Missing or invalid key' >&2; exit 2 ;;
  esac
  printf 'Authorization: Bearer %s\n' "$PCB_KARTOTEKA_API_TOKEN" |
    curl --disable --proto '=https' --silent --show-error --fail --max-time 20 \
      --header @- --header 'Accept: application/json' \
      "$PCB_KARTOTEKA_BASE_URL/api/integration/v1/projects?limit=1&offset=0"
)
~~~

Use returned typed UUIDs in later paths. For a numbered assembly execution, read its composition with /assembly-executions/{execution_id}/composition. Query /where-used/board/{board_id} for direct incoming relationships. Inspect the OpenAPI object_type enum for other types. Obtain parameters from returned records rather than using values from a different installation.

## Engineering data model

An **execution** (`исполнение`) is a design or configuration variant. It does not mean running a program or an individually manufactured unit. Keep identifiers from each source installation in separate namespaces.

| Domain term | Meaning and identity |
| --- | --- |
| Project | A catalog container. Use the UUID `project.id` as its identity and retain `number` and `name` as attributes. |
| Board family | A logical board across revisions. It has no separate UUID. Its identity is `(project_id, board_number)`. |
| Board revision | One design revision in a family. `board.id` is the UUID of that revision, and `revision` is the revision number within the family. `board_id` in a reference points to this revision. |
| Base board execution | Variant zero of one board revision. `/boards/{board_id}/executions` returns it as `execution_number: 0`, `id: null`, with a designation without the `-00` suffix. The identity of this implicit base is `(board_id, 0)`. |
| Numbered board execution | A saved variant of a particular board revision with its own execution UUID and `execution_number`. Save the parent `board_id` as well. Numbers can recur in other revisions. |
| Assembly | A registry entry whose `id` is the assembly UUID. Its composition consists of direct positions that can reference a board revision or another assembly. A nested assembly is an assembly occurring inside another assembly. |
| Product | An engineering object with its own UUID `CatalogProduct.id`. Its optional `registry_entry_id` identifies a separate ESKD registry entry. That entry can refer back with `product_id`. |
| Complex or system | A complex is a registry entry that can have products and other entries as children. The model has no separate complex execution. |
| Part | A registry entry of type `detail`. It may participate in direct registry relationships. |
| Registry entry | A `CatalogEntry` UUID is distinct from a linked board revision or product UUID. A board entry can contain `board_id`, a product entry can contain `product_id`. |
| Saved assembly or product execution | `CatalogExecution.id` is the execution UUID. Its `entry_id` refers to its owning registry entry. To list a product's saved executions, first find the product's `registry_entry_id`. |
| Composition position | An occurrence identified in its parent and execution context by `relation` and the opaque `position_id`. The component and the chosen component execution have their own identifiers. |
| Where Used | Direct incoming occurrences of a component, including the parent, the selected executions where recorded, and the position. Follow each returned parent with another Where Used request for transitive usage. |

Display labels and designations describe an object. They are not substitutes for UUIDs. Keep leading zeros in strings such as ESKD designation codes. JSON numbers including `board_number`, `revision`, `execution_number`, and `quantity` remain numbers.

### Russian catalog terminology

| Russian term | English meaning in this API |
|---|---|
| проект | Project |
| семейство плат / ревизия платы | Board family / a specific board revision |
| исполнение / базовое исполнение / номерное исполнение | Design variant / base variant / numbered variant |
| сборка / вложенная сборка | Assembly / subassembly used as a component of another assembly |
| изделие / комплекс | Product / complex (system) |
| деталь / запись реестра | Part / registry entry |
| позиция состава / количество | Composition position (one occurrence) / quantity per parent |
| применяемость / где используется | Where Used (direct incoming relationships) |
| эскизное обозначение / обозначение ЕСКД | Sketch designation / designation under the Unified System for Design Documentation (ESKD) |

### Designations and descriptions

Sketch designations express the project, board and revision in the example sketch numbering. An ESKD designation is a formal designation associated with an engineering registry entry or board revision. A revision can be assigned a formal ESKD designation while an older revision retains a sketch designation. Read and store each revision's returned `assembly_designation` and `pcb_designation` literally. A saved PCB designation takes precedence. For a strict assembly ESKD designation with no assigned PCB designation, `pcb_designation` is `null`. Sketch and older formats follow their own display rules.

For a board revision `comment` is its general description. `initial_execution_description` describes only its base execution. A numbered board execution has its own `description`. Do not fill an empty or null base description using the board `comment`. Saved registry executions have their own `name` and `comment`. The API displays execution 1 with `-01`. The base uses its unsuffixed designation, with no `-00`.


### Positions, selections and effective compositions

| `relation` | Meaning of one occurrence |
| --- | --- |
| `assembly_position` | An explicit assembly position. `parent.execution_id` identifies the assembly execution whose composition was requested. `component.id` and `component.execution_id` identify the selected board revision or nested assembly and its selected execution. `quantity` is the number of units in this occurrence per one parent assembly. |
| `legacy_assembly_board` | An earlier assembly-to-board membership in the base assembly composition, returned where there is no explicit position for that same assembly and board pair. The relationship refers to the board's base execution. Its `position_id` can be `<assembly UUID>:<board revision UUID>`. |
| `product_board` | A product's direct board occurrence. It can select a board revision and numbered board execution and has a stored quantity. The link does not select a parent product execution. |
| `eskd_parent` | A parent-child registry link, including complex-to-product and product-to-assembly. It stores neither a quantity nor an execution selection for either end. `quantity`, `execution_id`, and `execution_number` may therefore be `null`. `position_id` identifies the child registry entry while `component.id` can identify the linked engineering object. |

Request `/assemblies/{assembly_id}/composition` without `execution_id` for the base composition. Request it with a saved assembly execution UUID, or use `/assembly-executions/{execution_id}/composition`, for that execution's independent effective set of positions. Missing rows in a numbered execution are not automatically inherited by the client from the base. Legacy base memberships and registry-child rows are not overlaid on a numbered-execution snapshot. A saved execution with no visible positions can return a successful empty page.

The API suppresses duplicate representations of relationships before returning results. For example, where an explicit assembly-to-board position represents the same pair, a legacy assembly membership for that pair is suppressed. A registry parent representation of a board is also suppressed where a corresponding explicit board relationship exists. A product's registry mirror of a board base is suppressed where an explicit product-to-base-board link exists. Preserve every remaining occurrence. Deduplicating on `component.id` loses legitimate repeated positions.

`position` is a stored ordering value where available. For a project-restricted key it is always `null`, while returned ordering and `position_id` remain meaningful. For a known board or assembly base, `execution_id: null` with `execution_number: 0` usually identifies the base. When both are `null`, the selection was not recorded. A `quantity` of `0` is a real zero-valued occurrence and remains in the composition. `quantity: null` means that no quantity was stored. Do not treat either value as a missing position, and propagate an unknown quantity as unknown in path totals.

An ESKD link from a complex to a product or from a product to an assembly does not record an execution selection or quantity. Product executions can be listed, but v1 exposes no separate product-execution composition. If exploring the base composition of an assembly reached through such a link, mark it as a base preview with an unknown actual selection. Do not claim that the designer selected the base or compute a complete quantity through an unknown-quantity link.

### Visibility and deletion

The key's project scope applies to both endpoints of a composition or Where Used edge before counts and results are returned. A project can have `is_visible: false` in the browser yet be accessible through an API key that includes it. Archived, non-deleted board revisions remain visible to the API. Soft-deleted projects, entries, revisions and executions are excluded. A list filter for an absent or inaccessible UUID can return an empty page, while an inaccessible object used as a path root returns `404`. A registry `parent_id` or product `registry_entry_id` can be `null` when the related entry is inaccessible. An absent result does not by itself prove deletion.

<a id="recipes"></a>


## Pagination, limits and errors

List requests use limit 1–200 (default 100) and offset 0–1,000,000 (default 0). Continue with offset + len(items) until reaching total or an empty page. Each request reads its own snapshot. Concurrent catalog changes may shift page boundaries, so reconcile repeated exports.

The application normally limits each key and route to 120 requests/minute within each application process. The three export operations use 30/minute. The standard gateway also limits API traffic from a source IP to 20 requests/second with a burst of 40. Bound concurrency and honor Retry-After. The default audit retention is 90 days. An audited request that cannot be recorded can receive 503. If repeated, contact the installation administrator with the route, time and status without the key or headers.

| Status | Action |
|---|---|
| 200 and empty items | No accessible matches, or the offset is past the end. |
| 401 | Key missing, invalid, expired or revoked, or a browser JWT was used. Obtain a valid key. |
| 404 | Resource absent or outside scope. Verify the typed identifier and project access. |
| 405 | Use GET for these operations. |
| 413 | A project export exceeds its bound. Board export supports up to 10,000 revisions and 20,000 total revision/execution rows. Catalog project export supports 10,000 combined entries, products and saved executions. Use paginated resources. |
| 422 | Correct invalid UUID, type, range or filter. |
| 429 | Rate limited. Honor Retry-After when supplied and reduce request rate. |
| 500, 502, 503, 504 | Retry a bounded number of idempotent GETs. Stop and contact the administrator if failures persist. |

The included client permits at most 5 retries, honors numeric Retry-After up to 60 seconds and stops on a longer or invalid value. TLS, DNS and network failures are transport errors. Reject partial JSON and unexpected redirects. Never forward a key to another origin.

## Operations

All paths below are GET. The OpenAPI specification is authoritative for allowed filters, typed identifiers, schemas and documented statuses.

| Path | Operation ID |
|---|---|
| /api/integration/v1/projects | list_projects_api_integration_v1_projects_get |
| /api/integration/v1/projects/{project_id} | get_project_api_integration_v1_projects__project_id__get |
| /api/integration/v1/boards | list_boards_api_integration_v1_boards_get |
| /api/integration/v1/boards/{board_id} | get_board_api_integration_v1_boards__board_id__get |
| /api/integration/v1/projects/{project_id}/boards | list_project_boards_api_integration_v1_projects__project_id__boards_get |
| /api/integration/v1/projects/{project_id}/export | export_project_api_integration_v1_projects__project_id__export_get |
| /api/integration/v1/projects/{project_id}/board-families | list_board_families_api_integration_v1_projects__project_id__board_families_get |
| /api/integration/v1/projects/{project_id}/board-families/{board_number} | list_family_revisions_api_integration_v1_projects__project_id__board_families__board_number__get |
| /api/integration/v1/boards/{board_id}/executions | list_board_executions_api_integration_v1_boards__board_id__executions_get |
| /api/integration/v1/assemblies | list_assemblies_api_integration_v1_assemblies_get |
| /api/integration/v1/assemblies/{object_id} | get_assemblies_api_integration_v1_assemblies__object_id__get |
| /api/integration/v1/products | list_products_api_integration_v1_products_get |
| /api/integration/v1/products/{object_id} | get_products_api_integration_v1_products__object_id__get |
| /api/integration/v1/complexes | list_complexes_api_integration_v1_complexes_get |
| /api/integration/v1/complexes/{object_id} | get_complexes_api_integration_v1_complexes__object_id__get |
| /api/integration/v1/eskd/entries | list_eskd_entries_api_integration_v1_eskd_entries_get |
| /api/integration/v1/eskd/entries/{object_id} | get_eskd_entries_api_integration_v1_eskd_entries__object_id__get |
| /api/integration/v1/eskd/designations | list_designations_api_integration_v1_eskd_designations_get |
| /api/integration/v1/eskd/designations/{designation_id} | get_designation_api_integration_v1_eskd_designations__designation_id__get |
| /api/integration/v1/assembly-executions | list_assembly_executions_api_integration_v1_assembly_executions_get |
| /api/integration/v1/assembly-executions/{execution_id} | get_assembly_executions_api_integration_v1_assembly_executions__execution_id__get |
| /api/integration/v1/product-executions | list_product_executions_api_integration_v1_product_executions_get |
| /api/integration/v1/product-executions/{execution_id} | get_product_executions_api_integration_v1_product_executions__execution_id__get |
| /api/integration/v1/catalog/projects/{project_id}/export | project_catalog_index_api_integration_v1_catalog_projects__project_id__export_get |
| /api/integration/v1/catalog/objects/{kind}/{object_id}/export | object_catalog_index_api_integration_v1_catalog_objects__kind___object_id__export_get |
| /api/integration/v1/assemblies/{assembly_id}/composition | assembly_composition_api_integration_v1_assemblies__assembly_id__composition_get |
| /api/integration/v1/assembly-executions/{execution_id}/composition | assembly_execution_composition_api_integration_v1_assembly_executions__execution_id__composition_get |
| /api/integration/v1/products/{product_id}/composition | product_composition_api_integration_v1_products__product_id__composition_get |
| /api/integration/v1/complexes/{complex_id}/composition | complex_composition_api_integration_v1_complexes__complex_id__composition_get |
| /api/integration/v1/where-used/{object_type}/{object_id} | where_used_api_integration_v1_where_used__object_type___object_id__get |
