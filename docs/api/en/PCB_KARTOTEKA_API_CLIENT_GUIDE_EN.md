# PCB Kartoteka Integration API client guide

Use `/api/integration/v2` to discover a service key’s permissions, read granted fields and submit authorized changes. The v1 section below covers existing read integrations. Its 30 GET operations and client remain available for existing v1 keys.

[V2 OpenAPI 3.1](../customer-openapi-v2.json) · [Capability response schema](../integration-capabilities-v2.schema.json) · [Field and action catalog](../integration-field-catalog-v2.json) · [Standalone agent guide](../PCB_KARTOTEKA_API_AGENT.md) · [Python reference client](../altium_client.py)

Family-wide properties and individual revision fields are configured independently. Permissions on `items.*` control the corresponding composition fields; structural containers are inferred. Designation inputs are independently selectable, but required sibling inputs and domain rules still apply. Change an existing designation’s code or serial number through `designation.update`; assign or remove designations through `eskd_entry.assign_designations`.

Changing a sketch family designation via `board.update_family` requires `board.renumber_family.board_number` if it changes the number, plus `board.update.legacy_designation` if it clears manual designations. To preserve those designations, use `board.renumber_family` directly. A registry parent assignment that adds a product link requires `product_board.add` with `board_id` and `quantity`. Adding a board to an assembly through the registry requires `assembly_composition.replace` with `items`, `items.board_id` and `items.quantity`. For a quantity-only edit, identify existing positions by `items.id` and retain every position in order. Never retry a 403 with a broader payload.

## Configure the service key

The same v2 key can read the engineering catalog and submit changes. Read `/api/integration/v2/capabilities`: `read_views` lists the complete GET templates available on this key, relative to `/api/integration/v2`. These include board families and executions, project and object exports, composition and Where Used. The response retains the published read format, including its `api_version: "v1"` marker where present. Follow the returned v2 links within the installation origin. Each target must be within scope and its view must be authorized. To read a subset of fields, use `/objects/{resource}` and its detail route. For example, a restricted key can register boards and later read their allowed parameters while inventory quantities stay hidden.

In **API-интеграции**, enter an integration name and optionally an expiration date. Expand the relevant groups and set each field to **Недоступно** (unavailable), **Чтение** (read) or **Запись** (write). A group dropdown applies the level to all supported engineering fields even when collapsed. Under group write, read-only system fields remain readable without making the group **Смешанный** (mixed). Individual fields can be overridden after selecting a group. The new form grants no write rights by default; a key without permissions cannot be issued. Select **Создать ключ** and save the one-time secret in a secure store.

New keys use v2 and cover current and future projects under API visibility rules. Scope does not grant access to unselected fields, administration or deleted objects. Field write includes read and the supported create, edit and domain actions associated with that field. Board number and revision number are independently configurable; status write permits valid transitions. Actions with multiple inputs require permission for the fields actually submitted or affected; unrelated inputs are not granted automatically. Group **Запись** grants all supported engineering capabilities in the group. Creation requires all mandatory client inputs; missing inputs do not remove valid editing permissions. Group **Недоступно** or **Чтение** removes the group’s write grants.

An application administrator can open **Права** in the row of an active v2 key and save revised field and operation grants. The administrative route `PUT /api/integration-keys/{id}/policy` takes the last observed policy in `previous_grants` and the desired policy in `field_grants`. A stale `previous_grants` returns `409`. Reload before editing again. The key keeps its identity and secret. Each new request and replay is checked against the current policy.

Existing v1 keys remain read-only and are not converted to v2. Editing an existing v2 key preserves its project scope and unchanged asymmetric granular permissions; custom access may have a compact indication. A restricted key does not silently become an all-project key. The administrative API retains independent read, create and update grants and can support restricted scope and `include_created_projects`; these are not controls in the new form. If a created project is outside a restricted key’s scope, the receipt contains its ID and an empty `fields` object.

## Read and write safely

To read an automatically generated board designation, grant its source fields `project.number`, `board.board_number` and `board.revision` as well as the designation itself. An explicit legacy or PCB override depends on the corresponding `board.legacy_designation` or `board.textolite_name` grant. A numbered execution’s designation also needs its readable `execution_number`. Registered boards can share values with ESKD; reading a shared name, comment or designation can therefore require grants on both cards. Each full GET in the v2 OpenAPI lists its required source fields under `x-kartoteka-required-read`.

Use the installation origin and `Authorization: Bearer <service key>`. Verify TLS on HTTPS and keep the bearer header on that origin. The reference client permits loopback HTTP for isolated testing and refuses redirects.

For an isolated, trusted LAN approved by the installation owner, set `PCB_KARTOTEKA_BASE_URL=http://192.168.10.42:8080` to the actual gateway origin and set `PCB_KARTOTEKA_ALLOW_LAN_HTTP=1` for this Python process. The setting is off by default. It accepts literal RFC 1918 IPv4 or IPv6 ULA addresses. HTTP exposes the service key and engineering data in cleartext and provides no server authentication or protection against tampering. Use trusted HTTPS on public or untrusted networks. The reference client connects directly in LAN HTTP mode and rejects redirects. When importing the v2 client, pass `Client(origin, token, allow_lan_http=True)` explicitly. For a future Altium plugin, use verified HTTPS by default and require explicit operator opt-in per installation for trusted-LAN HTTP. Bind that choice and credential to the configured origin, use a direct connection for HTTP and reject redirects. The Python setting configures only the reference examples.

Read `GET /api/integration/v2/capabilities` first. The response includes the integration ID, scope and effective resource fields and actions. The Python client binds to that integration ID automatically. To request actions for a known target, supply both `resource` and `object_id`. Use the universal catalog’s conditions together with the live key’s section. Permissions can change after discovery.

List `GET /api/integration/v2/objects/{resource}` with optional `project_id` and `limit` 1–200 (default 50). Increment `offset` by the returned item count and stop at a short or empty page. Each request has its own view of the catalog. Read a precise object with `GET /api/integration/v2/objects/{resource}/{object_id}` and retain the `ETag` response header.

Send creation and named actions to `POST /api/integration/v2/commands/{resource}/{action}`. Actions on existing objects take a target UUID in the `target` query parameter. Project creation has no target. Send ordinary updates to `PATCH /api/integration/v2/objects/{resource}/{object_id}`. Supply a durable `Idempotency-Key` for every intended mutation and the current `If-Match` validator for each new request on a target. Each JSON body contains the intended granted inputs. Omitted patch fields keep their values. An explicit JSON `null` clears an eligible nullable field. For board revision creation, an absent or null Altium project name inherits the source name.

Read business values from `fields`. An absent property is withheld or unavailable through the chosen operation. A present property with `null` is an authorized null value. Store resource IDs and references separately from business values. Protocol references use typed UUIDs and the strong ETag is opaque. It can change when a browser edit changes the aggregate. Use catalog revision fields for engineering version labels.

Send all positions to keep, in the intended order, for the base composition or the selected `execution_id`. An authorized `items.id` identifies an existing position in that execution. Without a position ID the component reference must identify it unambiguously. Omitted values on a retained position are preserved. Insertion requires rights to the component reference and `items.quantity`, including when the default is 1. Removing a position by omission or moving its ordinal requires grants for that position’s component reference, quantity and any selected component execution. Use `items.board_execution_id` for a numbered board variant and `items.nested_assembly_execution_id` for a numbered nested assembly. If any affected component or execution is inaccessible, the replacement returns 404. Missing side-effect grants return 403. The original composition survives either rejection.

A replacement also synchronizes the assembly’s legacy board membership. If the stored membership or quantity disagrees with the explicit positions across executions, the service returns `409` and preserves the historical data. Reconcile this in the application before retrying. Changing a membership quantity requires `items.quantity`. If this operation would change a board registry entry’s parent, it also needs `eskd_entry.update` with `parent_id`. If it would add the board to the parent product, it needs `product_board.add` with `board_id` and `quantity`. These are conditional grants on actual effects.

Removing a stored ESKD designation requires grants for its kind, code and serial number.

## Recover a pending mutation

Before sending, record the installation identity, integration UUID, target, request payload, ETag and operation key in a local pending operation. Protect this file as engineering data and omit all credentials. If the connection drops, explicitly resend the original operation with the same key and values. The response is projected under current rights. If the remote change succeeded and the local write-back failed, resume from the saved receipt or reconcile the remote ID from the replay before changing local project properties. Keep the same integration identity when resuming.

| Response | Recovery |
|---|---|
| `401` | Verify validity, expiration and revocation with the administrator. Use a valid v2 service key. |
| `403` | Read current capabilities and compare each operation and input path. |
| `404` | Verify typed identifier and both sides of any cross-project link with the administrator. |
| `409` | Resolve the business conflict or conflicting reuse of the operation key. Preserve the original pending operation. |
| `412` | Read the target and current ETag. Review changes, then prepare a deliberate new operation with a fresh key. |
| `422`, `428` | Correct the input or missing headers. Review domain conditions for the selected target. |
| `429`, `503` | Back off and honor `Retry-After` when supplied. Explicitly resume the same operation. |

The server stores receipts keyed by integration and operation ID. The current service has no automatic receipt expiration. Administrators may need to reconcile a pending write after a key expires or is revoked. For a replacement key, establish whether the original mutation reached Kartoteka and verify its authoritative IDs before sending anything new.

Application version: **0.11.0**. Integration API versions: **v1** (read-only) and **v2** (catalog 2.0).

## Altium service key profiles

These granular administrative API examples show `field_grants` for one v2 key; their asymmetric grants may not be exactly representable in the simplified UI. New UI-issued keys cover all current and future projects; use only the projects intended by the operator. The profile names select branches of the reference example via `PCB_SYNTHETIC_PROFILE`. They are not server roles. Neither profile grants stock access, project edits, renumbering or later changes to the Altium project name.

### A. Register one board in an existing project (`minimal`)

Read the project number and name for selection. The project UUID is the creation target. Supply the board title and Altium project name. Read the allocated board number, revision and both canonical designation fields. The project number is also a source for generated designations. This branch ends after read-back. Optionally add `board.read.name` for a title preview.

~~~json
{
  "project": {
    "read": [
      "number",
      "name"
    ],
    "actions": {}
  },
  "board": {
    "read": [
      "board_number",
      "revision",
      "assembly_designation",
      "pcb_designation"
    ],
    "actions": {
      "create": [
        "name",
        "altium_project_name"
      ]
    }
  }
}
~~~

### B. Register, revise, add an execution and edit (`full`)

Use the same reads as A. On the first revision set the base execution description. Create another revision from that board UUID with an Altium name and release label. Create a numbered execution with a description against the **new revision UUID**. Retain the returned execution UUID. Update only the link and comment on the revision, then read its designations. The example uses the execution receipt ID and needs no execution business fields. For a numbered execution picker, additionally grant `board_execution.read` fields `board_id`, `execution_number`, `description` and, if displayed, `designation`.

~~~json
{
  "project": {
    "read": [
      "number",
      "name"
    ],
    "actions": {}
  },
  "board": {
    "read": [
      "board_number",
      "revision",
      "assembly_designation",
      "pcb_designation"
    ],
    "actions": {
      "create": [
        "name",
        "altium_project_name",
        "initial_execution_description"
      ],
      "create_revision": [
        "altium_project_name",
        "release_revision"
      ],
      "update": [
        "altium_link",
        "comment"
      ]
    }
  },
  "board_execution": {
    "read": [],
    "actions": {
      "create": [
        "description"
      ]
    }
  }
}
~~~

**Optional new project branch for B.** Replace the project's empty `actions` with `{"create":["number","name"]}`. Keep both project reads. For a restricted key issued through the administrative API, `include_created_projects` controls whether its newly created project enters scope. Otherwise the workflow would lose access immediately after project creation. Supply an unused project number instead of an existing UUID. The existing-project branch needs neither additional permission.

These examples register a new family with generated designations. For existing manual designations, PCB overrides or linked ESKD records, grant their source fields only if needed. A missing returned field must never clear a local value.

### Safe restart

Start with `PCB_SYNTHETIC_MODE=new` in an empty state directory. Use `resume` only for the same installation, integration, project selection, design, profile and inputs. Preserve the journal on a mismatch. For an unrelated operation, use a separate empty directory. If the previous outcome is unknown, reconcile it with the original journal before starting another operation for the same intent. A local receipt records a past result. Read the current object before writing values back to Altium.

## V2 field dictionary

The object envelope carries its `id`, `project_id` and `resource` type. A receipt for an out-of-scope newly created project can omit `project_id`. A dash indicates a property absent from this v2 object.

### `project` · Проекты

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `fields.number` | Номер проекта | read, `create`, `update`, `business` | `{"type":"integer"}` | `123` |
| `fields.name` | Наименование | read, `create`, `update`, `business` | `{"type":"string","minLength":1,"maxLength":200}` | `"Controller PCB"` |
| `fields.description` | Описание | read, `create`, `update`, `business` | `{"default":null,"anyOf":[{"maxLength":1000,"type":"string"},{"type":"null"}]}` | `"Synthetic demonstration"` |
| `fields.is_visible` | Видимость проекта | read, `set_visibility`, `business` | `{"type":"boolean"}` | `true` |
| `fields.boards_count` | Количество плат | read, `computed`, Calculated or allocated by Kartoteka. | `{"type":"integer","default":0}` | `1` |
| `fields.created_at` | Создано | read, `system`, System-managed audit or attribution field. | `{"type":"string","format":"date-time"}` | `"2026-01-15T10:00:00Z"` |
| `fields.updated_at` | Изменено | read, `system`, System-managed audit or attribution field. | `{"type":"string","format":"date-time"}` | `"2026-01-15T10:00:00Z"` |
| `id` | Идентификатор | `protocol`, Envelope identifier assigned by the server. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |

#### `project.create` · Создать проект

Create a project with an available client-supplied number. This requires an installation-level grant.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `number` | Номер проекта | required | `{"type":"integer","minimum":1,"maximum":999}` | `123` |
| `name` | Наименование | required | `{"type":"string","minLength":1,"maxLength":200}` | `"Controller PCB"` |
| `description` | Описание | optional or contextual | `{"default":null,"anyOf":[{"maxLength":1000,"type":"string"},{"type":"null"}]}` | `"Synthetic demonstration"` |

#### `project.update` · Изменить проект

Edit project metadata. A changed project number must be available.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `number` | Номер проекта | optional or contextual | `{"type":"integer","minimum":1,"maximum":999}` | `123` |
| `name` | Наименование | optional or contextual | `{"type":"string","minLength":1,"maxLength":200}` | `"Controller PCB"` |
| `description` | Описание | optional or contextual | `{"anyOf":[{"maxLength":1000,"type":"string"},{"type":"null"}]}` | `"Synthetic demonstration"` |

#### `project.set_visibility` · Изменить видимость проекта

Hide a project or restore visibility by its ID. Other hidden-project data and operations remain unavailable.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `is_visible` | Видимость проекта | required | `{"type":"boolean"}` | `true` |

### `board` · Платы и ревизии

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `fields.name` | Наименование | read, `create`, `update`, `update_family`, `business` | `{"type":"string"}` | `"Controller PCB"` |
| `fields.status` | Статус платы | read, `set_status`, `business` | `{"type":"string","enum":["development","ordered","received","production","archive"]}` | `"development"` |
| `fields.quantity_stock` | На складе | read, `update`, `business` | `{"type":"integer"}` | `1` |
| `fields.quantity_ordered` | Заказано | read, `update`, `business` | `{"type":"integer"}` | `1` |
| `fields.quantity_production` | В производстве | read, `update`, `business` | `{"type":"integer"}` | `1` |
| `fields.comment` | Комментарий | read, `create`, `update`, `business` | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Reviewed in Altium"` |
| `fields.initial_execution_description` | Описание начального исполнения | read, `create`, `update`, `business` | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Uncoated base"` |
| `fields.altium_project_name` | Проект Altium | read, `create`, `create_revision`, `update`, `business` | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"RobotController"` |
| `fields.release_revision` | Ревизия выпуска (rev:) | read, `create`, `create_revision`, `update`, `business` | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"1.2"` |
| `fields.altium_link` | Ссылка Altium | read, `create`, `update`, `business` | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"https://design.example.invalid/object/123"` |
| `fields.legacy_designation` | Ранее выданное обозначение | read, `create`, `update`, `business` | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| `fields.textolite_name` | Наименование текстолита | read, `create`, `update`, `business` | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| `fields.revision_name` | Название ревизии | read, `create`, `update`, `business` | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Prototype B"` |
| `fields.board_number` | Номер платы | read, `renumber`, `renumber_family`, `business` | `{"type":"integer"}` | `1` |
| `fields.revision` | Номер ревизии в картотеке | read, `renumber`, `renumber_registered_revision`, `business` | `{"type":"integer"}` | `1` |
| `fields.assembly_designation` | Обозначение сборки | read, `computed`, Calculated or allocated by Kartoteka. | `{"type":"string"}` | `"Synthetic value"` |
| `fields.pcb_designation` | Обозначение текстолита | read, `computed`, Calculated or allocated by Kartoteka. | `{"default":null,"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| `fields.created_at` | Создано | read, `system`, System-managed audit or attribution field. | `{"type":"string","format":"date-time"}` | `"2026-01-15T10:00:00Z"` |
| `fields.updated_at` | Изменено | read, `system`, System-managed audit or attribution field. | `{"type":"string","format":"date-time"}` | `"2026-01-15T10:00:00Z"` |
| `id` | Идентификатор | `protocol`, Envelope identifier assigned by the server. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `project_id` | Проект | `protocol`, Envelope identifier assigned by the server. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| — | Связанная сборка | `protocol`, Derived relationship identifier is omitted from this v2 response. | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| — | Связанные сборки | `protocol`, Derived relationship identifier is omitted from this v2 response. | `{"type":"array"}` | `[]` |
| — | Номер связанного проекта | `relationship`, Read the related resource under its own grants. | `{"default":null,"anyOf":[{"type":"integer"},{"type":"null"}]}` | `1` |
| — | Название связанного проекта | `relationship`, Read the related resource under its own grants. | `{"default":null,"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| — | Количество в связанной сборке | `relationship`, Read the related resource under its own grants. | `{"default":null,"anyOf":[{"type":"integer"},{"type":"null"}]}` | `1` |
| — | Применяемость в изделиях | `relationship`, Read the related resource under its own grants. | `{"type":"array"}` | `[]` |
| — | Исполнения | `relationship`, Read the related resource under its own grants. | `{"type":"array"}` | `[]` |
| — | Создал пользователь | `system`, System-managed audit or attribution field. | `{"default":null,"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |

#### `board.create` · Зарегистрировать плату

Register the first revision of a new board family. Kartoteka allocates the board number. An explicit Altium project name overrides the default.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `name` | Наименование | required | `{"type":"string","minLength":1,"maxLength":200}` | `"Controller PCB"` |
| `comment` | Комментарий | optional or contextual | `{"default":null,"anyOf":[{"maxLength":1000,"type":"string"},{"type":"null"}]}` | `"Reviewed in Altium"` |
| `initial_execution_description` | Описание начального исполнения | optional or contextual | `{"default":null,"anyOf":[{"maxLength":2000,"type":"string"},{"type":"null"}]}` | `"Uncoated base"` |
| `altium_project_name` | Проект Altium | optional or contextual | `{"default":null,"anyOf":[{"maxLength":200,"type":"string"},{"type":"null"}]}` | `"RobotController"` |
| `release_revision` | Ревизия выпуска (rev:) | optional or contextual | `{"default":null,"anyOf":[{"maxLength":20,"pattern":"^\\d+(?:\\.\\d+)*$","type":"string"},{"type":"null"}]}` | `"1.2"` |
| `altium_link` | Ссылка Altium | optional or contextual | `{"default":null,"anyOf":[{"maxLength":500,"type":"string"},{"type":"null"}]}` | `"https://design.example.invalid/object/123"` |
| `legacy_designation` | Ранее выданное обозначение | optional or contextual | `{"default":null,"anyOf":[{"maxLength":100,"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| `textolite_name` | Наименование текстолита | optional or contextual | `{"default":null,"anyOf":[{"maxLength":200,"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| `revision_name` | Название ревизии | optional or contextual | `{"default":null,"anyOf":[{"maxLength":200,"type":"string"},{"type":"null"}]}` | `"Prototype B"` |

#### `board.create_revision` · Создать новую ревизию

Create the next revision of the selected family. The source revision keeps its status. An omitted or null Altium project name inherits the source name.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `altium_project_name` | Проект Altium | optional or contextual | `{"default":null,"anyOf":[{"maxLength":200,"type":"string"},{"type":"null"}]}` | `"RobotController"` |
| `release_revision` | Ревизия выпуска (rev:) | optional or contextual | `{"default":null,"anyOf":[{"maxLength":20,"pattern":"^\\d+(?:\\.\\d+)*$","type":"string"},{"type":"null"}]}` | `"1.2"` |

#### `board.update` · Изменить ревизию и начальное исполнение

Edit the exact revision. Set the base execution description on the revision itself.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `name` | Наименование | optional or contextual | `{"type":"string","minLength":1,"maxLength":200}` | `"Controller PCB"` |
| `quantity_stock` | На складе | optional or contextual | `{"type":"integer","minimum":0,"maximum":999999}` | `0` |
| `quantity_ordered` | Заказано | optional or contextual | `{"type":"integer","minimum":0,"maximum":999999}` | `0` |
| `quantity_production` | В производстве | optional or contextual | `{"type":"integer","minimum":0,"maximum":999999}` | `0` |
| `comment` | Комментарий | optional or contextual | `{"anyOf":[{"maxLength":1000,"type":"string"},{"type":"null"}]}` | `"Reviewed in Altium"` |
| `initial_execution_description` | Описание начального исполнения | optional or contextual | `{"anyOf":[{"maxLength":2000,"type":"string"},{"type":"null"}]}` | `"Uncoated base"` |
| `altium_project_name` | Проект Altium | optional or contextual | `{"anyOf":[{"maxLength":200,"type":"string"},{"type":"null"}]}` | `"RobotController"` |
| `release_revision` | Ревизия выпуска (rev:) | optional or contextual | `{"anyOf":[{"maxLength":20,"pattern":"^\\d+(?:\\.\\d+)*$","type":"string"},{"type":"null"}]}` | `"1.2"` |
| `altium_link` | Ссылка Altium | optional or contextual | `{"anyOf":[{"maxLength":500,"type":"string"},{"type":"null"}]}` | `"https://design.example.invalid/object/123"` |
| `legacy_designation` | Ранее выданное обозначение | optional or contextual | `{"anyOf":[{"maxLength":100,"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| `textolite_name` | Наименование текстолита | optional or contextual | `{"anyOf":[{"maxLength":200,"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| `revision_name` | Название ревизии | optional or contextual | `{"anyOf":[{"maxLength":200,"type":"string"},{"type":"null"}]}` | `"Prototype B"` |

#### `board.update_family` · Изменить семейство плат

Change the name or designation shared across revisions in a board family.

`[{"when":{"side_effect":"renumber_family"},"required_action_grants":{"board.renumber_family":["board_number"]}},{"when":{"side_effect":"clear_manual_designation"},"required_action_grants":{"board.update":["legacy_designation"]}}]`

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `name` | Наименование | optional or contextual | `{"type":"string","minLength":1,"maxLength":200}` | `"Controller PCB"` |
| `designation` | Обозначение | optional or contextual | `{"type":"string","minLength":1,"maxLength":100}` | `"ТРЛЕ.Э123.99.01"` |

#### `board.renumber` · Вручную изменить номер платы или ревизии

Change an individual unregistered board or revision number after checking uniqueness.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `board_number` | Номер платы | optional or contextual | `{"type":"integer","minimum":1,"maximum":99}` | `1` |
| `revision` | Номер ревизии в картотеке | optional or contextual | `{"type":"integer","minimum":0,"maximum":9}` | `0` |

#### `board.renumber_family` · Изменить номер семейства плат

Renumber every revision of a board family while preserving registered designations and links.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `board_number` | Номер платы | required | `{"type":"integer","minimum":1,"maximum":99}` | `1` |

#### `board.renumber_registered_revision` · Изменить номер ревизии платы ЕСКД

Change a registered board revision number without changing its family number or ESKD designations.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `revision` | Номер ревизии в картотеке | required | `{"type":"integer","minimum":0,"maximum":9}` | `0` |

#### `board.set_status` · Перевести плату в другой статус

Apply a valid board status transition with the corresponding field grant.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `status` | Статус платы | required | `{"type":"string","enum":["development","ordered","received","production","archive"]}` | `"development"` |

#### `board.create_textolite` · Назначить обозначение текстолита

Classify the PCB from its construction parameters and allocate an ESKD serial number.

`[{"when":{"base_type":"rigid"},"required":["side_type"]},{"when":{"base_type":"flexible"},"required":["contour_type"]},{"when":{"side_type":"multi"},"required":["layer_count","width_mm"],"minimum":{"layer_count":3}},{"when":{"contour_type":"straight"},"required":["width_mm"]},{"when":{"contour_type":"curved"},"required":["side_type","contour_convexity"]}]`

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `base_type` | Тип основания | required | `{"type":"string","enum":["rigid","flexible"]}` | `"rigid"` |
| `contour_type` | Форма контура | optional or contextual | `{"default":null,"anyOf":[{"enum":["straight","curved"],"type":"string"},{"type":"null"}]}` | `"straight"` |
| `side_type` | Слойность | optional or contextual | `{"default":null,"anyOf":[{"enum":["single","double","multi"],"type":"string"},{"type":"null"}]}` | `"single"` |
| `layer_count` | Число слоёв | optional or contextual | `{"default":null,"anyOf":[{"minimum":1,"type":"integer"},{"type":"null"}]}` | `1` |
| `contour_convexity` | Выпуклость контура | optional or contextual | `{"default":null,"anyOf":[{"enum":["convex","concave"],"type":"string"},{"type":"null"}]}` | `"convex"` |
| `width_mm` | Ширина, мм | optional or contextual | `{"default":null,"anyOf":[{"type":"number"},{"pattern":"^(?!^[-+.]*$)[+-]?0*\\d*\\.?\\d*$","type":"string"},{"type":"null"}]}` | `1` |

### `board_execution` · Номерные исполнения плат

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `fields.description` | Описание | read, `create`, `update`, `business` | `{"type":"string"}` | `"Synthetic demonstration"` |
| `fields.execution_number` | Номер исполнения | read, `update`, `business` | `{"type":"integer"}` | `1` |
| `fields.designation` | Обозначение | read, `computed`, Calculated or allocated by Kartoteka. | `{"type":"string"}` | `"ТРЛЕ.Э123.99.01"` |
| `fields.created_at` | Создано | read, `system`, System-managed audit or attribution field. | `{"type":"string","format":"date-time"}` | `"2026-01-15T10:00:00Z"` |
| `fields.updated_at` | Изменено | read, `system`, System-managed audit or attribution field. | `{"type":"string","format":"date-time"}` | `"2026-01-15T10:00:00Z"` |
| `fields.board_id` | Ревизия платы | read, `reference`, Set this relationship through its owner or composition action. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `id` | Идентификатор | `protocol`, Envelope identifier assigned by the server. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| — | Применяемость в изделиях | `relationship`, Read the related resource under its own grants. | `{"type":"array"}` | `[]` |
| — | Создал пользователь | `system`, System-managed audit or attribution field. | `{"default":null,"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |

#### `board_execution.create` · Создать исполнение платы

Create a numbered board execution. Kartoteka allocates a suffix from 01 through 99.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `description` | Описание | required | `{"type":"string","minLength":1,"maxLength":2000}` | `"Synthetic demonstration"` |

#### `board_execution.update` · Изменить исполнение платы

Edit a numbered execution. A replacement number must be available. Edit base execution details on the board revision.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `execution_number` | Номер исполнения | optional or contextual | `{"type":"integer","minimum":1,"maximum":99}` | `1` |
| `description` | Описание | optional or contextual | `{"type":"string","minLength":1,"maxLength":2000}` | `"Synthetic demonstration"` |

### `product` · Карточки изделий

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `fields.decimal_number` | Децимальный номер изделия | read, `create`, `update`, `business` | `{"type":"string"}` | `"LAB-123"` |
| `fields.name` | Наименование | read, `create`, `update`, `business` | `{"type":"string"}` | `"Controller PCB"` |
| `fields.created_at` | Создано | read, `system`, System-managed audit or attribution field. | `{"type":"string","format":"date-time"}` | `"2026-01-15T10:00:00Z"` |
| `fields.updated_at` | Изменено | read, `system`, System-managed audit or attribution field. | `{"type":"string","format":"date-time"}` | `"2026-01-15T10:00:00Z"` |
| `fields.registry_entry_id` | Связанная запись ЕСКД | read, `reference`, Set this relationship through its owner or composition action. | `{"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `id` | Идентификатор | `protocol`, Envelope identifier assigned by the server. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `project_id` | Проект | `protocol`, Envelope identifier assigned by the server. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |

#### `product.create` · Создать карточку изделия

Create a product with an available decimal number. Kartoteka creates the associated registry entry.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `decimal_number` | Децимальный номер изделия | required | `{"type":"string","minLength":1,"maxLength":100}` | `"LAB-123"` |
| `name` | Наименование | required | `{"type":"string","minLength":1,"maxLength":200}` | `"Controller PCB"` |

#### `product.update` · Изменить карточку изделия

Edit product metadata and synchronize the associated registry entry.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `decimal_number` | Децимальный номер изделия | optional or contextual | `{"type":"string","minLength":1,"maxLength":100}` | `"LAB-123"` |
| `name` | Наименование | optional or contextual | `{"type":"string","minLength":1,"maxLength":200}` | `"Controller PCB"` |

#### `product.add_assembly` · Включить сборку в изделие

Associate an assembly with a product. Creating missing legacy board links also requires product_board.add grants for board_id and quantity.

`[{"when":{"side_effect":"add_product_board"},"required_action_grants":{"product_board.add":["board_id","quantity"]}}]`

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `assembly_id` | Связанная сборка | required | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |

### `product_board` · Позиции плат в изделии

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `fields.quantity` | Количество | read, `add`, `set_quantity`, `business` | `{"type":"integer"}` | `1` |
| `fields.created_at` | Создано | read, `system`, System-managed audit or attribution field. | `{"type":"string","format":"date-time"}` | `"2026-01-15T10:00:00Z"` |
| `fields.product_id` | Изделие | read, `reference`, Set this relationship through its owner or composition action. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `fields.board_id` | Ревизия платы | read, `add`, `remove`, `reference` | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `fields.execution_id` | Исполнение | read, `add`, `remove`, `reference` | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `id` | Идентификатор | `protocol`, Envelope identifier assigned by the server. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `project_id` | Проект | `protocol`, Envelope identifier assigned by the server. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| — | Связанная сборка | `protocol`, Derived relationship identifier is omitted from this v2 response. | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| — | Связанные сборки | `protocol`, Derived relationship identifier is omitted from this v2 response. | `{"type":"array"}` | `[]` |
| — | Номер связанного проекта | `relationship`, Read the related resource under its own grants. | `{"type":"integer"}` | `1` |
| — | Название связанного проекта | `relationship`, Read the related resource under its own grants. | `{"type":"string"}` | `"Synthetic value"` |
| — | Номер платы | `relationship`, Read the related resource under its own grants. | `{"type":"integer"}` | `1` |
| — | Наименование | `relationship`, Read the related resource under its own grants. | `{"type":"string"}` | `"Controller PCB"` |
| — | Номер ревизии в картотеке | `relationship`, Read the related resource under its own grants. | `{"type":"integer"}` | `1` |
| — | Обозначение сборки | `relationship`, Read the related resource under its own grants. | `{"type":"string"}` | `"Synthetic value"` |
| — | Обозначение текстолита | `relationship`, Read the related resource under its own grants. | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| — | Проект Altium | `relationship`, Read the related resource under its own grants. | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"RobotController"` |
| — | Номер исполнения | `relationship`, Read the related resource under its own grants. | `{"default":null,"anyOf":[{"type":"integer"},{"type":"null"}]}` | `1` |
| — | Обозначение связанного исполнения | `relationship`, Read the related resource under its own grants. | `{"default":null,"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| — | Описание связанного исполнения | `relationship`, Read the related resource under its own grants. | `{"default":null,"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |

#### `product_board.add` · Добавить плату в изделие

Add an exact board revision to a product. A supplied execution must belong to that revision. Omission selects the base execution.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `board_id` | Ревизия платы | required | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `execution_id` | Исполнение | optional or contextual | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `quantity` | Количество | optional or contextual | `{"type":"integer","minimum":1,"maximum":999999,"default":1}` | `1` |

#### `product_board.set_quantity` · Изменить количество в позиции

Change the quantity on the specified position for an exact board revision and execution.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `quantity` | Количество | required | `{"type":"integer","minimum":1,"maximum":999999}` | `1` |

#### `product_board.remove` · Убрать плату из изделия

Remove the specified board and execution association from a product; both objects remain.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `board_id` | Ревизия платы | required | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `execution_id` | Исполнение | optional or contextual | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |

### `eskd_entry` · Реестр ЕСКД: комплексы, изделия, сборки, детали и платы

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `fields.entity_type` | Тип объекта ЕСКД | read, `create`, `move_or_retype`, `business` | `{"type":"string","enum":["complex","product","assembly","detail","board"]}` | `"detail"` |
| `fields.numbering` | Тип нумерации | read, `create`, `assign_designations`, `business` | `{"type":"string","enum":["eskd","sketch"]}` | `"eskd"` |
| `fields.name` | Наименование | read, `create`, `update`, `business` | `{"type":"string"}` | `"Controller PCB"` |
| `fields.internal_designation` | Внутреннее обозначение | read, `create`, `update`, `business` | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| `fields.sketch_designation` | Эскизный номер | read, `create`, `assign_designations`, `business` | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"LAB-123"` |
| `fields.surname` | Кто выдал номер | read, `create`, `update`, `business` | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| `fields.comment` | Комментарий | read, `create`, `update`, `business` | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Reviewed in Altium"` |
| `fields.issued_on` | Дата выдачи | read, `update`, `business` | `{"default":null,"anyOf":[{"format":"date","type":"string"},{"type":"null"}]}` | `"2026-01-15"` |
| `fields.board_number` | Номер платы | read, `computed`, Calculated or allocated by Kartoteka. | `{"anyOf":[{"type":"integer"},{"type":"null"}]}` | `1` |
| `fields.created_at` | Создано | read, `system`, System-managed audit or attribution field. | `{"type":"string","format":"date-time"}` | `"2026-01-15T10:00:00Z"` |
| `fields.updated_at` | Изменено | read, `system`, System-managed audit or attribution field. | `{"type":"string","format":"date-time"}` | `"2026-01-15T10:00:00Z"` |
| `fields.parent_id` | Входит в состав | read, `create`, `update`, `reference` | `{"anyOf":[{"type":"string","format":"uuid"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `fields.product_id` | Изделие | read, `reference`, Set this relationship through its owner or composition action. | `{"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `fields.board_id` | Ревизия платы | read, `reference`, Set this relationship through its owner or composition action. | `{"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `id` | Идентификатор | `protocol`, Envelope identifier assigned by the server. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `project_id` | Проект | `move_or_retype`, `protocol`, Envelope identifier assigned by the server. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| — | Номер связанного проекта | `relationship`, Read the related resource under its own grants. | `{"type":"integer"}` | `1` |
| — | Название связанного проекта | `relationship`, Read the related resource under its own grants. | `{"type":"string"}` | `"Synthetic value"` |
| — | Родительская запись | `relationship`, Read the related resource under its own grants. | `{"anyOf":[{"type":"object"},{"type":"null"}]}` | `null` |
| — | Исполнения | `relationship`, Read the related resource under its own grants. | `{"type":"array"}` | `[]` |
| — | Набор обозначений | `assign_designations`, `relationship`, Read the related resource under its own grants. | `{"type":"array"}` | `[{"kind": "main", "code": "725135", "serial_number": 1}]` |
| — | Коды классов ЕСКД | `relationship`, Read the related resource under its own grants. | `{"type":"array"}` | `[]` |
| — | Создал пользователь | `system`, System-managed audit or attribution field. | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |

#### `eskd_entry.create` · Создать запись ЕСКД

Create a registry entry and allocate its serial number. Sketch numbering is available for products and assemblies. Assign the PCB designation separately.

`[{"when":{"entity_type":"board"},"required":["assembly_code"]},{"when":{"side_effect":"add_product_board"},"required_action_grants":{"product_board.add":["board_id","quantity"]}},{"when":{"side_effect":"add_assembly_board"},"required_action_grants":{"assembly_composition.replace":["items","items.board_id","items.quantity"]}},{"when":{"entity_type":["product","assembly"],"numbering":"sketch"},"required":["sketch_designation"]},{"when":{"entity_type":["complex","product","assembly","detail"],"numbering":"eskd"},"required":["code"]}]`

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `entity_type` | Тип объекта ЕСКД | required | `{"type":"string","enum":["complex","product","assembly","detail","board"]}` | `"detail"` |
| `numbering` | Тип нумерации | optional or contextual | `{"type":"string","enum":["eskd","sketch"],"default":"eskd"}` | `"eskd"` |
| `name` | Наименование | required | `{"type":"string","minLength":1,"maxLength":255}` | `"Controller PCB"` |
| `internal_designation` | Внутреннее обозначение | optional or contextual | `{"default":null,"anyOf":[{"maxLength":100,"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| `surname` | Кто выдал номер | optional or contextual | `{"default":null,"anyOf":[{"maxLength":100,"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| `code` | Код ЕСКД | optional or contextual | `{"default":null,"anyOf":[{"pattern":"^\\d{6}$","type":"string"},{"type":"null"}]}` | `"725135"` |
| `assembly_code` | Код ЕСКД сборки платы | optional or contextual | `{"default":null,"anyOf":[{"pattern":"^\\d{6}$","type":"string"},{"type":"null"}]}` | `"468365"` |
| `sketch_designation` | Эскизный номер | optional or contextual | `{"default":null,"anyOf":[{"maxLength":100,"type":"string"},{"type":"null"}]}` | `"LAB-123"` |
| `parent_id` | Входит в состав | optional or contextual | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `comment` | Комментарий | optional or contextual | `{"default":null,"anyOf":[{"maxLength":2000,"type":"string"},{"type":"null"}]}` | `"Reviewed in Altium"` |
| `release_revision` | Ревизия выпуска (rev:) | optional or contextual | `{"default":null,"anyOf":[{"maxLength":20,"pattern":"^\\d+(?:\\.\\d+)*$","type":"string"},{"type":"null"}]}` | `"1.2"` |

#### `eskd_entry.update` · Изменить сведения записи ЕСКД

Edit registry metadata. The allowed parent depends on the entry type and project. The issue date applies to ESKD numbering.

`[{"when":{"side_effect":"add_product_board"},"required_action_grants":{"product_board.add":["board_id","quantity"]}}]`

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `name` | Наименование | optional or contextual | `{"type":"string","minLength":1,"maxLength":255}` | `"Controller PCB"` |
| `internal_designation` | Внутреннее обозначение | optional or contextual | `{"anyOf":[{"maxLength":100,"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| `surname` | Кто выдал номер | optional or contextual | `{"anyOf":[{"maxLength":100,"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |
| `comment` | Комментарий | optional or contextual | `{"anyOf":[{"maxLength":2000,"type":"string"},{"type":"null"}]}` | `"Reviewed in Altium"` |
| `issued_on` | Дата выдачи | optional or contextual | `{"anyOf":[{"format":"date","type":"string"},{"type":"null"}]}` | `"2026-01-15"` |
| `parent_id` | Входит в состав | optional or contextual | `{"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |

#### `eskd_entry.assign_designations` · Изменить нумерацию и обозначения

Change numbering or designations. Kartoteka verifies designation types and uniqueness. Removal requires grants for the stored kind, code and serial number.

`[{"when":{"removes_existing_designation":true},"required_grants":["designations.kind","designations.code","designations.serial_number"]}]`

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `numbering` | Тип нумерации | optional or contextual | `{"type":"string","enum":["eskd","sketch"]}` | `"eskd"` |
| `sketch_designation` | Эскизный номер | optional or contextual | `{"anyOf":[{"maxLength":100,"type":"string"},{"type":"null"}]}` | `"LAB-123"` |
| `designations` | Набор обозначений | optional or contextual | `{"type":"array","maxItems":3}` | `[{"kind": "main", "code": "725135", "serial_number": 1}]` |
| `designations.kind` | Вид обозначения | required | `{"type":"string","enum":["main","assembly","pcb"]}` | `"main"` |
| `designations.code` | Код ЕСКД | required | `{"type":"string","pattern":"^\\d{6}$"}` | `"725135"` |
| `designations.serial_number` | Порядковый номер ЕСКД | required | `{"type":"integer","minimum":1,"maximum":999}` | `1` |

#### `eskd_entry.move_or_retype` · Перенести запись в другой проект или изменить тип

Move a registry entry or change its type subject to source and destination access and domain rules.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `project_id` | Проект | optional or contextual | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `entity_type` | Тип объекта ЕСКД | optional or contextual | `{"type":"string","enum":["complex","product","assembly","detail","board"]}` | `"detail"` |

### `designation` · Обозначения ЕСКД

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `fields.kind` | Вид обозначения | read, `business`, Calculated or allocated by Kartoteka. | `{"type":"string"}` | `"Synthetic value"` |
| `fields.code` | Код ЕСКД | read, `update`, `business` | `{"type":"string"}` | `"725135"` |
| `fields.serial_number` | Порядковый номер ЕСКД | read, `update`, `business` | `{"type":"integer"}` | `1` |
| `fields.designation` | Обозначение | read, `computed`, Calculated or allocated by Kartoteka. | `{"type":"string"}` | `"ТРЛЕ.Э123.99.01"` |
| `fields.entry_id` | Запись ЕСКД | read, `reference`, Set this relationship through its owner or composition action. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `id` | Идентификатор | `protocol`, Envelope identifier assigned by the server. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |

#### `designation.update` · Изменить код или порядковый номер

Change the code or serial number of an existing designation, subject to uniqueness checks.

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `code` | Код ЕСКД | optional or contextual | `{"type":"string","pattern":"^\\d{6}$"}` | `"725135"` |
| `serial_number` | Порядковый номер ЕСКД | optional or contextual | `{"type":"integer","minimum":1,"maximum":999}` | `1` |

### `eskd_execution` · Исполнения изделий и сборок ЕСКД

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `fields.execution_number` | Номер исполнения | read, `create`, `update`, `business` | `{"type":"integer"}` | `1` |
| `fields.name` | Наименование | read, `create`, `update`, `business` | `{"type":"string"}` | `"Controller PCB"` |
| `fields.comment` | Комментарий | read, `create`, `update`, `business` | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Reviewed in Altium"` |
| `fields.issued_on` | Дата выдачи | read, `create`, `update`, `business` | `{"anyOf":[{"format":"date","type":"string"},{"type":"null"}]}` | `"2026-01-15"` |
| `fields.designation` | Обозначение | read, `computed`, Calculated or allocated by Kartoteka. | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"ТРЛЕ.Э123.99.01"` |
| `fields.entry_id` | Запись ЕСКД | read, `reference`, Set this relationship through its owner or composition action. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `id` | Идентификатор | `protocol`, Envelope identifier assigned by the server. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |

#### `eskd_execution.create` · Создать исполнение ЕСКД

Create a saved execution for a product or assembly. Supply the product execution name. An assembly execution derives its name from the parent.

`[{"when":{"target_entity_type":"product"},"required":["name"],"excluded":["comment"]},{"when":{"target_entity_type":"assembly"},"excluded":["name"]}]`

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `execution_number` | Номер исполнения | required | `{"type":"integer","minimum":1,"maximum":99}` | `1` |
| `name` | Наименование | optional or contextual | `{"type":"string","minLength":1,"maxLength":255}` | `"Controller PCB"` |
| `comment` | Комментарий | optional or contextual | `{"default":null,"anyOf":[{"maxLength":2000,"type":"string"},{"type":"null"}]}` | `"Reviewed in Altium"` |
| `issued_on` | Дата выдачи | optional or contextual | `{"default":null,"anyOf":[{"format":"date","type":"string"},{"type":"null"}]}` | `"2026-01-15"` |

#### `eskd_execution.update` · Изменить исполнение ЕСКД

Edit the execution and use an available suffix. The product form allows the name. The assembly form allows the comment.

`[{"when":{"target_entity_type":"product"},"excluded":["comment"]},{"when":{"target_entity_type":"assembly"},"excluded":["name"]}]`

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `execution_number` | Номер исполнения | optional or contextual | `{"type":"integer","minimum":1,"maximum":99}` | `1` |
| `name` | Наименование | optional or contextual | `{"type":"string","minLength":1,"maxLength":255}` | `"Controller PCB"` |
| `comment` | Комментарий | optional or contextual | `{"anyOf":[{"maxLength":2000,"type":"string"},{"type":"null"}]}` | `"Reviewed in Altium"` |
| `issued_on` | Дата выдачи | optional or contextual | `{"anyOf":[{"format":"date","type":"string"},{"type":"null"}]}` | `"2026-01-15"` |

### `assembly_composition` · Позиции состава сборки

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `fields.quantity` | Количество | read, `business`, Calculated or allocated by Kartoteka. | `{"type":"integer"}` | `1` |
| `fields.component_type` | Тип компонента | read, `computed`, Calculated or allocated by Kartoteka. | `{"type":"string","enum":["board","assembly"],"default":"board"}` | `"board"` |
| `fields.position` | Порядок позиции | read, `computed`, Calculated or allocated by Kartoteka. | `{"type":"integer","minimum":0}` | `0` |
| `fields.assembly_id` | Связанная сборка | read, `reference`, Set this relationship through its owner or composition action. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `fields.assembly_execution_id` | Исполнение сборки-владельца | read, `reference`, Set this relationship through its owner or composition action. | `{"anyOf":[{"type":"string","format":"uuid"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `fields.board_id` | Ревизия платы | read, `reference`, Set this relationship through its owner or composition action. | `{"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `fields.board_execution_id` | Исполнение платы | read, `reference`, Set this relationship through its owner or composition action. | `{"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `fields.nested_assembly_id` | Вложенная сборка | read, `reference`, Set this relationship through its owner or composition action. | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `fields.nested_assembly_execution_id` | Исполнение вложенной сборки | read, `reference`, Set this relationship through its owner or composition action. | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `id` | Идентификатор | `protocol`, Envelope identifier assigned by the server. | `{"type":"string","format":"uuid"}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| — | Номер связанного проекта | `relationship`, Read the related resource under its own grants. | `{"type":"integer"}` | `1` |
| — | Название связанного проекта | `relationship`, Read the related resource under its own grants. | `{"type":"string"}` | `"Synthetic value"` |
| — | Обозначение | `relationship`, Read the related resource under its own grants. | `{"type":"string"}` | `"ТРЛЕ.Э123.99.01"` |
| — | Название связанной платы | `relationship`, Read the related resource under its own grants. | `{"type":"string"}` | `"Synthetic value"` |
| — | Описание связанного исполнения | `relationship`, Read the related resource under its own grants. | `{"anyOf":[{"type":"string"},{"type":"null"}]}` | `"Synthetic value"` |

#### `assembly_composition.replace` · Заменить состав сборки

Replace positions in one execution. Omitted positions are removed only with grants for their affected fields; moving a position checks those grants too. Adding a position requires its component and quantity grants, including for the default quantity. Retained positions preserve omitted values. Supply position IDs for repeated components.

`[{"when":{"execution_id":null},"minimum":{"items.quantity":1}},{"when":{"items.id":null},"exactly_one":["items.board_id","items.nested_assembly_id"]},{"when":{"items.id":"existing_position_id"},"id_scope":"selected_execution","omitted_fields":"preserve"},{"when":{"position_effect":"create"},"required_grants":["items.quantity"]},{"when":{"side_effect":"legacy_board_membership_change"},"required_grants":["items.quantity"]},{"when":{"side_effect":"reparent_board_entry"},"required_action_grants":{"eskd_entry.update":["parent_id"]}},{"when":{"side_effect":"add_product_board"},"required_action_grants":{"product_board.add":["board_id","quantity"]}}]`

| JSON path | UI label | Eligibility | Type and constraints | Example |
|---|---|---|---|---|
| `execution_id` | Исполнение | optional or contextual | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `items` | Состав исполнения | required | `{"type":"array","maxItems":1000}` | `[{"board_id": "62dff358-9ca7-4295-89d1-1b05a58e0d70", "quantity": 2}]` |
| `items.id` | Идентификатор существующей позиции | optional or contextual | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `items.board_id` | Ревизия платы | optional or contextual | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `items.board_execution_id` | Исполнение платы | optional or contextual | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `items.nested_assembly_id` | Вложенная сборка | optional or contextual | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `items.nested_assembly_execution_id` | Исполнение вложенной сборки | optional or contextual | `{"default":null,"anyOf":[{"format":"uuid","type":"string"},{"type":"null"}]}` | `"62dff358-9ca7-4295-89d1-1b05a58e0d70"` |
| `items.quantity` | Количество | optional or contextual | `{"type":"integer","minimum":0,"maximum":999999,"default":1}` | `0` |

#### `assembly_composition.add_legacy_board` · Добавить плату через старую связь

Use assembly_composition.replace to add a board or change its position quantity.



# PCB Kartoteka Integration API v1
## Customer integration guide

Use this API to synchronize a local catalog of boards and engineering variants, resolve the contents of an assembly, or trace a component into its direct parents. Begin with projects, then follow the typed identifiers returned by the service. The [OpenAPI 3.1 contract](../customer-openapi.json) contains the 30 supported GET operations and their schemas. The examples below use the synthetic catalog; preserve returned names, numbers and designations in their original form.

[Connection and first request](#connect) · [Engineering data model](#model) · [Worked recipes](#recipes) · [Limits and errors](#limits) · [Operations by route](#route-index) · [Field dictionary](#response-field-dictionary)

<a id="connect"></a>
## Connect and identify your scope

Set the base URL to the HTTPS origin supplied by the owner. The machine API prefix is `/api/integration/v1`. Replace `kartoteka.example.invalid` in all examples with the supplied origin. Verify its TLS certificate before sending a key. The owner chooses each key's lifetime.

Send `Authorization: Bearer <API_KEY>` and `Accept: application/json` on every API request. Full-catalog keys also cover future projects. Selected-project keys retain their assigned project UUIDs. Use `GET /api/integration/v1/projects` with the customer key to discover access. The browser visibility flag does not determine service-key scope.

| Variable | Meaning and default |
|---|---|
| `PCB_KARTOTEKA_BASE_URL` | Required origin. Set to `https://kartoteka.example.invalid`. It excludes the API prefix. |
| `PCB_KARTOTEKA_ALLOW_LAN_HTTP` | Python only. Exact value `1` enables direct HTTP to a private LAN address. Off by default. |
| `PCB_KARTOTEKA_API_TOKEN` | Owner-supplied service key. Inject into this process from a secret store, or use the Python client's hidden interactive prompt. No default. |
| `PCB_KARTOTEKA_TIMEOUT` | Python network timeout in seconds. Positive, finite number; default 15. |
| `PCB_KARTOTEKA_PAGE_SIZE` | Python page size for `pages` and `tree`: 1–200 items, default 100. |
| `PCB_KARTOTEKA_RETRIES` | Additional Python attempts on eligible transient failures: 0–5, default 2. |

For an isolated, trusted LAN approved by the installation owner, set `PCB_KARTOTEKA_BASE_URL=http://192.168.10.42:8080` to the actual gateway origin and set `PCB_KARTOTEKA_ALLOW_LAN_HTTP=1` for this Python process. The setting is off by default. It accepts literal RFC 1918 IPv4 or IPv6 ULA addresses. HTTP exposes the service key and engineering data in cleartext and provides no server authentication or protection against tampering. Use trusted HTTPS on public or untrusted networks. The reference client connects directly in LAN HTTP mode and rejects redirects.

### First GET with curl (POSIX shell)

The example expects the token in the current process environment. The shell's built-in `printf` passes the header to curl on standard input. No secret is placed in the command arguments. Keep shell tracing, HTTP tracing, verbose header logging and credentialed redirects off.

```sh
export PCB_KARTOTEKA_BASE_URL='https://kartoteka.example.invalid'
(
  set +x
  LC_ALL=C
  export LC_ALL
  case "${PCB_KARTOTEKA_API_TOKEN-}" in
    ''|*[!A-Za-z0-9._~+/=-]*) printf '%s\n' 'Missing or invalid API key' >&2; exit 2 ;;
  esac
  printf 'Authorization: Bearer %s\n' "$PCB_KARTOTEKA_API_TOKEN" |
    curl --disable --proto '=https' --silent --show-error --fail --max-time 20 \
      --header @- --header 'Accept: application/json' \
      "$PCB_KARTOTEKA_BASE_URL/api/integration/v1/projects?limit=1&offset=0"
)
```

### First GET with PowerShell 7

Use a native header dictionary and one quoted URI; the ampersand is part of the query string. The service key is already in this process's environment. Return only expected fields; avoid dumping request objects on error.

```powershell
$env:PCB_KARTOTEKA_BASE_URL = 'https://kartoteka.example.invalid'
if ($env:PCB_KARTOTEKA_API_TOKEN -cnotmatch '^[A-Za-z0-9._~+/-]+=*\z') {
    throw 'Missing or invalid API key'
}
$uri = "$env:PCB_KARTOTEKA_BASE_URL/api/integration/v1/projects?limit=1&offset=0"
$headers = @{ Authorization = 'Bearer ' + $env:PCB_KARTOTEKA_API_TOKEN; Accept = 'application/json' }
try {
    $page = Invoke-RestMethod -Uri $uri -Method Get -Headers $headers -MaximumRedirection 0 -TimeoutSec 20 -ErrorAction Stop
    if ($page.api_version -cne 'v1') { throw 'Unexpected API version' }
    $page | Select-Object api_version, total, limit, offset
    $page.items | Select-Object id, number, name
} catch {
    if ($_.Exception.Response) { throw ('HTTP ' + [int]$_.Exception.Response.StatusCode) }
    throw 'No usable API response. Check the URL, TLS, connectivity and response format.'
} finally {
    $headers.Clear()
}
```

### Use the included Python client from another service

The [Python client](../pcb_client.py) uses the standard library. Run the snippet next to that file. Supply the same two connection variables. `Client.get()` accepts an API-relative path such as `/projects` and keyword query parameters; the client adds the prefix exactly once. `Client.rows()` iterates through all pages and yields individual records. Use a single client per import job.

```python
from pcb_client import Client

client = Client()
first = client.get("/projects", limit=1, offset=0)
print(first["api_version"], first["total"])
for project in client.rows("/projects"):
    print(project["id"], project["number"], project["name"])
```

The first GET should return HTTP 200, JSON, `api_version: "v1"`, and a page. A scope with zero projects can return `items: []` and `total: 0`. Individual detail records need not contain `api_version`. API responses use `Cache-Control: no-store`. Export results may contain origin-relative resource links starting with `/api/integration/v1/`. For a raw HTTP client append these links to the origin. For the Python client remove the prefix and supply query parameters separately. A catalog field such as `altium_link` is user data; it is never a destination for an API key.

<a id="model"></a>
## Engineering data model

An **execution** (`исполнение`) is a design or configuration variant. It does not mean running a program or an individually manufactured unit. Keep identifiers from each source installation in separate namespaces. UUIDs in this guide identify objects in the synthetic catalog.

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

Sketch designations express the project, board and revision in the example sketch numbering. An ESKD designation is a formal designation associated with an engineering registry entry or board revision. A revision can be assigned a formal ESKD designation while an older revision retains a sketch designation. Read and store each revision's returned `assembly_designation` and `pcb_designation` literally. A saved PCB designation takes precedence. For a strict assembly ESKD designation such as `ТРЛЕ.468365.001` with no assigned PCB designation, `pcb_designation` is `null`. Sketch and older formats follow their own display rules.

For a board revision `comment` is its general description. `initial_execution_description` describes only its base execution. A numbered board execution has its own `description`. Do not fill an empty or null base description using the board `comment`. Saved registry executions have their own `name` and `comment`. The API displays execution 1 with `-01`. The base uses its unsuffixed designation, with no `-00`.

The synthetic project 801 board revision `afc01c00-71c3-514c-8f65-97a36020b8a6` has `comment: "Общее примечание: плата питания, ревизия 0."` while its base has `description: null` and `designation: "ТРЛЕ.468365.001"`. Its numbered execution 1 has UUID `cc40e79b-9bc0-5a1f-bab8-d89ab8f93b95`, `designation: "ТРЛЕ.468365.001-01"`, and `description: "Питание 12 В"`. These strings are returned catalog data and are preserved exactly.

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

## Practical recipes

The examples use the included `pcb_client.py` from a terminal in the directory containing that file. `PCB_KARTOTEKA_BASE_URL` is the origin **without** the `/api/integration/v1` prefix. `PCB_KARTOTEKA_API_TOKEN` contains the key supplied by the owner through the client's secret store. The client adds the prefix and uses normal HTTPS certificate validation. Its `pages` command reads every page; `get` reads one response; `tree` follows compositions while preserving paths and occurrence IDs. Its optional `PCB_KARTOTEKA_PAGE_SIZE` is a client-side value from 1 through 200.

The examples use synthetic catalog data. The complete complex-to-board path requires a key with access to projects 801 and 802. A project-801-only key can read the project-801 examples; a 802-only key cannot access those roots. Full-catalog and selected-project keys can return different totals.

### List accessible projects and check scope

```sh
python pcb_client.py pages /projects
```

Use the returned `id` values to request individual projects, and compare their `number` values with the scope arranged with the owner. In the synthetic example a full key returns 801 `Питание`, 802 `Управление`, and 803 `Связь`. Project 803 has `is_visible: false`, but a key that includes it can read it. Its example UUID is `00ea8a0e-aa6f-5002-9667-fc9f01da3018`. A key restricted to 801 and 802 receives `404` on `/projects/00ea8a0e-aa6f-5002-9667-fc9f01da3018` in that sample catalog.

### Read a family, its revisions and board executions

Project 801 has UUID `167b8dc3-87b3-5880-89e1-f31c60ffcd94`. Board family `1` groups its board revisions. A numbered execution belongs to one exact revision.

```sh
python pcb_client.py pages /projects/167b8dc3-87b3-5880-89e1-f31c60ffcd94/board-families
python pcb_client.py pages /projects/167b8dc3-87b3-5880-89e1-f31c60ffcd94/board-families/1
python pcb_client.py get /boards/afc01c00-71c3-514c-8f65-97a36020b8a6
python pcb_client.py pages /boards/afc01c00-71c3-514c-8f65-97a36020b8a6/executions
```

The accepted family has revision 0 `afc01c00-71c3-514c-8f65-97a36020b8a6` and revision 1 `e13c34a2-06d1-5c31-a86f-c15f6bb3c41d`, each with base and numbered executions 1–4, plus revision 2 `ac17df0b-ddf8-56e6-b322-f514e75095d2` with only base. The board detail includes saved numbered executions. The execution page also includes the implicit base. Use the returned `id` and `execution_number` for each selected revision and execution.

### Compare base and numbered assembly compositions

```sh
python pcb_client.py pages /assemblies/a24c7b03-6217-54d1-b95c-e524bac18b9b/composition
python pcb_client.py pages /assembly-executions entry_id=a24c7b03-6217-54d1-b95c-e524bac18b9b
python pcb_client.py pages /assembly-executions/2d5777d1-6e4f-55dc-aff5-c4465df51064/composition
python pcb_client.py pages /assemblies/a24c7b03-6217-54d1-b95c-e524bac18b9b/composition execution_id=2d5777d1-6e4f-55dc-aff5-c4465df51064
```

The last two requests address the same selected composition. Treat the base and selected responses as separate effective sets. The base composition contains two occurrences of revision `afc01c00-71c3-514c-8f65-97a36020b8a6`: `position_id` `6c4e5dd3-fcec-54c7-9d45-43470497b45a` selects base, quantity 1; `dba8c000-c564-5794-ac33-88ccf85f9cca` selects execution 01, quantity 2. Store both.

### Traverse nested assemblies and preserve zero quantities

```sh
python pcb_client.py tree assembly c653d7a6-32c3-501c-9da7-185e92c9437b --execution f82c5fa9-dbf0-5197-8595-19f7bd84334a
```

The output contains an independent path for every occurrence. Keep `position_id`, parent and selected component for each step. The example execution contains two occurrences of the same nested `Модуль защиты` assembly, selecting its executions 02 and 01, each quantity 1. Position `a100c3a1-ec59-5d75-9357-2127e6dd2686` selects execution 01 of `Плата фильтра` with `quantity: 0`. Keep that occurrence and its zero path total. The client carries `null` forward when a quantity on a path is unknown and guards against cycles on the current path.

### Traverse a complex through a product and nested assemblies to a board

```sh
python pcb_client.py tree complex d5d0ad60-4c6b-5d3e-94d7-2425234c9736
```

The following is one path in the accepted synthetic catalog. Retrieve all pages and preserve all other occurrences too.

| Direct request, relative to the API prefix | One returned child | Child execution number | Quantity |
| --- | --- | --- | --- |
| `/complexes/d5d0ad60-4c6b-5d3e-94d7-2425234c9736/composition` | Product `Шкаф управления`, UUID `62966088-b8df-5d64-8e9c-2c683bfbc310` | `null` | `null` |
| `/products/62966088-b8df-5d64-8e9c-2c683bfbc310/composition` | Assembly `Блок управления`, UUID `8da411ff-55fd-579e-82c3-7dd715c22f20` | `null` | `null` |
| `/assemblies/8da411ff-55fd-579e-82c3-7dd715c22f20/composition` | `Модуль питания`, execution 01 | 1 | 1 |
| `/assembly-executions/f82c5fa9-dbf0-5197-8595-19f7bd84334a/composition` | `Модуль защиты`, execution 02 | 2 | 1 |
| `/assembly-executions/56fe6ce8-937f-55ca-a834-3b40240c4b53/composition` | `Плата питания`, revision 0, execution 04 | 4 | 1 |

The final board revision UUID is `afc01c00-71c3-514c-8f65-97a36020b8a6`. Its selected execution UUID is `1fe5afb9-8251-536e-9caf-d10eda9ac0fd`, with designation `ТРЛЕ.468365.001-04`. Because the first two links store neither execution nor quantity, the example uses the base assembly as a preview of an unspecified choice. A board quantity for the whole complex cannot be calculated from this path.

### Find direct Where Used relationships

```sh
python pcb_client.py pages /where-used/board-revision/afc01c00-71c3-514c-8f65-97a36020b8a6
python pcb_client.py pages /where-used/board-revision/afc01c00-71c3-514c-8f65-97a36020b8a6 execution_number=0
python pcb_client.py pages /where-used/board-execution/cc40e79b-9bc0-5a1f-bab8-d89ab8f93b95
python pcb_client.py pages /where-used/assembly/c653d7a6-32c3-501c-9da7-185e92c9437b
```

The first request finds direct uses of one exact revision. The second filters explicitly selected base executions. The third uses a numbered execution UUID. The fourth finds direct assembly uses. To discover higher-level uses, request Where Used for each returned parent, with appropriate cycle and depth protection. Do not infer indirect uses from a direct response.

### Read all pages consistently

```sh
python pcb_client.py pages /eskd/designations project_id=167b8dc3-87b3-5880-89e1-f31c60ffcd94
```

For direct requests, start at `offset=0` and request a `limit` from 1 to 200. Advance by the number of returned `items`, stopping at the reported total (including zero). An unexpected empty page before that boundary means the refresh is incomplete. `total` counts accessible, filtered rows before pagination. The included `Client.rows()` rejects unexpected offsets, incomplete pages or a changed total. Separate HTTP requests are separate snapshots, so even unchanged totals cannot prove that rows stayed in the same order during concurrent edits. Stage a full refresh, check stable identifiers and reconcile under the consumer's update policy. Do not delete existing consumer records merely because a changed scope or an interrupted refresh omitted them.

### Import a project partition with identity checks

This example stages board revisions for the accessible projects before a local commit. The dictionary is an in-memory staging area for the small demo. For a larger catalog, use a staging table with a unique constraint on installation and revision UUID. The same UUID can occur in many composition positions; apply this uniqueness check only to the **board revision catalog**. Use the occurrence identity described above for composition tables.

```python
from pcb_client import Client

client = Client()
staged = {}
for project in client.rows("/projects"):
    for board in client.rows("/boards", project_id=project["id"]):
        if board["project_id"] != project["id"] or board["id"] in staged:
            raise RuntimeError("Board identity changed during import; discard staging")
        staged[board["id"]] = board

# Commit the completed staging set in one local transaction.
print("Board revisions staged:", len(staged))
```

To import an assembly tree, call `tree(client, "assembly", assembly_uuid, execution_uuid)` from `pcb_client`. Omit the fourth argument for the base view. Each output row retains its path and the selection basis used for intermediate assemblies. Traversal stops on a cycle, a depth of 32 or more at expansion, or more than 5,000 occurrences. If it stops, discard that incomplete traversal.


<a id="limits"></a>

## Limits, failures, and synchronization

Default application limits are 120 requests per minute for most operations and 30 per minute for each of the three export operations. These counters are scoped to a service key and route within an application process. A gateway can apply additional shared limits. Confirm them with the operator, pace requests, and bound concurrency.

The operator can configure a shared quota for all integration keys, for example 10,000 admitted, audited requests per UTC calendar day. Admission occurs after the key and minute limit are checked and before catalog reading. An admitted request consumes one unit even if it later returns 404 or times out. A quota-exhausted response is HTTP 429 with a `detail` field and a numeric `Retry-After` in seconds until 00:00 UTC. Schedule remaining work after that instant. An application minute-limit response uses an `error` field. Gateway responses can use a different body. Honor `Retry-After` wherever present.

The API records admissions. Audit unavailability or capacity exhaustion can cause HTTP 503 with `Retry-After: 1`. Example settings are 125,000 records, 64 MiB with indexes, and 90 days of retention. For repeated 503 responses, stop the job and report its time, route and HTTP status to the owner. Resetting the daily request count does not resolve an audit or database failure.

| Outcome | Meaning and client action |
| --- | --- |
| 200 with an empty `items` array | No accessible matches, or the requested offset is past the end. Compare `total`, `offset` and filters. An empty page does not prove deletion. |
| 401 | An API key is missing, invalid, expired or revoked, or a browser JWT was used. The application returns `WWW-Authenticate: Bearer`. Stop retrying with the same credential and ask the owner to check it. |
| 404 | An object or execution is absent, belongs to another object, has an inappropriate type, or is outside the key scope. Verify type and UUID with the owner. The API does not reveal which explanation applies. |
| 405 | The method is unsupported. Customer operations use GET. |
| 413 | A project export exceeds its bound. Board export is bounded by 10,000 revisions and 20,000 total revision and numbered-execution rows. Catalog project export is bounded by 10,000 combined registry, product and saved-execution records. Use the paginated routes. |
| 422 | A UUID, type, enum, range, search length or filter combination is invalid. Schema validation can return an array in `detail`; combination validation can return a string. Correct the input before retrying. |
| 429 | Rate or daily quota exceeded. Respect `Retry-After`, reduce concurrency and postpone the job when the delay is long. |
| 500, 502, 503, 504 | An application, gateway, database or audit operation failed. Retry an idempotent GET a bounded number of times with delay. Stop and contact the owner when failures persist. |
| Redirect, HTML, unexpected 403 | The request may have reached an unexpected route or gateway policy. Stop and check the URL with the owner. Do not follow a redirect with the bearer credential. |

A connection timeout, DNS error, refused connection, incomplete response, and TLS certificate verification failure are transport failures and do not supply a valid HTTP status from the API. An HTTP error has an actual response status. Keep certificate validation enabled and verify the exact IP or hostname. Never accept a broken or partial JSON document as a successful response. Do not include an API key, authorization header, proxy credentials, or environment dump in diagnostics.

The included `pcb_client.py` uses normal Python TLS verification, rejects redirects, and has bounded retries. Set `PCB_KARTOTEKA_RETRIES` to an integer from 0 to 5; its default is 2. For 429, 500, 502, 503 and 504 it uses exponential delay. It honors numeric `Retry-After` values up to 60 seconds. A longer or unparseable value stops the example and asks the caller to defer rather than retry early. A 429 without the header gets a 60-second delay. Repeated failures stop with a sanitized error. An interrupted or timed-out request may still consume quota.

Each individual request is read using a consistent read-only snapshot. Separate requests, including successive pages or exports, do not share a snapshot. Equal `total` values across pages do not prove their records stayed unchanged. API v1 has no global snapshot token, deletion feed or guaranteed incremental change cursor.

For a full refresh, stage records separately from the last successful local version. Read accessible projects and each required page in documented order with `limit` and `offset`. Check the reported offsets and totals, expected identity uniqueness and cross-references. The maximum offset for one request is 1,000,000; partition by supported filters if needed. If a page is incomplete or changes during traversal, stop and retry the full partition or arrange a stable read window. Only publish the staged accessible projection after a complete consistent pass. A missing item may have become inaccessible or moved during a concurrent edit. Use an agreed policy before deleting it from the consumer system.

The sample `Client.rows()` checks page size, offset, total and unchanged total. It cannot detect all concurrent replacements or reordering when the total remains equal. Preserve `0`, `false`, empty string, `null`, absent fields and empty arrays as distinct states.

<a id="route-index"></a>
## Operations by route

Paths below are relative to `/api/integration/v1`. Each entry links to its parameter table, response fields and a complete request/response example.

1. [`GET /projects`](#operation-01)
2. [`GET /projects/{project_id}`](#operation-02)
3. [`GET /boards`](#operation-03)
4. [`GET /boards/{board_id}`](#operation-04)
5. [`GET /projects/{project_id}/boards`](#operation-05)
6. [`GET /projects/{project_id}/export`](#operation-06)
7. [`GET /projects/{project_id}/board-families`](#operation-07)
8. [`GET /projects/{project_id}/board-families/{board_number}`](#operation-08)
9. [`GET /boards/{board_id}/executions`](#operation-09)
10. [`GET /assemblies`](#operation-10)
11. [`GET /assemblies/{object_id}`](#operation-11)
12. [`GET /products`](#operation-12)
13. [`GET /products/{object_id}`](#operation-13)
14. [`GET /complexes`](#operation-14)
15. [`GET /complexes/{object_id}`](#operation-15)
16. [`GET /eskd/entries`](#operation-16)
17. [`GET /eskd/entries/{object_id}`](#operation-17)
18. [`GET /eskd/designations`](#operation-18)
19. [`GET /eskd/designations/{designation_id}`](#operation-19)
20. [`GET /assembly-executions`](#operation-20)
21. [`GET /assembly-executions/{execution_id}`](#operation-21)
22. [`GET /product-executions`](#operation-22)
23. [`GET /product-executions/{execution_id}`](#operation-23)
24. [`GET /catalog/projects/{project_id}/export`](#operation-24)
25. [`GET /catalog/objects/{kind}/{object_id}/export`](#operation-25)
26. [`GET /assemblies/{assembly_id}/composition`](#operation-26)
27. [`GET /assembly-executions/{execution_id}/composition`](#operation-27)
28. [`GET /products/{product_id}/composition`](#operation-28)
29. [`GET /complexes/{complex_id}/composition`](#operation-29)
30. [`GET /where-used/{object_type}/{object_id}`](#operation-30)

## Integration API operation reference

Every operation below uses HTTPS GET with `Authorization: Bearer <API_KEY>` and `Accept: application/json`. All successful examples are recorded HTTP 200 responses from the synthetic demonstration catalog; time and content can change. They use a full-catalog key, and a selected-project key may return fewer rows or 404 for inaccessible objects. Requests show paths relative to `PCB_KARTOTEKA_BASE_URL`, which is the origin without the API prefix. Any path parameter is required. All UUIDs are strings. An object absent or inaccessible to the key, or of a different type, may yield 404. See the [schema dictionary](#response-field-dictionary) for all returned fields.

Every operation requires an active service key. Missing or unusable credentials return `401`, invalid arguments can return `422`, and throttling returns `429`. See [limits and errors](#limits) for gateway and service failures. A list can return `200` with zero matches. For an optional query filter, omit the parameter to disable it; do not send the string `null`. Only the two project export operations have the documented size-related `413` response.

All paged endpoints accept optional `limit` integer 1–200 (default 100) and `offset` integer 0–1,000,000 (default 0). Omitting `project_id` searches across accessible projects; `entry_id` filters saved variants by registry entry. Unless stated otherwise, optional filters have no value by default. A page contains `api_version`, `items`, `total`, `limit` and `offset`. An inaccessible list filter returns an empty page, while an inaccessible required root generally returns 404. The `q` filter is at most 200 characters, trimmed and case-insensitive, matches substrings, and retains SQL `%` and `_` pattern semantics. URL-encode it. Catalog-entry search checks stored name, sketch designation, internal designation and displayed linked designations.

<a id="operation-01"></a>
### 01. GET `/api/integration/v1/projects`

List accessible projects ordered by project number. boards_count includes non-deleted archived board revisions.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [IntegrationProjectListResponse](#schema-integrationprojectlistresponse).

Recorded request and representative response

```http
GET /api/integration/v1/projects?limit=1&offset=2
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "boards_count": 9,
      "created_at": "2026-11-29T12:51:45.040228Z",
      "description": "Вымышленный демонстрационный проект.",
      "id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "is_visible": false,
      "name": "Связь",
      "number": 803,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    }
  ],
  "limit": 1,
  "offset": 2,
  "total": 3
}
```

<a id="operation-02"></a>
### 02. GET `/api/integration/v1/projects/{project_id}`

Read a single accessible project by its project UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | path | yes | string (uuid) |

Response schema [IntegrationProjectResponse](#schema-integrationprojectresponse).

Recorded request and representative response

```http
GET /api/integration/v1/projects/00ea8a0e-aa6f-5002-9667-fc9f01da3018
```

```json
{
  "boards_count": 9,
  "created_at": "2026-11-29T12:51:45.040228Z",
  "description": "Вымышленный демонстрационный проект.",
  "id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
  "is_visible": false,
  "name": "Связь",
  "number": 803,
  "updated_at": "2026-11-29T12:51:45.040228Z"
}
```

<a id="operation-03"></a>
### 03. GET `/api/integration/v1/boards`

List board revisions filtered by project_id and q. Search matches stored name, altium_project_name, legacy_designation and textolite_name. Order is project number, board_number, revision.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | query | no | string (uuid) or null |
| `q` | query | no | Search text, up to 200 characters. Omit for an unfiltered list. |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [IntegrationBoardListResponse](#schema-integrationboardlistresponse).

Recorded request and representative response

```http
GET /api/integration/v1/boards?project_id=167b8dc3-87b3-5880-89e1-f31c60ffcd94&q=++%D0%BF%D0%9B%D0%B0%D0%A2%D0%B0+%D0%9F%D0%B8%D0%A2%D0%B0%D0%9D%D0%B8%D0%AF++&limit=100&offset=0
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "altium_link": null,
      "altium_project_name": "demo_801_01_r0",
      "assembly_designation": "ТРЛЕ.468365.001",
      "board_number": 1,
      "comment": "Общее примечание: плата питания, ревизия 0.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 12 В",
          "designation": "ТРЛЕ.468365.001-01",
          "execution_number": 1,
          "id": "cc40e79b-9bc0-5a1f-bab8-d89ab8f93b95",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 24 В",
          "designation": "ТРЛЕ.468365.001-02",
          "execution_number": 2,
          "id": "d79d5629-012c-578d-96ce-27517f65c733",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Разъём для внешнего модуля",
          "designation": "ТРЛЕ.468365.001-03",
          "execution_number": 3,
          "id": "e652b454-81d7-5239-8dcc-3c837e7928dc",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Альтернативная комплектация компонентов",
          "designation": "ТРЛЕ.468365.001-04",
          "execution_number": 4,
          "id": "1fe5afb9-8251-536e-9caf-d10eda9ac0fd",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        }
      ],
      "id": "afc01c00-71c3-514c-8f65-97a36020b8a6",
      "initial_execution_description": null,
      "legacy_designation": "ТРЛЕ.468365.001",
      "name": "Плата питания",
      "pcb_designation": "ТРЛЕ.758724.001",
      "project_id": "167b8dc3-87b3-5880-89e1-f31c60ffcd94",
      "project_name": "Питание",
      "project_number": 801,
      "quantity_ordered": 1,
      "quantity_production": 0,
      "quantity_stock": 1,
      "release_revision": "1.0",
      "revision": 0,
      "revision_name": "Ревизия 0",
      "status": "development",
      "textolite_name": "ТРЛЕ.758724.001",
      "updated_at": "2026-11-29T12:51:45.040228Z"
    },
    {
      "altium_link": null,
      "altium_project_name": "demo_801_01_r1",
      "assembly_designation": "ТРЛЕ.468365.001",
      "board_number": 1,
      "comment": "Общее примечание: плата питания, ревизия 1.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 12 В",
          "designation": "ТРЛЕ.468365.001-01",
          "execution_number": 1,
          "id": "ed7aee2e-ef74-5936-824e-977064ab97e1",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 24 В",
          "designation": "ТРЛЕ.468365.001-02",
          "execution_number": 2,
          "id": "7527953c-cc38-5197-9d40-69aa21b3456f",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Разъём для внешнего модуля",
          "designation": "ТРЛЕ.468365.001-03",
          "execution_number": 3,
          "id": "76b6fb35-039d-5a66-9d9d-ef48ce7cd86c",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Альтернативная комплектация компонентов",
          "designation": "ТРЛЕ.468365.001-04",
          "execution_number": 4,
          "id": "85b31251-bbb1-5443-a820-df5eb56904e9",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        }
      ],
      "id": "e13c34a2-06d1-5c31-a86f-c15f6bb3c41d",
      "initial_execution_description": "Базовая комплектация на 24 В.",
      "legacy_designation": "ТРЛЕ.468365.001",
      "name": "Плата питания",
      "pcb_designation": "ТРЛЕ.758724.001",
      "project_id": "167b8dc3-87b3-5880-89e1-f31c60ffcd94",
      "project_name": "Питание",
      "project_number": 801,
      "quantity_ordered": 1,
      "quantity_production": 1,
      "quantity_stock": 2,
      "release_revision": "2.0",
      "revision": 1,
      "revision_name": "Ревизия 1",
      "status": "production",
      "textolite_name": "ТРЛЕ.758724.001",
      "updated_at": "2026-11-29T12:51:45.040228Z"
    },
    {
      "altium_link": null,
      "altium_project_name": "demo_801_01_r2",
      "assembly_designation": "ТРЛЕ.468365.001",
      "board_number": 1,
      "comment": "Общее примечание: плата питания, ревизия 2.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [],
      "id": "ac17df0b-ddf8-56e6-b322-f514e75095d2",
      "initial_execution_description": null,
      "legacy_designation": "ТРЛЕ.468365.001",
      "name": "Плата питания",
      "pcb_designation": "ТРЛЕ.758724.001",
      "project_id": "167b8dc3-87b3-5880-89e1-f31c60ffcd94",
      "project_name": "Питание",
      "project_number": 801,
      "quantity_ordered": 1,
      "quantity_production": 2,
      "quantity_stock": 3,
      "release_revision": "3.0",
      "revision": 2,
      "revision_name": "Ревизия 2",
      "status": "production",
      "textolite_name": "ТРЛЕ.758724.001",
      "updated_at": "2026-11-29T12:51:45.040228Z"
    }
  ],
  "limit": 100,
  "offset": 0,
  "total": 3
}
```

<a id="operation-04"></a>
### 04. GET `/api/integration/v1/boards/{board_id}`

Read one board revision by its board UUID, including active stored numbered executions in execution-number order. For an implicit base use the separate execution list.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `board_id` | path | yes | string (uuid) |

Response schema [IntegrationBoardResponse](#schema-integrationboardresponse).

Recorded request and representative response

```http
GET /api/integration/v1/boards/bd48bd83-7e85-5d05-a044-9aa1169d1b10
```

```json
{
  "altium_link": null,
  "altium_project_name": "demo_803_01_r2",
  "assembly_designation": "ТРЛЕ.Э803.99.01.20",
  "board_number": 1,
  "comment": "Общее примечание: плата ethernet, ревизия 2.",
  "created_at": "2026-11-29T12:51:45.040228Z",
  "executions": [],
  "id": "bd48bd83-7e85-5d05-a044-9aa1169d1b10",
  "initial_execution_description": null,
  "legacy_designation": "ТРЛЕ.Э803.99.01.20",
  "name": "Плата Ethernet",
  "pcb_designation": "ТРЛЕ.Э803.99.01.21",
  "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
  "project_name": "Связь",
  "project_number": 803,
  "quantity_ordered": 1,
  "quantity_production": 2,
  "quantity_stock": 3,
  "release_revision": "3.0",
  "revision": 2,
  "revision_name": "Ревизия 2",
  "status": "production",
  "textolite_name": null,
  "updated_at": "2026-11-29T12:51:45.040228Z"
}
```

<a id="operation-05"></a>
### 05. GET `/api/integration/v1/projects/{project_id}/boards`

List a project's board revisions ordered by board_number and revision.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | path | yes | string (uuid) |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [IntegrationBoardListResponse](#schema-integrationboardlistresponse).

Recorded request and representative response

```http
GET /api/integration/v1/projects/167b8dc3-87b3-5880-89e1-f31c60ffcd94/boards?limit=4&offset=8
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "altium_link": null,
      "altium_project_name": "demo_801_05_r0",
      "assembly_designation": "ТРЛЕ.468365.005",
      "board_number": 5,
      "comment": "Общее примечание: плата измерения, ревизия 0.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 12 В",
          "designation": "ТРЛЕ.468365.005-01",
          "execution_number": 1,
          "id": "2f7d685e-afca-5e91-9ce1-766d1211afb0",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 24 В",
          "designation": "ТРЛЕ.468365.005-02",
          "execution_number": 2,
          "id": "ea252eb7-8c1d-5143-b380-e91d44dbbd1a",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        }
      ],
      "id": "6e166346-3313-50ea-8394-7ad9b1ad4d08",
      "initial_execution_description": null,
      "legacy_designation": "ТРЛЕ.468365.005",
      "name": "Плата измерения",
      "pcb_designation": null,
      "project_id": "167b8dc3-87b3-5880-89e1-f31c60ffcd94",
      "project_name": "Питание",
      "project_number": 801,
      "quantity_ordered": 5,
      "quantity_production": 0,
      "quantity_stock": 1,
      "release_revision": "1.0",
      "revision": 0,
      "revision_name": "Ревизия 0",
      "status": "archive",
      "textolite_name": null,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    }
  ],
  "limit": 4,
  "offset": 8,
  "total": 9
}
```

<a id="operation-06"></a>
### 06. GET `/api/integration/v1/projects/{project_id}/export`

Export a project's details and board revisions with their active numbered executions. Unpaged. Maximum 10,000 revisions and 20,000 total revisions plus executions. Use paged endpoints after HTTP 413.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | path | yes | string (uuid) |

Response schema [IntegrationProjectExportResponse](#schema-integrationprojectexportresponse).

Recorded request and representative response

```http
GET /api/integration/v1/projects/00ea8a0e-aa6f-5002-9667-fc9f01da3018/export
```

```json
{
  "api_version": "v1",
  "boards": [
    {
      "altium_link": null,
      "altium_project_name": "demo_803_01_r0",
      "assembly_designation": "ТРЛЕ.468365.101",
      "board_number": 1,
      "comment": "Общее примечание: плата ethernet, ревизия 0.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 12 В",
          "designation": "ТРЛЕ.468365.101-01",
          "execution_number": 1,
          "id": "e94303aa-39d1-5478-94d5-f5a8a68b5a3c",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 24 В",
          "designation": "ТРЛЕ.468365.101-02",
          "execution_number": 2,
          "id": "dd6306a9-5e1c-5e63-ae0b-4351b321fae8",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Разъём для внешнего модуля",
          "designation": "ТРЛЕ.468365.101-03",
          "execution_number": 3,
          "id": "5c158741-fb4a-5ca8-be01-b44ccc60542a",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Альтернативная комплектация компонентов",
          "designation": "ТРЛЕ.468365.101-04",
          "execution_number": 4,
          "id": "b1e38583-59e2-5201-a150-6b81a555a152",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        }
      ],
      "id": "a4e870a1-86f2-51d2-b563-41346d5a5a96",
      "initial_execution_description": null,
      "legacy_designation": "ТРЛЕ.468365.101",
      "name": "Плата Ethernet",
      "pcb_designation": null,
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "project_name": "Связь",
      "project_number": 803,
      "quantity_ordered": 1,
      "quantity_production": 0,
      "quantity_stock": 1,
      "release_revision": "1.0",
      "revision": 0,
      "revision_name": "Ревизия 0",
      "status": "development",
      "textolite_name": null,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    },
    {
      "altium_link": null,
      "altium_project_name": "demo_803_01_r1",
      "assembly_designation": "ТРЛЕ.Э803.99.01.10",
      "board_number": 1,
      "comment": "Общее примечание: плата ethernet, ревизия 1.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 12 В",
          "designation": "ТРЛЕ.Э803.99.01.10-01",
          "execution_number": 1,
          "id": "98365d2f-cf86-562a-bbd4-fbb351d86523",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 24 В",
          "designation": "ТРЛЕ.Э803.99.01.10-02",
          "execution_number": 2,
          "id": "9fa9d62d-f0f1-570d-9ce5-fafa1bf5f820",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Разъём для внешнего модуля",
          "designation": "ТРЛЕ.Э803.99.01.10-03",
          "execution_number": 3,
          "id": "a50fb71c-247e-5b8c-af20-cd775e928d37",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Альтернативная комплектация компонентов",
          "designation": "ТРЛЕ.Э803.99.01.10-04",
          "execution_number": 4,
          "id": "754ab3e0-8b04-59a3-84ba-a53c51b78eb2",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        }
      ],
      "id": "01ba3cdd-968a-5fb6-9d3a-abab4462c60f",
      "initial_execution_description": "Базовая комплектация на 24 В.",
      "legacy_designation": "ТРЛЕ.Э803.99.01.10",
      "name": "Плата Ethernet",
      "pcb_designation": "ТРЛЕ.Э803.99.01.11",
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "project_name": "Связь",
      "project_number": 803,
      "quantity_ordered": 1,
      "quantity_production": 1,
      "quantity_stock": 2,
      "release_revision": "2.0",
      "revision": 1,
      "revision_name": "Ревизия 1",
      "status": "production",
      "textolite_name": null,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    },
    {
      "altium_link": null,
      "altium_project_name": "demo_803_01_r2",
      "assembly_designation": "ТРЛЕ.Э803.99.01.20",
      "board_number": 1,
      "comment": "Общее примечание: плата ethernet, ревизия 2.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [],
      "id": "bd48bd83-7e85-5d05-a044-9aa1169d1b10",
      "initial_execution_description": null,
      "legacy_designation": "ТРЛЕ.Э803.99.01.20",
      "name": "Плата Ethernet",
      "pcb_designation": "ТРЛЕ.Э803.99.01.21",
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "project_name": "Связь",
      "project_number": 803,
      "quantity_ordered": 1,
      "quantity_production": 2,
      "quantity_stock": 3,
      "release_revision": "3.0",
      "revision": 2,
      "revision_name": "Ревизия 2",
      "status": "production",
      "textolite_name": null,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    },
    {
      "altium_link": "https://example.invalid/demo/803/2/0",
      "altium_project_name": "demo_803_02_r0",
      "assembly_designation": "ТРЛЕ.468365.102",
      "board_number": 2,
      "comment": "Общее примечание: плата can, ревизия 0.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 12 В",
          "designation": "ТРЛЕ.468365.102-01",
          "execution_number": 1,
          "id": "df506cc7-d44c-5055-a085-a31789d35f4b",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 24 В",
          "designation": "ТРЛЕ.468365.102-02",
          "execution_number": 2,
          "id": "4f61f12b-8002-5438-aa6b-31dc3d3be83b",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Разъём для внешнего модуля",
          "designation": "ТРЛЕ.468365.102-03",
          "execution_number": 3,
          "id": "41eb1229-640e-564e-8bcb-e987fad12494",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        }
      ],
      "id": "038b1210-717c-59a0-b785-af1e2d7afddf",
      "initial_execution_description": "Базовая комплектация на 24 В.",
      "legacy_designation": "ТРЛЕ.468365.102",
      "name": "Плата CAN",
      "pcb_designation": null,
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "project_name": "Связь",
      "project_number": 803,
      "quantity_ordered": 2,
      "quantity_production": 0,
      "quantity_stock": 1,
      "release_revision": "1.0",
      "revision": 0,
      "revision_name": "Ревизия 0",
      "status": "development",
      "textolite_name": null,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    },
    {
      "altium_link": "https://example.invalid/demo/803/2/1",
      "altium_project_name": "demo_803_02_r1",
      "assembly_designation": "ТРЛЕ.Э803.99.02.10",
      "board_number": 2,
      "comment": "Общее примечание: плата can, ревизия 1.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 12 В",
          "designation": "ТРЛЕ.Э803.99.02.10-01",
          "execution_number": 1,
          "id": "d72ca24a-0892-59ff-83c2-d54fddc9f52d",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        }
      ],
      "id": "68dcf6ae-584e-5a1d-b6d1-979a86c2d1ea",
      "initial_execution_description": null,
      "legacy_designation": "ТРЛЕ.Э803.99.02.10",
      "name": "Плата CAN",
      "pcb_designation": "ТРЛЕ.Э803.99.02.11",
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "project_name": "Связь",
      "project_number": 803,
      "quantity_ordered": 2,
      "quantity_production": 1,
      "quantity_stock": 2,
      "release_revision": "2.0",
      "revision": 1,
      "revision_name": "Ревизия 1",
      "status": "production",
      "textolite_name": null,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    },
    {
      "altium_link": null,
      "altium_project_name": "demo_803_03_r0",
      "assembly_designation": "ТРЛЕ.Э803.99.03.00",
      "board_number": 3,
      "comment": "Общее примечание: плата rs-485, ревизия 0.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 12 В",
          "designation": "ТРЛЕ.Э803.99.03.00-01",
          "execution_number": 1,
          "id": "b8a3bf01-34ec-55de-a52f-21015239f604",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 24 В",
          "designation": "ТРЛЕ.Э803.99.03.00-02",
          "execution_number": 2,
          "id": "d4fc9df7-ccdd-50a8-a8ab-6b6b95189414",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        }
      ],
      "id": "ae17aacd-400e-5c65-a2c4-2aae293f95dc",
      "initial_execution_description": null,
      "legacy_designation": "ТРЛЕ.Э803.99.03.00",
      "name": "Плата RS-485",
      "pcb_designation": "ТРЛЕ.Э803.99.03.01",
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "project_name": "Связь",
      "project_number": 803,
      "quantity_ordered": 3,
      "quantity_production": 0,
      "quantity_stock": 1,
      "release_revision": "1.0",
      "revision": 0,
      "revision_name": "Ревизия 0",
      "status": "development",
      "textolite_name": null,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    },
    {
      "altium_link": null,
      "altium_project_name": "demo_803_03_r1",
      "assembly_designation": "ТРЛЕ.Э803.99.03.10",
      "board_number": 3,
      "comment": "Общее примечание: плата rs-485, ревизия 1.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 12 В",
          "designation": "ТРЛЕ.Э803.99.03.10-01",
          "execution_number": 1,
          "id": "98ecb266-e40e-5bfb-9854-a5491b3f51e1",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 24 В",
          "designation": "ТРЛЕ.Э803.99.03.10-02",
          "execution_number": 2,
          "id": "875e9448-2c21-55e0-a23d-25eb29ca8ea2",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Разъём для внешнего модуля",
          "designation": "ТРЛЕ.Э803.99.03.10-03",
          "execution_number": 3,
          "id": "6e8f8d54-e55a-5fd9-954c-925b3ff2566b",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        }
      ],
      "id": "c6113154-ebd9-5cd7-9c81-b53f42a8a493",
      "initial_execution_description": "Базовая комплектация на 24 В.",
      "legacy_designation": "ТРЛЕ.Э803.99.03.10",
      "name": "Плата RS-485",
      "pcb_designation": "ТРЛЕ.Э803.99.03.11",
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "project_name": "Связь",
      "project_number": 803,
      "quantity_ordered": 3,
      "quantity_production": 1,
      "quantity_stock": 2,
      "release_revision": "2.0",
      "revision": 1,
      "revision_name": "Ревизия 1",
      "status": "production",
      "textolite_name": null,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    },
    {
      "altium_link": "https://example.invalid/demo/803/4/0",
      "altium_project_name": "demo_803_04_r0",
      "assembly_designation": "ТРЛЕ.Э803.99.04.00",
      "board_number": 4,
      "comment": "Общее примечание: плата телеметрии, ревизия 0.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 12 В",
          "designation": "ТРЛЕ.Э803.99.04.00-01",
          "execution_number": 1,
          "id": "38fb91fe-640a-506a-9e99-4f85d8110d3c",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 24 В",
          "designation": "ТРЛЕ.Э803.99.04.00-02",
          "execution_number": 2,
          "id": "497856da-5fc1-5780-a9fc-ffb60beb424b",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        }
      ],
      "id": "ab7c58ed-0512-5891-b965-2aa2f76aa42f",
      "initial_execution_description": "Базовая комплектация на 24 В.",
      "legacy_designation": "ТРЛЕ.Э803.99.04.00",
      "name": "Плата телеметрии",
      "pcb_designation": "ТРЛЕ.Э803.99.04.01",
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "project_name": "Связь",
      "project_number": 803,
      "quantity_ordered": 4,
      "quantity_production": 0,
      "quantity_stock": 1,
      "release_revision": "1.0",
      "revision": 0,
      "revision_name": "Ревизия 0",
      "status": "development",
      "textolite_name": null,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    },
    {
      "altium_link": null,
      "altium_project_name": "demo_803_05_r0",
      "assembly_designation": "ТРЛЕ.Э803.99.05.00",
      "board_number": 5,
      "comment": "Общее примечание: плата преобразователя, ревизия 0.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 12 В",
          "designation": "ТРЛЕ.Э803.99.05.00-01",
          "execution_number": 1,
          "id": "7e928574-4a92-5ca6-b96b-8142d76100fa",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        },
        {
          "created_at": "2026-11-29T12:51:45.040228Z",
          "description": "Питание 24 В",
          "designation": "ТРЛЕ.Э803.99.05.00-02",
          "execution_number": 2,
          "id": "38c71569-a831-54c4-b9e8-78b1e0fb95a5",
          "updated_at": "2026-11-29T12:51:45.040228Z"
        }
      ],
      "id": "8b66f74d-e6c9-5377-8d47-9764505e7b80",
      "initial_execution_description": null,
      "legacy_designation": "ТРЛЕ.Э803.99.05.00",
      "name": "Плата преобразователя",
      "pcb_designation": "ТРЛЕ.Э803.99.05.01",
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "project_name": "Связь",
      "project_number": 803,
      "quantity_ordered": 5,
      "quantity_production": 0,
      "quantity_stock": 1,
      "release_revision": "1.0",
      "revision": 0,
      "revision_name": "Ревизия 0",
      "status": "archive",
      "textolite_name": null,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    }
  ],
  "exported_at": "2026-11-30T13:52:52.718209Z",
  "project": {
    "boards_count": 9,
    "created_at": "2026-11-29T12:51:45.040228Z",
    "description": "Вымышленный демонстрационный проект.",
    "id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
    "is_visible": false,
    "name": "Связь",
    "number": 803,
    "updated_at": "2026-11-29T12:51:45.040228Z"
  }
}
```

<a id="operation-07"></a>
### 07. GET `/api/integration/v1/projects/{project_id}/board-families`

List logical board families for a project ordered by board_number. revisions_count includes non-deleted revisions.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | path | yes | string (uuid) |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [IntegrationBoardFamilies](#schema-integrationboardfamilies).

Recorded request and representative response

```http
GET /api/integration/v1/projects/167b8dc3-87b3-5880-89e1-f31c60ffcd94/board-families?limit=2&offset=4
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "board_number": 5,
      "project_id": "167b8dc3-87b3-5880-89e1-f31c60ffcd94",
      "revisions_count": 1
    }
  ],
  "limit": 2,
  "offset": 4,
  "total": 5
}
```

<a id="operation-08"></a>
### 08. GET `/api/integration/v1/projects/{project_id}/board-families/{board_number}`

List a board family's revisions ordered by revision. Identity is project UUID plus board_number.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | path | yes | string (uuid) |
| `board_number` | path | yes | integer |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [IntegrationBoardListResponse](#schema-integrationboardlistresponse).

Recorded request and representative response

```http
GET /api/integration/v1/projects/00ea8a0e-aa6f-5002-9667-fc9f01da3018/board-families/1?limit=2&offset=2
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "altium_link": null,
      "altium_project_name": "demo_803_01_r2",
      "assembly_designation": "ТРЛЕ.Э803.99.01.20",
      "board_number": 1,
      "comment": "Общее примечание: плата ethernet, ревизия 2.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "executions": [],
      "id": "bd48bd83-7e85-5d05-a044-9aa1169d1b10",
      "initial_execution_description": null,
      "legacy_designation": "ТРЛЕ.Э803.99.01.20",
      "name": "Плата Ethernet",
      "pcb_designation": "ТРЛЕ.Э803.99.01.21",
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "project_name": "Связь",
      "project_number": 803,
      "quantity_ordered": 1,
      "quantity_production": 2,
      "quantity_stock": 3,
      "release_revision": "3.0",
      "revision": 2,
      "revision_name": "Ревизия 2",
      "status": "production",
      "textolite_name": null,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    }
  ],
  "limit": 2,
  "offset": 2,
  "total": 3
}
```

<a id="operation-09"></a>
### 09. GET `/api/integration/v1/boards/{board_id}/executions`

List the variants of a board revision, base first then stored numbered variants in number order. The base has null id, execution_number 0 and no -00 designation suffix.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `board_id` | path | yes | string (uuid) |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [IntegrationBoardVariants](#schema-integrationboardvariants).

Recorded request and representative response

```http
GET /api/integration/v1/boards/ac17df0b-ddf8-56e6-b322-f514e75095d2/executions?limit=100&offset=0
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "board_id": "ac17df0b-ddf8-56e6-b322-f514e75095d2",
      "description": null,
      "designation": "ТРЛЕ.468365.001",
      "execution_number": 0,
      "id": null
    }
  ],
  "limit": 100,
  "offset": 0,
  "total": 1
}
```

<a id="operation-10"></a>
### 10. GET `/api/integration/v1/assemblies`

List assembly registry entries. Search applies to name, sketch_designation, internal_designation and the displayed designation. Results are ordered by name and UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | query | no | string (uuid) or null |
| `q` | query | no | Search text, up to 200 characters. Omit for an unfiltered list. |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [CatalogPage_CatalogEntry_](#schema-catalogpage-catalogentry-).

Recorded request and representative response

```http
GET /api/integration/v1/assemblies?limit=5&offset=5
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "board_id": null,
      "comment": null,
      "created_at": "2026-01-01T00:00:00Z",
      "designations": [
        {
          "code": "468521",
          "designation": "ТРЛЕ.468521.001",
          "entry_id": "db932c66-6eb2-5661-b610-4b52245bb6e4",
          "id": "f7e222d2-54ae-599f-b56a-05e81eb29587",
          "kind": "main",
          "serial_number": 1
        }
      ],
      "entity_type": "assembly",
      "id": "db932c66-6eb2-5661-b610-4b52245bb6e4",
      "internal_designation": null,
      "issued_on": "2026-01-01",
      "name": "Модуль связи",
      "numbering": "eskd",
      "parent_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
      "product_id": null,
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "sketch_designation": null,
      "updated_at": "2026-01-01T00:00:00Z"
    }
  ],
  "limit": 5,
  "offset": 5,
  "total": 6
}
```

<a id="operation-11"></a>
### 11. GET `/api/integration/v1/assemblies/{object_id}`

Read an assembly by its ESKD registry-entry UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `object_id` | path | yes | string (uuid) |

Response schema [CatalogEntry](#schema-catalogentry).

Recorded request and representative response

```http
GET /api/integration/v1/assemblies/8da411ff-55fd-579e-82c3-7dd715c22f20
```

```json
{
  "board_id": null,
  "comment": null,
  "created_at": "2026-01-01T00:00:00Z",
  "designations": [],
  "entity_type": "assembly",
  "id": "8da411ff-55fd-579e-82c3-7dd715c22f20",
  "internal_designation": null,
  "issued_on": null,
  "name": "Блок управления",
  "numbering": "sketch",
  "parent_id": "41dbe495-309e-5f41-ba64-338f7dae2722",
  "product_id": null,
  "project_id": "ac7649fb-674a-510d-ae62-facfd2b94aa6",
  "sketch_designation": "ТРЛЕ.Э802.01.02.00",
  "updated_at": "2026-01-01T00:00:00Z"
}
```

<a id="operation-12"></a>
### 12. GET `/api/integration/v1/products`

List products. Search applies to name and decimal_number. Results are ordered by name and UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | query | no | string (uuid) or null |
| `q` | query | no | Search text, up to 200 characters. Omit for an unfiltered list. |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [CatalogPage_CatalogProduct_](#schema-catalogpage-catalogproduct-).

Recorded request and representative response

```http
GET /api/integration/v1/products?project_id=00ea8a0e-aa6f-5002-9667-fc9f01da3018&limit=100&offset=0
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "created_at": "2026-01-01T00:00:00Z",
      "decimal_number": "ТРЛЕ.465659.001",
      "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
      "name": "Шлюз связи",
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "registry_entry_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
      "updated_at": "2026-01-01T00:00:00Z"
    }
  ],
  "limit": 100,
  "offset": 0,
  "total": 1
}
```

<a id="operation-13"></a>
### 13. GET `/api/integration/v1/products/{object_id}`

Read a product by its product UUID. This differs from its registry-entry UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `object_id` | path | yes | string (uuid) |

Response schema [CatalogProduct](#schema-catalogproduct).

Recorded request and representative response

```http
GET /api/integration/v1/products/6cb69201-f11e-5477-a2c2-5c164f5eacc3
```

```json
{
  "created_at": "2026-01-01T00:00:00Z",
  "decimal_number": "ТРЛЕ.465659.001",
  "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
  "name": "Шлюз связи",
  "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
  "registry_entry_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
  "updated_at": "2026-01-01T00:00:00Z"
}
```

<a id="operation-14"></a>
### 14. GET `/api/integration/v1/complexes`

List complex/system registry entries. Search applies to name, sketch_designation, internal_designation and displayed designation. Results are ordered by name and UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | query | no | string (uuid) or null |
| `q` | query | no | Search text, up to 200 characters. Omit for an unfiltered list. |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [CatalogPage_CatalogEntry_](#schema-catalogpage-catalogentry-).

Recorded request and representative response

```http
GET /api/integration/v1/complexes?project_id=00ea8a0e-aa6f-5002-9667-fc9f01da3018&limit=100&offset=0
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "board_id": null,
      "comment": null,
      "created_at": "2026-01-01T00:00:00Z",
      "designations": [
        {
          "code": "425541",
          "designation": "ТРЛЕ.425541.002",
          "entry_id": "448e432c-3bd0-5015-bbd4-4d7f5c7f224d",
          "id": "98775461-5c90-521e-a73a-7b619d59ecd6",
          "kind": "main",
          "serial_number": 2
        }
      ],
      "entity_type": "complex",
      "id": "448e432c-3bd0-5015-bbd4-4d7f5c7f224d",
      "internal_designation": null,
      "issued_on": "2026-01-01",
      "name": "Система мониторинга",
      "numbering": "eskd",
      "parent_id": null,
      "product_id": null,
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "sketch_designation": null,
      "updated_at": "2026-01-01T00:00:00Z"
    }
  ],
  "limit": 100,
  "offset": 0,
  "total": 1
}
```

<a id="operation-15"></a>
### 15. GET `/api/integration/v1/complexes/{object_id}`

Read a complex by its ESKD registry-entry UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `object_id` | path | yes | string (uuid) |

Response schema [CatalogEntry](#schema-catalogentry).

Recorded request and representative response

```http
GET /api/integration/v1/complexes/448e432c-3bd0-5015-bbd4-4d7f5c7f224d
```

```json
{
  "board_id": null,
  "comment": null,
  "created_at": "2026-01-01T00:00:00Z",
  "designations": [
    {
      "code": "425541",
      "designation": "ТРЛЕ.425541.002",
      "entry_id": "448e432c-3bd0-5015-bbd4-4d7f5c7f224d",
      "id": "98775461-5c90-521e-a73a-7b619d59ecd6",
      "kind": "main",
      "serial_number": 2
    }
  ],
  "entity_type": "complex",
  "id": "448e432c-3bd0-5015-bbd4-4d7f5c7f224d",
  "internal_designation": null,
  "issued_on": "2026-01-01",
  "name": "Система мониторинга",
  "numbering": "eskd",
  "parent_id": null,
  "product_id": null,
  "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
  "sketch_designation": null,
  "updated_at": "2026-01-01T00:00:00Z"
}
```

<a id="operation-16"></a>
### 16. GET `/api/integration/v1/eskd/entries`

List registry entries of supported entity types. Search applies to name, sketch_designation, internal_designation and displayed designations. Order by name and ID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | query | no | string (uuid) or null |
| `q` | query | no | Search text, up to 200 characters. Omit for an unfiltered list. |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [CatalogPage_CatalogEntry_](#schema-catalogpage-catalogentry-).

Recorded request and representative response

```http
GET /api/integration/v1/eskd/entries?limit=5&offset=0
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "board_id": null,
      "comment": null,
      "created_at": "2026-01-01T00:00:00Z",
      "designations": [
        {
          "code": "436514",
          "designation": "ТРЛЕ.436514.001",
          "entry_id": "02db60a1-8193-5860-9287-7157168f5ef6",
          "id": "fb653380-3fa1-5e43-a324-e21ba3b7c4db",
          "kind": "main",
          "serial_number": 1
        }
      ],
      "entity_type": "product",
      "id": "02db60a1-8193-5860-9287-7157168f5ef6",
      "internal_designation": null,
      "issued_on": "2026-01-01",
      "name": "Блок распределения питания",
      "numbering": "eskd",
      "parent_id": "d5d0ad60-4c6b-5d3e-94d7-2425234c9736",
      "product_id": "19c5ae78-99b8-5ee6-a3c8-32ebe6a9fdad",
      "project_id": "ac7649fb-674a-510d-ae62-facfd2b94aa6",
      "sketch_designation": null,
      "updated_at": "2026-01-01T00:00:00Z"
    },
    {
      "board_id": null,
      "comment": null,
      "created_at": "2026-01-01T00:00:00Z",
      "designations": [
        {
          "code": "468521",
          "designation": "ТРЛЕ.468521.002",
          "entry_id": "e30bb579-11d5-5490-95fc-b814521ffb60",
          "id": "be9c2706-8e08-5b69-a5f4-fabbba3feb86",
          "kind": "main",
          "serial_number": 2
        }
      ],
      "entity_type": "assembly",
      "id": "e30bb579-11d5-5490-95fc-b814521ffb60",
      "internal_designation": null,
      "issued_on": "2026-01-01",
      "name": "Блок телеметрии",
      "numbering": "eskd",
      "parent_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
      "product_id": null,
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "sketch_designation": null,
      "updated_at": "2026-01-01T00:00:00Z"
    },
    {
      "board_id": null,
      "comment": null,
      "created_at": "2026-01-01T00:00:00Z",
      "designations": [],
      "entity_type": "assembly",
      "id": "8da411ff-55fd-579e-82c3-7dd715c22f20",
      "internal_designation": null,
      "issued_on": null,
      "name": "Блок управления",
      "numbering": "sketch",
      "parent_id": "41dbe495-309e-5f41-ba64-338f7dae2722",
      "product_id": null,
      "project_id": "ac7649fb-674a-510d-ae62-facfd2b94aa6",
      "sketch_designation": "ТРЛЕ.Э802.01.02.00",
      "updated_at": "2026-01-01T00:00:00Z"
    },
    {
      "board_id": null,
      "comment": null,
      "created_at": "2026-01-01T00:00:00Z",
      "designations": [
        {
          "code": "758741",
          "designation": "ТРЛЕ.758741.001",
          "entry_id": "c7bef48e-581d-58f2-bedf-a57197f8498a",
          "id": "5e3a70fc-4648-570f-b0eb-24f7ac7cc22c",
          "kind": "main",
          "serial_number": 1
        }
      ],
      "entity_type": "detail",
      "id": "c7bef48e-581d-58f2-bedf-a57197f8498a",
      "internal_designation": null,
      "issued_on": "2026-01-01",
      "name": "Корпус модуля питания",
      "numbering": "eskd",
      "parent_id": "c653d7a6-32c3-501c-9da7-185e92c9437b",
      "product_id": null,
      "project_id": "167b8dc3-87b3-5880-89e1-f31c60ffcd94",
      "sketch_designation": null,
      "updated_at": "2026-01-01T00:00:00Z"
    },
    {
      "board_id": null,
      "comment": null,
      "created_at": "2026-01-01T00:00:00Z",
      "designations": [
        {
          "code": "758741",
          "designation": "ТРЛЕ.758741.002",
          "entry_id": "fc926aad-8956-5f68-b1b3-972477747943",
          "id": "a3c21b80-b113-54c1-a061-edb32807d1a6",
          "kind": "main",
          "serial_number": 2
        }
      ],
      "entity_type": "detail",
      "id": "fc926aad-8956-5f68-b1b3-972477747943",
      "internal_designation": null,
      "issued_on": "2026-01-01",
      "name": "Кронштейн шкафа",
      "numbering": "eskd",
      "parent_id": "41dbe495-309e-5f41-ba64-338f7dae2722",
      "product_id": null,
      "project_id": "ac7649fb-674a-510d-ae62-facfd2b94aa6",
      "sketch_designation": null,
      "updated_at": "2026-01-01T00:00:00Z"
    }
  ],
  "limit": 5,
  "offset": 0,
  "total": 20
}
```

<a id="operation-17"></a>
### 17. GET `/api/integration/v1/eskd/entries/{object_id}`

Read one ESKD registry entry by registry-entry UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `object_id` | path | yes | string (uuid) |

Response schema [CatalogEntry](#schema-catalogentry).

Recorded request and representative response

```http
GET /api/integration/v1/eskd/entries/8da411ff-55fd-579e-82c3-7dd715c22f20
```

```json
{
  "board_id": null,
  "comment": null,
  "created_at": "2026-01-01T00:00:00Z",
  "designations": [],
  "entity_type": "assembly",
  "id": "8da411ff-55fd-579e-82c3-7dd715c22f20",
  "internal_designation": null,
  "issued_on": null,
  "name": "Блок управления",
  "numbering": "sketch",
  "parent_id": "41dbe495-309e-5f41-ba64-338f7dae2722",
  "product_id": null,
  "project_id": "ac7649fb-674a-510d-ae62-facfd2b94aa6",
  "sketch_designation": "ТРЛЕ.Э802.01.02.00",
  "updated_at": "2026-01-01T00:00:00Z"
}
```

<a id="operation-18"></a>
### 18. GET `/api/integration/v1/eskd/designations`

List ESKD designation records. Search applies to the displayed designation, including manual overrides. The stored code and serial number still determine order. Sort by stored code, serial_number, kind and ID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | query | no | string (uuid) or null |
| `q` | query | no | Search text, up to 200 characters. Omit for an unfiltered list. |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [CatalogPage_CatalogDesignation_](#schema-catalogpage-catalogdesignation-).

Recorded request and representative response

```http
GET /api/integration/v1/eskd/designations?project_id=ac7649fb-674a-510d-ae62-facfd2b94aa6&limit=100&offset=0
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "code": "425541",
      "designation": "ТРЛЕ.425541.001",
      "entry_id": "d5d0ad60-4c6b-5d3e-94d7-2425234c9736",
      "id": "2f13dd37-ea9b-5a98-8a97-bbb3d3a3a760",
      "kind": "main",
      "serial_number": 1
    },
    {
      "code": "436514",
      "designation": "ТРЛЕ.436514.001",
      "entry_id": "02db60a1-8193-5860-9287-7157168f5ef6",
      "id": "fb653380-3fa1-5e43-a324-e21ba3b7c4db",
      "kind": "main",
      "serial_number": 1
    },
    {
      "code": "758741",
      "designation": "ТРЛЕ.758741.002",
      "entry_id": "fc926aad-8956-5f68-b1b3-972477747943",
      "id": "a3c21b80-b113-54c1-a061-edb32807d1a6",
      "kind": "main",
      "serial_number": 2
    }
  ],
  "limit": 100,
  "offset": 0,
  "total": 3
}
```

<a id="operation-19"></a>
### 19. GET `/api/integration/v1/eskd/designations/{designation_id}`

Read one ESKD designation record by designation UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `designation_id` | path | yes | string (uuid) |

Response schema [CatalogDesignation](#schema-catalogdesignation).

Recorded request and representative response

```http
GET /api/integration/v1/eskd/designations/926720d5-26f4-53a3-a48a-7794268b03cd
```

```json
{
  "code": "758724",
  "designation": "ТРЛЕ.758724.001",
  "entry_id": "883426ab-d69b-5ad1-be54-734c6b20c9d0",
  "id": "926720d5-26f4-53a3-a48a-7794268b03cd",
  "kind": "pcb",
  "serial_number": 1
}
```

<a id="operation-20"></a>
### 20. GET `/api/integration/v1/assembly-executions`

List stored assembly design variants, optionally filtering by project_id and registry entry_id. Order by parent name and UUID then execution_number and execution UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | query | no | string (uuid) or null |
| `entry_id` | query | no | string (uuid) or null |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [CatalogPage_CatalogExecution_](#schema-catalogpage-catalogexecution-).

Recorded request and representative response

```http
GET /api/integration/v1/assembly-executions?limit=5&offset=10
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "comment": "Канал Ethernet и CAN",
      "designation": "ТРЛЕ.468521.001-01",
      "entry_id": "db932c66-6eb2-5661-b610-4b52245bb6e4",
      "execution_number": 1,
      "id": "5f86bc17-0beb-509c-ac2c-f286a2663060",
      "issued_on": "2026-01-01",
      "name": "Модуль связи"
    },
    {
      "comment": "Канал Ethernet без CAN",
      "designation": "ТРЛЕ.468521.001-02",
      "entry_id": "db932c66-6eb2-5661-b610-4b52245bb6e4",
      "execution_number": 2,
      "id": "56a7dce4-bffd-55f7-94c3-5466f8052d97",
      "issued_on": "2026-01-01",
      "name": "Модуль связи"
    }
  ],
  "limit": 5,
  "offset": 10,
  "total": 12
}
```

<a id="operation-21"></a>
### 21. GET `/api/integration/v1/assembly-executions/{execution_id}`

Read a stored assembly design variant by execution UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `execution_id` | path | yes | string (uuid) |

Response schema [CatalogExecution](#schema-catalogexecution).

Recorded request and representative response

```http
GET /api/integration/v1/assembly-executions/5f86bc17-0beb-509c-ac2c-f286a2663060
```

```json
{
  "comment": "Канал Ethernet и CAN",
  "designation": "ТРЛЕ.468521.001-01",
  "entry_id": "db932c66-6eb2-5661-b610-4b52245bb6e4",
  "execution_number": 1,
  "id": "5f86bc17-0beb-509c-ac2c-f286a2663060",
  "issued_on": "2026-01-01",
  "name": "Модуль связи"
}
```

<a id="operation-22"></a>
### 22. GET `/api/integration/v1/product-executions`

List stored product design variants, optionally filtering by project_id and registry entry_id. Order by parent name and UUID then execution_number and execution UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | query | no | string (uuid) or null |
| `entry_id` | query | no | string (uuid) or null |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [CatalogPage_CatalogExecution_](#schema-catalogpage-catalogexecution-).

Recorded request and representative response

```http
GET /api/integration/v1/product-executions?limit=5&offset=5
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "comment": null,
      "designation": "ТРЛЕ.465659.001-02",
      "entry_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
      "execution_number": 2,
      "id": "5b978f2f-009f-5632-938f-0aa5f26280c0",
      "issued_on": "2026-01-01",
      "name": "Шлюз связи, без CAN"
    }
  ],
  "limit": 5,
  "offset": 5,
  "total": 6
}
```

<a id="operation-23"></a>
### 23. GET `/api/integration/v1/product-executions/{execution_id}`

Read a stored product design variant by execution UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `execution_id` | path | yes | string (uuid) |

Response schema [CatalogExecution](#schema-catalogexecution).

Recorded request and representative response

```http
GET /api/integration/v1/product-executions/e464c20b-79ba-56b8-948a-640bba3e6bf9
```

```json
{
  "comment": null,
  "designation": "ТРЛЕ.465659.001-01",
  "entry_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
  "execution_number": 1,
  "id": "e464c20b-79ba-56b8-948a-640bba3e6bf9",
  "issued_on": "2026-01-01",
  "name": "Шлюз связи, с CAN"
}
```

<a id="operation-24"></a>
### 24. GET `/api/integration/v1/catalog/projects/{project_id}/export`

Export project ESKD entries with designations, products, stored executions and relative links. Arrays follow their corresponding list order. Follow the returned `project` and `board_export` links for project details and board revisions. Unpaged. Maximum 10,000 entries across those three arrays. Use paged endpoints after HTTP 413.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `project_id` | path | yes | string (uuid) |

Response schema [CatalogProjectExport](#schema-catalogprojectexport).

Recorded request and representative response

```http
GET /api/integration/v1/catalog/projects/00ea8a0e-aa6f-5002-9667-fc9f01da3018/export
```

```json
{
  "api_version": "v1",
  "entries": [
    {
      "board_id": null,
      "comment": null,
      "created_at": "2026-01-01T00:00:00Z",
      "designations": [
        {
          "code": "468521",
          "designation": "ТРЛЕ.468521.002",
          "entry_id": "e30bb579-11d5-5490-95fc-b814521ffb60",
          "id": "be9c2706-8e08-5b69-a5f4-fabbba3feb86",
          "kind": "main",
          "serial_number": 2
        }
      ],
      "entity_type": "assembly",
      "id": "e30bb579-11d5-5490-95fc-b814521ffb60",
      "internal_designation": null,
      "issued_on": "2026-01-01",
      "name": "Блок телеметрии",
      "numbering": "eskd",
      "parent_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
      "product_id": null,
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "sketch_designation": null,
      "updated_at": "2026-01-01T00:00:00Z"
    },
    {
      "board_id": null,
      "comment": null,
      "created_at": "2026-01-01T00:00:00Z",
      "designations": [
        {
          "code": "468521",
          "designation": "ТРЛЕ.468521.001",
          "entry_id": "db932c66-6eb2-5661-b610-4b52245bb6e4",
          "id": "f7e222d2-54ae-599f-b56a-05e81eb29587",
          "kind": "main",
          "serial_number": 1
        }
      ],
      "entity_type": "assembly",
      "id": "db932c66-6eb2-5661-b610-4b52245bb6e4",
      "internal_designation": null,
      "issued_on": "2026-01-01",
      "name": "Модуль связи",
      "numbering": "eskd",
      "parent_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
      "product_id": null,
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "sketch_designation": null,
      "updated_at": "2026-01-01T00:00:00Z"
    },
    {
      "board_id": "038b1210-717c-59a0-b785-af1e2d7afddf",
      "comment": "Общее примечание: плата can, ревизия 0.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "designations": [
        {
          "code": "468365",
          "designation": "ТРЛЕ.468365.102",
          "entry_id": "0f29a165-d0b3-547e-9f90-5c074fe1a987",
          "id": "19bfcd97-9bd8-500c-9dde-d00e39e70efd",
          "kind": "assembly",
          "serial_number": 102
        }
      ],
      "entity_type": "board",
      "id": "0f29a165-d0b3-547e-9f90-5c074fe1a987",
      "internal_designation": null,
      "issued_on": "2026-01-01",
      "name": "Плата CAN",
      "numbering": "eskd",
      "parent_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
      "product_id": null,
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "sketch_designation": null,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    },
    {
      "board_id": "a4e870a1-86f2-51d2-b563-41346d5a5a96",
      "comment": "Общее примечание: плата ethernet, ревизия 0.",
      "created_at": "2026-11-29T12:51:45.040228Z",
      "designations": [
        {
          "code": "468365",
          "designation": "ТРЛЕ.468365.101",
          "entry_id": "bd75652b-c3ee-5e8b-bae0-4f30fcf18d2a",
          "id": "262a82fe-22dc-5380-8e0f-c1e438dfc46c",
          "kind": "assembly",
          "serial_number": 101
        }
      ],
      "entity_type": "board",
      "id": "bd75652b-c3ee-5e8b-bae0-4f30fcf18d2a",
      "internal_designation": null,
      "issued_on": "2026-01-01",
      "name": "Плата Ethernet",
      "numbering": "eskd",
      "parent_id": "db932c66-6eb2-5661-b610-4b52245bb6e4",
      "product_id": null,
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "sketch_designation": null,
      "updated_at": "2026-11-29T12:51:45.040228Z"
    },
    {
      "board_id": null,
      "comment": null,
      "created_at": "2026-01-01T00:00:00Z",
      "designations": [
        {
          "code": "425541",
          "designation": "ТРЛЕ.425541.002",
          "entry_id": "448e432c-3bd0-5015-bbd4-4d7f5c7f224d",
          "id": "98775461-5c90-521e-a73a-7b619d59ecd6",
          "kind": "main",
          "serial_number": 2
        }
      ],
      "entity_type": "complex",
      "id": "448e432c-3bd0-5015-bbd4-4d7f5c7f224d",
      "internal_designation": null,
      "issued_on": "2026-01-01",
      "name": "Система мониторинга",
      "numbering": "eskd",
      "parent_id": null,
      "product_id": null,
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "sketch_designation": null,
      "updated_at": "2026-01-01T00:00:00Z"
    },
    {
      "board_id": null,
      "comment": null,
      "created_at": "2026-01-01T00:00:00Z",
      "designations": [
        {
          "code": "465659",
          "designation": "ТРЛЕ.465659.001",
          "entry_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
          "id": "5fb9eb01-e7e4-5de1-875f-f6925e900bfc",
          "kind": "main",
          "serial_number": 1
        }
      ],
      "entity_type": "product",
      "id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
      "internal_designation": null,
      "issued_on": "2026-01-01",
      "name": "Шлюз связи",
      "numbering": "eskd",
      "parent_id": "448e432c-3bd0-5015-bbd4-4d7f5c7f224d",
      "product_id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "sketch_designation": null,
      "updated_at": "2026-01-01T00:00:00Z"
    }
  ],
  "executions": [
    {
      "comment": "Один измерительный канал",
      "designation": "ТРЛЕ.468521.002-01",
      "entry_id": "e30bb579-11d5-5490-95fc-b814521ffb60",
      "execution_number": 1,
      "id": "9335ca56-7da8-5e6a-b94d-ba76dd808c74",
      "issued_on": "2026-01-01",
      "name": "Блок телеметрии"
    },
    {
      "comment": "Два измерительных канала",
      "designation": "ТРЛЕ.468521.002-02",
      "entry_id": "e30bb579-11d5-5490-95fc-b814521ffb60",
      "execution_number": 2,
      "id": "6ff677b4-02e6-5132-bc64-db04051e45e6",
      "issued_on": "2026-01-01",
      "name": "Блок телеметрии"
    },
    {
      "comment": "Канал Ethernet и CAN",
      "designation": "ТРЛЕ.468521.001-01",
      "entry_id": "db932c66-6eb2-5661-b610-4b52245bb6e4",
      "execution_number": 1,
      "id": "5f86bc17-0beb-509c-ac2c-f286a2663060",
      "issued_on": "2026-01-01",
      "name": "Модуль связи"
    },
    {
      "comment": "Канал Ethernet без CAN",
      "designation": "ТРЛЕ.468521.001-02",
      "entry_id": "db932c66-6eb2-5661-b610-4b52245bb6e4",
      "execution_number": 2,
      "id": "56a7dce4-bffd-55f7-94c3-5466f8052d97",
      "issued_on": "2026-01-01",
      "name": "Модуль связи"
    },
    {
      "comment": null,
      "designation": "ТРЛЕ.465659.001-01",
      "entry_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
      "execution_number": 1,
      "id": "e464c20b-79ba-56b8-948a-640bba3e6bf9",
      "issued_on": "2026-01-01",
      "name": "Шлюз связи, с CAN"
    },
    {
      "comment": null,
      "designation": "ТРЛЕ.465659.001-02",
      "entry_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
      "execution_number": 2,
      "id": "5b978f2f-009f-5632-938f-0aa5f26280c0",
      "issued_on": "2026-01-01",
      "name": "Шлюз связи, без CAN"
    }
  ],
  "links": {
    "assemblies": "/api/integration/v1/assemblies?project_id=00ea8a0e-aa6f-5002-9667-fc9f01da3018",
    "assembly_executions": "/api/integration/v1/assembly-executions?project_id=00ea8a0e-aa6f-5002-9667-fc9f01da3018",
    "board_export": "/api/integration/v1/projects/00ea8a0e-aa6f-5002-9667-fc9f01da3018/export",
    "board_families": "/api/integration/v1/projects/00ea8a0e-aa6f-5002-9667-fc9f01da3018/board-families",
    "boards": "/api/integration/v1/projects/00ea8a0e-aa6f-5002-9667-fc9f01da3018/boards",
    "complexes": "/api/integration/v1/complexes?project_id=00ea8a0e-aa6f-5002-9667-fc9f01da3018",
    "designations": "/api/integration/v1/eskd/designations?project_id=00ea8a0e-aa6f-5002-9667-fc9f01da3018",
    "product_executions": "/api/integration/v1/product-executions?project_id=00ea8a0e-aa6f-5002-9667-fc9f01da3018",
    "products": "/api/integration/v1/products?project_id=00ea8a0e-aa6f-5002-9667-fc9f01da3018",
    "project": "/api/integration/v1/projects/00ea8a0e-aa6f-5002-9667-fc9f01da3018",
    "registry": "/api/integration/v1/eskd/entries?project_id=00ea8a0e-aa6f-5002-9667-fc9f01da3018"
  },
  "products": [
    {
      "created_at": "2026-01-01T00:00:00Z",
      "decimal_number": "ТРЛЕ.465659.001",
      "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
      "name": "Шлюз связи",
      "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
      "registry_entry_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
      "updated_at": "2026-01-01T00:00:00Z"
    }
  ],
  "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018"
}
```

<a id="operation-25"></a>
### 25. GET `/api/integration/v1/catalog/objects/{kind}/{object_id}/export`

Export one assembly, product or complex and its available relative resource links. kind is assembly, product or complex. Use the product UUID for product and the registry-entry UUID for assembly or complex.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `kind` | path | yes | string `assembly`, `product`, `complex` |
| `object_id` | path | yes | string (uuid) |

Response schema [CatalogObjectExport](#schema-catalogobjectexport).

Recorded request and representative response

```http
GET /api/integration/v1/catalog/objects/product/6cb69201-f11e-5477-a2c2-5c164f5eacc3/export
```

```json
{
  "api_version": "v1",
  "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
  "kind": "product",
  "links": {
    "composition": "/api/integration/v1/products/6cb69201-f11e-5477-a2c2-5c164f5eacc3/composition",
    "executions": "/api/integration/v1/product-executions?entry_id=4ea79af9-15a6-5952-97c1-32ae310f254f",
    "object": "/api/integration/v1/products/6cb69201-f11e-5477-a2c2-5c164f5eacc3",
    "where_used": "/api/integration/v1/where-used/product/6cb69201-f11e-5477-a2c2-5c164f5eacc3"
  },
  "object": {
    "created_at": "2026-01-01T00:00:00Z",
    "decimal_number": "ТРЛЕ.465659.001",
    "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
    "name": "Шлюз связи",
    "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
    "registry_entry_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
    "updated_at": "2026-01-01T00:00:00Z"
  }
}
```

<a id="operation-26"></a>
### 26. GET `/api/integration/v1/assemblies/{assembly_id}/composition`

List the direct positions of an assembly, in [composition order](#relationship-order). With no execution_id select the base composition. An execution_id selects that assembly's saved execution composition. A nonexistent, unavailable or foreign execution gives HTTP 404.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `assembly_id` | path | yes | string (uuid) |
| `execution_id` | query | no | string (uuid) or null |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [IntegrationRelationshipPage](#schema-integrationrelationshippage).

Recorded request and representative response

```http
GET /api/integration/v1/assemblies/a24c7b03-6217-54d1-b95c-e524bac18b9b/composition?execution_id=56fe6ce8-937f-55ca-a834-3b40240c4b53&limit=2&offset=2
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "component": {
        "board_number": 3,
        "designation": "ТРЛЕ.468365.003",
        "execution_description": null,
        "execution_id": null,
        "execution_number": 0,
        "id": "2d93c44a-48c6-5141-ac59-4eea60e50a23",
        "name": "Плата защиты",
        "object_type": "board-revision",
        "project_id": "167b8dc3-87b3-5880-89e1-f31c60ffcd94",
        "revision": 0
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.436711.001-02",
        "execution_description": "Защита линии питания 24 В",
        "execution_id": "56fe6ce8-937f-55ca-a834-3b40240c4b53",
        "execution_number": 2,
        "id": "a24c7b03-6217-54d1-b95c-e524bac18b9b",
        "name": "Модуль защиты",
        "object_type": "assembly",
        "project_id": "167b8dc3-87b3-5880-89e1-f31c60ffcd94",
        "revision": null
      },
      "position": 2,
      "position_id": "a60daead-b4c9-5642-9983-f1e2952a2f48",
      "quantity": 1,
      "relation": "assembly_position"
    }
  ],
  "limit": 2,
  "offset": 2,
  "total": 3
}
```

<a id="operation-27"></a>
### 27. GET `/api/integration/v1/assembly-executions/{execution_id}/composition`

List a saved assembly execution's direct composition. Equivalent to the parent assembly's composition with this execution_id.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `execution_id` | path | yes | string (uuid) |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [IntegrationRelationshipPage](#schema-integrationrelationshippage).

Recorded request and representative response

```http
GET /api/integration/v1/assembly-executions/006b2efb-3fd2-53cc-a0a8-3c3de6f183fe/composition?limit=100&offset=0
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "component": {
        "board_number": 2,
        "designation": "ТРЛЕ.Э802.99.02.00-02",
        "execution_description": "Питание 24 В",
        "execution_id": "073fc531-7800-5262-a0fe-3518f159e5ad",
        "execution_number": 2,
        "id": "81dbd542-12f1-525c-badd-6b7ef78a7389",
        "name": "Плата интерфейсов",
        "object_type": "board-revision",
        "project_id": "ac7649fb-674a-510d-ae62-facfd2b94aa6",
        "revision": 0
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.Э802.01.01.00-01",
        "execution_description": "Два канала дискретного ввода",
        "execution_id": "006b2efb-3fd2-53cc-a0a8-3c3de6f183fe",
        "execution_number": 1,
        "id": "f2535b9f-ca12-5b05-a541-d41b7c31f5f3",
        "name": "Модуль ввода-вывода",
        "object_type": "assembly",
        "project_id": "ac7649fb-674a-510d-ae62-facfd2b94aa6",
        "revision": null
      },
      "position": 0,
      "position_id": "680658fc-49f5-5b33-8bfb-53bd18a2f23e",
      "quantity": 1,
      "relation": "assembly_position"
    },
    {
      "component": {
        "board_number": 3,
        "designation": "ТРЛЕ.Э802.99.03.10-01",
        "execution_description": "Питание 12 В",
        "execution_id": "e543096f-a054-54a9-97ea-39e1c9e02a12",
        "execution_number": 1,
        "id": "ee80897c-64f4-570b-89a0-7244137c6109",
        "name": "Плата входов",
        "object_type": "board-revision",
        "project_id": "ac7649fb-674a-510d-ae62-facfd2b94aa6",
        "revision": 1
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.Э802.01.01.00-01",
        "execution_description": "Два канала дискретного ввода",
        "execution_id": "006b2efb-3fd2-53cc-a0a8-3c3de6f183fe",
        "execution_number": 1,
        "id": "f2535b9f-ca12-5b05-a541-d41b7c31f5f3",
        "name": "Модуль ввода-вывода",
        "object_type": "assembly",
        "project_id": "ac7649fb-674a-510d-ae62-facfd2b94aa6",
        "revision": null
      },
      "position": 1,
      "position_id": "d58bc970-40c9-5150-af29-952d77994479",
      "quantity": 1,
      "relation": "assembly_position"
    }
  ],
  "limit": 100,
  "offset": 0,
  "total": 2
}
```

<a id="operation-28"></a>
### 28. GET `/api/integration/v1/products/{product_id}/composition`

List a product's direct board relationships and child ESKD entries. product_id is the product UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `product_id` | path | yes | string (uuid) |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [IntegrationRelationshipPage](#schema-integrationrelationshippage).

Recorded request and representative response

```http
GET /api/integration/v1/products/6cb69201-f11e-5477-a2c2-5c164f5eacc3/composition?limit=100&offset=0
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "component": {
        "board_number": 2,
        "designation": "ТРЛЕ.468365.102",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "038b1210-717c-59a0-b785-af1e2d7afddf",
        "name": "Плата CAN",
        "object_type": "board-revision",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": 0
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.465659.001",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
        "name": "Шлюз связи",
        "object_type": "product",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "position": null,
      "position_id": "0f29a165-d0b3-547e-9f90-5c074fe1a987",
      "quantity": null,
      "relation": "eskd_parent"
    },
    {
      "component": {
        "board_number": null,
        "designation": "ТРЛЕ.468521.001",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "db932c66-6eb2-5661-b610-4b52245bb6e4",
        "name": "Модуль связи",
        "object_type": "assembly",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.465659.001",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
        "name": "Шлюз связи",
        "object_type": "product",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "position": null,
      "position_id": "db932c66-6eb2-5661-b610-4b52245bb6e4",
      "quantity": null,
      "relation": "eskd_parent"
    },
    {
      "component": {
        "board_number": null,
        "designation": "ТРЛЕ.468521.002",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "e30bb579-11d5-5490-95fc-b814521ffb60",
        "name": "Блок телеметрии",
        "object_type": "assembly",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.465659.001",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
        "name": "Шлюз связи",
        "object_type": "product",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "position": null,
      "position_id": "e30bb579-11d5-5490-95fc-b814521ffb60",
      "quantity": null,
      "relation": "eskd_parent"
    },
    {
      "component": {
        "board_number": 1,
        "designation": "ТРЛЕ.468365.001",
        "execution_description": null,
        "execution_id": null,
        "execution_number": 0,
        "id": "afc01c00-71c3-514c-8f65-97a36020b8a6",
        "name": "Плата питания",
        "object_type": "board-revision",
        "project_id": "167b8dc3-87b3-5880-89e1-f31c60ffcd94",
        "revision": 0
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.465659.001",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
        "name": "Шлюз связи",
        "object_type": "product",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "position": null,
      "position_id": "45fd5720-807d-5cd1-80dc-22b98ac0fb13",
      "quantity": 1,
      "relation": "product_board"
    },
    {
      "component": {
        "board_number": 3,
        "designation": "ТРЛЕ.Э803.99.03.00",
        "execution_description": null,
        "execution_id": null,
        "execution_number": 0,
        "id": "ae17aacd-400e-5c65-a2c4-2aae293f95dc",
        "name": "Плата RS-485",
        "object_type": "board-revision",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": 0
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.465659.001",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
        "name": "Шлюз связи",
        "object_type": "product",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "position": null,
      "position_id": "d548fcfe-5fb1-506a-9057-9d341044d3cf",
      "quantity": 1,
      "relation": "product_board"
    },
    {
      "component": {
        "board_number": 4,
        "designation": "ТРЛЕ.Э803.99.04.00",
        "execution_description": "Базовая комплектация на 24 В.",
        "execution_id": null,
        "execution_number": 0,
        "id": "ab7c58ed-0512-5891-b965-2aa2f76aa42f",
        "name": "Плата телеметрии",
        "object_type": "board-revision",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": 0
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.465659.001",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
        "name": "Шлюз связи",
        "object_type": "product",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "position": null,
      "position_id": "dd9f91d0-5746-5514-b5c4-d1a075cf219e",
      "quantity": 1,
      "relation": "product_board"
    },
    {
      "component": {
        "board_number": 1,
        "designation": "ТРЛЕ.468365.101",
        "execution_description": null,
        "execution_id": null,
        "execution_number": 0,
        "id": "a4e870a1-86f2-51d2-b563-41346d5a5a96",
        "name": "Плата Ethernet",
        "object_type": "board-revision",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": 0
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.465659.001",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
        "name": "Шлюз связи",
        "object_type": "product",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "position": null,
      "position_id": "ede38a1b-238f-5b7c-bce6-955c798d5845",
      "quantity": 1,
      "relation": "product_board"
    },
    {
      "component": {
        "board_number": 1,
        "designation": "ТРЛЕ.468365.101-04",
        "execution_description": "Альтернативная комплектация компонентов",
        "execution_id": "b1e38583-59e2-5201-a150-6b81a555a152",
        "execution_number": 4,
        "id": "a4e870a1-86f2-51d2-b563-41346d5a5a96",
        "name": "Плата Ethernet",
        "object_type": "board-revision",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": 0
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.465659.001",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
        "name": "Шлюз связи",
        "object_type": "product",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "position": null,
      "position_id": "ef8b9f25-aa7c-55c9-9b09-f18a0cb1d34b",
      "quantity": 2,
      "relation": "product_board"
    },
    {
      "component": {
        "board_number": 2,
        "designation": "ТРЛЕ.Э803.99.02.10",
        "execution_description": null,
        "execution_id": null,
        "execution_number": 0,
        "id": "68dcf6ae-584e-5a1d-b6d1-979a86c2d1ea",
        "name": "Плата CAN",
        "object_type": "board-revision",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": 1
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.465659.001",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
        "name": "Шлюз связи",
        "object_type": "product",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "position": null,
      "position_id": "f1af6ede-926f-5174-a079-68fe02a654c9",
      "quantity": 1,
      "relation": "product_board"
    }
  ],
  "limit": 100,
  "offset": 0,
  "total": 9
}
```

<a id="operation-29"></a>
### 29. GET `/api/integration/v1/complexes/{complex_id}/composition`

List direct ESKD child entries of a complex. complex_id is its registry-entry UUID.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `complex_id` | path | yes | string (uuid) |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [IntegrationRelationshipPage](#schema-integrationrelationshippage).

Recorded request and representative response

```http
GET /api/integration/v1/complexes/448e432c-3bd0-5015-bbd4-4d7f5c7f224d/composition?limit=100&offset=0
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "component": {
        "board_number": null,
        "designation": "ТРЛЕ.465659.001",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
        "name": "Шлюз связи",
        "object_type": "product",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.425541.002",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "448e432c-3bd0-5015-bbd4-4d7f5c7f224d",
        "name": "Система мониторинга",
        "object_type": "complex",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "position": null,
      "position_id": "4ea79af9-15a6-5952-97c1-32ae310f254f",
      "quantity": null,
      "relation": "eskd_parent"
    }
  ],
  "limit": 100,
  "offset": 0,
  "total": 1
}
```

<a id="operation-30"></a>
### 30. GET `/api/integration/v1/where-used/{object_type}/{object_id}`

List direct parents of an object. object_type selects the UUID namespace and matching behavior described below.

| Parameter | Location | Required | Type and constraints |
| --- | --- | --- | --- |
| `object_type` | path | yes | string `board`, `board-revision`, `board-execution`, `assembly`, `assembly-execution`, `product`, `complex`, `detail`, `eskd-entry` |
| `object_id` | path | yes | string (uuid) |
| `execution_number` | query | no | Integer 0–99. Omit for all applicable variants. See [Where Used object selection](#where-used-object-selection). |
| `limit` | query | no | integer, minimum 1, maximum 200, default `100` |
| `offset` | query | no | integer, minimum 0, maximum 1000000, default `0` |

Response schema [IntegrationRelationshipPage](#schema-integrationrelationshippage).

Recorded request and representative response

```http
GET /api/integration/v1/where-used/board-revision/038b1210-717c-59a0-b785-af1e2d7afddf?limit=100&offset=0
```

```json
{
  "api_version": "v1",
  "items": [
    {
      "component": {
        "board_number": 2,
        "designation": "ТРЛЕ.468365.102",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "038b1210-717c-59a0-b785-af1e2d7afddf",
        "name": "Плата CAN",
        "object_type": "board-revision",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": 0
      },
      "parent": {
        "board_number": null,
        "designation": "ТРЛЕ.465659.001",
        "execution_description": null,
        "execution_id": null,
        "execution_number": null,
        "id": "6cb69201-f11e-5477-a2c2-5c164f5eacc3",
        "name": "Шлюз связи",
        "object_type": "product",
        "project_id": "00ea8a0e-aa6f-5002-9667-fc9f01da3018",
        "revision": null
      },
      "position": null,
      "position_id": "0f29a165-d0b3-547e-9f90-5c074fe1a987",
      "quantity": null,
      "relation": "eskd_parent"
    }
  ],
  "limit": 100,
  "offset": 0,
  "total": 1
}
```

### Where Used object selection

`board` accepts a revision UUID and searches every accessible revision in its logical family when execution_number is absent. With that filter it is restricted to that revision. `board-revision` searches that revision. `board-execution` takes the stored numbered board execution UUID. `assembly` takes an assembly registry-entry UUID and searches its variants. `assembly-execution` takes a stored assembly execution UUID. `product` takes a product UUID. `complex` and `detail` take their ESKD registry-entry UUIDs. `eskd-entry` takes any ESKD entry UUID and resolves board/product source objects.

`execution_number` is optional integer 0–99. Zero selects explicit base usages. Null/unknown ESKD relationships do not match zero. A missing numbered execution is 404. An existing execution with no accessible usages yields an empty page. The filter combined with a board-execution or assembly-execution UUID is 422. It is also invalid for complex/detail, including their eskd-entry form. Product-to-complex links do not record a selected product execution.

<a id="relationship-order"></a>

Composition pages order by stored position with null last, then relation and position_id. Where Used orders first by component revision with null first, then component UUID, parent UUID and parent execution UUID with base first, then composition ordering. Internal linking identifiers can cause order to differ from display names. For a selected-project key the `position` value is null while available ordering remains. The API checks scope on both ends before counting relationships. Numbered assembly compositions are saved snapshots and may be empty; the base composition can also contain older links without an explicit equivalent position.

<a id='response-field-dictionary'></a>
## Response field dictionary

Tables state OpenAPI presence and nullability separately. A required nullable field is present and may contain JSON null. An optional field can be omitted. Null means absent or unknown as described for that field, zero is a value, and [] is a present empty collection. Dates use YYYY-MM-DD. Date-times use RFC 3339; preserve the explicit offset, with Z indicating UTC. Numeric quantities count units represented by the relation or inventory field. The model exposes no physical measurement unit for these quantities. Display names and designations can change; use typed UUIDs as identities.

<a id="schema-boardstatus"></a>
### BoardStatus

Values `development`, `ordered`, `received`, `production`, `archive`. Archived boards remain readable.

<a id="schema-catalogdesignation"></a>
### CatalogDesignation

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `id` | string (uuid) | required | Designation-record UUID, distinct from registry-entry UUID. |
| `entry_id` | string (uuid) | required | UUID of the associated ESKD registry entry. |
| `kind` | string | required | Designation kind: main, assembly or pcb. |
| `code` | string | required | Six-digit ESKD code string; retain leading zeroes. |
| `serial_number` | integer | required | Designation serial number, from 1 to 999. |
| `designation` | string | required | Display designation; it may change and is not an immutable identifier. |

<a id="schema-catalogentry"></a>
### CatalogEntry

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `id` | string (uuid) | required | Registry-entry UUID. For a product this differs from the product UUID. |
| `entity_type` | string | required | Registry type: complex, product, assembly, detail or board. |
| `numbering` | string `eskd`, `sketch` | required | sketch when a sketch number exists, otherwise eskd. |
| `project_id` | string (uuid) | required | Owning project UUID. |
| `name` | string | required | Name or display label of the object. |
| `internal_designation` | string or null | required | Internal designation, if any. |
| `sketch_designation` | string or null | required | Sketch designation, if any. |
| `comment` | string or null | required | Comment associated with this record. |
| `issued_on` | string (date) or null | required | Date the designation or execution was issued, YYYY-MM-DD. |
| `parent_id` | string (uuid) or null | required | Accessible parent ESKD entry UUID. Null also covers no parent or inaccessible parent. |
| `product_id` | string (uuid) or null | required | Linked product UUID for a product entry, otherwise null. |
| `board_id` | string (uuid) or null | required | Linked board-revision UUID for a board entry, otherwise null. |
| `designations` | array of [CatalogDesignation](#schema-catalogdesignation) | required | Assigned designation records; may be empty. |
| `created_at` | string (date-time) | required | Creation date and time in RFC 3339 format. |
| `updated_at` | string (date-time) | required | Last update date and time in RFC 3339 format. |

<a id="schema-catalogexecution"></a>
### CatalogExecution

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `id` | string (uuid) | required | UUID of this saved execution of a registry entry. |
| `entry_id` | string (uuid) | required | UUID of the associated ESKD registry entry. |
| `execution_number` | integer | required | Design variant number. 0 identifies a known base execution; a positive number identifies a numbered execution. |
| `name` | string | required | Assembly execution uses the source entry name; product execution uses its saved execution name. |
| `comment` | string or null | required | Comment associated with this record. |
| `issued_on` | string (date) or null | required | Date the designation or execution was issued, YYYY-MM-DD. |
| `designation` | string or null | required | Displayed execution designation, null if the source entry has none. The base has no -00 suffix. |

<a id="schema-catalogobjectexport"></a>
### CatalogObjectExport

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `api_version` | string | optional | Contract version. The current service returns v1. |
| `kind` | string | required | Exported object kind: assembly, product or complex. |
| `id` | string (uuid) | required | Product UUID for product, registry-entry UUID for assembly or complex. |
| `object` | [CatalogEntry](#schema-catalogentry) or [CatalogProduct](#schema-catalogproduct) | required | CatalogProduct for product, otherwise CatalogEntry. |
| `links` | object mapping strings to string | required | Named relative URLs for available related resources; keys depend on the object type. |

<a id="schema-catalogpage-catalogdesignation-"></a>
### CatalogPage_CatalogDesignation_

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `api_version` | string | optional | Contract version. The current service returns v1. |
| `items` | array of [CatalogDesignation](#schema-catalogdesignation) | required | Items in this page. An empty page has []. |
| `total` | integer | required | Number of accessible matching records before pagination. |
| `limit` | integer | required | Requested page size. |
| `offset` | integer | required | Number of matching records skipped. |

<a id="schema-catalogpage-catalogentry-"></a>
### CatalogPage_CatalogEntry_

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `api_version` | string | optional | Contract version. The current service returns v1. |
| `items` | array of [CatalogEntry](#schema-catalogentry) | required | Items in this page. An empty page has []. |
| `total` | integer | required | Number of accessible matching records before pagination. |
| `limit` | integer | required | Requested page size. |
| `offset` | integer | required | Number of matching records skipped. |

<a id="schema-catalogpage-catalogexecution-"></a>
### CatalogPage_CatalogExecution_

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `api_version` | string | optional | Contract version. The current service returns v1. |
| `items` | array of [CatalogExecution](#schema-catalogexecution) | required | Items in this page. An empty page has []. |
| `total` | integer | required | Number of accessible matching records before pagination. |
| `limit` | integer | required | Requested page size. |
| `offset` | integer | required | Number of matching records skipped. |

<a id="schema-catalogpage-catalogproduct-"></a>
### CatalogPage_CatalogProduct_

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `api_version` | string | optional | Contract version. The current service returns v1. |
| `items` | array of [CatalogProduct](#schema-catalogproduct) | required | Items in this page. An empty page has []. |
| `total` | integer | required | Number of accessible matching records before pagination. |
| `limit` | integer | required | Requested page size. |
| `offset` | integer | required | Number of matching records skipped. |

<a id="schema-catalogproduct"></a>
### CatalogProduct

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `id` | string (uuid) | required | Product UUID in the main catalog. |
| `project_id` | string (uuid) | required | Owning project UUID. |
| `decimal_number` | string | required | Stored product designation. |
| `name` | string | required | Name or display label of the object. |
| `registry_entry_id` | string (uuid) or null | required | Accessible ESKD product-entry UUID, or null. |
| `created_at` | string (date-time) | required | Creation date and time in RFC 3339 format. |
| `updated_at` | string (date-time) | required | Last update date and time in RFC 3339 format. |

<a id="schema-catalogprojectexport"></a>
### CatalogProjectExport

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `api_version` | string | optional | Contract version. The current service returns v1. |
| `project_id` | string (uuid) | required | Owning project UUID. |
| `entries` | array of [CatalogEntry](#schema-catalogentry) | required | Project registry entries and their designations. |
| `products` | array of [CatalogProduct](#schema-catalogproduct) | required | Project products. |
| `executions` | array of [CatalogExecution](#schema-catalogexecution) | required | Saved executions of project registry entries. |
| `links` | object mapping strings to string | required | Named relative URLs for available related resources; keys depend on the object type. |

<a id="schema-httpvalidationerror"></a>
### HTTPValidationError

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `detail` | array of [ValidationError](#schema-validationerror) | optional | List of ValidationError records for a 422 validation failure. |

<a id="schema-integrationboardfamilies"></a>
### IntegrationBoardFamilies

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `api_version` | string | optional | Contract version. The current service returns v1. |
| `items` | array of [IntegrationBoardFamily](#schema-integrationboardfamily) | required | Items in this page. An empty page has []. |
| `total` | integer | required | Number of accessible matching records before pagination. |
| `limit` | integer | required | Requested page size. |
| `offset` | integer | required | Number of matching records skipped. |

<a id="schema-integrationboardfamily"></a>
### IntegrationBoardFamily

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `project_id` | string (uuid) | required | Owning project UUID. |
| `board_number` | integer | required | Logical board number within the project. |
| `revisions_count` | integer | required | Count of non-deleted revisions in this family. |

<a id="schema-integrationboardlistresponse"></a>
### IntegrationBoardListResponse

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `api_version` | string | optional | Contract version. The current service returns v1. |
| `items` | array of [IntegrationBoardResponse](#schema-integrationboardresponse) | required | Items in this page. An empty page has []. |
| `total` | integer | required | Number of accessible matching records before pagination. |
| `limit` | integer | required | Requested page size. |
| `offset` | integer | required | Number of matching records skipped. |

<a id="schema-integrationboardresponse"></a>
### IntegrationBoardResponse

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `id` | string (uuid) | required | UUID of this specific board revision. |
| `project_id` | string (uuid) | required | Owning project UUID. |
| `project_number` | integer | required | Project number. |
| `project_name` | string | required | Project display name. |
| `board_number` | integer | required | Logical board number within the project. |
| `name` | string | required | Name or display label of the object. |
| `revision` | integer | required | Revision number within the logical board family. |
| `assembly_designation` | string | required | Displayed assembly designation of this board revision. |
| `pcb_designation` | string or null | required | Displayed PCB designation; null when a PCB designation is unassigned. |
| `legacy_designation` | string or null | required | Stored legacy assembly designation; does not create another identity. |
| `textolite_name` | string or null | required | Stored PCB designation. The displayed value is pcb_designation. |
| `altium_project_name` | string or null | required | Saved Altium project name. |
| `altium_link` | string or null | required | Saved Altium link. |
| `release_revision` | string or null | required | Release revision string, distinct from the numerical revision field. |
| `revision_name` | string or null | required | Revision label. |
| `initial_execution_description` | string or null | required | Explicit description of the base execution, if any. |
| `status` | [BoardStatus](#schema-boardstatus) | required | BoardStatus. Archived revisions remain available for reading. |
| `quantity_stock` | integer | required | Recorded inventory quantity. |
| `quantity_ordered` | integer | required | Recorded ordered quantity. |
| `quantity_production` | integer | required | Recorded production quantity. |
| `comment` | string or null | required | General board/revision comment, distinct from the base-execution description. |
| `executions` | array of [IntegrationExecutionResponse](#schema-integrationexecutionresponse) | required | Active stored numbered executions. The base is returned separately by the board executions route. |
| `created_at` | string (date-time) | required | Creation date and time in RFC 3339 format. |
| `updated_at` | string (date-time) | required | Last update date and time in RFC 3339 format. |

<a id="schema-integrationboardvariant"></a>
### IntegrationBoardVariant

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `id` | string (uuid) or null | required | Stored numbered execution UUID. Null for the base; board_id identifies its revision. |
| `board_id` | string (uuid) | required | Board revision UUID. |
| `execution_number` | integer | required | Design variant number. 0 identifies a known base execution; a positive number identifies a numbered execution. |
| `designation` | string | required | Base designation has no -00 suffix. Numbered variants have a suffix. |
| `description` | string or null | required | Explicit description of this selected execution. Null means absent. |

<a id="schema-integrationboardvariants"></a>
### IntegrationBoardVariants

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `api_version` | string | optional | Contract version. The current service returns v1. |
| `items` | array of [IntegrationBoardVariant](#schema-integrationboardvariant) | required | Items in this page. An empty page has []. |
| `total` | integer | required | Number of accessible matching records before pagination. |
| `limit` | integer | required | Requested page size. |
| `offset` | integer | required | Number of matching records skipped. |

<a id="schema-integrationexecutionresponse"></a>
### IntegrationExecutionResponse

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `id` | string (uuid) | required | UUID of this stored numbered board execution. |
| `execution_number` | integer | required | Design variant number. 0 identifies a known base execution; a positive number identifies a numbered execution. |
| `designation` | string | required | Display designation; it may change and is not an immutable identifier. |
| `description` | string | required | Description of this numbered board execution. |
| `created_at` | string (date-time) | required | Creation date and time in RFC 3339 format. |
| `updated_at` | string (date-time) | required | Last update date and time in RFC 3339 format. |

<a id="schema-integrationprojectexportresponse"></a>
### IntegrationProjectExportResponse

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `api_version` | string | optional | Contract version. The current service returns v1. |
| `exported_at` | string (date-time) | required | Time the export was produced. This is not a change cursor. |
| `project` | [IntegrationProjectResponse](#schema-integrationprojectresponse) | required | Project card in this export. |
| `boards` | array of [IntegrationBoardResponse](#schema-integrationboardresponse) | required | Non-deleted board revisions and their stored numbered executions. |

<a id="schema-integrationprojectlistresponse"></a>
### IntegrationProjectListResponse

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `api_version` | string | optional | Contract version. The current service returns v1. |
| `items` | array of [IntegrationProjectResponse](#schema-integrationprojectresponse) | required | Items in this page. An empty page has []. |
| `total` | integer | required | Number of accessible matching records before pagination. |
| `limit` | integer | required | Requested page size. |
| `offset` | integer | required | Number of matching records skipped. |

<a id="schema-integrationprojectresponse"></a>
### IntegrationProjectResponse

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `id` | string (uuid) | required | Project UUID. |
| `number` | integer | required | Numeric project number. |
| `name` | string | required | Name or display label of the object. |
| `description` | string or null | required | Project description. Null means no description. |
| `is_visible` | boolean | required | Visibility in the interactive UI. Service-key scope independently controls API access. |
| `boards_count` | integer | required | Count of non-deleted board revisions, including archived ones. |
| `created_at` | string (date-time) | required | Creation date and time in RFC 3339 format. |
| `updated_at` | string (date-time) | required | Last update date and time in RFC 3339 format. |

<a id="schema-integrationrelationship"></a>
### IntegrationRelationship

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `relation` | string `assembly_position`, `legacy_assembly_board`, `product_board`, `eskd_parent` | required | Direct relationship kind: assembly_position, legacy_assembly_board, product_board or eskd_parent. |
| `position_id` | string | required | String position identifier. A legacy link may use assembly_id:board_id. |
| `position` | integer or null | required | Stored sequence position, or null. A selected-project key always receives null. |
| `quantity` | integer or null | required | Quantity in this direct position. Null for eskd_parent and 0 is meaningful for assembly executions. |
| `parent` | [IntegrationRelationshipObject](#schema-integrationrelationshipobject) | required | Reference to the immediate parent object. |
| `component` | [IntegrationRelationshipObject](#schema-integrationrelationshipobject) | required | Reference to the immediate component object. |

<a id="schema-integrationrelationshipobject"></a>
### IntegrationRelationshipObject

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `object_type` | string `board-revision`, `assembly`, `product`, `complex`, `detail` | required | Normalized type: board-revision, assembly, product, complex or detail. |
| `id` | string (uuid) | required | Board-revision, product or ESKD-entry UUID according to object_type. |
| `project_id` | string (uuid) | required | Owning project UUID. |
| `name` | string | required | Name or display label of the object. |
| `designation` | string or null | required | Display designation; it may change and is not an immutable identifier. |
| `board_number` | integer or null | optional | Board number only for a revision reference. |
| `revision` | integer or null | optional | Board revision number, otherwise null. |
| `execution_id` | string (uuid) or null | optional | UUID of a selected stored numbered execution; null can denote the base or an unknown selection, interpret execution_number. |
| `execution_number` | integer or null | optional | 0 is a known base, positive is numbered, null means an execution selection is not specified. |
| `execution_description` | string or null | optional | Description of the selected execution, if known. |

<a id="schema-integrationrelationshippage"></a>
### IntegrationRelationshipPage

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `api_version` | string | optional | Contract version. The current service returns v1. |
| `items` | array of [IntegrationRelationship](#schema-integrationrelationship) | required | Items in this page. An empty page has []. |
| `total` | integer | required | Number of accessible matching records before pagination. |
| `limit` | integer | required | Requested page size. |
| `offset` | integer | required | Number of matching records skipped. |

<a id="schema-validationerror"></a>
### ValidationError

| Field | Type | Presence | Meaning |
| --- | --- | --- | --- |
| `loc` | array of string or integer | required | Path to the invalid input, for example query and limit. |
| `msg` | string | required | Validation error description. |
| `type` | string | required | Machine-readable validation error code. |
| `input` | any JSON | optional | Original input when included; may be any JSON value including null. |
| `ctx` | object | optional | Additional validation context when supplied. |
