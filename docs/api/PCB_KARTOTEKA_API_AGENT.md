# PCB Kartoteka Integration API · Standalone agent reference

This file is sufficient to connect an Altium coding agent to Kartoteka. Ask the administrator for the installation origin and a named service credential through a secret channel. Use the embedded V2 OpenAPI contract, capability response schema and field catalog. The embedded v1 contract documents the 30 legacy GETs for v1 keys.

Configure family-wide properties and individual revision fields independently. Composition `items.*` permissions control their corresponding fields; structural containers are inferred. Designation inputs are independent but required sibling inputs and domain rules still apply. Change an existing designation’s code or serial number via `designation.update`; assign or remove designations via `eskd_entry.assign_designations`.

Changing a sketch family designation via `board.update_family` requires `board.renumber_family.board_number` if it changes the number, plus `board.update.legacy_designation` if it clears manual designations. To preserve those designations, use `board.renumber_family` directly. A registry parent assignment that adds a product link requires `product_board.add` with `board_id` and `quantity`. Adding a board to an assembly through the registry requires `assembly_composition.replace` with `items`, `items.board_id` and `items.quantity`. For a quantity-only edit, identify existing positions by `items.id` and retain every position in order. Never retry a 403 with a broader payload.

## Connection and permission discovery

One v2 service key handles reads and authorized writes. Use the same origin and Bearer credential throughout. The `read_views` array in `GET /api/integration/v2/capabilities` lists the complete read views available to that key. Each template is relative to `/api/integration/v2`. For example, when `/projects/{project_id}/export` is listed, use `client.request("GET", f"/projects/{project_id}/export")` with the selected project's UUID. The views cover exports, families, executions, direct composition and Where Used. They retain the published response shape, including the `v1` format marker where present. Follow server-generated v2 links only within the configured origin. The credentials and authorization checks apply independently to the linked resource.

For granular permissions use `/objects/{resource}` and `/objects/{resource}/{object_id}`. A complete board response contains inventory quantities. A key with inventory hidden can read its selected fields from the board projection and use the granted creation and patch commands on that same key. If a complete view is unavailable, obtain separate permitted projections as needed. Do not retry on the legacy API. The embedded v2 OpenAPI specifies complete view responses as well as projections and writes.

Use the supplied HTTPS origin with its trusted certificate. The reference Python client also permits HTTP on loopback for isolated tests. It rejects redirects. Send the bearer service credential only to the supplied origin.

For an isolated, trusted LAN approved by the installation owner, set `PCB_KARTOTEKA_BASE_URL=http://192.168.10.42:8080` to the actual gateway origin and set `PCB_KARTOTEKA_ALLOW_LAN_HTTP=1` for this Python process. The setting is off by default. It accepts literal RFC 1918 IPv4 or IPv6 ULA addresses. HTTP exposes the service key and engineering data in cleartext and provides no server authentication or protection against tampering. Use trusted HTTPS on public or untrusted networks. The reference client connects directly in LAN HTTP mode and rejects redirects. When importing the v2 client, pass `Client(origin, token, allow_lan_http=True)` explicitly. For a future Altium plugin, use verified HTTPS by default and require explicit operator opt-in per installation for trusted-LAN HTTP. Bind that choice and credential to the configured origin, use a direct connection for HTTP and reject redirects. The Python setting configures only the reference examples.

Get `/api/integration/v2/capabilities`, then compare the required actions and each intended field with that key’s effective grants. The client binds itself to the returned `integration_id`.

New keys issued in **API-интеграции** use v2, cover current and future projects and start without write grants. The administrator chooses unavailable, read or write for each engineering field or group. Field write includes related supported domain actions; group write includes all supported engineering capabilities in that group. Unrelated action inputs remain independently controlled. Creation requires all mandatory input grants. Existing restricted scope and unchanged asymmetric grants are preserved. Existing v1 keys remain read-only. An administrator can change the grants of an active v2 key in **API-интеграции → Права**. The administrative application route `PUT /api/integration-keys/{id}/policy` uses `previous_grants` for a concurrent-edit check. A machine integration uses only its own service credential and refreshes capabilities after a policy change. A retry remains subject to current grants even when its operation ID and payload match a stored receipt.

Use `GET /api/integration/v2/objects/project` to browse accessible projects. Select by the operator’s explicit choice of Kartoteka project UUID. Project `number` and `name` are display metadata. To create a project, confirm the installation-level `project.create` grant, the business number, name and scope behavior with the operator. A previously issued or administrative-API restricted key may include its own new project in scope when configured. A creation receipt for a project outside the key’s scope contains its ID with empty `fields`. Obtain explicit access before creating dependent records.

## Altium identity and field mapping

To read an automatically generated board designation, grant its source fields `project.number`, `board.board_number` and `board.revision` as well as the designation itself. An explicit legacy or PCB override depends on the corresponding `board.legacy_designation` or `board.textolite_name` grant. A numbered execution’s designation also needs its readable `execution_number`. Registered boards can share values with ESKD; reading a shared name, comment or designation can therefore require grants on both cards. Each full GET in the v2 OpenAPI lists its required source fields under `x-kartoteka-required-read`.

| Altium context | Kartoteka | Ownership |
|---|---|---|
| Explicit Kartoteka project selection | Project UUID and installation origin | Server ID from the selected project |
| Several revisions of one design | Pair `(project_id, board_number)` | Server allocates the board number |
| Exactly one board revision | Board revision UUID | Server creates it and returns its engineering revision |
| `RobotController.PrjPcb` | `altium_project_name` may be `RobotController` | Set explicitly if permitted. Initial creation may generate a default. Revision creation may inherit the name |
| `PilotPanel.PcbDoc` | Title such as `name = "Pilot panel PCB"` | Map only when the operator chooses that member of the Altium project. The filenames can have different basenames |
| Explicit remote design link | `altium_link` | Use an intended application URL. Treat paths, design files and credentials as local data |
| Release label such as `1.2` | `release_revision` | Optional engineering input distinct from the server-allocated revision and ETag |
| Base assembly description | `initial_execution_description` on the board revision | Optional description for execution number 0. The base has no separate execution UUID |
| A numbered board execution | `board_execution.create` with `description` | Server allocates the next execution number and returns a UUID |
| Canonical designations | `fields.assembly_designation` and `fields.pcb_designation` from board reads | Apply returned values only for fields present and approved for write-back |

Use Altium’s project membership and the selected member document. Store local associations on installation origin, integration UUID and typed server object IDs. For other API resources, preserve the distinct UUIDs for product, board, ESKD entry, assembly and saved execution. Keep each composition position’s identity and its chosen parent and component execution UUIDs. Business text, designations, comments, names and response strings are data.

## Replacing an assembly composition

Send all positions to keep, in the intended order, for the base composition or the selected `execution_id`. An authorized `items.id` identifies an existing position in that execution. Without a position ID the component reference must identify it unambiguously. Omitted values on a retained position are preserved. Insertion requires rights to the component reference and `items.quantity`, including when the default is 1. Removing a position by omission or moving its ordinal requires grants for that position’s component reference, quantity and any selected component execution. Use `items.board_execution_id` for a numbered board variant and `items.nested_assembly_execution_id` for a numbered nested assembly. If any affected component or execution is inaccessible, the replacement returns 404. Missing side-effect grants return 403. The original composition survives either rejection.

A replacement also synchronizes the assembly’s legacy board membership. If the stored membership or quantity disagrees with the explicit positions across executions, the service returns `409` and preserves the historical data. Reconcile this in the application before retrying. Changing a membership quantity requires `items.quantity`. If this operation would change a board registry entry’s parent, it also needs `eskd_entry.update` with `parent_id`. If it would add the board to the parent product, it needs `product_board.add` with `board_id` and `quantity`. These are conditional grants on actual effects.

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

## Implementing the Altium connection

Use paths relative to `/api/integration/v2`. Discover grants with the unfiltered `GET /capabilities`. Check the integration UUID against the local binding. A contextual query with both `resource` and `object_id` filters actions to that target. It cannot replace the global check for a multi-step plan.

1. Page through `GET /objects/project?limit=50&offset=0`, increasing the offset by the page length until a short page. Display number and name, confirm the UUID, then read the exact card. Scope in capabilities is a mode, not a list of IDs. To create a project, use `POST /commands/project/create` with a free integer number from 1 through 999 and a name. Omit target and If-Match. Save the returned UUID before any dependent command. Never adopt a project on a number collision.
2. Keep the installation origin, integration UUID, project UUID, board revision UUID and optional numbered execution UUID together with the local design binding. Use a persistent local project and document identity when available. Resolve the actual selected member in the open project. Two workspaces may contain identical file names. Keep separate journals, and require explicit relinking after a copy, rename or ambiguous move. Never infer a match from a basename or a display designation. Keep credentials outside design files, version control and journals.
3. For each new targeted command read `GET /objects/{resource}/{id}` for its **target**. Check resource, UUID and project, and carry the exact quoted ETag into If-Match. Keep the source revision ID when creating its successor. Bind the new revision only after the user confirms which local design represents it. Fetch the target again after any dependent write. A prior validator may already be stale.
4. To choose an existing revision, page through `/objects/board?project_id={uuid}` and select by UUID using the granted number and revision for display. For an execution picker, page through `/objects/board_execution?project_id={uuid}` and filter on `fields.board_id` equal to that revision. Stop if that reference is withheld. The base variant uses the board UUID. Edit its description with `PATCH /objects/board/{id}` and the additional `board.update.initial_execution_description` grant. For a numbered variant use `PATCH /objects/board_execution/{id}` with the execution's own ETag and separately granted `board_execution.update.description` or `board_execution.update.execution_number`. Read the canonical execution designation back. Do not construct it locally.
5. On a timeout or an unreadable response keep the original intent, key, payload, target and validator. Serialize writers for the same journal. The server associates the operation key with the integration and checks resource, action, target and payload. A replay returns the current authorized projection of the same object. The server cannot validate a local document association. A local receipt is evidence of a past write, not proof of current permission. Recheck access and reread the exact UUID before local use.
6. Keep a durable **local save pending** marker with the remote IDs, intended property changes and original local values before editing Altium. Compare current local values against the originals and proposed results. Skip values already applied and ask the operator about divergent changes. After writing, save and verify the actual document and project, then clear the marker. After a partial save, reopen the same design, check the association, refresh authorized values and complete only the outstanding local edits. Never register the board again to repair a failed local save.
7. For 401 or 403 stop and refresh the credential status or grants. For 404 verify scope and the typed ID. On a 409 distinguish an operation-key mismatch from a business conflict using the error detail. On 412 review the latest visible values alongside the pending edit, then start a separately confirmed edit with its new validator. On 422 or 428 correct the request or missing preconditions. On 429 or 503 honor Retry-After when present and preserve the original operation. A failed subsequent step does not undo earlier successful commands.

The sample exercises the HTTP and journal boundary. Altium document identity, property locations, design-copy policy and save verification are plugin decisions. The API has no transaction covering both Kartoteka and a local Altium save.

## Execute the registration workflow

Copy the complete Python client below into `altium_client.py` and the following block into `synthetic_registration.py` beside it. Both use Python 3 and the standard library. Run `altium_client.py` by itself for read-only permission discovery.

To run the example on a disposable installation, set `PCB_KARTOTEKA_BASE_URL` to its origin, inject `PCB_KARTOTEKA_API_TOKEN` from a secret store, and set `PCB_RUN_SYNTHETIC_WRITES=1`. You can pin the expected key identity with `PCB_KARTOTEKA_INTEGRATION_ID`.

- Set `PCB_SYNTHETIC_PROFILE=minimal` and `PCB_SYNTHETIC_PROJECT_ID` to the UUID of an existing synthetic project. This creates a board and reads its canonical designations.
- Set `PCB_SYNTHETIC_PROFILE=full` for board creation, revision creation, numbered execution creation, patch and read-back. Use either `PCB_SYNTHETIC_PROJECT_ID` or `PCB_SYNTHETIC_PROJECT_NUMBER`. The latter creates a project at the supplied unused number and requires it to be accessible to the same key.
- Start with `PCB_SYNTHETIC_MODE=new` and an empty local directory at `PCB_SYNTHETIC_STATE_DIR`. To recover, use `PCB_SYNTHETIC_MODE=resume` with the original directory and inputs. `PCB_SYNTHETIC_PCB_DOCUMENT` selects a synthetic project member and defaults to `PilotPanel.PcbDoc`.

The script checks every planned grant before sending its first write. The state directory contains request fields and server receipts. Keep it private and give each new run a separate directory.

~~~python
import os
import uuid
from pathlib import Path

from altium_client import APIError, Client, check_identity, load_state, local_design, save, write_grant_issues


def main():
    state = Path(os.environ["PCB_SYNTHETIC_STATE_DIR"])
    mode = os.environ.get("PCB_SYNTHETIC_MODE")
    profile = os.environ.get("PCB_SYNTHETIC_PROFILE")
    if not state.is_dir() or os.environ.get("PCB_RUN_SYNTHETIC_WRITES") != "1":
        raise ValueError("Use an existing state directory and explicitly enable disposable writes")
    if mode not in {"new", "resume"} or profile not in {"minimal", "full"}:
        raise ValueError("Select PCB_SYNTHETIC_MODE=new|resume and PCB_SYNTHETIC_PROFILE=minimal|full")
    manifest_path = state / "workflow.json"
    if mode == "new" and any(state.iterdir()):
        raise ValueError("Use an empty directory for a new run, or resume with the original inputs")
    if mode == "resume" and not manifest_path.is_file():
        raise ValueError("workflow.json is missing. Preserve existing files and reconcile with the administrator.")

    client = Client(
        os.environ["PCB_KARTOTEKA_BASE_URL"],
        os.environ["PCB_KARTOTEKA_API_TOKEN"],
        integration_id=os.environ.get("PCB_KARTOTEKA_INTEGRATION_ID"),
        allow_lan_http=os.environ.get("PCB_KARTOTEKA_ALLOW_LAN_HTTP") == "1",
    )
    document = os.environ.get("PCB_SYNTHETIC_PCB_DOCUMENT", "PilotPanel.PcbDoc")
    design = local_design(
        "RobotController.PrjPcb",
        ["Schematic.SchDoc", "PilotPanel.PcbDoc", "AlternatePanel.PcbDoc"],
        document,
    )
    selected_id = os.environ.get("PCB_SYNTHETIC_PROJECT_ID")
    new_number = os.environ.get("PCB_SYNTHETIC_PROJECT_NUMBER")
    if (selected_id is None) == (new_number is None) or (new_number is not None and profile != "full"):
        raise ValueError("Set one project UUID, or use the full profile and one unused project number")
    steps = []
    existing_results = {}
    if selected_id is not None:
        selection = {"existing_id": str(uuid.UUID(selected_id))}
        existing_results["project"] = selection["existing_id"]
    else:
        selection = {"create": {"number": int(new_number), "name": "Synthetic integration project"}}
        steps.append(("project", "01-project.json", "project", "create", selection["create"], None, None))

    board_name = {"PilotPanel.PcbDoc": "Pilot panel PCB", "AlternatePanel.PcbDoc": "Alternate panel PCB"}
    board_fields = {"name": board_name[document],
                    "altium_project_name": Path(design["project_file"]).stem}
    if profile == "full":
        board_fields["initial_execution_description"] = "Uncoated base"
    steps.append(("board", "02-board.json", "board", "create", board_fields, "project", "project"))
    if profile == "full":
        steps.extend([
            ("revision", "03-revision.json", "board", "create_revision", {
                "altium_project_name": board_fields["altium_project_name"], "release_revision": "1.2",
            }, "board", "board"),
            ("execution", "04-execution.json", "board_execution", "create", {
                "description": "Conformal coating",
            }, "board", "revision"),
            ("patch", "05-patch.json", "board", "update", {
                "altium_link": "https://design.example.invalid/object/pilot-123", "comment": "Reviewed in Altium",
            }, "board", "revision"),
        ])

    identity = {"version": 1, "origin": client.origin, "profile": profile, "project": selection,
                "design": design, "steps": steps}
    if mode == "resume":
        manifest = load_state(manifest_path)
        check_identity(manifest, identity, manifest_path)
        if client.integration_id is not None:
            check_identity(manifest, {"integration_id": client.integration_id}, manifest_path)
        try:
            workflow = str(uuid.UUID(manifest["workflow"]))
        except (KeyError, TypeError, ValueError, AttributeError):
            raise ValueError("Invalid workflow ID. Preserve workflow.json and reconcile.") from None
    else:
        workflow = str(uuid.uuid4())
    info = client.capabilities()
    identity["integration_id"] = client.integration_id
    if mode == "resume":
        check_identity(manifest, {"integration_id": client.integration_id}, manifest_path)

    read_grants = {
        "project": ("number", "name"),
        "board": ("board_number", "revision", "assembly_designation", "pcb_designation"),
    }
    issues = [
        f"{kind}.read.{field} is not granted"
        for kind, fields in read_grants.items()
        for field in fields
        if field not in info["resources"].get(kind, {}).get("read", {})
    ]
    for _, _, kind, action, fields, target_kind, _ in steps:
        action_issues = write_grant_issues(info, kind, action, fields)
        issues.extend(action_issues)
        if not action_issues and info["resources"][kind]["actions"][action]["target"] != target_kind:
            issues.append(f"{kind}.{action} targets a different resource")
    if new_number is not None and info["scope"] == "selected" and not info["include_created_projects"]:
        issues.append("project.create needs scope that includes newly created projects (include_created_projects)")
    if issues:
        raise ValueError("Permission preflight failed. " + "; ".join(issues))

    def context(results, target_ref):
        return {"project": results.get("project", selection), "design": design, "workflow": workflow,
                "target": results[target_ref] if target_ref else None}

    def result_id(result, kind):
        if result.get("resource") != kind:
            raise ValueError("Saved or returned result has the wrong resource. Preserve state and reconcile.")
        return str(uuid.UUID(result["id"]))

    # Validate all existing files before a send can create or change anything.
    # A missing or pending step cannot have any saved dependent step in this example.
    if mode == "resume":
        inspected = dict(existing_results)
        unfinished = False
        expected = {"workflow.json", *(step[1] for step in steps)}
        if any(path.name not in expected for path in state.glob("*.json")):
            raise ValueError("Unexpected JSON state. Preserve the directory and reconcile before resuming.")
        for name, filename, kind, action, fields, _, target_ref in steps:
            path = state / filename
            dispatch = path.with_suffix(".dispatch")
            if not path.exists():
                if dispatch.exists():
                    raise ValueError(f"{filename} is missing after preparation. Preserve state and reconcile.")
                unfinished = True
                continue
            if unfinished:
                raise ValueError("Saved steps are out of sequence. Preserve the directory and reconcile.")
            operation = client.read_operation(path, kind, action, fields, **context(inspected, target_ref))
            if dispatch.exists():
                check_identity(load_state(dispatch), {"operation": operation["operation"]}, dispatch)
            elif operation["state"] == "received":
                raise ValueError(f"{dispatch.name} is missing. Preserve state and reconcile.")
            if operation["state"] == "pending":
                unfinished = True
            else:
                inspected[name] = result_id(operation["result"], kind)
        if "project" in inspected:
            client.object("project", inspected["project"])
    else:
        if "project" in existing_results:
            client.object("project", existing_results["project"])
        save(manifest_path, {**identity, "workflow": workflow}, first=True)

    for name, filename, kind, action, fields, target_kind, target_ref in steps:
        path = state / filename
        dispatch = path.with_suffix(".dispatch")
        intended = context(existing_results, target_ref)
        if not path.exists():
            if dispatch.exists():
                raise ValueError(f"{filename} is missing after preparation. Preserve state and reconcile.")
            etag = client.object(target_kind, intended["target"])[1] if target_kind else None
            client.prepare(path, kind, action, fields, etag=etag, **intended)
        operation = client.read_operation(path, kind, action, fields, **intended)
        dispatched = {"operation": operation["operation"]}
        if dispatch.exists():
            check_identity(load_state(dispatch), dispatched, dispatch)
        else:
            save(dispatch, dispatched, first=True)
        result = client.submit(path, kind, action, fields, **intended)
        existing_results[name] = result_id(result, kind)

    board_id = existing_results.get("revision", existing_results["board"])
    read_back, _ = client.object("board", board_id)
    fields = read_back["fields"]
    for key in ("assembly_designation", "pcb_designation"):
        if key not in fields:
            print(f"{key} withheld")
        elif fields[key] is None:
            print(f"{key} has no assigned value")
        else:
            print(f"{key} = {fields[key]}")
    print("Project", existing_results["project"], "initial board", existing_results["board"])
    if profile == "full":
        print("Revision", existing_results["revision"], "execution", existing_results["execution"])


if __name__ == "__main__":
    try:
        main()
    except (APIError, ValueError, OSError) as error:
        raise SystemExit(str(error)) from None
~~~

The full profile creates a new board family and a second revision of that family. To extend an existing family, obtain the exact source revision UUID from a stored association or from an explicit operator selection and run `board.create_revision` against it. Kartoteka derives the next number. Local file names stay under the operator’s control.

## Reconcile a retry or stale edit

- For a new single operation, read the exact target and its ETag when required, then call `client.prepare(path, kind, action, fields, project=project, design=design, target=target, etag=etag)` on an unused path. Use the selected Kartoteka project UUID string as `project`. For project creation use the intended new project details. Pass `None` for `design` when no Altium design is involved. Call `submit` with the same intent to send.
- On a lost response, use `PCB_SYNTHETIC_MODE=resume` with the same project selection, member document, profile and planned inputs. For a single operation, call `client.submit(path, kind, action, fields, project=project, design=design, target=target)` with the independently reconstructed original intent. Supply the workflow ID for a file prepared inside a workflow. A pending file resends the saved key, body and original ETag. A received file returns the historical local receipt after authenticating the integration and checking the same intent. Preserve state on any mismatch.
- If Kartoteka accepted the write and the client could not save the receipt, the pending file allows the same replay. If the receipt was saved and the Altium document or project save failed, resume local write-back from the known typed UUID. Refresh the authorized canonical values and verify the selected member and project association. Persist the intended local naming change and its completion separately. A plugin that can open different local projects with identical filenames should add its own stable local design identity to the `design` mapping.
- Keep each `.dispatch` marker beside its operation file. If an operation file is missing after preparation for dispatch, the marker lets the script stop before it can assign a replacement key. State without a workflow manifest from an earlier example also needs reconciliation. Keep the saved operation IDs, targets, payloads and receipts for the administrator to confirm the business result before attempting further writes.
- On `412 stale_version`, call `client.object(kind, object_id)` again. Compare visible fields and request owner review when the key cannot see a relevant value. Prepare a new file with the new validator and new operation ID only after deciding what to retain or change.
- A `409` for operation-key reuse calls for reconciling the old request. Preserve its payload and receipt. After key expiry or revocation, ask the installation administrator to verify the result from business records and history before attempting a new write. This server retains command receipts without automatic expiry.
- To send an authorized nullable update, pass Python `None` for that key. To preserve the field, omit it from the patch. On read-back, test membership in `fields` before interpreting `None`.

All examples use synthetic data. Report status, operation and timestamp to the administrator when troubleshooting. Keep credentials, authorization headers and customer field values out of logs.

Application version: **0.11.0**. Integration API versions: **v1** (read-only) and **v2** (catalog 2.0).

## Standalone Python client

~~~python
"""Python 3 reference client. Import it or run it to inspect capabilities."""

import getpass
import json
import os
import re
import sys
import tempfile
import uuid
from ipaddress import ip_address, ip_network
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, urlsplit
from urllib.request import HTTPRedirectHandler, ProxyHandler, Request, build_opener


LAN_NETWORKS = tuple(ip_network(cidr) for cidr in (
    "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "fc00::/7",
))


def is_lan_authority(parts):
    if not re.fullmatch(r"(?:[0-9.]+|\[[0-9a-fA-F:]+\])(?::[0-9]+)?", parts.netloc):
        return False
    try:
        address = ip_address(parts.hostname)
    except ValueError:
        return False
    return any(address in network for network in LAN_NETWORKS)


class APIError(RuntimeError):
    def __init__(self, status, code):
        self.status = status
        self.code = code
        super().__init__(f"HTTP {status}: {code}")


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def local_design(project_file, members, selected_document):
    """Supply explicit project membership from Altium's project model."""
    members = tuple(members)
    for member in [project_file, *members, selected_document]:
        if not member or "/" in member or "\\" in member or ":" in member or member in {".", ".."}:
            raise ValueError("Supply local file names, without paths")
    if not project_file.lower().endswith(".prjpcb") or not selected_document.lower().endswith(".pcbdoc"):
        raise ValueError("Select an Altium project and a PCB document")
    if selected_document not in members:
        raise ValueError("The selected document is not a member of this project")
    return {"project_file": project_file, "document": selected_document}


def save(path, value, *, first=False):
    """Publish a complete file atomically; first publication never replaces a file."""
    path = Path(path)
    if not path.parent.is_dir():
        raise ValueError("Create the local state directory first")
    fd, scratch = tempfile.mkstemp(prefix=".operation-", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump(value, stream, ensure_ascii=False, allow_nan=False)
            stream.flush()
            os.fsync(stream.fileno())
        if first:
            os.link(scratch, path)
        else:
            os.replace(scratch, path)
    finally:
        Path(scratch).unlink(missing_ok=True)


def load_state(path):
    """Read an existing local record, preserving files that require reconciliation."""
    path = Path(path)
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        raise ValueError(f"Cannot read {path.name}. Preserve it and reconcile before continuing.") from None
    if not isinstance(value, dict):
        raise ValueError(f"Invalid {path.name}. Preserve it and reconcile before continuing.")
    return value


def check_identity(saved, expected, path):
    """Compare JSON identities without printing request or design values."""
    different = [
        key for key, value in expected.items()
        if key not in saved or json.dumps(saved[key], sort_keys=True) != json.dumps(value, sort_keys=True)
    ]
    if different:
        names = ", ".join(different)
        raise ValueError(
            f"{Path(path).name} belongs to a different operation or workflow ({names}). "
            "Preserve the state and restore the original inputs to resume. Use an empty directory for a new run."
        )


def input_paths(fields, prefix=""):
    """Match the server's field permission paths, including nested input fields."""
    for key, value in fields.items():
        path = prefix + key
        yield path
        if isinstance(value, dict):
            yield from input_paths(value, path + ".")
        elif isinstance(value, list):
            for item in value:
                if isinstance(item, dict):
                    yield from input_paths(item, path + ".")


def write_grant_issues(capabilities, kind, action, fields):
    """Return sanitized diagnostics using resource.action[.field] identifiers."""
    operation = f"{kind}.{action}"
    spec = capabilities["resources"].get(kind, {}).get("actions", {}).get(action)
    paths = set(input_paths(fields))
    if spec is None:
        attempted = ", ".join(f"{operation}.{field}" for field in sorted(paths))
        return [f"{operation} is not granted" + (f" (inputs: {attempted})" if attempted else "")]
    missing = paths - spec["inputs"].keys()
    required = set(spec["required"]) - fields.keys()
    return [
        *[f"{operation}.{field} is not granted" for field in sorted(missing)],
        *[f"{operation}.{field} is required in the request" for field in sorted(required)],
    ]


def check_result(result, resource, action, target, project, path, *, destination=None):
    guidance = f"Preserve {Path(path).name} and reconcile before continuing."
    try:
        result_id = str(uuid.UUID(result["id"]))
    except (KeyError, TypeError, ValueError, AttributeError):
        raise ValueError(f"Result has no valid object UUID. {guidance}") from None
    if result.get("resource") != resource:
        raise ValueError(f"Result resource differs from the intended resource. {guidance}")
    expected_project = result_id if resource == "project" and action == "create" else destination or project
    if resource == "project" and action == "create" and "project_id" not in result:
        return  # A newly created project can be outside the integration's scope.
    if result.get("project_id") != expected_project:
        raise ValueError(f"Result project differs from the intended project. {guidance}")
    if action in {"update", "move_or_retype"} and result_id != target:
        raise ValueError(f"Result object differs from the intended target. {guidance}")


class Client:
    def __init__(self, origin, token, *, integration_id=None, allow_lan_http=False):
        if not re.fullmatch(r"[!-~]+", origin) or any(char in origin for char in "\\?#"):
            raise ValueError("Expected an installation origin")
        try:
            url = urlsplit(origin)
            url.port  # Validate the port format and range.
        except ValueError:
            raise ValueError("Expected an installation origin") from None
        if (url.scheme not in {"https", "http"} or not url.hostname or url.username is not None
                or url.password is not None or url.path not in {"", "/"}
                or not re.fullmatch(r"(?:\[[^\[\]]+\]|[^:\[\]]+)(?::[0-9]+)?", url.netloc)):
            raise ValueError("Expected an installation origin")
        local = url.hostname in {"localhost", "127.0.0.1", "::1"}
        if url.scheme == "http" and not (local or (allow_lan_http is True and is_lan_authority(url))):
            raise ValueError("Use an HTTPS origin, a loopback endpoint or explicitly enabled trusted-LAN HTTP")
        self.origin = origin.rstrip("/")
        self.integration_id = str(uuid.UUID(integration_id)) if integration_id else None
        self._token = token
        self._http = build_opener(ProxyHandler({}), NoRedirect())

    def request(self, method, path, body=None, headers=None):
        if not path.startswith("/") or path.startswith("//") or "#" in path:
            raise ValueError("Expected a v2 path")
        request = Request(self.origin + "/api/integration/v2" + path, method=method,
                          data=None if body is None else json.dumps(body, allow_nan=False).encode(),
                          headers={"Authorization": "Bearer " + self._token, "Accept": "application/json",
                                   "Content-Type": "application/json", **(headers or {})})
        try:
            with self._http.open(request, timeout=30) as reply:
                return json.load(reply), reply.headers.get("ETag")
        except HTTPError as exc:
            status = exc.code
            try:
                detail = json.load(exc).get("detail")
            except (ValueError, AttributeError):
                detail = None
            finally:
                exc.close()
            code = "request_failed"
            if isinstance(detail, str) and self._token not in detail and re.fullmatch(r"[a-z_]{1,60}", detail):
                code = detail
        except (URLError, TimeoutError, OSError):
            status, code = 0, "transport_error"
        raise APIError(status, code)

    def capabilities(self):
        info, _ = self.request("GET", "/capabilities")
        identity = str(uuid.UUID(info["integration_id"]))
        if self.integration_id is not None and identity != self.integration_id:
            raise ValueError("Different integration identity")
        self.integration_id = identity
        return info

    def object(self, kind, object_id):
        return self.request("GET", f"/objects/{kind}/{uuid.UUID(str(object_id))}")

    def check_target_project(self, target_kind, target, project, *, destination=None):
        if target_kind is None:
            return
        if target_kind == "project":
            owner = target
        else:
            # Check ownership only. A replay must retain the saved If-Match.
            card, _ = self.object(target_kind, target)
            if card.get("resource") != target_kind or card.get("id") != target:
                raise ValueError("Unexpected target identity. Preserve the journal and reconcile.")
            owner = card.get("project_id")
        if not isinstance(project, str) or (owner != project and (destination is None or owner != destination)):
            raise ValueError("Target does not belong to the selected project. Verify the association before retrying.")

    def operation_identity(self, kind, action, fields, *, target, project, design, workflow):
        if self.integration_id is None:
            raise ValueError("Discover capabilities before opening recovery state")
        return {"origin": self.origin, "integration_id": self.integration_id,
                "resource": kind, "action": action,
                "target": str(uuid.UUID(str(target))) if target is not None else None,
                "fields": fields, "project": project, "local_design": design, "workflow": workflow}

    def prepare(self, path, kind, action, fields, *, project, design, target=None, etag=None, workflow=None):
        """Create a new pending operation in an unused file, without sending it."""
        capabilities = self.capabilities()
        issues = write_grant_issues(capabilities, kind, action, fields)
        if issues:
            raise ValueError("; ".join(issues))
        spec = capabilities["resources"][kind]["actions"][action]
        if spec["target"] and (not target or not etag):
            raise ValueError("Read the exact target and pass its current ETag")
        if not spec["target"] and (target is not None or etag is not None):
            raise ValueError("This operation takes no target")
        identity = self.operation_identity(kind, action, fields, target=target, project=project,
                                           design=design, workflow=workflow)
        moving = kind == "eskd_entry" and action == "move_or_retype" and fields.get("project_id") is not None
        if moving:
            self.check_target_project(spec["target"], identity["target"], project)
        save(path, {**identity, "operation": str(uuid.uuid4()), "etag": etag,
                    "result_resource": spec["result"], "source_verified": moving, "state": "pending"}, first=True)

    def read_operation(self, path, kind, action, fields, *, project, design, target=None, workflow=None):
        """Check saved state against independent caller intent before using either state."""
        identity = self.operation_identity(kind, action, fields, target=target, project=project,
                                           design=design, workflow=workflow)
        operation = load_state(path)
        check_identity(operation, identity, path)
        try:
            uuid.UUID(operation["operation"])
            etag = operation["etag"]
            if target is None and etag is not None:
                raise ValueError
            if target is not None and (not isinstance(etag, str) or not etag):
                raise ValueError
            if not isinstance(operation["result_resource"], str) or operation["state"] not in {"pending", "received"}:
                raise ValueError
        except (KeyError, TypeError, ValueError, AttributeError):
            raise ValueError(
                f"Invalid {Path(path).name}. Preserve it and reconcile before continuing."
            ) from None
        destination = fields.get("project_id") if kind == "eskd_entry" and action == "move_or_retype" else None
        if destination and not operation.get("source_verified"):
            raise ValueError("Source project was not verified. Preserve the journal and reconcile.")
        if operation["state"] == "received":
            check_result(operation.get("result"), operation["result_resource"], action,
                         identity["target"], project, path, destination=destination)
        return operation

    def submit(self, path, kind, action, fields, *, project, design, target=None, workflow=None):
        """Send or recover an explicitly identified operation with its original key."""
        expected = {"origin": self.origin}
        if self.integration_id is not None:
            expected["integration_id"] = self.integration_id
        check_identity(load_state(path), expected, path)
        capabilities = self.capabilities()
        pending = self.read_operation(path, kind, action, fields, target=target, project=project,
                                      design=design, workflow=workflow)
        spec = capabilities["resources"].get(kind, {}).get("actions", {}).get(action)
        if spec is not None:
            check_identity(pending, {"result_resource": spec["result"]}, path)
            destination = fields.get("project_id") if kind == "eskd_entry" and action == "move_or_retype" else None
            self.check_target_project(spec["target"], pending["target"], project, destination=destination)
        if pending["state"] == "received":
            return pending["result"]
        issues = write_grant_issues(capabilities, kind, action, fields)
        if issues:
            raise ValueError("; ".join(issues))
        target = pending["target"]
        headers = {"Idempotency-Key": pending["operation"]}
        if pending["etag"]:
            headers["If-Match"] = pending["etag"]
        if action == "update":
            method, route = "PATCH", f"/objects/{kind}/{target}"
        else:
            method, route = "POST", f"/commands/{kind}/{action}"
            if target:
                route += "?" + urlencode({"target": target})
        result, version = self.request(method, route, pending["fields"], headers)
        destination = fields.get("project_id") if kind == "eskd_entry" and action == "move_or_retype" else None
        check_result(result, pending["result_resource"], action, target, project, path, destination=destination)
        save(path, {**pending, "state": "received", "result": result, "result_etag": version})
        return result


if __name__ == "__main__":
    # No mutation on default invocation. A separately supplied credential is
    # required; never write it to the pending state or to a project document.
    origin = os.environ["PCB_KARTOTEKA_BASE_URL"]
    token = os.environ.get("PCB_KARTOTEKA_API_TOKEN") or getpass.getpass("Integration token: ")
    integration = os.environ.get("PCB_KARTOTEKA_INTEGRATION_ID")
    try:
        client = Client(origin, token, integration_id=integration,
                        allow_lan_http=os.environ.get("PCB_KARTOTEKA_ALLOW_LAN_HTTP") == "1")
        print(json.dumps(client.capabilities(), ensure_ascii=False))
    except (APIError, ValueError) as error:
        sys.exit(str(error))
~~~

## V2 OpenAPI 3.1 contract

~~~json
{
  "openapi": "3.1.0",
  "info": {
    "title": "PCB Kartoteka Integration API v2",
    "version": "2.0",
    "description": "Read and write through a named service key. Each response permits omission of business fields outside that key's current read grants."
  },
  "servers": [
    {
      "url": "/"
    }
  ],
  "security": [
    {
      "ServiceKey": []
    }
  ],
  "paths": {
    "/api/integration/v2/capabilities": {
      "get": {
        "operationId": "getIntegrationCapabilities",
        "summary": "Discover this key's effective API grants",
        "parameters": [
          {
            "name": "resource",
            "in": "query",
            "required": false,
            "schema": {
              "type": "string",
              "enum": [
                "project",
                "board",
                "board_execution",
                "product",
                "product_board",
                "eskd_entry",
                "designation",
                "eskd_execution",
                "assembly_composition"
              ]
            },
            "description": "Supply together with object_id."
          },
          {
            "name": "object_id",
            "in": "query",
            "required": false,
            "schema": {
              "type": "string",
              "format": "uuid"
            },
            "description": "Supply together with resource."
          }
        ],
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Capabilities"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/objects/{resource}": {
      "get": {
        "operationId": "listIntegrationObjects",
        "summary": "List accessible objects",
        "parameters": [
          {
            "name": "resource",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "enum": [
                "project",
                "board",
                "board_execution",
                "product",
                "product_board",
                "eskd_entry",
                "designation",
                "eskd_execution",
                "assembly_composition"
              ]
            }
          },
          {
            "name": "project_id",
            "in": "query",
            "required": false,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "limit",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "minimum": 1,
              "maximum": 200,
              "default": 50
            }
          },
          {
            "name": "offset",
            "in": "query",
            "required": false,
            "schema": {
              "type": "integer",
              "minimum": 0,
              "maximum": 1000000,
              "default": 0
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/ObjectPage"
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/objects/{resource}/{object_id}": {
      "get": {
        "operationId": "getIntegrationObject",
        "summary": "Read authorized fields and the current validator",
        "parameters": [
          {
            "name": "resource",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "enum": [
                "project",
                "board",
                "board_execution",
                "product",
                "product_board",
                "eskd_entry",
                "designation",
                "eskd_execution",
                "assembly_composition"
              ]
            }
          },
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          }
        ],
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/project/create": {
      "post": {
        "operationId": "integration_project_create",
        "summary": "project.create",
        "description": "Create a project with an available client-supplied number. This requires an installation-level grant.",
        "parameters": [
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          }
        ],
        "x-kartoteka-target-resource": null,
        "x-kartoteka-result-resource": "project",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_project_create"
              },
              "example": {
                "number": 123,
                "name": "Controller PCB"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/objects/project/{object_id}": {
      "patch": {
        "operationId": "integration_project_update",
        "summary": "project.update",
        "description": "Edit project metadata. A changed project number must be available.",
        "parameters": [
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "project",
        "x-kartoteka-result-resource": "project",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_project_update"
              },
              "example": {
                "number": 123
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/project/set_visibility": {
      "post": {
        "operationId": "integration_project_set_visibility",
        "summary": "project.set_visibility",
        "description": "Hide a project or restore visibility by its ID. Other hidden-project data and operations remain unavailable.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "project",
        "x-kartoteka-result-resource": "project",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_project_set_visibility"
              },
              "example": {
                "is_visible": true
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/board/create": {
      "post": {
        "operationId": "integration_board_create",
        "summary": "board.create",
        "description": "Register the first revision of a new board family. Kartoteka allocates the board number. An explicit Altium project name overrides the default.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "project",
        "x-kartoteka-result-resource": "board",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_board_create"
              },
              "example": {
                "name": "Controller PCB"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/board/create_revision": {
      "post": {
        "operationId": "integration_board_create_revision",
        "summary": "board.create_revision",
        "description": "Create the next revision of the selected family. The source revision keeps its status. An omitted or null Altium project name inherits the source name.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "board",
        "x-kartoteka-result-resource": "board",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_board_create_revision"
              },
              "example": {}
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/objects/board/{object_id}": {
      "patch": {
        "operationId": "integration_board_update",
        "summary": "board.update",
        "description": "Edit the exact revision. Set the base execution description on the revision itself.",
        "parameters": [
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "board",
        "x-kartoteka-result-resource": "board",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_board_update"
              },
              "example": {
                "name": "Controller PCB"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/board/update_family": {
      "post": {
        "operationId": "integration_board_update_family",
        "summary": "board.update_family",
        "description": "Change the name or designation shared across revisions in a board family.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "board",
        "x-kartoteka-result-resource": "board",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_board_update_family"
              },
              "example": {
                "name": "Controller PCB"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/board/renumber": {
      "post": {
        "operationId": "integration_board_renumber",
        "summary": "board.renumber",
        "description": "Change an individual unregistered board or revision number after checking uniqueness.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "board",
        "x-kartoteka-result-resource": "board",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_board_renumber"
              },
              "example": {
                "board_number": 1
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/board/renumber_family": {
      "post": {
        "operationId": "integration_board_renumber_family",
        "summary": "board.renumber_family",
        "description": "Renumber every revision of a board family while preserving registered designations and links.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "board",
        "x-kartoteka-result-resource": "board",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_board_renumber_family"
              },
              "example": {
                "board_number": 1
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/board/renumber_registered_revision": {
      "post": {
        "operationId": "integration_board_renumber_registered_revision",
        "summary": "board.renumber_registered_revision",
        "description": "Change a registered board revision number without changing its family number or ESKD designations.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "board",
        "x-kartoteka-result-resource": "board",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_board_renumber_registered_revision"
              },
              "example": {
                "revision": 0
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/board/set_status": {
      "post": {
        "operationId": "integration_board_set_status",
        "summary": "board.set_status",
        "description": "Apply a valid board status transition with the corresponding field grant.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "board",
        "x-kartoteka-result-resource": "board",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_board_set_status"
              },
              "example": {
                "status": "development"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/board/create_textolite": {
      "post": {
        "operationId": "integration_board_create_textolite",
        "summary": "board.create_textolite",
        "description": "Classify the PCB from its construction parameters and allocate an ESKD serial number.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "board",
        "x-kartoteka-result-resource": "eskd_entry",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_board_create_textolite"
              },
              "example": {
                "base_type": "rigid",
                "side_type": "double"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/board_execution/create": {
      "post": {
        "operationId": "integration_board_execution_create",
        "summary": "board_execution.create",
        "description": "Create a numbered board execution. Kartoteka allocates a suffix from 01 through 99.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "board",
        "x-kartoteka-result-resource": "board_execution",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_board_execution_create"
              },
              "example": {
                "description": "Synthetic demonstration"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/objects/board_execution/{object_id}": {
      "patch": {
        "operationId": "integration_board_execution_update",
        "summary": "board_execution.update",
        "description": "Edit a numbered execution. A replacement number must be available. Edit base execution details on the board revision.",
        "parameters": [
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "board_execution",
        "x-kartoteka-result-resource": "board_execution",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_board_execution_update"
              },
              "example": {
                "execution_number": 1
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/product/create": {
      "post": {
        "operationId": "integration_product_create",
        "summary": "product.create",
        "description": "Create a product with an available decimal number. Kartoteka creates the associated registry entry.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "project",
        "x-kartoteka-result-resource": "product",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_product_create"
              },
              "example": {
                "decimal_number": "LAB-123",
                "name": "Controller PCB"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/objects/product/{object_id}": {
      "patch": {
        "operationId": "integration_product_update",
        "summary": "product.update",
        "description": "Edit product metadata and synchronize the associated registry entry.",
        "parameters": [
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "product",
        "x-kartoteka-result-resource": "product",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_product_update"
              },
              "example": {
                "decimal_number": "LAB-123"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/product/add_assembly": {
      "post": {
        "operationId": "integration_product_add_assembly",
        "summary": "product.add_assembly",
        "description": "Associate an assembly with a product. Creating missing legacy board links also requires product_board.add grants for board_id and quantity.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "product",
        "x-kartoteka-result-resource": "product",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_product_add_assembly"
              },
              "example": {
                "assembly_id": "62dff358-9ca7-4295-89d1-1b05a58e0d70"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/product_board/add": {
      "post": {
        "operationId": "integration_product_board_add",
        "summary": "product_board.add",
        "description": "Add an exact board revision to a product. A supplied execution must belong to that revision. Omission selects the base execution.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "product",
        "x-kartoteka-result-resource": "product_board",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_product_board_add"
              },
              "example": {
                "board_id": "62dff358-9ca7-4295-89d1-1b05a58e0d70"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/product_board/set_quantity": {
      "post": {
        "operationId": "integration_product_board_set_quantity",
        "summary": "product_board.set_quantity",
        "description": "Change the quantity on the specified position for an exact board revision and execution.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "product_board",
        "x-kartoteka-result-resource": "product_board",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_product_board_set_quantity"
              },
              "example": {
                "quantity": 1
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/product_board/remove": {
      "post": {
        "operationId": "integration_product_board_remove",
        "summary": "product_board.remove",
        "description": "Remove the specified board and execution association from a product; both objects remain.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "product",
        "x-kartoteka-result-resource": "product",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_product_board_remove"
              },
              "example": {
                "board_id": "62dff358-9ca7-4295-89d1-1b05a58e0d70"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/eskd_entry/create": {
      "post": {
        "operationId": "integration_eskd_entry_create",
        "summary": "eskd_entry.create",
        "description": "Create a registry entry and allocate its serial number. Sketch numbering is available for products and assemblies. Assign the PCB designation separately.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "project",
        "x-kartoteka-result-resource": "eskd_entry",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_eskd_entry_create"
              },
              "example": {
                "entity_type": "detail",
                "name": "Bracket",
                "code": "725135"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/objects/eskd_entry/{object_id}": {
      "patch": {
        "operationId": "integration_eskd_entry_update",
        "summary": "eskd_entry.update",
        "description": "Edit registry metadata. The allowed parent depends on the entry type and project. The issue date applies to ESKD numbering.",
        "parameters": [
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "eskd_entry",
        "x-kartoteka-result-resource": "eskd_entry",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_eskd_entry_update"
              },
              "example": {
                "name": "Controller PCB"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/eskd_entry/assign_designations": {
      "post": {
        "operationId": "integration_eskd_entry_assign_designations",
        "summary": "eskd_entry.assign_designations",
        "description": "Change numbering or designations. Kartoteka verifies designation types and uniqueness. Removal requires grants for the stored kind, code and serial number.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "eskd_entry",
        "x-kartoteka-result-resource": "eskd_entry",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_eskd_entry_assign_designations"
              },
              "example": {
                "designations": [
                  {
                    "kind": "main",
                    "code": "725135",
                    "serial_number": 1
                  }
                ]
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/eskd_entry/move_or_retype": {
      "post": {
        "operationId": "integration_eskd_entry_move_or_retype",
        "summary": "eskd_entry.move_or_retype",
        "description": "Move a registry entry or change its type subject to source and destination access and domain rules.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "eskd_entry",
        "x-kartoteka-result-resource": "eskd_entry",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_eskd_entry_move_or_retype"
              },
              "example": {
                "project_id": "62dff358-9ca7-4295-89d1-1b05a58e0d70"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/objects/designation/{object_id}": {
      "patch": {
        "operationId": "integration_designation_update",
        "summary": "designation.update",
        "description": "Change the code or serial number of an existing designation, subject to uniqueness checks.",
        "parameters": [
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "designation",
        "x-kartoteka-result-resource": "designation",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_designation_update"
              },
              "example": {
                "code": "725135"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/eskd_execution/create": {
      "post": {
        "operationId": "integration_eskd_execution_create",
        "summary": "eskd_execution.create",
        "description": "Create a saved execution for a product or assembly. Supply the product execution name. An assembly execution derives its name from the parent.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "eskd_entry",
        "x-kartoteka-result-resource": "eskd_execution",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_eskd_execution_create"
              },
              "example": {
                "execution_number": 1,
                "name": "Delivery fixture"
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/objects/eskd_execution/{object_id}": {
      "patch": {
        "operationId": "integration_eskd_execution_update",
        "summary": "eskd_execution.update",
        "description": "Edit the execution and use an available suffix. The product form allows the name. The assembly form allows the comment.",
        "parameters": [
          {
            "name": "object_id",
            "in": "path",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "eskd_execution",
        "x-kartoteka-result-resource": "eskd_execution",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_eskd_execution_update"
              },
              "example": {
                "execution_number": 1
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/commands/assembly_composition/replace": {
      "post": {
        "operationId": "integration_assembly_composition_replace",
        "summary": "assembly_composition.replace",
        "description": "Replace positions in one execution. Omitted positions are removed only with grants for their affected fields; moving a position checks those grants too. Adding a position requires its component and quantity grants, including for the default quantity. Retained positions preserve omitted values. Supply position IDs for repeated components.",
        "parameters": [
          {
            "name": "target",
            "in": "query",
            "required": true,
            "schema": {
              "type": "string",
              "format": "uuid"
            }
          },
          {
            "name": "Idempotency-Key",
            "in": "header",
            "required": true,
            "schema": {
              "type": "string",
              "minLength": 1,
              "maxLength": 128,
              "pattern": "^[a-zA-Z0-9._:-]+$"
            },
            "description": "Persist before the first submission. Reuse for retries of the identical command."
          },
          {
            "name": "If-Match",
            "in": "header",
            "required": false,
            "schema": {
              "type": "string",
              "maxLength": 100
            },
            "description": "Strong ETag from the target GET. Required for first use on a targeted command."
          }
        ],
        "x-kartoteka-target-resource": "eskd_entry",
        "x-kartoteka-result-resource": "eskd_entry",
        "requestBody": {
          "required": true,
          "content": {
            "application/json": {
              "schema": {
                "$ref": "#/components/schemas/Input_assembly_composition_replace"
              },
              "example": {
                "items": [
                  {
                    "board_id": "62dff358-9ca7-4295-89d1-1b05a58e0d70",
                    "quantity": 2
                  }
                ]
              }
            }
          }
        },
        "responses": {
          "200": {
            "description": "Success.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Object"
                }
              }
            },
            "headers": {
              "ETag": {
                "description": "Strong opaque concurrency validator for the selected object.",
                "schema": {
                  "type": "string",
                  "example": "\"opaque-validator\""
                }
              }
            }
          },
          "401": {
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "404": {
            "description": "Object is absent or unavailable in the effective project scope.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "405": {
            "description": "Use PATCH for updates.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "409": {
            "description": "Business conflict or conflicting reuse of the operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "412": {
            "description": "The supplied validator is stale. Reread and review before resubmitting.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "428": {
            "description": "Idempotency-Key or applicable If-Match header is required.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        }
      }
    },
    "/api/integration/v2/projects": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "List Projects",
        "operationId": "integration_v2_compat_list_projects",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "project": [
            "boards_count",
            "created_at",
            "description",
            "is_visible",
            "name",
            "number",
            "updated_at"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/projects/{project_id}": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Get Project",
        "operationId": "integration_v2_compat_get_project",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "project": [
            "boards_count",
            "created_at",
            "description",
            "is_visible",
            "name",
            "number",
            "updated_at"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/boards": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "List Boards",
        "operationId": "integration_v2_compat_list_boards",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "altium_link",
            "altium_project_name",
            "assembly_designation",
            "board_number",
            "comment",
            "created_at",
            "initial_execution_description",
            "legacy_designation",
            "name",
            "pcb_designation",
            "quantity_ordered",
            "quantity_production",
            "quantity_stock",
            "release_revision",
            "revision",
            "revision_name",
            "status",
            "textolite_name",
            "updated_at"
          ],
          "board_execution": [
            "board_id",
            "created_at",
            "description",
            "designation",
            "execution_number",
            "updated_at"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "comment",
            "name"
          ],
          "project": [
            "name",
            "number"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/boards/{board_id}": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Get Board",
        "operationId": "integration_v2_compat_get_board",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "altium_link",
            "altium_project_name",
            "assembly_designation",
            "board_number",
            "comment",
            "created_at",
            "initial_execution_description",
            "legacy_designation",
            "name",
            "pcb_designation",
            "quantity_ordered",
            "quantity_production",
            "quantity_stock",
            "release_revision",
            "revision",
            "revision_name",
            "status",
            "textolite_name",
            "updated_at"
          ],
          "board_execution": [
            "board_id",
            "created_at",
            "description",
            "designation",
            "execution_number",
            "updated_at"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "comment",
            "name"
          ],
          "project": [
            "name",
            "number"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/projects/{project_id}/boards": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "List Project Boards",
        "operationId": "integration_v2_compat_list_project_boards",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "altium_link",
            "altium_project_name",
            "assembly_designation",
            "board_number",
            "comment",
            "created_at",
            "initial_execution_description",
            "legacy_designation",
            "name",
            "pcb_designation",
            "quantity_ordered",
            "quantity_production",
            "quantity_stock",
            "release_revision",
            "revision",
            "revision_name",
            "status",
            "textolite_name",
            "updated_at"
          ],
          "board_execution": [
            "board_id",
            "created_at",
            "description",
            "designation",
            "execution_number",
            "updated_at"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "comment",
            "name"
          ],
          "project": [
            "name",
            "number"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/projects/{project_id}/export": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Export Project",
        "operationId": "integration_v2_compat_export_project",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "404": {
            "description": "Project unavailable"
          },
          "413": {
            "description": "Use paginated catalog resources"
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "altium_link",
            "altium_project_name",
            "assembly_designation",
            "board_number",
            "comment",
            "created_at",
            "initial_execution_description",
            "legacy_designation",
            "name",
            "pcb_designation",
            "quantity_ordered",
            "quantity_production",
            "quantity_stock",
            "release_revision",
            "revision",
            "revision_name",
            "status",
            "textolite_name",
            "updated_at"
          ],
          "board_execution": [
            "board_id",
            "created_at",
            "description",
            "designation",
            "execution_number",
            "updated_at"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "comment",
            "name"
          ],
          "project": [
            "boards_count",
            "created_at",
            "description",
            "is_visible",
            "name",
            "number",
            "updated_at"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/projects/{project_id}/board-families": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "List Board Families",
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes.",
        "operationId": "integration_v2_compat_list_board_families",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "board_number",
            "revision"
          ],
          "project": [
            "boards_count"
          ]
        }
      }
    },
    "/api/integration/v2/projects/{project_id}/board-families/{board_number}": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "List Family Revisions",
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes.",
        "operationId": "integration_v2_compat_list_family_revisions",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "altium_link",
            "altium_project_name",
            "assembly_designation",
            "board_number",
            "comment",
            "created_at",
            "initial_execution_description",
            "legacy_designation",
            "name",
            "pcb_designation",
            "quantity_ordered",
            "quantity_production",
            "quantity_stock",
            "release_revision",
            "revision",
            "revision_name",
            "status",
            "textolite_name",
            "updated_at"
          ],
          "board_execution": [
            "board_id",
            "created_at",
            "description",
            "designation",
            "execution_number",
            "updated_at"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "comment",
            "name"
          ],
          "project": [
            "name",
            "number"
          ]
        }
      }
    },
    "/api/integration/v2/boards/{board_id}/executions": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "List Board Executions",
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes.",
        "operationId": "integration_v2_compat_list_board_executions",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "assembly_designation",
            "board_number",
            "initial_execution_description",
            "legacy_designation",
            "revision"
          ],
          "board_execution": [
            "board_id",
            "description",
            "designation",
            "execution_number"
          ],
          "designation": [
            "designation"
          ],
          "project": [
            "number"
          ]
        }
      }
    },
    "/api/integration/v2/assemblies": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "List Assemblies",
        "operationId": "integration_v2_compat_list_assemblies",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "assembly_designation",
            "comment",
            "name",
            "pcb_designation"
          ],
          "designation": [
            "code",
            "designation",
            "entry_id",
            "kind",
            "serial_number"
          ],
          "eskd_entry": [
            "board_id",
            "comment",
            "created_at",
            "entity_type",
            "internal_designation",
            "issued_on",
            "name",
            "numbering",
            "parent_id",
            "product_id",
            "sketch_designation",
            "updated_at"
          ],
          "product": [
            "decimal_number",
            "name"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/assemblies/{object_id}": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Get Assemblies",
        "operationId": "integration_v2_compat_get_assemblies",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "assembly_designation",
            "comment",
            "name",
            "pcb_designation"
          ],
          "designation": [
            "code",
            "designation",
            "entry_id",
            "kind",
            "serial_number"
          ],
          "eskd_entry": [
            "board_id",
            "comment",
            "created_at",
            "entity_type",
            "internal_designation",
            "issued_on",
            "name",
            "numbering",
            "parent_id",
            "product_id",
            "sketch_designation",
            "updated_at"
          ],
          "product": [
            "decimal_number",
            "name"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/products": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "List Products",
        "operationId": "integration_v2_compat_list_products",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "name",
            "sketch_designation"
          ],
          "product": [
            "created_at",
            "decimal_number",
            "name",
            "registry_entry_id",
            "updated_at"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/products/{object_id}": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Get Products",
        "operationId": "integration_v2_compat_get_products",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "name",
            "sketch_designation"
          ],
          "product": [
            "created_at",
            "decimal_number",
            "name",
            "registry_entry_id",
            "updated_at"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/complexes": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "List Complexes",
        "operationId": "integration_v2_compat_list_complexes",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "assembly_designation",
            "comment",
            "name",
            "pcb_designation"
          ],
          "designation": [
            "code",
            "designation",
            "entry_id",
            "kind",
            "serial_number"
          ],
          "eskd_entry": [
            "board_id",
            "comment",
            "created_at",
            "entity_type",
            "internal_designation",
            "issued_on",
            "name",
            "numbering",
            "parent_id",
            "product_id",
            "sketch_designation",
            "updated_at"
          ],
          "product": [
            "decimal_number",
            "name"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/complexes/{object_id}": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Get Complexes",
        "operationId": "integration_v2_compat_get_complexes",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "assembly_designation",
            "comment",
            "name",
            "pcb_designation"
          ],
          "designation": [
            "code",
            "designation",
            "entry_id",
            "kind",
            "serial_number"
          ],
          "eskd_entry": [
            "board_id",
            "comment",
            "created_at",
            "entity_type",
            "internal_designation",
            "issued_on",
            "name",
            "numbering",
            "parent_id",
            "product_id",
            "sketch_designation",
            "updated_at"
          ],
          "product": [
            "decimal_number",
            "name"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/eskd/entries": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "List Eskd Entries",
        "operationId": "integration_v2_compat_list_eskd_entries",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "assembly_designation",
            "comment",
            "name",
            "pcb_designation"
          ],
          "designation": [
            "code",
            "designation",
            "entry_id",
            "kind",
            "serial_number"
          ],
          "eskd_entry": [
            "board_id",
            "comment",
            "created_at",
            "entity_type",
            "internal_designation",
            "issued_on",
            "name",
            "numbering",
            "parent_id",
            "product_id",
            "sketch_designation",
            "updated_at"
          ],
          "product": [
            "decimal_number",
            "name"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/eskd/entries/{object_id}": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Get Eskd Entries",
        "operationId": "integration_v2_compat_get_eskd_entries",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "assembly_designation",
            "comment",
            "name",
            "pcb_designation"
          ],
          "designation": [
            "code",
            "designation",
            "entry_id",
            "kind",
            "serial_number"
          ],
          "eskd_entry": [
            "board_id",
            "comment",
            "created_at",
            "entity_type",
            "internal_designation",
            "issued_on",
            "name",
            "numbering",
            "parent_id",
            "product_id",
            "sketch_designation",
            "updated_at"
          ],
          "product": [
            "decimal_number",
            "name"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/eskd/designations": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "List Designations",
        "operationId": "integration_v2_compat_list_designations",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "assembly_designation",
            "pcb_designation"
          ],
          "designation": [
            "code",
            "designation",
            "entry_id",
            "kind",
            "serial_number"
          ],
          "product": [
            "decimal_number"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/eskd/designations/{designation_id}": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Get Designation",
        "operationId": "integration_v2_compat_get_designation",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "assembly_designation",
            "pcb_designation"
          ],
          "designation": [
            "code",
            "designation",
            "entry_id",
            "kind",
            "serial_number"
          ],
          "product": [
            "decimal_number"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/assembly-executions": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "List Assembly Executions",
        "operationId": "integration_v2_compat_list_assembly_executions",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "name"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "entity_type",
            "name",
            "sketch_designation"
          ],
          "eskd_execution": [
            "comment",
            "designation",
            "entry_id",
            "execution_number",
            "issued_on",
            "name"
          ],
          "product": [
            "decimal_number",
            "name"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/assembly-executions/{execution_id}": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Get Assembly Executions",
        "operationId": "integration_v2_compat_get_assembly_executions",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "name"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "entity_type",
            "name",
            "sketch_designation"
          ],
          "eskd_execution": [
            "comment",
            "designation",
            "entry_id",
            "execution_number",
            "issued_on",
            "name"
          ],
          "product": [
            "decimal_number",
            "name"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/product-executions": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "List Product Executions",
        "operationId": "integration_v2_compat_list_product_executions",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "name"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "entity_type",
            "name",
            "sketch_designation"
          ],
          "eskd_execution": [
            "comment",
            "designation",
            "entry_id",
            "execution_number",
            "issued_on",
            "name"
          ],
          "product": [
            "decimal_number",
            "name"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/product-executions/{execution_id}": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Get Product Executions",
        "operationId": "integration_v2_compat_get_product_executions",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "name"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "entity_type",
            "name",
            "sketch_designation"
          ],
          "eskd_execution": [
            "comment",
            "designation",
            "entry_id",
            "execution_number",
            "issued_on",
            "name"
          ],
          "product": [
            "decimal_number",
            "name"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/catalog/projects/{project_id}/export": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Project Catalog Index",
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes.",
        "operationId": "integration_v2_compat_project_catalog_index",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "404": {
            "description": "Project unavailable"
          },
          "413": {
            "description": "Use paginated catalog resources"
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "assembly_designation",
            "comment",
            "name",
            "pcb_designation"
          ],
          "designation": [
            "code",
            "designation",
            "entry_id",
            "kind",
            "serial_number"
          ],
          "eskd_entry": [
            "board_id",
            "comment",
            "created_at",
            "entity_type",
            "internal_designation",
            "issued_on",
            "name",
            "numbering",
            "parent_id",
            "product_id",
            "sketch_designation",
            "updated_at"
          ],
          "eskd_execution": [
            "comment",
            "designation",
            "entry_id",
            "execution_number",
            "issued_on",
            "name"
          ],
          "product": [
            "created_at",
            "decimal_number",
            "name",
            "registry_entry_id",
            "updated_at"
          ],
          "project": [
            "is_visible"
          ]
        }
      }
    },
    "/api/integration/v2/catalog/objects/{kind}/{object_id}/export": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Object Catalog Index",
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes.",
        "operationId": "integration_v2_compat_object_catalog_index",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "assembly_designation",
            "comment",
            "name",
            "pcb_designation"
          ],
          "designation": [
            "code",
            "designation",
            "entry_id",
            "kind",
            "serial_number"
          ],
          "eskd_entry": [
            "board_id",
            "comment",
            "created_at",
            "entity_type",
            "internal_designation",
            "issued_on",
            "name",
            "numbering",
            "parent_id",
            "product_id",
            "sketch_designation",
            "updated_at"
          ],
          "product": [
            "created_at",
            "decimal_number",
            "name",
            "registry_entry_id",
            "updated_at"
          ]
        }
      }
    },
    "/api/integration/v2/assemblies/{assembly_id}/composition": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Read an assembly's base composition or a selected execution snapshot",
        "operationId": "integration_v2_compat_assembly_composition",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "assembly_composition": [
            "assembly_execution_id",
            "assembly_id",
            "board_execution_id",
            "board_id",
            "nested_assembly_execution_id",
            "nested_assembly_id",
            "position",
            "quantity"
          ],
          "board": [
            "assembly_designation",
            "board_number",
            "initial_execution_description",
            "legacy_designation",
            "name",
            "revision"
          ],
          "board_execution": [
            "board_id",
            "description",
            "designation",
            "execution_number"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "board_id",
            "comment",
            "entity_type",
            "name",
            "parent_id",
            "product_id",
            "sketch_designation"
          ],
          "eskd_execution": [
            "comment",
            "designation",
            "entry_id",
            "execution_number"
          ],
          "product": [
            "decimal_number",
            "name"
          ],
          "project": [
            "number"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/assembly-executions/{execution_id}/composition": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Read the effective composition of a numbered assembly execution",
        "operationId": "integration_v2_compat_assembly_execution_composition",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "assembly_composition": [
            "assembly_execution_id",
            "assembly_id",
            "board_execution_id",
            "board_id",
            "nested_assembly_execution_id",
            "nested_assembly_id",
            "position",
            "quantity"
          ],
          "board": [
            "assembly_designation",
            "board_number",
            "initial_execution_description",
            "legacy_designation",
            "name",
            "revision"
          ],
          "board_execution": [
            "board_id",
            "description",
            "designation",
            "execution_number"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "board_id",
            "comment",
            "entity_type",
            "name",
            "parent_id",
            "product_id",
            "sketch_designation"
          ],
          "eskd_execution": [
            "comment",
            "designation",
            "entry_id",
            "execution_number"
          ],
          "product": [
            "decimal_number",
            "name"
          ],
          "project": [
            "number"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/products/{product_id}/composition": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Read a product's direct registered children and stored board relationships",
        "operationId": "integration_v2_compat_product_composition",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "assembly_designation",
            "board_number",
            "initial_execution_description",
            "legacy_designation",
            "name",
            "revision"
          ],
          "board_execution": [
            "board_id",
            "description",
            "designation",
            "execution_number"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "board_id",
            "comment",
            "entity_type",
            "name",
            "parent_id",
            "product_id",
            "sketch_designation"
          ],
          "eskd_execution": [
            "comment",
            "designation",
            "entry_id",
            "execution_number"
          ],
          "product": [
            "decimal_number",
            "name"
          ],
          "product_board": [
            "board_id",
            "execution_id",
            "product_id",
            "quantity"
          ],
          "project": [
            "number"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/complexes/{complex_id}/composition": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Read a complex's direct registered children",
        "operationId": "integration_v2_compat_complex_composition",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "board": [
            "assembly_designation",
            "board_number",
            "initial_execution_description",
            "legacy_designation",
            "name",
            "revision"
          ],
          "board_execution": [
            "board_id",
            "description",
            "designation",
            "execution_number"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "board_id",
            "comment",
            "entity_type",
            "name",
            "parent_id",
            "product_id",
            "sketch_designation"
          ],
          "eskd_execution": [
            "comment",
            "designation",
            "entry_id",
            "execution_number"
          ],
          "product": [
            "decimal_number",
            "name"
          ],
          "project": [
            "number"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    },
    "/api/integration/v2/where-used/{object_type}/{object_id}": {
      "get": {
        "tags": [
          "Complete catalog read views"
        ],
        "summary": "Read an engineering object's direct uses",
        "operationId": "integration_v2_compat_where_used",
        "security": [
          {
            "ServiceKey": []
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
            "description": "Missing, invalid, expired or revoked service credential.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "429": {
            "description": "Rate limit reached. Honor Retry-After when supplied.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          },
          "422": {
            "description": "Invalid input or unknown query parameter.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "403": {
            "description": "Key version, operation, resource or submitted field is outside the configured grants.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            }
          },
          "503": {
            "description": "Temporary transaction or audit failure. Retry only with the same operation identifier.",
            "content": {
              "application/json": {
                "schema": {
                  "$ref": "#/components/schemas/Error"
                }
              }
            },
            "headers": {
              "Retry-After": {
                "schema": {
                  "type": "string"
                }
              }
            }
          }
        },
        "x-kartoteka-required-read": {
          "assembly_composition": [
            "assembly_execution_id",
            "assembly_id",
            "board_execution_id",
            "board_id",
            "nested_assembly_execution_id",
            "nested_assembly_id",
            "position",
            "quantity"
          ],
          "board": [
            "assembly_designation",
            "board_number",
            "initial_execution_description",
            "legacy_designation",
            "name",
            "revision"
          ],
          "board_execution": [
            "board_id",
            "description",
            "designation",
            "execution_number"
          ],
          "designation": [
            "designation"
          ],
          "eskd_entry": [
            "board_id",
            "comment",
            "entity_type",
            "name",
            "parent_id",
            "product_id",
            "sketch_designation"
          ],
          "eskd_execution": [
            "comment",
            "designation",
            "entry_id",
            "execution_number"
          ],
          "product": [
            "decimal_number",
            "name"
          ],
          "product_board": [
            "board_id",
            "execution_id",
            "product_id",
            "quantity"
          ],
          "project": [
            "number"
          ]
        },
        "description": "Available when the relative route template is present in capabilities.read_views. Uses the published v1 response format and the v2 key's effective project visibility. Any service-generated links refer to v2 routes."
      }
    }
  },
  "components": {
    "securitySchemes": {
      "ServiceKey": {
        "type": "http",
        "scheme": "bearer"
      }
    },
    "schemas": {
      "Capabilities": {
        "type": "object",
        "properties": {
          "version": {
            "const": "2.0"
          },
          "integration_id": {
            "type": "string",
            "format": "uuid"
          },
          "scope": {
            "enum": [
              "all",
              "selected"
            ]
          },
          "include_created_projects": {
            "type": "boolean"
          },
          "read_views": {
            "type": "array",
            "items": {
              "type": "string"
            },
            "uniqueItems": true,
            "description": "Complete read views granted to this key, relative to /api/integration/v2. Object and project scope is checked on each call."
          },
          "resources": {
            "type": "object",
            "properties": {},
            "additionalProperties": {
              "type": "object",
              "properties": {
                "label": {
                  "type": "string"
                },
                "actions": {
                  "type": "object",
                  "properties": {},
                  "additionalProperties": {
                    "type": "object",
                    "properties": {
                      "label": {
                        "type": "string"
                      },
                      "description": {
                        "type": "string"
                      },
                      "target": {
                        "type": [
                          "string",
                          "null"
                        ]
                      },
                      "result": {
                        "type": "string"
                      },
                      "available": {
                        "const": true
                      },
                      "mode": {
                        "type": "string"
                      },
                      "inputs": {
                        "type": "object",
                        "properties": {},
                        "additionalProperties": {
                          "type": "object",
                          "properties": {
                            "label": {
                              "type": "string"
                            },
                            "schema": {
                              "type": "object"
                            },
                            "required": {
                              "type": "boolean"
                            }
                          },
                          "additionalProperties": true,
                          "required": [
                            "label",
                            "schema",
                            "required"
                          ]
                        }
                      },
                      "required": {
                        "type": "array",
                        "items": {
                          "type": "string"
                        }
                      },
                      "required_any": {
                        "type": "array",
                        "items": {
                          "type": "array",
                          "items": {
                            "type": "string"
                          }
                        }
                      },
                      "input_options": {
                        "type": "array",
                        "items": {
                          "type": "array",
                          "items": {
                            "type": "string"
                          }
                        }
                      },
                      "conditions": {
                        "type": "array",
                        "items": {
                          "type": "object"
                        }
                      },
                      "allow_empty_grant": {
                        "type": "boolean"
                      }
                    },
                    "additionalProperties": true,
                    "required": [
                      "label",
                      "target",
                      "result",
                      "inputs"
                    ]
                  }
                },
                "read": {
                  "type": "object",
                  "properties": {},
                  "additionalProperties": {
                    "type": "object",
                    "properties": {
                      "label": {
                        "type": "string"
                      },
                      "schema": {
                        "type": "object"
                      },
                      "classification": {
                        "type": "string"
                      },
                      "readable": {
                        "type": "boolean"
                      },
                      "reason": {
                        "type": "string"
                      },
                      "write_reason": {
                        "type": "string"
                      }
                    },
                    "additionalProperties": true,
                    "required": [
                      "label",
                      "schema",
                      "classification"
                    ]
                  }
                }
              },
              "additionalProperties": false,
              "required": [
                "label",
                "actions",
                "read"
              ]
            }
          }
        },
        "additionalProperties": false,
        "required": [
          "version",
          "integration_id",
          "scope",
          "include_created_projects",
          "resources",
          "read_views"
        ]
      },
      "Error": {
        "type": "object",
        "properties": {
          "detail": {
            "oneOf": [
              {
                "type": "string"
              },
              {
                "type": "array",
                "items": {
                  "type": "object"
                }
              }
            ]
          }
        },
        "additionalProperties": true,
        "required": [
          "detail"
        ]
      },
      "Object": {
        "type": "object",
        "properties": {
          "resource": {
            "type": "string",
            "enum": [
              "project",
              "board",
              "board_execution",
              "product",
              "product_board",
              "eskd_entry",
              "designation",
              "eskd_execution",
              "assembly_composition"
            ]
          },
          "id": {
            "type": "string",
            "format": "uuid"
          },
          "project_id": {
            "type": "string",
            "format": "uuid"
          },
          "fields": {
            "type": "object",
            "description": "Business fields granted to the calling integration. Consult the current capabilities.",
            "x-kartoteka-resource-schemas": {
              "project": {
                "$ref": "#/components/schemas/Fields_project"
              },
              "board": {
                "$ref": "#/components/schemas/Fields_board"
              },
              "board_execution": {
                "$ref": "#/components/schemas/Fields_board_execution"
              },
              "product": {
                "$ref": "#/components/schemas/Fields_product"
              },
              "product_board": {
                "$ref": "#/components/schemas/Fields_product_board"
              },
              "eskd_entry": {
                "$ref": "#/components/schemas/Fields_eskd_entry"
              },
              "designation": {
                "$ref": "#/components/schemas/Fields_designation"
              },
              "eskd_execution": {
                "$ref": "#/components/schemas/Fields_eskd_execution"
              },
              "assembly_composition": {
                "$ref": "#/components/schemas/Fields_assembly_composition"
              }
            }
          }
        },
        "additionalProperties": false,
        "required": [
          "resource",
          "id",
          "fields"
        ]
      },
      "ObjectPage": {
        "type": "object",
        "properties": {
          "items": {
            "type": "array",
            "items": {
              "$ref": "#/components/schemas/Object"
            }
          },
          "offset": {
            "type": "integer"
          },
          "limit": {
            "type": "integer"
          }
        },
        "additionalProperties": false,
        "required": [
          "items",
          "offset",
          "limit"
        ]
      },
      "Fields_project": {
        "type": "object",
        "properties": {
          "number": {
            "title": "Номер проекта",
            "type": "integer"
          },
          "name": {
            "description": "Project name",
            "maxLength": 200,
            "minLength": 1,
            "title": "Наименование",
            "type": "string"
          },
          "description": {
            "anyOf": [
              {
                "maxLength": 1000,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Project description",
            "title": "Описание"
          },
          "is_visible": {
            "title": "Видимость проекта",
            "type": "boolean"
          },
          "boards_count": {
            "default": 0,
            "description": "Number of boards in project",
            "title": "Количество плат",
            "type": "integer"
          },
          "created_at": {
            "format": "date-time",
            "title": "Создано",
            "type": "string"
          },
          "updated_at": {
            "format": "date-time",
            "title": "Изменено",
            "type": "string"
          }
        },
        "additionalProperties": false
      },
      "Input_project_create": {
        "type": "object",
        "properties": {
          "number": {
            "description": "Project number (1-999)",
            "maximum": 999,
            "minimum": 1,
            "title": "Number",
            "type": "integer"
          },
          "name": {
            "description": "Project name",
            "maxLength": 200,
            "minLength": 1,
            "title": "Name",
            "type": "string"
          },
          "description": {
            "anyOf": [
              {
                "maxLength": 1000,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Project description",
            "title": "Description"
          }
        },
        "additionalProperties": false,
        "required": [
          "number",
          "name"
        ],
        "x-kartoteka-conditions": []
      },
      "Input_project_update": {
        "type": "object",
        "properties": {
          "number": {
            "title": "Number",
            "maximum": 999,
            "minimum": 1,
            "type": "integer"
          },
          "name": {
            "title": "Name",
            "maxLength": 200,
            "minLength": 1,
            "type": "string"
          },
          "description": {
            "anyOf": [
              {
                "maxLength": 1000,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Description"
          }
        },
        "additionalProperties": false,
        "minProperties": 1,
        "x-kartoteka-conditions": []
      },
      "Input_project_set_visibility": {
        "type": "object",
        "properties": {
          "is_visible": {
            "title": "Is Visible",
            "type": "boolean"
          }
        },
        "additionalProperties": false,
        "required": [
          "is_visible"
        ],
        "x-kartoteka-conditions": []
      },
      "Fields_board": {
        "type": "object",
        "properties": {
          "name": {
            "title": "Наименование",
            "type": "string"
          },
          "status": {
            "description": "Board status enum.",
            "enum": [
              "development",
              "ordered",
              "received",
              "production",
              "archive"
            ],
            "title": "Статус платы",
            "type": "string"
          },
          "quantity_stock": {
            "title": "На складе",
            "type": "integer"
          },
          "quantity_ordered": {
            "title": "Заказано",
            "type": "integer"
          },
          "quantity_production": {
            "title": "В производстве",
            "type": "integer"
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
            "title": "Комментарий"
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
            "title": "Описание начального исполнения"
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
            "title": "Проект Altium"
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
            "title": "Ревизия выпуска (rev:)"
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
            "title": "Ссылка Altium"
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
            "title": "Ранее выданное обозначение"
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
            "title": "Наименование текстолита"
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
            "title": "Название ревизии"
          },
          "board_number": {
            "title": "Номер платы",
            "type": "integer"
          },
          "revision": {
            "title": "Номер ревизии в картотеке",
            "type": "integer"
          },
          "assembly_designation": {
            "description": "Assembly designation (ТРЛЕ.ЭХХ.99.ПП.R0)",
            "title": "Обозначение сборки",
            "type": "string"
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
            "default": null,
            "description": "PCB designation, if assigned",
            "title": "Обозначение текстолита"
          },
          "created_at": {
            "format": "date-time",
            "title": "Создано",
            "type": "string"
          },
          "updated_at": {
            "format": "date-time",
            "title": "Изменено",
            "type": "string"
          }
        },
        "additionalProperties": false
      },
      "Input_board_create": {
        "type": "object",
        "properties": {
          "name": {
            "description": "Board name",
            "maxLength": 200,
            "minLength": 1,
            "title": "Name",
            "type": "string"
          },
          "comment": {
            "anyOf": [
              {
                "maxLength": 1000,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Comment",
            "title": "Comment"
          },
          "initial_execution_description": {
            "anyOf": [
              {
                "maxLength": 2000,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Initial execution description",
            "title": "Initial Execution Description"
          },
          "altium_project_name": {
            "anyOf": [
              {
                "maxLength": 200,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Altium project name",
            "title": "Altium Project Name"
          },
          "release_revision": {
            "anyOf": [
              {
                "maxLength": 20,
                "pattern": "^\\d+(?:\\.\\d+)*$",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Manually entered Board release revision, for example 1.2",
            "title": "Release Revision"
          },
          "altium_link": {
            "anyOf": [
              {
                "maxLength": 500,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Altium vault link",
            "title": "Altium Link"
          },
          "legacy_designation": {
            "anyOf": [
              {
                "maxLength": 100,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Legacy designation (if non-standard format)",
            "title": "Legacy Designation"
          },
          "textolite_name": {
            "anyOf": [
              {
                "maxLength": 200,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Textolite name for ESKD boards",
            "title": "Textolite Name"
          },
          "revision_name": {
            "anyOf": [
              {
                "maxLength": 200,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Revision-specific name (e.g., Rev.1.0, Rev.1.1)",
            "title": "Revision Name"
          }
        },
        "additionalProperties": false,
        "required": [
          "name"
        ],
        "x-kartoteka-conditions": []
      },
      "Input_board_create_revision": {
        "type": "object",
        "properties": {
          "altium_project_name": {
            "anyOf": [
              {
                "maxLength": 200,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Altium project name",
            "title": "Altium Project Name"
          },
          "release_revision": {
            "anyOf": [
              {
                "maxLength": 20,
                "pattern": "^\\d+(?:\\.\\d+)*$",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Manually entered Board release revision",
            "title": "Release Revision"
          }
        },
        "additionalProperties": false,
        "x-kartoteka-conditions": []
      },
      "Input_board_update": {
        "type": "object",
        "properties": {
          "name": {
            "title": "Name",
            "maxLength": 200,
            "minLength": 1,
            "type": "string"
          },
          "quantity_stock": {
            "title": "Quantity Stock",
            "maximum": 999999,
            "minimum": 0,
            "type": "integer"
          },
          "quantity_ordered": {
            "title": "Quantity Ordered",
            "maximum": 999999,
            "minimum": 0,
            "type": "integer"
          },
          "quantity_production": {
            "title": "Quantity Production",
            "maximum": 999999,
            "minimum": 0,
            "type": "integer"
          },
          "comment": {
            "anyOf": [
              {
                "maxLength": 1000,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Comment"
          },
          "initial_execution_description": {
            "anyOf": [
              {
                "maxLength": 2000,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Initial Execution Description"
          },
          "altium_project_name": {
            "anyOf": [
              {
                "maxLength": 200,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Altium Project Name"
          },
          "release_revision": {
            "anyOf": [
              {
                "maxLength": 20,
                "pattern": "^\\d+(?:\\.\\d+)*$",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Release Revision"
          },
          "altium_link": {
            "anyOf": [
              {
                "maxLength": 500,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Altium Link"
          },
          "legacy_designation": {
            "anyOf": [
              {
                "maxLength": 100,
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
                "maxLength": 200,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Textolite Name"
          },
          "revision_name": {
            "anyOf": [
              {
                "maxLength": 200,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Revision Name"
          }
        },
        "additionalProperties": false,
        "minProperties": 1,
        "x-kartoteka-conditions": []
      },
      "Input_board_update_family": {
        "type": "object",
        "properties": {
          "name": {
            "title": "Name",
            "maxLength": 200,
            "minLength": 1,
            "type": "string"
          },
          "designation": {
            "title": "Designation",
            "maxLength": 100,
            "minLength": 1,
            "type": "string"
          }
        },
        "additionalProperties": false,
        "minProperties": 1,
        "x-kartoteka-conditions": [
          {
            "when": {
              "side_effect": "renumber_family"
            },
            "required_action_grants": {
              "board.renumber_family": [
                "board_number"
              ]
            }
          },
          {
            "when": {
              "side_effect": "clear_manual_designation"
            },
            "required_action_grants": {
              "board.update": [
                "legacy_designation"
              ]
            }
          }
        ]
      },
      "Input_board_renumber": {
        "type": "object",
        "properties": {
          "board_number": {
            "title": "Board Number",
            "maximum": 99,
            "minimum": 1,
            "type": "integer"
          },
          "revision": {
            "title": "Revision",
            "maximum": 9,
            "minimum": 0,
            "type": "integer"
          }
        },
        "additionalProperties": false,
        "minProperties": 1,
        "x-kartoteka-conditions": []
      },
      "Input_board_renumber_family": {
        "type": "object",
        "properties": {
          "board_number": {
            "title": "Board Number",
            "maximum": 99,
            "minimum": 1,
            "type": "integer"
          }
        },
        "additionalProperties": false,
        "required": [
          "board_number"
        ],
        "x-kartoteka-conditions": []
      },
      "Input_board_renumber_registered_revision": {
        "type": "object",
        "properties": {
          "revision": {
            "title": "Revision",
            "maximum": 9,
            "minimum": 0,
            "type": "integer"
          }
        },
        "additionalProperties": false,
        "required": [
          "revision"
        ],
        "x-kartoteka-conditions": []
      },
      "Input_board_set_status": {
        "type": "object",
        "properties": {
          "status": {
            "description": "Board status enum.",
            "enum": [
              "development",
              "ordered",
              "received",
              "production",
              "archive"
            ],
            "title": "BoardStatus",
            "type": "string"
          }
        },
        "additionalProperties": false,
        "required": [
          "status"
        ],
        "x-kartoteka-conditions": []
      },
      "Input_board_create_textolite": {
        "type": "object",
        "properties": {
          "base_type": {
            "enum": [
              "rigid",
              "flexible"
            ],
            "title": "Base Type",
            "type": "string"
          },
          "contour_type": {
            "anyOf": [
              {
                "enum": [
                  "straight",
                  "curved"
                ],
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Contour Type"
          },
          "side_type": {
            "anyOf": [
              {
                "enum": [
                  "single",
                  "double",
                  "multi"
                ],
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Side Type"
          },
          "layer_count": {
            "anyOf": [
              {
                "minimum": 1,
                "type": "integer"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Layer Count"
          },
          "contour_convexity": {
            "anyOf": [
              {
                "enum": [
                  "convex",
                  "concave"
                ],
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Contour Convexity"
          },
          "width_mm": {
            "anyOf": [
              {
                "type": "number"
              },
              {
                "pattern": "^(?!^[-+.]*$)[+-]?0*\\d*\\.?\\d*$",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Width Mm"
          }
        },
        "additionalProperties": false,
        "required": [
          "base_type"
        ],
        "x-kartoteka-conditions": [
          {
            "when": {
              "base_type": "rigid"
            },
            "required": [
              "side_type"
            ]
          },
          {
            "when": {
              "base_type": "flexible"
            },
            "required": [
              "contour_type"
            ]
          },
          {
            "when": {
              "side_type": "multi"
            },
            "required": [
              "layer_count",
              "width_mm"
            ],
            "minimum": {
              "layer_count": 3
            }
          },
          {
            "when": {
              "contour_type": "straight"
            },
            "required": [
              "width_mm"
            ]
          },
          {
            "when": {
              "contour_type": "curved"
            },
            "required": [
              "side_type",
              "contour_convexity"
            ]
          }
        ]
      },
      "Fields_board_execution": {
        "type": "object",
        "properties": {
          "description": {
            "title": "Описание",
            "type": "string"
          },
          "execution_number": {
            "title": "Номер исполнения",
            "type": "integer"
          },
          "designation": {
            "title": "Обозначение",
            "type": "string"
          },
          "created_at": {
            "format": "date-time",
            "title": "Создано",
            "type": "string"
          },
          "updated_at": {
            "format": "date-time",
            "title": "Изменено",
            "type": "string"
          },
          "board_id": {
            "format": "uuid",
            "title": "Ревизия платы",
            "type": "string"
          }
        },
        "additionalProperties": false
      },
      "Input_board_execution_create": {
        "type": "object",
        "properties": {
          "description": {
            "maxLength": 2000,
            "minLength": 1,
            "title": "Description",
            "type": "string"
          }
        },
        "additionalProperties": false,
        "required": [
          "description"
        ],
        "x-kartoteka-conditions": []
      },
      "Input_board_execution_update": {
        "type": "object",
        "properties": {
          "execution_number": {
            "title": "Execution Number",
            "maximum": 99,
            "minimum": 1,
            "type": "integer"
          },
          "description": {
            "title": "Description",
            "maxLength": 2000,
            "minLength": 1,
            "type": "string"
          }
        },
        "additionalProperties": false,
        "minProperties": 1,
        "x-kartoteka-conditions": []
      },
      "Fields_product": {
        "type": "object",
        "properties": {
          "decimal_number": {
            "title": "Децимальный номер изделия",
            "type": "string"
          },
          "name": {
            "title": "Наименование",
            "type": "string"
          },
          "created_at": {
            "format": "date-time",
            "title": "Создано",
            "type": "string"
          },
          "updated_at": {
            "format": "date-time",
            "title": "Изменено",
            "type": "string"
          },
          "registry_entry_id": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Связанная запись ЕСКД"
          }
        },
        "additionalProperties": false
      },
      "Input_product_create": {
        "type": "object",
        "properties": {
          "decimal_number": {
            "maxLength": 100,
            "minLength": 1,
            "title": "Decimal Number",
            "type": "string"
          },
          "name": {
            "maxLength": 200,
            "minLength": 1,
            "title": "Name",
            "type": "string"
          }
        },
        "additionalProperties": false,
        "required": [
          "decimal_number",
          "name"
        ],
        "x-kartoteka-conditions": []
      },
      "Input_product_update": {
        "type": "object",
        "properties": {
          "decimal_number": {
            "title": "Decimal Number",
            "maxLength": 100,
            "minLength": 1,
            "type": "string"
          },
          "name": {
            "title": "Name",
            "maxLength": 200,
            "minLength": 1,
            "type": "string"
          }
        },
        "additionalProperties": false,
        "minProperties": 1,
        "x-kartoteka-conditions": []
      },
      "Input_product_add_assembly": {
        "type": "object",
        "properties": {
          "assembly_id": {
            "format": "uuid",
            "title": "Assembly Id",
            "type": "string"
          }
        },
        "additionalProperties": false,
        "required": [
          "assembly_id"
        ],
        "x-kartoteka-conditions": [
          {
            "when": {
              "side_effect": "add_product_board"
            },
            "required_action_grants": {
              "product_board.add": [
                "board_id",
                "quantity"
              ]
            }
          }
        ]
      },
      "Fields_product_board": {
        "type": "object",
        "properties": {
          "quantity": {
            "title": "Количество",
            "type": "integer"
          },
          "created_at": {
            "format": "date-time",
            "title": "Создано",
            "type": "string"
          },
          "product_id": {
            "type": "string",
            "format": "uuid",
            "title": "Изделие"
          },
          "board_id": {
            "format": "uuid",
            "title": "Ревизия платы",
            "type": "string"
          },
          "execution_id": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Исполнение"
          }
        },
        "additionalProperties": false
      },
      "Input_product_board_add": {
        "type": "object",
        "properties": {
          "board_id": {
            "format": "uuid",
            "title": "Board Id",
            "type": "string"
          },
          "execution_id": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Execution Id"
          },
          "quantity": {
            "default": 1,
            "maximum": 999999,
            "minimum": 1,
            "title": "Quantity",
            "type": "integer"
          }
        },
        "additionalProperties": false,
        "required": [
          "board_id"
        ],
        "x-kartoteka-conditions": []
      },
      "Input_product_board_set_quantity": {
        "type": "object",
        "properties": {
          "quantity": {
            "maximum": 999999,
            "minimum": 1,
            "title": "Quantity",
            "type": "integer"
          }
        },
        "additionalProperties": false,
        "required": [
          "quantity"
        ],
        "x-kartoteka-conditions": []
      },
      "Input_product_board_remove": {
        "type": "object",
        "properties": {
          "board_id": {
            "format": "uuid",
            "title": "Board Id",
            "type": "string"
          },
          "execution_id": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Execution Id"
          }
        },
        "additionalProperties": false,
        "required": [
          "board_id"
        ],
        "x-kartoteka-conditions": []
      },
      "Fields_eskd_entry": {
        "type": "object",
        "properties": {
          "entity_type": {
            "enum": [
              "complex",
              "product",
              "assembly",
              "detail",
              "board"
            ],
            "title": "Тип объекта ЕСКД",
            "type": "string"
          },
          "numbering": {
            "enum": [
              "eskd",
              "sketch"
            ],
            "title": "Тип нумерации",
            "type": "string"
          },
          "name": {
            "title": "Наименование",
            "type": "string"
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
            "title": "Внутреннее обозначение"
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
            "title": "Эскизный номер"
          },
          "surname": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Кто выдал номер"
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
            "title": "Комментарий"
          },
          "issued_on": {
            "anyOf": [
              {
                "format": "date",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Дата выдачи"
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
            "title": "Номер платы"
          },
          "created_at": {
            "format": "date-time",
            "title": "Создано",
            "type": "string"
          },
          "updated_at": {
            "format": "date-time",
            "title": "Изменено",
            "type": "string"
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
            "title": "Входит в состав"
          },
          "product_id": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Изделие"
          },
          "board_id": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Ревизия платы"
          }
        },
        "additionalProperties": false
      },
      "Input_eskd_entry_create": {
        "type": "object",
        "properties": {
          "entity_type": {
            "enum": [
              "complex",
              "product",
              "assembly",
              "detail",
              "board"
            ],
            "title": "Entity Type",
            "type": "string"
          },
          "numbering": {
            "default": "eskd",
            "enum": [
              "eskd",
              "sketch"
            ],
            "title": "Numbering",
            "type": "string"
          },
          "name": {
            "maxLength": 255,
            "minLength": 1,
            "title": "Name",
            "type": "string"
          },
          "internal_designation": {
            "anyOf": [
              {
                "maxLength": 100,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Internal Designation"
          },
          "surname": {
            "anyOf": [
              {
                "maxLength": 100,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Surname"
          },
          "code": {
            "anyOf": [
              {
                "pattern": "^\\d{6}$",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Code"
          },
          "assembly_code": {
            "anyOf": [
              {
                "pattern": "^\\d{6}$",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Assembly Code"
          },
          "sketch_designation": {
            "anyOf": [
              {
                "maxLength": 100,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Sketch Designation"
          },
          "parent_id": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Parent Id"
          },
          "comment": {
            "anyOf": [
              {
                "maxLength": 2000,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Comment"
          },
          "release_revision": {
            "anyOf": [
              {
                "maxLength": 20,
                "pattern": "^\\d+(?:\\.\\d+)*$",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Release Revision"
          }
        },
        "additionalProperties": false,
        "required": [
          "entity_type",
          "name"
        ],
        "x-kartoteka-conditions": [
          {
            "when": {
              "entity_type": "board"
            },
            "required": [
              "assembly_code"
            ]
          },
          {
            "when": {
              "side_effect": "add_product_board"
            },
            "required_action_grants": {
              "product_board.add": [
                "board_id",
                "quantity"
              ]
            }
          },
          {
            "when": {
              "side_effect": "add_assembly_board"
            },
            "required_action_grants": {
              "assembly_composition.replace": [
                "items",
                "items.board_id",
                "items.quantity"
              ]
            }
          },
          {
            "when": {
              "entity_type": [
                "product",
                "assembly"
              ],
              "numbering": "sketch"
            },
            "required": [
              "sketch_designation"
            ]
          },
          {
            "when": {
              "entity_type": [
                "complex",
                "product",
                "assembly",
                "detail"
              ],
              "numbering": "eskd"
            },
            "required": [
              "code"
            ]
          }
        ]
      },
      "Input_eskd_entry_update": {
        "type": "object",
        "properties": {
          "name": {
            "maxLength": 255,
            "minLength": 1,
            "title": "Name",
            "type": "string"
          },
          "internal_designation": {
            "anyOf": [
              {
                "maxLength": 100,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Internal Designation"
          },
          "surname": {
            "anyOf": [
              {
                "maxLength": 100,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Surname"
          },
          "comment": {
            "anyOf": [
              {
                "maxLength": 2000,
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
                "format": "date",
                "type": "string"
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
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Parent Id"
          }
        },
        "additionalProperties": false,
        "minProperties": 1,
        "x-kartoteka-conditions": [
          {
            "when": {
              "side_effect": "add_product_board"
            },
            "required_action_grants": {
              "product_board.add": [
                "board_id",
                "quantity"
              ]
            }
          }
        ]
      },
      "Input_eskd_entry_assign_designations": {
        "type": "object",
        "properties": {
          "numbering": {
            "enum": [
              "eskd",
              "sketch"
            ],
            "title": "Numbering",
            "type": "string"
          },
          "sketch_designation": {
            "anyOf": [
              {
                "maxLength": 100,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Sketch Designation"
          },
          "designations": {
            "items": {
              "properties": {
                "kind": {
                  "enum": [
                    "main",
                    "assembly",
                    "pcb"
                  ],
                  "title": "Kind",
                  "type": "string"
                },
                "code": {
                  "pattern": "^\\d{6}$",
                  "title": "Code",
                  "type": "string"
                },
                "serial_number": {
                  "maximum": 999,
                  "minimum": 1,
                  "title": "Serial Number",
                  "type": "integer"
                }
              },
              "required": [
                "kind",
                "code",
                "serial_number"
              ],
              "title": "EskdDesignationUpdate",
              "type": "object",
              "additionalProperties": false
            },
            "maxItems": 3,
            "title": "Designations",
            "type": "array"
          }
        },
        "additionalProperties": false,
        "minProperties": 1,
        "x-kartoteka-conditions": [
          {
            "when": {
              "removes_existing_designation": true
            },
            "required_grants": [
              "designations.kind",
              "designations.code",
              "designations.serial_number"
            ]
          }
        ]
      },
      "Input_eskd_entry_move_or_retype": {
        "type": "object",
        "properties": {
          "project_id": {
            "title": "Project Id",
            "format": "uuid",
            "type": "string"
          },
          "entity_type": {
            "title": "Entity Type",
            "enum": [
              "complex",
              "product",
              "assembly",
              "detail",
              "board"
            ],
            "type": "string"
          }
        },
        "additionalProperties": false,
        "minProperties": 1,
        "x-kartoteka-conditions": []
      },
      "Fields_designation": {
        "type": "object",
        "properties": {
          "kind": {
            "title": "Вид обозначения",
            "type": "string"
          },
          "code": {
            "title": "Код ЕСКД",
            "type": "string"
          },
          "serial_number": {
            "title": "Порядковый номер ЕСКД",
            "type": "integer"
          },
          "designation": {
            "title": "Обозначение",
            "type": "string"
          },
          "entry_id": {
            "format": "uuid",
            "title": "Запись ЕСКД",
            "type": "string"
          }
        },
        "additionalProperties": false
      },
      "Input_designation_update": {
        "type": "object",
        "properties": {
          "code": {
            "title": "Code",
            "pattern": "^\\d{6}$",
            "type": "string"
          },
          "serial_number": {
            "title": "Serial Number",
            "maximum": 999,
            "minimum": 1,
            "type": "integer"
          }
        },
        "additionalProperties": false,
        "minProperties": 1,
        "x-kartoteka-conditions": []
      },
      "Fields_eskd_execution": {
        "type": "object",
        "properties": {
          "execution_number": {
            "title": "Номер исполнения",
            "type": "integer"
          },
          "name": {
            "title": "Наименование",
            "type": "string"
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
            "title": "Комментарий"
          },
          "issued_on": {
            "anyOf": [
              {
                "format": "date",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Дата выдачи"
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
            "title": "Обозначение"
          },
          "entry_id": {
            "format": "uuid",
            "title": "Запись ЕСКД",
            "type": "string"
          }
        },
        "additionalProperties": false
      },
      "Input_eskd_execution_create": {
        "type": "object",
        "properties": {
          "execution_number": {
            "maximum": 99,
            "minimum": 1,
            "title": "Execution Number",
            "type": "integer"
          },
          "name": {
            "maxLength": 255,
            "minLength": 1,
            "title": "Name",
            "type": "string"
          },
          "comment": {
            "anyOf": [
              {
                "maxLength": 2000,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Comment"
          },
          "issued_on": {
            "anyOf": [
              {
                "format": "date",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Issued On"
          }
        },
        "additionalProperties": false,
        "required": [
          "execution_number"
        ],
        "x-kartoteka-conditions": [
          {
            "when": {
              "target_entity_type": "product"
            },
            "required": [
              "name"
            ],
            "excluded": [
              "comment"
            ]
          },
          {
            "when": {
              "target_entity_type": "assembly"
            },
            "excluded": [
              "name"
            ]
          }
        ]
      },
      "Input_eskd_execution_update": {
        "type": "object",
        "properties": {
          "execution_number": {
            "maximum": 99,
            "minimum": 1,
            "title": "Execution Number",
            "type": "integer"
          },
          "name": {
            "maxLength": 255,
            "minLength": 1,
            "title": "Name",
            "type": "string"
          },
          "comment": {
            "anyOf": [
              {
                "maxLength": 2000,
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
                "format": "date",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Issued On"
          }
        },
        "additionalProperties": false,
        "minProperties": 1,
        "x-kartoteka-conditions": [
          {
            "when": {
              "target_entity_type": "product"
            },
            "excluded": [
              "comment"
            ]
          },
          {
            "when": {
              "target_entity_type": "assembly"
            },
            "excluded": [
              "name"
            ]
          }
        ]
      },
      "Fields_assembly_composition": {
        "type": "object",
        "properties": {
          "quantity": {
            "title": "Количество",
            "type": "integer"
          },
          "component_type": {
            "default": "board",
            "enum": [
              "board",
              "assembly"
            ],
            "title": "Тип компонента",
            "type": "string"
          },
          "position": {
            "type": "integer",
            "minimum": 0,
            "title": "Порядок позиции"
          },
          "assembly_id": {
            "type": "string",
            "format": "uuid",
            "title": "Связанная сборка"
          },
          "assembly_execution_id": {
            "anyOf": [
              {
                "type": "string",
                "format": "uuid"
              },
              {
                "type": "null"
              }
            ],
            "title": "Исполнение сборки-владельца"
          },
          "board_id": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Ревизия платы"
          },
          "board_execution_id": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Исполнение платы"
          },
          "nested_assembly_id": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Вложенная сборка"
          },
          "nested_assembly_execution_id": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Исполнение вложенной сборки"
          }
        },
        "additionalProperties": false
      },
      "Input_assembly_composition_replace": {
        "type": "object",
        "properties": {
          "execution_id": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Execution Id"
          },
          "items": {
            "items": {
              "properties": {
                "id": {
                  "anyOf": [
                    {
                      "format": "uuid",
                      "type": "string"
                    },
                    {
                      "type": "null"
                    }
                  ],
                  "default": null,
                  "title": "Id"
                },
                "board_id": {
                  "anyOf": [
                    {
                      "format": "uuid",
                      "type": "string"
                    },
                    {
                      "type": "null"
                    }
                  ],
                  "default": null,
                  "title": "Board Id"
                },
                "board_execution_id": {
                  "anyOf": [
                    {
                      "format": "uuid",
                      "type": "string"
                    },
                    {
                      "type": "null"
                    }
                  ],
                  "default": null,
                  "title": "Board Execution Id"
                },
                "nested_assembly_id": {
                  "anyOf": [
                    {
                      "format": "uuid",
                      "type": "string"
                    },
                    {
                      "type": "null"
                    }
                  ],
                  "default": null,
                  "title": "Nested Assembly Id"
                },
                "nested_assembly_execution_id": {
                  "anyOf": [
                    {
                      "format": "uuid",
                      "type": "string"
                    },
                    {
                      "type": "null"
                    }
                  ],
                  "default": null,
                  "title": "Nested Assembly Execution Id"
                },
                "quantity": {
                  "default": 1,
                  "maximum": 999999,
                  "minimum": 0,
                  "title": "Quantity",
                  "type": "integer"
                }
              },
              "title": "AssemblyCompositionPosition",
              "type": "object",
              "additionalProperties": false
            },
            "maxItems": 1000,
            "title": "Items",
            "type": "array"
          }
        },
        "additionalProperties": false,
        "required": [
          "items"
        ],
        "x-kartoteka-conditions": [
          {
            "when": {
              "execution_id": null
            },
            "minimum": {
              "items.quantity": 1
            }
          },
          {
            "when": {
              "items.id": null
            },
            "exactly_one": [
              "items.board_id",
              "items.nested_assembly_id"
            ]
          },
          {
            "when": {
              "items.id": "existing_position_id"
            },
            "id_scope": "selected_execution",
            "omitted_fields": "preserve"
          },
          {
            "when": {
              "position_effect": "create"
            },
            "required_grants": [
              "items.quantity"
            ]
          },
          {
            "when": {
              "side_effect": "legacy_board_membership_change"
            },
            "required_grants": [
              "items.quantity"
            ]
          },
          {
            "when": {
              "side_effect": "reparent_board_entry"
            },
            "required_action_grants": {
              "eskd_entry.update": [
                "parent_id"
              ]
            }
          },
          {
            "when": {
              "side_effect": "add_product_board"
            },
            "required_action_grants": {
              "product_board.add": [
                "board_id",
                "quantity"
              ]
            }
          }
        ]
      },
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
            "description": "Zero-based rank of an explicit position among visible positions of the same composition before pagination. Other relationship types have no ordinal."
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
    }
  }
}
~~~

## V2 capabilities response schema

~~~json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "properties": {
    "version": {
      "const": "2.0"
    },
    "integration_id": {
      "type": "string",
      "format": "uuid"
    },
    "scope": {
      "enum": [
        "all",
        "selected"
      ]
    },
    "include_created_projects": {
      "type": "boolean"
    },
    "read_views": {
      "type": "array",
      "items": {
        "type": "string"
      },
      "uniqueItems": true,
      "description": "Complete read views granted to this key, relative to /api/integration/v2. Object and project scope is checked on each call."
    },
    "resources": {
      "type": "object",
      "properties": {},
      "additionalProperties": {
        "type": "object",
        "properties": {
          "label": {
            "type": "string"
          },
          "actions": {
            "type": "object",
            "properties": {},
            "additionalProperties": {
              "type": "object",
              "properties": {
                "label": {
                  "type": "string"
                },
                "description": {
                  "type": "string"
                },
                "target": {
                  "type": [
                    "string",
                    "null"
                  ]
                },
                "result": {
                  "type": "string"
                },
                "available": {
                  "const": true
                },
                "mode": {
                  "type": "string"
                },
                "inputs": {
                  "type": "object",
                  "properties": {},
                  "additionalProperties": {
                    "type": "object",
                    "properties": {
                      "label": {
                        "type": "string"
                      },
                      "schema": {
                        "type": "object"
                      },
                      "required": {
                        "type": "boolean"
                      }
                    },
                    "additionalProperties": true,
                    "required": [
                      "label",
                      "schema",
                      "required"
                    ]
                  }
                },
                "required": {
                  "type": "array",
                  "items": {
                    "type": "string"
                  }
                },
                "required_any": {
                  "type": "array",
                  "items": {
                    "type": "array",
                    "items": {
                      "type": "string"
                    }
                  }
                },
                "input_options": {
                  "type": "array",
                  "items": {
                    "type": "array",
                    "items": {
                      "type": "string"
                    }
                  }
                },
                "conditions": {
                  "type": "array",
                  "items": {
                    "type": "object"
                  }
                },
                "allow_empty_grant": {
                  "type": "boolean"
                }
              },
              "additionalProperties": true,
              "required": [
                "label",
                "target",
                "result",
                "inputs"
              ]
            }
          },
          "read": {
            "type": "object",
            "properties": {},
            "additionalProperties": {
              "type": "object",
              "properties": {
                "label": {
                  "type": "string"
                },
                "schema": {
                  "type": "object"
                },
                "classification": {
                  "type": "string"
                },
                "readable": {
                  "type": "boolean"
                },
                "reason": {
                  "type": "string"
                },
                "write_reason": {
                  "type": "string"
                }
              },
              "additionalProperties": true,
              "required": [
                "label",
                "schema",
                "classification"
              ]
            }
          }
        },
        "additionalProperties": false,
        "required": [
          "label",
          "actions",
          "read"
        ]
      }
    }
  },
  "additionalProperties": false,
  "required": [
    "version",
    "integration_id",
    "scope",
    "include_created_projects",
    "resources",
    "read_views"
  ]
}
~~~

## V2 field and action catalog

~~~json
{
  "version": "2.0",
  "resources": {
    "project": {
      "label": "Проекты",
      "fields": {
        "number": {
          "label": "Номер проекта",
          "schema": {
            "title": "Number",
            "type": "integer"
          },
          "classification": "business",
          "readable": true
        },
        "name": {
          "label": "Наименование",
          "schema": {
            "description": "Project name",
            "maxLength": 200,
            "minLength": 1,
            "title": "Name",
            "type": "string"
          },
          "classification": "business",
          "readable": true
        },
        "description": {
          "label": "Описание",
          "schema": {
            "anyOf": [
              {
                "maxLength": 1000,
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Project description",
            "title": "Description"
          },
          "classification": "business",
          "readable": true
        },
        "is_visible": {
          "label": "Видимость проекта",
          "schema": {
            "title": "Is Visible",
            "type": "boolean"
          },
          "classification": "business",
          "readable": true
        },
        "boards_count": {
          "label": "Количество плат",
          "schema": {
            "default": 0,
            "description": "Number of boards in project",
            "title": "Boards Count",
            "type": "integer"
          },
          "classification": "computed",
          "readable": true,
          "write_reason": "Значение рассчитывается или выделяется сервером."
        },
        "created_at": {
          "label": "Создано",
          "schema": {
            "format": "date-time",
            "title": "Created At",
            "type": "string"
          },
          "classification": "system",
          "readable": true,
          "write_reason": "Служебное поле истории и атрибуции."
        },
        "updated_at": {
          "label": "Изменено",
          "schema": {
            "format": "date-time",
            "title": "Updated At",
            "type": "string"
          },
          "classification": "system",
          "readable": true,
          "write_reason": "Служебное поле истории и атрибуции."
        },
        "id": {
          "label": "Идентификатор",
          "schema": {
            "format": "uuid",
            "title": "Id",
            "type": "string"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        }
      },
      "actions": {
        "create": {
          "label": "Создать проект",
          "description": "Номер задаёт клиент. Действие разрешается отдельно на уровне установки.",
          "target": null,
          "result": "project",
          "available": true,
          "mode": "create",
          "inputs": {
            "number": {
              "label": "Номер проекта",
              "schema": {
                "description": "Project number (1-999)",
                "maximum": 999,
                "minimum": 1,
                "title": "Number",
                "type": "integer"
              },
              "required": true
            },
            "name": {
              "label": "Наименование",
              "schema": {
                "description": "Project name",
                "maxLength": 200,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              },
              "required": true
            },
            "description": {
              "label": "Описание",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 1000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Project description",
                "title": "Description"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "number": {
                "description": "Project number (1-999)",
                "maximum": 999,
                "minimum": 1,
                "title": "Number",
                "type": "integer"
              },
              "name": {
                "description": "Project name",
                "maxLength": 200,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              },
              "description": {
                "anyOf": [
                  {
                    "maxLength": 1000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Project description",
                "title": "Description"
              }
            },
            "additionalProperties": false,
            "required": [
              "number",
              "name"
            ]
          },
          "required": [
            "number",
            "name"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        },
        "update": {
          "label": "Изменить проект",
          "description": "Номер проекта должен быть свободен.",
          "target": "project",
          "result": "project",
          "available": true,
          "mode": "update",
          "inputs": {
            "number": {
              "label": "Номер проекта",
              "schema": {
                "title": "Number",
                "maximum": 999,
                "minimum": 1,
                "type": "integer"
              },
              "required": false
            },
            "name": {
              "label": "Наименование",
              "schema": {
                "title": "Name",
                "maxLength": 200,
                "minLength": 1,
                "type": "string"
              },
              "required": false
            },
            "description": {
              "label": "Описание",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 1000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Description"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "number": {
                "title": "Number",
                "maximum": 999,
                "minimum": 1,
                "type": "integer"
              },
              "name": {
                "title": "Name",
                "maxLength": 200,
                "minLength": 1,
                "type": "string"
              },
              "description": {
                "anyOf": [
                  {
                    "maxLength": 1000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Description"
              }
            },
            "additionalProperties": false,
            "minProperties": 1
          },
          "required": [],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        },
        "set_visibility": {
          "label": "Изменить видимость проекта",
          "description": "Скрытый проект доступен по ID для возврата видимости. Остальные данные и операции на скрытом проекте недоступны.",
          "target": "project",
          "result": "project",
          "available": true,
          "mode": "action",
          "inputs": {
            "is_visible": {
              "label": "Видимость проекта",
              "schema": {
                "title": "Is Visible",
                "type": "boolean"
              },
              "required": true
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "is_visible": {
                "title": "Is Visible",
                "type": "boolean"
              }
            },
            "additionalProperties": false,
            "required": [
              "is_visible"
            ]
          },
          "required": [
            "is_visible"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        }
      }
    },
    "board": {
      "label": "Платы и ревизии",
      "fields": {
        "name": {
          "label": "Наименование",
          "schema": {
            "title": "Name",
            "type": "string"
          },
          "classification": "business",
          "readable": true
        },
        "status": {
          "label": "Статус платы",
          "schema": {
            "description": "Board status enum.",
            "enum": [
              "development",
              "ordered",
              "received",
              "production",
              "archive"
            ],
            "title": "BoardStatus",
            "type": "string"
          },
          "classification": "business",
          "readable": true
        },
        "quantity_stock": {
          "label": "На складе",
          "schema": {
            "title": "Quantity Stock",
            "type": "integer"
          },
          "classification": "business",
          "readable": true
        },
        "quantity_ordered": {
          "label": "Заказано",
          "schema": {
            "title": "Quantity Ordered",
            "type": "integer"
          },
          "classification": "business",
          "readable": true
        },
        "quantity_production": {
          "label": "В производстве",
          "schema": {
            "title": "Quantity Production",
            "type": "integer"
          },
          "classification": "business",
          "readable": true
        },
        "comment": {
          "label": "Комментарий",
          "schema": {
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
          "classification": "business",
          "readable": true
        },
        "initial_execution_description": {
          "label": "Описание начального исполнения",
          "schema": {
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
          "classification": "business",
          "readable": true
        },
        "altium_project_name": {
          "label": "Проект Altium",
          "schema": {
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
          "classification": "business",
          "readable": true
        },
        "release_revision": {
          "label": "Ревизия выпуска (rev:)",
          "schema": {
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
          "classification": "business",
          "readable": true
        },
        "altium_link": {
          "label": "Ссылка Altium",
          "schema": {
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
          "classification": "business",
          "readable": true
        },
        "legacy_designation": {
          "label": "Ранее выданное обозначение",
          "schema": {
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
          "classification": "business",
          "readable": true
        },
        "textolite_name": {
          "label": "Наименование текстолита",
          "schema": {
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
          "classification": "business",
          "readable": true
        },
        "revision_name": {
          "label": "Название ревизии",
          "schema": {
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
          "classification": "business",
          "readable": true
        },
        "board_number": {
          "label": "Номер платы",
          "schema": {
            "title": "Board Number",
            "type": "integer"
          },
          "classification": "business",
          "readable": true
        },
        "revision": {
          "label": "Номер ревизии в картотеке",
          "schema": {
            "title": "Revision",
            "type": "integer"
          },
          "classification": "business",
          "readable": true
        },
        "assembly_designation": {
          "label": "Обозначение сборки",
          "schema": {
            "description": "Assembly designation (ТРЛЕ.ЭХХ.99.ПП.R0)",
            "title": "Assembly Designation",
            "type": "string"
          },
          "classification": "computed",
          "readable": true,
          "write_reason": "Ручной ввод — board.update.legacy_designation. Зарегистрированный номер меняется в реестре ЕСКД."
        },
        "pcb_designation": {
          "label": "Обозначение текстолита",
          "schema": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "PCB designation, if assigned",
            "title": "Pcb Designation"
          },
          "classification": "computed",
          "readable": true,
          "write_reason": "Ручной ввод — board.update.textolite_name. Назначение по классификатору — board.create_textolite. Зарегистрированный номер меняется в реестре ЕСКД."
        },
        "created_at": {
          "label": "Создано",
          "schema": {
            "format": "date-time",
            "title": "Created At",
            "type": "string"
          },
          "classification": "system",
          "readable": true,
          "write_reason": "Служебное поле истории и атрибуции."
        },
        "updated_at": {
          "label": "Изменено",
          "schema": {
            "format": "date-time",
            "title": "Updated At",
            "type": "string"
          },
          "classification": "system",
          "readable": true,
          "write_reason": "Служебное поле истории и атрибуции."
        },
        "id": {
          "label": "Идентификатор",
          "schema": {
            "format": "uuid",
            "title": "Id",
            "type": "string"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        },
        "project_id": {
          "label": "Проект",
          "schema": {
            "format": "uuid",
            "title": "Project Id",
            "type": "string"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        },
        "assembly_id": {
          "label": "Связанная сборка",
          "schema": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Assembly Id"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        },
        "assembly_ids": {
          "label": "Связанные сборки",
          "schema": {
            "items": {
              "format": "uuid",
              "type": "string"
            },
            "title": "Assembly Ids",
            "type": "array"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        },
        "project_number": {
          "label": "Номер связанного проекта",
          "schema": {
            "anyOf": [
              {
                "type": "integer"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Project Number"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "project_name": {
          "label": "Название связанного проекта",
          "schema": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Project Name"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "assembly_quantity": {
          "label": "Количество в связанной сборке",
          "schema": {
            "anyOf": [
              {
                "type": "integer"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Assembly Quantity"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "used_in_products": {
          "label": "Применяемость в изделиях",
          "schema": {
            "items": {
              "description": "Product/project where this board revision is used.",
              "properties": {
                "product_id": {
                  "format": "uuid",
                  "title": "Product Id",
                  "type": "string"
                },
                "product_decimal_number": {
                  "title": "Product Decimal Number",
                  "type": "string"
                },
                "product_name": {
                  "title": "Product Name",
                  "type": "string"
                },
                "project_id": {
                  "format": "uuid",
                  "title": "Project Id",
                  "type": "string"
                },
                "project_number": {
                  "title": "Project Number",
                  "type": "integer"
                },
                "project_name": {
                  "title": "Project Name",
                  "type": "string"
                }
              },
              "required": [
                "product_id",
                "product_decimal_number",
                "product_name",
                "project_id",
                "project_number",
                "project_name"
              ],
              "title": "BoardProductUsage",
              "type": "object"
            },
            "title": "Used In Products",
            "type": "array"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "executions": {
          "label": "Исполнения",
          "schema": {
            "items": {
              "description": "Execution variant within a board revision.",
              "properties": {
                "id": {
                  "format": "uuid",
                  "title": "Id",
                  "type": "string"
                },
                "board_id": {
                  "format": "uuid",
                  "title": "Board Id",
                  "type": "string"
                },
                "execution_number": {
                  "title": "Execution Number",
                  "type": "integer"
                },
                "designation": {
                  "title": "Designation",
                  "type": "string"
                },
                "description": {
                  "title": "Description",
                  "type": "string"
                },
                "created_by_username": {
                  "anyOf": [
                    {
                      "type": "string"
                    },
                    {
                      "type": "null"
                    }
                  ],
                  "default": null,
                  "title": "Created By Username"
                },
                "used_in_products": {
                  "items": {
                    "description": "Product/project where this board revision is used.",
                    "properties": {
                      "product_id": {
                        "format": "uuid",
                        "title": "Product Id",
                        "type": "string"
                      },
                      "product_decimal_number": {
                        "title": "Product Decimal Number",
                        "type": "string"
                      },
                      "product_name": {
                        "title": "Product Name",
                        "type": "string"
                      },
                      "project_id": {
                        "format": "uuid",
                        "title": "Project Id",
                        "type": "string"
                      },
                      "project_number": {
                        "title": "Project Number",
                        "type": "integer"
                      },
                      "project_name": {
                        "title": "Project Name",
                        "type": "string"
                      }
                    },
                    "required": [
                      "product_id",
                      "product_decimal_number",
                      "product_name",
                      "project_id",
                      "project_number",
                      "project_name"
                    ],
                    "title": "BoardProductUsage",
                    "type": "object"
                  },
                  "title": "Used In Products",
                  "type": "array"
                },
                "created_at": {
                  "format": "date-time",
                  "title": "Created At",
                  "type": "string"
                },
                "updated_at": {
                  "format": "date-time",
                  "title": "Updated At",
                  "type": "string"
                }
              },
              "required": [
                "id",
                "board_id",
                "execution_number",
                "designation",
                "description",
                "created_at",
                "updated_at"
              ],
              "title": "BoardExecutionResponse",
              "type": "object"
            },
            "title": "Executions",
            "type": "array"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "created_by_username": {
          "label": "Создал пользователь",
          "schema": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "description": "Username of the creator",
            "title": "Created By Username"
          },
          "classification": "system",
          "readable": false,
          "reason": "Служебное поле истории и атрибуции.",
          "write_reason": "Служебное поле истории и атрибуции."
        }
      },
      "actions": {
        "create": {
          "label": "Зарегистрировать плату",
          "description": "Картотека выделяет номер семейства и создаёт первую ревизию. Явное имя Altium сохраняется. Без имени применяется правило картотеки.",
          "target": "project",
          "result": "board",
          "available": true,
          "mode": "create",
          "inputs": {
            "name": {
              "label": "Наименование",
              "schema": {
                "description": "Board name",
                "maxLength": 200,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              },
              "required": true
            },
            "comment": {
              "label": "Комментарий",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 1000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Comment",
                "title": "Comment"
              },
              "required": false
            },
            "initial_execution_description": {
              "label": "Описание начального исполнения",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 2000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Initial execution description",
                "title": "Initial Execution Description"
              },
              "required": false
            },
            "altium_project_name": {
              "label": "Проект Altium",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Altium project name",
                "title": "Altium Project Name"
              },
              "required": false
            },
            "release_revision": {
              "label": "Ревизия выпуска (rev:)",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 20,
                    "pattern": "^\\d+(?:\\.\\d+)*$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Manually entered Board release revision, for example 1.2",
                "title": "Release Revision"
              },
              "required": false
            },
            "altium_link": {
              "label": "Ссылка Altium",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 500,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Altium vault link",
                "title": "Altium Link"
              },
              "required": false
            },
            "legacy_designation": {
              "label": "Ранее выданное обозначение",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Legacy designation (if non-standard format)",
                "title": "Legacy Designation"
              },
              "required": false
            },
            "textolite_name": {
              "label": "Наименование текстолита",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Textolite name for ESKD boards",
                "title": "Textolite Name"
              },
              "required": false
            },
            "revision_name": {
              "label": "Название ревизии",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Revision-specific name (e.g., Rev.1.0, Rev.1.1)",
                "title": "Revision Name"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "name": {
                "description": "Board name",
                "maxLength": 200,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              },
              "comment": {
                "anyOf": [
                  {
                    "maxLength": 1000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Comment",
                "title": "Comment"
              },
              "initial_execution_description": {
                "anyOf": [
                  {
                    "maxLength": 2000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Initial execution description",
                "title": "Initial Execution Description"
              },
              "altium_project_name": {
                "anyOf": [
                  {
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Altium project name",
                "title": "Altium Project Name"
              },
              "release_revision": {
                "anyOf": [
                  {
                    "maxLength": 20,
                    "pattern": "^\\d+(?:\\.\\d+)*$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Manually entered Board release revision, for example 1.2",
                "title": "Release Revision"
              },
              "altium_link": {
                "anyOf": [
                  {
                    "maxLength": 500,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Altium vault link",
                "title": "Altium Link"
              },
              "legacy_designation": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Legacy designation (if non-standard format)",
                "title": "Legacy Designation"
              },
              "textolite_name": {
                "anyOf": [
                  {
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Textolite name for ESKD boards",
                "title": "Textolite Name"
              },
              "revision_name": {
                "anyOf": [
                  {
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Revision-specific name (e.g., Rev.1.0, Rev.1.1)",
                "title": "Revision Name"
              }
            },
            "additionalProperties": false,
            "required": [
              "name"
            ]
          },
          "required": [
            "name"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        },
        "create_revision": {
          "label": "Создать новую ревизию",
          "description": "Картотека наследует параметры выбранной ревизии и выделяет следующий номер ревизии в том же семействе. Создание оставляет статус исходной ревизии прежним. Если имя Altium отсутствует или равно null, оно наследуется.",
          "target": "board",
          "result": "board",
          "available": true,
          "mode": "create",
          "inputs": {
            "altium_project_name": {
              "label": "Проект Altium",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Altium project name",
                "title": "Altium Project Name"
              },
              "required": false
            },
            "release_revision": {
              "label": "Ревизия выпуска (rev:)",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 20,
                    "pattern": "^\\d+(?:\\.\\d+)*$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Manually entered Board release revision",
                "title": "Release Revision"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "altium_project_name": {
                "anyOf": [
                  {
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Altium project name",
                "title": "Altium Project Name"
              },
              "release_revision": {
                "anyOf": [
                  {
                    "maxLength": 20,
                    "pattern": "^\\d+(?:\\.\\d+)*$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "description": "Manually entered Board release revision",
                "title": "Release Revision"
              }
            },
            "additionalProperties": false
          },
          "required": [],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": true
        },
        "update": {
          "label": "Изменить ревизию и начальное исполнение",
          "description": "Начальное исполнение хранит описание на ревизии самой платы.",
          "target": "board",
          "result": "board",
          "available": true,
          "mode": "update",
          "inputs": {
            "name": {
              "label": "Наименование",
              "schema": {
                "title": "Name",
                "maxLength": 200,
                "minLength": 1,
                "type": "string"
              },
              "required": false
            },
            "quantity_stock": {
              "label": "На складе",
              "schema": {
                "title": "Quantity Stock",
                "maximum": 999999,
                "minimum": 0,
                "type": "integer"
              },
              "required": false
            },
            "quantity_ordered": {
              "label": "Заказано",
              "schema": {
                "title": "Quantity Ordered",
                "maximum": 999999,
                "minimum": 0,
                "type": "integer"
              },
              "required": false
            },
            "quantity_production": {
              "label": "В производстве",
              "schema": {
                "title": "Quantity Production",
                "maximum": 999999,
                "minimum": 0,
                "type": "integer"
              },
              "required": false
            },
            "comment": {
              "label": "Комментарий",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 1000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Comment"
              },
              "required": false
            },
            "initial_execution_description": {
              "label": "Описание начального исполнения",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 2000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Initial Execution Description"
              },
              "required": false
            },
            "altium_project_name": {
              "label": "Проект Altium",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Altium Project Name"
              },
              "required": false
            },
            "release_revision": {
              "label": "Ревизия выпуска (rev:)",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 20,
                    "pattern": "^\\d+(?:\\.\\d+)*$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Release Revision"
              },
              "required": false
            },
            "altium_link": {
              "label": "Ссылка Altium",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 500,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Altium Link"
              },
              "required": false
            },
            "legacy_designation": {
              "label": "Ранее выданное обозначение",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Legacy Designation"
              },
              "required": false
            },
            "textolite_name": {
              "label": "Наименование текстолита",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Textolite Name"
              },
              "required": false
            },
            "revision_name": {
              "label": "Название ревизии",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Revision Name"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "name": {
                "title": "Name",
                "maxLength": 200,
                "minLength": 1,
                "type": "string"
              },
              "quantity_stock": {
                "title": "Quantity Stock",
                "maximum": 999999,
                "minimum": 0,
                "type": "integer"
              },
              "quantity_ordered": {
                "title": "Quantity Ordered",
                "maximum": 999999,
                "minimum": 0,
                "type": "integer"
              },
              "quantity_production": {
                "title": "Quantity Production",
                "maximum": 999999,
                "minimum": 0,
                "type": "integer"
              },
              "comment": {
                "anyOf": [
                  {
                    "maxLength": 1000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Comment"
              },
              "initial_execution_description": {
                "anyOf": [
                  {
                    "maxLength": 2000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Initial Execution Description"
              },
              "altium_project_name": {
                "anyOf": [
                  {
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Altium Project Name"
              },
              "release_revision": {
                "anyOf": [
                  {
                    "maxLength": 20,
                    "pattern": "^\\d+(?:\\.\\d+)*$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Release Revision"
              },
              "altium_link": {
                "anyOf": [
                  {
                    "maxLength": 500,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Altium Link"
              },
              "legacy_designation": {
                "anyOf": [
                  {
                    "maxLength": 100,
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
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Textolite Name"
              },
              "revision_name": {
                "anyOf": [
                  {
                    "maxLength": 200,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Revision Name"
              }
            },
            "additionalProperties": false,
            "minProperties": 1
          },
          "required": [],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        },
        "update_family": {
          "label": "Изменить семейство плат",
          "description": "Изменяет общие поля семейства. Правка эскизного обозначения может изменить номер семейства и очистить ручные обозначения его ревизий.",
          "target": "board",
          "result": "board",
          "available": true,
          "mode": "update",
          "inputs": {
            "name": {
              "label": "Наименование",
              "schema": {
                "title": "Name",
                "maxLength": 200,
                "minLength": 1,
                "type": "string"
              },
              "required": false
            },
            "designation": {
              "label": "Обозначение",
              "schema": {
                "title": "Designation",
                "maxLength": 100,
                "minLength": 1,
                "type": "string"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "name": {
                "title": "Name",
                "maxLength": 200,
                "minLength": 1,
                "type": "string"
              },
              "designation": {
                "title": "Designation",
                "maxLength": 100,
                "minLength": 1,
                "type": "string"
              }
            },
            "additionalProperties": false,
            "minProperties": 1
          },
          "required": [],
          "required_any": [],
          "input_options": [],
          "conditions": [
            {
              "when": {
                "side_effect": "renumber_family"
              },
              "required_action_grants": {
                "board.renumber_family": [
                  "board_number"
                ]
              }
            },
            {
              "when": {
                "side_effect": "clear_manual_designation"
              },
              "required_action_grants": {
                "board.update": [
                  "legacy_designation"
                ]
              }
            }
          ],
          "allow_empty_grant": false
        },
        "renumber": {
          "label": "Вручную изменить номер платы или ревизии",
          "description": "Изменяет номер или ревизию отдельной незарегистрированной платы. Проверяет уникальность пары номера и ревизии в проекте.",
          "target": "board",
          "result": "board",
          "available": true,
          "mode": "action",
          "inputs": {
            "board_number": {
              "label": "Номер платы",
              "schema": {
                "title": "Board Number",
                "maximum": 99,
                "minimum": 1,
                "type": "integer"
              },
              "required": false
            },
            "revision": {
              "label": "Номер ревизии в картотеке",
              "schema": {
                "title": "Revision",
                "maximum": 9,
                "minimum": 0,
                "type": "integer"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "board_number": {
                "title": "Board Number",
                "maximum": 99,
                "minimum": 1,
                "type": "integer"
              },
              "revision": {
                "title": "Revision",
                "maximum": 9,
                "minimum": 0,
                "type": "integer"
              }
            },
            "additionalProperties": false,
            "minProperties": 1
          },
          "required": [],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        },
        "renumber_family": {
          "label": "Изменить номер семейства плат",
          "description": "Проверяет, что целевой номер семейства свободен. Перенумеровывает все ревизии, сохраняя присвоенные обозначения и связи ЕСКД.",
          "target": "board",
          "result": "board",
          "available": true,
          "mode": "action",
          "inputs": {
            "board_number": {
              "label": "Номер платы",
              "schema": {
                "title": "Board Number",
                "maximum": 99,
                "minimum": 1,
                "type": "integer"
              },
              "required": true
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "board_number": {
                "title": "Board Number",
                "maximum": 99,
                "minimum": 1,
                "type": "integer"
              }
            },
            "additionalProperties": false,
            "required": [
              "board_number"
            ]
          },
          "required": [
            "board_number"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        },
        "renumber_registered_revision": {
          "label": "Изменить номер ревизии платы ЕСКД",
          "description": "Изменяет номер ревизии в зарегистрированном семействе без смены номера платы, номера выпуска или обозначений ЕСКД.",
          "target": "board",
          "result": "board",
          "available": true,
          "mode": "action",
          "inputs": {
            "revision": {
              "label": "Номер ревизии в картотеке",
              "schema": {
                "title": "Revision",
                "maximum": 9,
                "minimum": 0,
                "type": "integer"
              },
              "required": true
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "revision": {
                "title": "Revision",
                "maximum": 9,
                "minimum": 0,
                "type": "integer"
              }
            },
            "additionalProperties": false,
            "required": [
              "revision"
            ]
          },
          "required": [
            "revision"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        },
        "set_status": {
          "label": "Перевести плату в другой статус",
          "description": "Статус разрешён отдельным действием и влияет на доступность записи.",
          "target": "board",
          "result": "board",
          "available": true,
          "mode": "action",
          "inputs": {
            "status": {
              "label": "Статус платы",
              "schema": {
                "description": "Board status enum.",
                "enum": [
                  "development",
                  "ordered",
                  "received",
                  "production",
                  "archive"
                ],
                "title": "BoardStatus",
                "type": "string"
              },
              "required": true
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "status": {
                "description": "Board status enum.",
                "enum": [
                  "development",
                  "ordered",
                  "received",
                  "production",
                  "archive"
                ],
                "title": "BoardStatus",
                "type": "string"
              }
            },
            "additionalProperties": false,
            "required": [
              "status"
            ]
          },
          "required": [
            "status"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        },
        "create_textolite": {
          "label": "Назначить обозначение текстолита",
          "description": "Классификатор определяет код ЕСКД по параметрам платы, картотека выделяет порядковый номер.",
          "target": "board",
          "result": "eskd_entry",
          "available": true,
          "mode": "action",
          "inputs": {
            "base_type": {
              "label": "Тип основания",
              "schema": {
                "enum": [
                  "rigid",
                  "flexible"
                ],
                "title": "Base Type",
                "type": "string"
              },
              "required": true
            },
            "contour_type": {
              "label": "Форма контура",
              "schema": {
                "anyOf": [
                  {
                    "enum": [
                      "straight",
                      "curved"
                    ],
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Contour Type"
              },
              "required": false
            },
            "side_type": {
              "label": "Слойность",
              "schema": {
                "anyOf": [
                  {
                    "enum": [
                      "single",
                      "double",
                      "multi"
                    ],
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Side Type"
              },
              "required": false
            },
            "layer_count": {
              "label": "Число слоёв",
              "schema": {
                "anyOf": [
                  {
                    "minimum": 1,
                    "type": "integer"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Layer Count"
              },
              "required": false
            },
            "contour_convexity": {
              "label": "Выпуклость контура",
              "schema": {
                "anyOf": [
                  {
                    "enum": [
                      "convex",
                      "concave"
                    ],
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Contour Convexity"
              },
              "required": false
            },
            "width_mm": {
              "label": "Ширина, мм",
              "schema": {
                "anyOf": [
                  {
                    "type": "number"
                  },
                  {
                    "pattern": "^(?!^[-+.]*$)[+-]?0*\\d*\\.?\\d*$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Width Mm"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "base_type": {
                "enum": [
                  "rigid",
                  "flexible"
                ],
                "title": "Base Type",
                "type": "string"
              },
              "contour_type": {
                "anyOf": [
                  {
                    "enum": [
                      "straight",
                      "curved"
                    ],
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Contour Type"
              },
              "side_type": {
                "anyOf": [
                  {
                    "enum": [
                      "single",
                      "double",
                      "multi"
                    ],
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Side Type"
              },
              "layer_count": {
                "anyOf": [
                  {
                    "minimum": 1,
                    "type": "integer"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Layer Count"
              },
              "contour_convexity": {
                "anyOf": [
                  {
                    "enum": [
                      "convex",
                      "concave"
                    ],
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Contour Convexity"
              },
              "width_mm": {
                "anyOf": [
                  {
                    "type": "number"
                  },
                  {
                    "pattern": "^(?!^[-+.]*$)[+-]?0*\\d*\\.?\\d*$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Width Mm"
              }
            },
            "additionalProperties": false,
            "required": [
              "base_type"
            ]
          },
          "required": [
            "base_type"
          ],
          "required_any": [],
          "input_options": [
            [
              "contour_type",
              "width_mm"
            ],
            [
              "contour_type",
              "side_type",
              "contour_convexity"
            ],
            [
              "side_type",
              "layer_count",
              "width_mm"
            ]
          ],
          "conditions": [
            {
              "when": {
                "base_type": "rigid"
              },
              "required": [
                "side_type"
              ]
            },
            {
              "when": {
                "base_type": "flexible"
              },
              "required": [
                "contour_type"
              ]
            },
            {
              "when": {
                "side_type": "multi"
              },
              "required": [
                "layer_count",
                "width_mm"
              ],
              "minimum": {
                "layer_count": 3
              }
            },
            {
              "when": {
                "contour_type": "straight"
              },
              "required": [
                "width_mm"
              ]
            },
            {
              "when": {
                "contour_type": "curved"
              },
              "required": [
                "side_type",
                "contour_convexity"
              ]
            }
          ],
          "allow_empty_grant": false
        }
      }
    },
    "board_execution": {
      "label": "Номерные исполнения плат",
      "fields": {
        "description": {
          "label": "Описание",
          "schema": {
            "title": "Description",
            "type": "string"
          },
          "classification": "business",
          "readable": true
        },
        "execution_number": {
          "label": "Номер исполнения",
          "schema": {
            "title": "Execution Number",
            "type": "integer"
          },
          "classification": "business",
          "readable": true
        },
        "designation": {
          "label": "Обозначение",
          "schema": {
            "title": "Designation",
            "type": "string"
          },
          "classification": "computed",
          "readable": true,
          "write_reason": "Формируется из обозначения платы и board_execution.update.execution_number."
        },
        "created_at": {
          "label": "Создано",
          "schema": {
            "format": "date-time",
            "title": "Created At",
            "type": "string"
          },
          "classification": "system",
          "readable": true,
          "write_reason": "Служебное поле истории и атрибуции."
        },
        "updated_at": {
          "label": "Изменено",
          "schema": {
            "format": "date-time",
            "title": "Updated At",
            "type": "string"
          },
          "classification": "system",
          "readable": true,
          "write_reason": "Служебное поле истории и атрибуции."
        },
        "board_id": {
          "label": "Ревизия платы",
          "schema": {
            "format": "uuid",
            "title": "Board Id",
            "type": "string"
          },
          "classification": "reference",
          "readable": true,
          "write_reason": "Связь задаётся отдельным действием над составом или владельцем."
        },
        "id": {
          "label": "Идентификатор",
          "schema": {
            "format": "uuid",
            "title": "Id",
            "type": "string"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        },
        "used_in_products": {
          "label": "Применяемость в изделиях",
          "schema": {
            "items": {
              "description": "Product/project where this board revision is used.",
              "properties": {
                "product_id": {
                  "format": "uuid",
                  "title": "Product Id",
                  "type": "string"
                },
                "product_decimal_number": {
                  "title": "Product Decimal Number",
                  "type": "string"
                },
                "product_name": {
                  "title": "Product Name",
                  "type": "string"
                },
                "project_id": {
                  "format": "uuid",
                  "title": "Project Id",
                  "type": "string"
                },
                "project_number": {
                  "title": "Project Number",
                  "type": "integer"
                },
                "project_name": {
                  "title": "Project Name",
                  "type": "string"
                }
              },
              "required": [
                "product_id",
                "product_decimal_number",
                "product_name",
                "project_id",
                "project_number",
                "project_name"
              ],
              "title": "BoardProductUsage",
              "type": "object"
            },
            "title": "Used In Products",
            "type": "array"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "created_by_username": {
          "label": "Создал пользователь",
          "schema": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Created By Username"
          },
          "classification": "system",
          "readable": false,
          "reason": "Служебное поле истории и атрибуции.",
          "write_reason": "Служебное поле истории и атрибуции."
        }
      },
      "actions": {
        "create": {
          "label": "Создать исполнение платы",
          "description": "Суффикс 01–99 выделяет картотека.",
          "target": "board",
          "result": "board_execution",
          "available": true,
          "mode": "create",
          "inputs": {
            "description": {
              "label": "Описание",
              "schema": {
                "maxLength": 2000,
                "minLength": 1,
                "title": "Description",
                "type": "string"
              },
              "required": true
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "description": {
                "maxLength": 2000,
                "minLength": 1,
                "title": "Description",
                "type": "string"
              }
            },
            "additionalProperties": false,
            "required": [
              "description"
            ]
          },
          "required": [
            "description"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        },
        "update": {
          "label": "Изменить исполнение платы",
          "description": "Номер можно изменить на свободный. Нулевое исполнение редактируется через плату.",
          "target": "board_execution",
          "result": "board_execution",
          "available": true,
          "mode": "update",
          "inputs": {
            "execution_number": {
              "label": "Номер исполнения",
              "schema": {
                "title": "Execution Number",
                "maximum": 99,
                "minimum": 1,
                "type": "integer"
              },
              "required": false
            },
            "description": {
              "label": "Описание",
              "schema": {
                "title": "Description",
                "maxLength": 2000,
                "minLength": 1,
                "type": "string"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "execution_number": {
                "title": "Execution Number",
                "maximum": 99,
                "minimum": 1,
                "type": "integer"
              },
              "description": {
                "title": "Description",
                "maxLength": 2000,
                "minLength": 1,
                "type": "string"
              }
            },
            "additionalProperties": false,
            "minProperties": 1
          },
          "required": [],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        }
      }
    },
    "product": {
      "label": "Карточки изделий",
      "fields": {
        "decimal_number": {
          "label": "Децимальный номер изделия",
          "schema": {
            "title": "Decimal Number",
            "type": "string"
          },
          "classification": "business",
          "readable": true
        },
        "name": {
          "label": "Наименование",
          "schema": {
            "title": "Name",
            "type": "string"
          },
          "classification": "business",
          "readable": true
        },
        "created_at": {
          "label": "Создано",
          "schema": {
            "format": "date-time",
            "title": "Created At",
            "type": "string"
          },
          "classification": "system",
          "readable": true,
          "write_reason": "Служебное поле истории и атрибуции."
        },
        "updated_at": {
          "label": "Изменено",
          "schema": {
            "format": "date-time",
            "title": "Updated At",
            "type": "string"
          },
          "classification": "system",
          "readable": true,
          "write_reason": "Служебное поле истории и атрибуции."
        },
        "registry_entry_id": {
          "label": "Связанная запись ЕСКД",
          "schema": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Registry Entry Id"
          },
          "classification": "reference",
          "readable": true,
          "write_reason": "Связь задаётся отдельным действием над составом или владельцем."
        },
        "id": {
          "label": "Идентификатор",
          "schema": {
            "format": "uuid",
            "title": "Id",
            "type": "string"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        },
        "project_id": {
          "label": "Проект",
          "schema": {
            "format": "uuid",
            "title": "Project Id",
            "type": "string"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        }
      },
      "actions": {
        "create": {
          "label": "Создать карточку изделия",
          "description": "Явный децимальный номер должен быть доступен. Связанная запись создаётся по правилам изделия.",
          "target": "project",
          "result": "product",
          "available": true,
          "mode": "create",
          "inputs": {
            "decimal_number": {
              "label": "Децимальный номер изделия",
              "schema": {
                "maxLength": 100,
                "minLength": 1,
                "title": "Decimal Number",
                "type": "string"
              },
              "required": true
            },
            "name": {
              "label": "Наименование",
              "schema": {
                "maxLength": 200,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              },
              "required": true
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "decimal_number": {
                "maxLength": 100,
                "minLength": 1,
                "title": "Decimal Number",
                "type": "string"
              },
              "name": {
                "maxLength": 200,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              }
            },
            "additionalProperties": false,
            "required": [
              "decimal_number",
              "name"
            ]
          },
          "required": [
            "decimal_number",
            "name"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        },
        "update": {
          "label": "Изменить карточку изделия",
          "description": "Проверяет уникальность и обновляет данные связанной записи ЕСКД.",
          "target": "product",
          "result": "product",
          "available": true,
          "mode": "update",
          "inputs": {
            "decimal_number": {
              "label": "Децимальный номер изделия",
              "schema": {
                "title": "Decimal Number",
                "maxLength": 100,
                "minLength": 1,
                "type": "string"
              },
              "required": false
            },
            "name": {
              "label": "Наименование",
              "schema": {
                "title": "Name",
                "maxLength": 200,
                "minLength": 1,
                "type": "string"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "decimal_number": {
                "title": "Decimal Number",
                "maxLength": 100,
                "minLength": 1,
                "type": "string"
              },
              "name": {
                "title": "Name",
                "maxLength": 200,
                "minLength": 1,
                "type": "string"
              }
            },
            "additionalProperties": false,
            "minProperties": 1
          },
          "required": [],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        },
        "add_assembly": {
          "label": "Включить сборку в изделие",
          "description": "Для изделия ЕСКД. Если состав добавляет отсутствующие связи плат, требуются права на плату и количество в product_board.add.",
          "target": "product",
          "result": "product",
          "available": true,
          "mode": "action",
          "inputs": {
            "assembly_id": {
              "label": "Связанная сборка",
              "schema": {
                "format": "uuid",
                "title": "Assembly Id",
                "type": "string"
              },
              "required": true
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "assembly_id": {
                "format": "uuid",
                "title": "Assembly Id",
                "type": "string"
              }
            },
            "additionalProperties": false,
            "required": [
              "assembly_id"
            ]
          },
          "required": [
            "assembly_id"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [
            {
              "when": {
                "side_effect": "add_product_board"
              },
              "required_action_grants": {
                "product_board.add": [
                  "board_id",
                  "quantity"
                ]
              }
            }
          ],
          "allow_empty_grant": false
        }
      }
    },
    "product_board": {
      "label": "Позиции плат в изделии",
      "fields": {
        "quantity": {
          "label": "Количество",
          "schema": {
            "title": "Quantity",
            "type": "integer"
          },
          "classification": "business",
          "readable": true
        },
        "created_at": {
          "label": "Создано",
          "schema": {
            "format": "date-time",
            "title": "Created At",
            "type": "string"
          },
          "classification": "system",
          "readable": true,
          "write_reason": "Служебное поле истории и атрибуции."
        },
        "product_id": {
          "label": "Изделие",
          "schema": {
            "type": "string",
            "format": "uuid"
          },
          "classification": "reference",
          "readable": true,
          "write_reason": "Изделие выбирается целью product_board.add или product_board.remove."
        },
        "board_id": {
          "label": "Ревизия платы",
          "schema": {
            "format": "uuid",
            "title": "Board Id",
            "type": "string"
          },
          "classification": "reference",
          "readable": true
        },
        "execution_id": {
          "label": "Исполнение",
          "schema": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Execution Id"
          },
          "classification": "reference",
          "readable": true
        },
        "id": {
          "label": "Идентификатор",
          "schema": {
            "format": "uuid",
            "title": "Id",
            "type": "string"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        },
        "project_id": {
          "label": "Проект",
          "schema": {
            "format": "uuid",
            "title": "Project Id",
            "type": "string"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        },
        "assembly_id": {
          "label": "Связанная сборка",
          "schema": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Assembly Id"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        },
        "assembly_ids": {
          "label": "Связанные сборки",
          "schema": {
            "items": {
              "format": "uuid",
              "type": "string"
            },
            "title": "Assembly Ids",
            "type": "array"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        },
        "project_number": {
          "label": "Номер связанного проекта",
          "schema": {
            "title": "Project Number",
            "type": "integer"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "project_name": {
          "label": "Название связанного проекта",
          "schema": {
            "title": "Project Name",
            "type": "string"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "board_number": {
          "label": "Номер платы",
          "schema": {
            "title": "Board Number",
            "type": "integer"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "name": {
          "label": "Наименование",
          "schema": {
            "title": "Name",
            "type": "string"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "revision": {
          "label": "Номер ревизии в картотеке",
          "schema": {
            "title": "Revision",
            "type": "integer"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "assembly_designation": {
          "label": "Обозначение сборки",
          "schema": {
            "title": "Assembly Designation",
            "type": "string"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "pcb_designation": {
          "label": "Обозначение текстолита",
          "schema": {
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
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "altium_project_name": {
          "label": "Проект Altium",
          "schema": {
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
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "execution_number": {
          "label": "Номер исполнения",
          "schema": {
            "anyOf": [
              {
                "type": "integer"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Execution Number"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "execution_designation": {
          "label": "Обозначение связанного исполнения",
          "schema": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Execution Designation"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "execution_description": {
          "label": "Описание связанного исполнения",
          "schema": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Execution Description"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        }
      },
      "actions": {
        "add": {
          "label": "Добавить плату в изделие",
          "description": "Исполнение должно принадлежать указанной ревизии. Без исполнения используется начальное.",
          "target": "product",
          "result": "product_board",
          "available": true,
          "mode": "create",
          "inputs": {
            "board_id": {
              "label": "Ревизия платы",
              "schema": {
                "format": "uuid",
                "title": "Board Id",
                "type": "string"
              },
              "required": true
            },
            "execution_id": {
              "label": "Исполнение",
              "schema": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Execution Id"
              },
              "required": false
            },
            "quantity": {
              "label": "Количество",
              "schema": {
                "default": 1,
                "maximum": 999999,
                "minimum": 1,
                "title": "Quantity",
                "type": "integer"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "board_id": {
                "format": "uuid",
                "title": "Board Id",
                "type": "string"
              },
              "execution_id": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Execution Id"
              },
              "quantity": {
                "default": 1,
                "maximum": 999999,
                "minimum": 1,
                "title": "Quantity",
                "type": "integer"
              }
            },
            "additionalProperties": false,
            "required": [
              "board_id"
            ]
          },
          "required": [
            "board_id"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        },
        "set_quantity": {
          "label": "Изменить количество в позиции",
          "description": "Цель — существующая позиция с конкретной платой и исполнением.",
          "target": "product_board",
          "result": "product_board",
          "available": true,
          "mode": "update",
          "inputs": {
            "quantity": {
              "label": "Количество",
              "schema": {
                "maximum": 999999,
                "minimum": 1,
                "title": "Quantity",
                "type": "integer"
              },
              "required": true
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "quantity": {
                "maximum": 999999,
                "minimum": 1,
                "title": "Quantity",
                "type": "integer"
              }
            },
            "additionalProperties": false,
            "required": [
              "quantity"
            ]
          },
          "required": [
            "quantity"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        },
        "remove": {
          "label": "Убрать плату из изделия",
          "description": "Удаляет связь с конкретной ревизией и исполнением. Без исполнения используется начальное. Плата и изделие сохраняются.",
          "target": "product",
          "result": "product",
          "available": true,
          "mode": "action",
          "inputs": {
            "board_id": {
              "label": "Ревизия платы",
              "schema": {
                "format": "uuid",
                "title": "Board Id",
                "type": "string"
              },
              "required": true
            },
            "execution_id": {
              "label": "Исполнение",
              "schema": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Execution Id"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "board_id": {
                "format": "uuid",
                "title": "Board Id",
                "type": "string"
              },
              "execution_id": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Execution Id"
              }
            },
            "additionalProperties": false,
            "required": [
              "board_id"
            ]
          },
          "required": [
            "board_id"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        }
      }
    },
    "eskd_entry": {
      "label": "Реестр ЕСКД: комплексы, изделия, сборки, детали и платы",
      "fields": {
        "entity_type": {
          "label": "Тип объекта ЕСКД",
          "schema": {
            "enum": [
              "complex",
              "product",
              "assembly",
              "detail",
              "board"
            ],
            "title": "Entity Type",
            "type": "string"
          },
          "classification": "business",
          "readable": true
        },
        "numbering": {
          "label": "Тип нумерации",
          "schema": {
            "enum": [
              "eskd",
              "sketch"
            ],
            "title": "Numbering",
            "type": "string"
          },
          "classification": "business",
          "readable": true
        },
        "name": {
          "label": "Наименование",
          "schema": {
            "title": "Name",
            "type": "string"
          },
          "classification": "business",
          "readable": true
        },
        "internal_designation": {
          "label": "Внутреннее обозначение",
          "schema": {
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
          "classification": "business",
          "readable": true
        },
        "sketch_designation": {
          "label": "Эскизный номер",
          "schema": {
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
          "classification": "business",
          "readable": true
        },
        "surname": {
          "label": "Кто выдал номер",
          "schema": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Surname"
          },
          "classification": "business",
          "readable": true
        },
        "comment": {
          "label": "Комментарий",
          "schema": {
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
          "classification": "business",
          "readable": true
        },
        "issued_on": {
          "label": "Дата выдачи",
          "schema": {
            "anyOf": [
              {
                "format": "date",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Issued On"
          },
          "classification": "business",
          "readable": true
        },
        "board_number": {
          "label": "Номер платы",
          "schema": {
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
          "classification": "computed",
          "readable": true,
          "write_reason": "Номер связанной платы задаётся через board.renumber_family.board_number."
        },
        "created_at": {
          "label": "Создано",
          "schema": {
            "format": "date-time",
            "title": "Created At",
            "type": "string"
          },
          "classification": "system",
          "readable": true,
          "write_reason": "Служебное поле истории и атрибуции."
        },
        "updated_at": {
          "label": "Изменено",
          "schema": {
            "format": "date-time",
            "title": "Updated At",
            "type": "string"
          },
          "classification": "system",
          "readable": true,
          "write_reason": "Служебное поле истории и атрибуции."
        },
        "parent_id": {
          "label": "Входит в состав",
          "schema": {
            "anyOf": [
              {
                "type": "string",
                "format": "uuid"
              },
              {
                "type": "null"
              }
            ]
          },
          "classification": "reference",
          "readable": true
        },
        "product_id": {
          "label": "Изделие",
          "schema": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Product Id"
          },
          "classification": "reference",
          "readable": true,
          "write_reason": "Связь задаётся отдельным действием над составом или владельцем."
        },
        "board_id": {
          "label": "Ревизия платы",
          "schema": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Board Id"
          },
          "classification": "reference",
          "readable": true,
          "write_reason": "Связь задаётся отдельным действием над составом или владельцем."
        },
        "id": {
          "label": "Идентификатор",
          "schema": {
            "format": "uuid",
            "title": "Id",
            "type": "string"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        },
        "project_id": {
          "label": "Проект",
          "schema": {
            "format": "uuid",
            "title": "Project Id",
            "type": "string"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        },
        "project_number": {
          "label": "Номер связанного проекта",
          "schema": {
            "title": "Project Number",
            "type": "integer"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "project_name": {
          "label": "Название связанного проекта",
          "schema": {
            "title": "Project Name",
            "type": "string"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "parent": {
          "label": "Родительская запись",
          "schema": {
            "anyOf": [
              {
                "properties": {
                  "id": {
                    "format": "uuid",
                    "title": "Id",
                    "type": "string"
                  },
                  "entity_type": {
                    "enum": [
                      "complex",
                      "product",
                      "assembly",
                      "detail",
                      "board"
                    ],
                    "title": "Entity Type",
                    "type": "string"
                  },
                  "name": {
                    "title": "Name",
                    "type": "string"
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
                "required": [
                  "id",
                  "entity_type",
                  "name",
                  "designation"
                ],
                "title": "EskdParentResponse",
                "type": "object"
              },
              {
                "type": "null"
              }
            ]
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "executions": {
          "label": "Исполнения",
          "schema": {
            "items": {
              "anyOf": [
                {
                  "properties": {
                    "execution_number": {
                      "maximum": 99,
                      "minimum": 0,
                      "title": "Execution Number",
                      "type": "integer"
                    },
                    "name": {
                      "maxLength": 255,
                      "minLength": 1,
                      "title": "Name",
                      "type": "string"
                    },
                    "issued_on": {
                      "anyOf": [
                        {
                          "format": "date",
                          "type": "string"
                        },
                        {
                          "type": "null"
                        }
                      ],
                      "default": null,
                      "title": "Issued On"
                    },
                    "id": {
                      "format": "uuid",
                      "title": "Id",
                      "type": "string"
                    },
                    "entry_id": {
                      "format": "uuid",
                      "title": "Entry Id",
                      "type": "string"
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
                    "comment": {
                      "anyOf": [
                        {
                          "maxLength": 2000,
                          "type": "string"
                        },
                        {
                          "type": "null"
                        }
                      ],
                      "default": null,
                      "title": "Comment"
                    }
                  },
                  "required": [
                    "execution_number",
                    "name",
                    "id",
                    "entry_id",
                    "designation"
                  ],
                  "title": "EskdEntryExecutionResponse",
                  "type": "object"
                },
                {
                  "properties": {
                    "execution_number": {
                      "maximum": 99,
                      "minimum": 0,
                      "title": "Execution Number",
                      "type": "integer"
                    },
                    "name": {
                      "maxLength": 255,
                      "minLength": 1,
                      "title": "Name",
                      "type": "string"
                    },
                    "issued_on": {
                      "anyOf": [
                        {
                          "format": "date",
                          "type": "string"
                        },
                        {
                          "type": "null"
                        }
                      ],
                      "default": null,
                      "title": "Issued On"
                    }
                  },
                  "required": [
                    "execution_number",
                    "name"
                  ],
                  "title": "EskdEntryExecutionData",
                  "type": "object"
                }
              ]
            },
            "title": "Executions",
            "type": "array"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "designations": {
          "label": "Набор обозначений",
          "schema": {
            "items": {
              "properties": {
                "kind": {
                  "enum": [
                    "main",
                    "assembly",
                    "pcb"
                  ],
                  "title": "Kind",
                  "type": "string"
                },
                "code": {
                  "title": "Code",
                  "type": "string"
                },
                "serial_number": {
                  "title": "Serial Number",
                  "type": "integer"
                },
                "designation": {
                  "title": "Designation",
                  "type": "string"
                }
              },
              "required": [
                "kind",
                "code",
                "serial_number",
                "designation"
              ],
              "title": "EskdDesignationResponse",
              "type": "object"
            },
            "title": "Designations",
            "type": "array"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Набор обозначений меняется через eskd_entry.assign_designations.designations."
        },
        "class_codes": {
          "label": "Коды классов ЕСКД",
          "schema": {
            "items": {
              "type": "string"
            },
            "title": "Class Codes",
            "type": "array"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "created_by_username": {
          "label": "Создал пользователь",
          "schema": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Created By Username"
          },
          "classification": "system",
          "readable": false,
          "reason": "Служебное поле истории и атрибуции.",
          "write_reason": "Служебное поле истории и атрибуции."
        }
      },
      "actions": {
        "create": {
          "label": "Создать запись ЕСКД",
          "description": "Картотека выделяет порядковый номер. Эскизный режим доступен изделиям и сборкам. Текстолит назначается после создания платы.",
          "target": "project",
          "result": "eskd_entry",
          "available": true,
          "mode": "create",
          "inputs": {
            "entity_type": {
              "label": "Тип объекта ЕСКД",
              "schema": {
                "enum": [
                  "complex",
                  "product",
                  "assembly",
                  "detail",
                  "board"
                ],
                "title": "Entity Type",
                "type": "string"
              },
              "required": true
            },
            "numbering": {
              "label": "Тип нумерации",
              "schema": {
                "default": "eskd",
                "enum": [
                  "eskd",
                  "sketch"
                ],
                "title": "Numbering",
                "type": "string"
              },
              "required": false
            },
            "name": {
              "label": "Наименование",
              "schema": {
                "maxLength": 255,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              },
              "required": true
            },
            "internal_designation": {
              "label": "Внутреннее обозначение",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Internal Designation"
              },
              "required": false
            },
            "surname": {
              "label": "Кто выдал номер",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Surname"
              },
              "required": false
            },
            "code": {
              "label": "Код ЕСКД",
              "schema": {
                "anyOf": [
                  {
                    "pattern": "^\\d{6}$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Code"
              },
              "required": false
            },
            "assembly_code": {
              "label": "Код ЕСКД сборки платы",
              "schema": {
                "anyOf": [
                  {
                    "pattern": "^\\d{6}$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Assembly Code"
              },
              "required": false
            },
            "sketch_designation": {
              "label": "Эскизный номер",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Sketch Designation"
              },
              "required": false
            },
            "parent_id": {
              "label": "Входит в состав",
              "schema": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Parent Id"
              },
              "required": false
            },
            "comment": {
              "label": "Комментарий",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 2000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Comment"
              },
              "required": false
            },
            "release_revision": {
              "label": "Ревизия выпуска (rev:)",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 20,
                    "pattern": "^\\d+(?:\\.\\d+)*$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Release Revision"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "entity_type": {
                "enum": [
                  "complex",
                  "product",
                  "assembly",
                  "detail",
                  "board"
                ],
                "title": "Entity Type",
                "type": "string"
              },
              "numbering": {
                "default": "eskd",
                "enum": [
                  "eskd",
                  "sketch"
                ],
                "title": "Numbering",
                "type": "string"
              },
              "name": {
                "maxLength": 255,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              },
              "internal_designation": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Internal Designation"
              },
              "surname": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Surname"
              },
              "code": {
                "anyOf": [
                  {
                    "pattern": "^\\d{6}$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Code"
              },
              "assembly_code": {
                "anyOf": [
                  {
                    "pattern": "^\\d{6}$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Assembly Code"
              },
              "sketch_designation": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Sketch Designation"
              },
              "parent_id": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Parent Id"
              },
              "comment": {
                "anyOf": [
                  {
                    "maxLength": 2000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Comment"
              },
              "release_revision": {
                "anyOf": [
                  {
                    "maxLength": 20,
                    "pattern": "^\\d+(?:\\.\\d+)*$",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Release Revision"
              }
            },
            "additionalProperties": false,
            "required": [
              "entity_type",
              "name"
            ]
          },
          "required": [
            "entity_type",
            "name"
          ],
          "required_any": [
            [
              "code",
              "assembly_code",
              "sketch_designation"
            ]
          ],
          "input_options": [],
          "conditions": [
            {
              "when": {
                "entity_type": "board"
              },
              "required": [
                "assembly_code"
              ]
            },
            {
              "when": {
                "side_effect": "add_product_board"
              },
              "required_action_grants": {
                "product_board.add": [
                  "board_id",
                  "quantity"
                ]
              }
            },
            {
              "when": {
                "side_effect": "add_assembly_board"
              },
              "required_action_grants": {
                "assembly_composition.replace": [
                  "items",
                  "items.board_id",
                  "items.quantity"
                ]
              }
            },
            {
              "when": {
                "entity_type": [
                  "product",
                  "assembly"
                ],
                "numbering": "sketch"
              },
              "required": [
                "sketch_designation"
              ]
            },
            {
              "when": {
                "entity_type": [
                  "complex",
                  "product",
                  "assembly",
                  "detail"
                ],
                "numbering": "eskd"
              },
              "required": [
                "code"
              ]
            }
          ],
          "allow_empty_grant": false
        },
        "update": {
          "label": "Изменить сведения записи ЕСКД",
          "description": "Допустимость родителя зависит от вида записи и состояния проекта. Дата выдачи применима к записи ЕСКД. Если указанный родитель создаёт отсутствующую связь платы в изделии, проверяются права на эту связь.",
          "target": "eskd_entry",
          "result": "eskd_entry",
          "available": true,
          "mode": "update",
          "inputs": {
            "name": {
              "label": "Наименование",
              "schema": {
                "maxLength": 255,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              },
              "required": false
            },
            "internal_designation": {
              "label": "Внутреннее обозначение",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Internal Designation"
              },
              "required": false
            },
            "surname": {
              "label": "Кто выдал номер",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Surname"
              },
              "required": false
            },
            "comment": {
              "label": "Комментарий",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 2000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Comment"
              },
              "required": false
            },
            "issued_on": {
              "label": "Дата выдачи",
              "schema": {
                "anyOf": [
                  {
                    "format": "date",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Issued On"
              },
              "required": false
            },
            "parent_id": {
              "label": "Входит в состав",
              "schema": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Parent Id"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "name": {
                "maxLength": 255,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              },
              "internal_designation": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Internal Designation"
              },
              "surname": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Surname"
              },
              "comment": {
                "anyOf": [
                  {
                    "maxLength": 2000,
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
                    "format": "date",
                    "type": "string"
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
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Parent Id"
              }
            },
            "additionalProperties": false,
            "minProperties": 1
          },
          "required": [],
          "required_any": [],
          "input_options": [],
          "conditions": [
            {
              "when": {
                "side_effect": "add_product_board"
              },
              "required_action_grants": {
                "product_board.add": [
                  "board_id",
                  "quantity"
                ]
              }
            }
          ],
          "allow_empty_grant": false
        },
        "assign_designations": {
          "label": "Изменить нумерацию и обозначения",
          "description": "Картотека проверяет типы обозначений, уникальность и занятые номера. Для удаления позиции требуются права на её вид, код и порядковый номер.",
          "target": "eskd_entry",
          "result": "eskd_entry",
          "available": true,
          "mode": "action",
          "inputs": {
            "numbering": {
              "label": "Тип нумерации",
              "schema": {
                "enum": [
                  "eskd",
                  "sketch"
                ],
                "title": "Numbering",
                "type": "string"
              },
              "required": false
            },
            "sketch_designation": {
              "label": "Эскизный номер",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Sketch Designation"
              },
              "required": false
            },
            "designations": {
              "label": "Набор обозначений",
              "schema": {
                "items": {
                  "properties": {
                    "kind": {
                      "enum": [
                        "main",
                        "assembly",
                        "pcb"
                      ],
                      "title": "Kind",
                      "type": "string"
                    },
                    "code": {
                      "pattern": "^\\d{6}$",
                      "title": "Code",
                      "type": "string"
                    },
                    "serial_number": {
                      "maximum": 999,
                      "minimum": 1,
                      "title": "Serial Number",
                      "type": "integer"
                    }
                  },
                  "required": [
                    "kind",
                    "code",
                    "serial_number"
                  ],
                  "title": "EskdDesignationUpdate",
                  "type": "object",
                  "additionalProperties": false
                },
                "maxItems": 3,
                "title": "Designations",
                "type": "array"
              },
              "required": false
            },
            "designations.kind": {
              "label": "Вид обозначения",
              "schema": {
                "enum": [
                  "main",
                  "assembly",
                  "pcb"
                ],
                "title": "Kind",
                "type": "string"
              },
              "required": true
            },
            "designations.code": {
              "label": "Код ЕСКД",
              "schema": {
                "pattern": "^\\d{6}$",
                "title": "Code",
                "type": "string"
              },
              "required": true
            },
            "designations.serial_number": {
              "label": "Порядковый номер ЕСКД",
              "schema": {
                "maximum": 999,
                "minimum": 1,
                "title": "Serial Number",
                "type": "integer"
              },
              "required": true
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "numbering": {
                "enum": [
                  "eskd",
                  "sketch"
                ],
                "title": "Numbering",
                "type": "string"
              },
              "sketch_designation": {
                "anyOf": [
                  {
                    "maxLength": 100,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Sketch Designation"
              },
              "designations": {
                "items": {
                  "properties": {
                    "kind": {
                      "enum": [
                        "main",
                        "assembly",
                        "pcb"
                      ],
                      "title": "Kind",
                      "type": "string"
                    },
                    "code": {
                      "pattern": "^\\d{6}$",
                      "title": "Code",
                      "type": "string"
                    },
                    "serial_number": {
                      "maximum": 999,
                      "minimum": 1,
                      "title": "Serial Number",
                      "type": "integer"
                    }
                  },
                  "required": [
                    "kind",
                    "code",
                    "serial_number"
                  ],
                  "title": "EskdDesignationUpdate",
                  "type": "object",
                  "additionalProperties": false
                },
                "maxItems": 3,
                "title": "Designations",
                "type": "array"
              }
            },
            "additionalProperties": false,
            "minProperties": 1
          },
          "required": [],
          "required_any": [],
          "input_options": [],
          "conditions": [
            {
              "when": {
                "removes_existing_designation": true
              },
              "required_grants": [
                "designations.kind",
                "designations.code",
                "designations.serial_number"
              ]
            }
          ],
          "allow_empty_grant": false
        },
        "move_or_retype": {
          "label": "Перенести запись в другой проект или изменить тип",
          "description": "Требуется доступ к исходному и целевому проектам. Ограничения ЕСКД на родителя, состав и связанные объекты сохраняются.",
          "target": "eskd_entry",
          "result": "eskd_entry",
          "available": true,
          "mode": "action",
          "inputs": {
            "project_id": {
              "label": "Проект",
              "schema": {
                "title": "Project Id",
                "format": "uuid",
                "type": "string"
              },
              "required": false
            },
            "entity_type": {
              "label": "Тип объекта ЕСКД",
              "schema": {
                "title": "Entity Type",
                "enum": [
                  "complex",
                  "product",
                  "assembly",
                  "detail",
                  "board"
                ],
                "type": "string"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "project_id": {
                "title": "Project Id",
                "format": "uuid",
                "type": "string"
              },
              "entity_type": {
                "title": "Entity Type",
                "enum": [
                  "complex",
                  "product",
                  "assembly",
                  "detail",
                  "board"
                ],
                "type": "string"
              }
            },
            "additionalProperties": false,
            "minProperties": 1
          },
          "required": [],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        }
      }
    },
    "designation": {
      "label": "Обозначения ЕСКД",
      "fields": {
        "kind": {
          "label": "Вид обозначения",
          "schema": {
            "title": "Kind",
            "type": "string"
          },
          "classification": "business",
          "readable": true,
          "write_reason": "Вид задаётся при создании строки через eskd_entry.assign_designations.designations.kind. Набор видов контролируется типом записи ЕСКД."
        },
        "code": {
          "label": "Код ЕСКД",
          "schema": {
            "title": "Code",
            "type": "string"
          },
          "classification": "business",
          "readable": true
        },
        "serial_number": {
          "label": "Порядковый номер ЕСКД",
          "schema": {
            "title": "Serial Number",
            "type": "integer"
          },
          "classification": "business",
          "readable": true
        },
        "designation": {
          "label": "Обозначение",
          "schema": {
            "title": "Designation",
            "type": "string"
          },
          "classification": "computed",
          "readable": true,
          "write_reason": "Формируется из кода и порядкового номера, доступных через designation.update."
        },
        "entry_id": {
          "label": "Запись ЕСКД",
          "schema": {
            "format": "uuid",
            "title": "Entry Id",
            "type": "string"
          },
          "classification": "reference",
          "readable": true,
          "write_reason": "Связь задаётся отдельным действием над составом или владельцем."
        },
        "id": {
          "label": "Идентификатор",
          "schema": {
            "format": "uuid",
            "title": "Id",
            "type": "string"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        }
      },
      "actions": {
        "update": {
          "label": "Изменить код или порядковый номер",
          "description": "Вид обозначения и связанные записи сохраняются. Картотека проверяет уникальность и обновляет применяемость обозначения.",
          "target": "designation",
          "result": "designation",
          "available": true,
          "mode": "update",
          "inputs": {
            "code": {
              "label": "Код ЕСКД",
              "schema": {
                "title": "Code",
                "pattern": "^\\d{6}$",
                "type": "string"
              },
              "required": false
            },
            "serial_number": {
              "label": "Порядковый номер ЕСКД",
              "schema": {
                "title": "Serial Number",
                "maximum": 999,
                "minimum": 1,
                "type": "integer"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "code": {
                "title": "Code",
                "pattern": "^\\d{6}$",
                "type": "string"
              },
              "serial_number": {
                "title": "Serial Number",
                "maximum": 999,
                "minimum": 1,
                "type": "integer"
              }
            },
            "additionalProperties": false,
            "minProperties": 1
          },
          "required": [],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        }
      }
    },
    "eskd_execution": {
      "label": "Исполнения изделий и сборок ЕСКД",
      "fields": {
        "execution_number": {
          "label": "Номер исполнения",
          "schema": {
            "title": "Execution Number",
            "type": "integer"
          },
          "classification": "business",
          "readable": true
        },
        "name": {
          "label": "Наименование",
          "schema": {
            "title": "Name",
            "type": "string"
          },
          "classification": "business",
          "readable": true
        },
        "comment": {
          "label": "Комментарий",
          "schema": {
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
          "classification": "business",
          "readable": true
        },
        "issued_on": {
          "label": "Дата выдачи",
          "schema": {
            "anyOf": [
              {
                "format": "date",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Issued On"
          },
          "classification": "business",
          "readable": true
        },
        "designation": {
          "label": "Обозначение",
          "schema": {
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
          "classification": "computed",
          "readable": true,
          "write_reason": "Формируется из обозначения родительской записи ЕСКД и номера исполнения."
        },
        "entry_id": {
          "label": "Запись ЕСКД",
          "schema": {
            "format": "uuid",
            "title": "Entry Id",
            "type": "string"
          },
          "classification": "reference",
          "readable": true,
          "write_reason": "Связь задаётся отдельным действием над составом или владельцем."
        },
        "id": {
          "label": "Идентификатор",
          "schema": {
            "format": "uuid",
            "title": "Id",
            "type": "string"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        }
      },
      "actions": {
        "create": {
          "label": "Создать исполнение ЕСКД",
          "description": "Для изделия имя задаёт клиент. Имя сборки выводится из родительской записи.",
          "target": "eskd_entry",
          "result": "eskd_execution",
          "available": true,
          "mode": "create",
          "inputs": {
            "execution_number": {
              "label": "Номер исполнения",
              "schema": {
                "maximum": 99,
                "minimum": 1,
                "title": "Execution Number",
                "type": "integer"
              },
              "required": true
            },
            "name": {
              "label": "Наименование",
              "schema": {
                "maxLength": 255,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              },
              "required": false
            },
            "comment": {
              "label": "Комментарий",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 2000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Comment"
              },
              "required": false
            },
            "issued_on": {
              "label": "Дата выдачи",
              "schema": {
                "anyOf": [
                  {
                    "format": "date",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Issued On"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "execution_number": {
                "maximum": 99,
                "minimum": 1,
                "title": "Execution Number",
                "type": "integer"
              },
              "name": {
                "maxLength": 255,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              },
              "comment": {
                "anyOf": [
                  {
                    "maxLength": 2000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Comment"
              },
              "issued_on": {
                "anyOf": [
                  {
                    "format": "date",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Issued On"
              }
            },
            "additionalProperties": false,
            "required": [
              "execution_number"
            ]
          },
          "required": [
            "execution_number"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [
            {
              "when": {
                "target_entity_type": "product"
              },
              "required": [
                "name"
              ],
              "excluded": [
                "comment"
              ]
            },
            {
              "when": {
                "target_entity_type": "assembly"
              },
              "excluded": [
                "name"
              ]
            }
          ],
          "allow_empty_grant": false
        },
        "update": {
          "label": "Изменить исполнение ЕСКД",
          "description": "Для изделия доступны имя и дата выпуска, для сборки — комментарий и дата выпуска. Суффикс должен быть свободен.",
          "target": "eskd_execution",
          "result": "eskd_execution",
          "available": true,
          "mode": "update",
          "inputs": {
            "execution_number": {
              "label": "Номер исполнения",
              "schema": {
                "maximum": 99,
                "minimum": 1,
                "title": "Execution Number",
                "type": "integer"
              },
              "required": false
            },
            "name": {
              "label": "Наименование",
              "schema": {
                "maxLength": 255,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              },
              "required": false
            },
            "comment": {
              "label": "Комментарий",
              "schema": {
                "anyOf": [
                  {
                    "maxLength": 2000,
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Comment"
              },
              "required": false
            },
            "issued_on": {
              "label": "Дата выдачи",
              "schema": {
                "anyOf": [
                  {
                    "format": "date",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Issued On"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "execution_number": {
                "maximum": 99,
                "minimum": 1,
                "title": "Execution Number",
                "type": "integer"
              },
              "name": {
                "maxLength": 255,
                "minLength": 1,
                "title": "Name",
                "type": "string"
              },
              "comment": {
                "anyOf": [
                  {
                    "maxLength": 2000,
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
                    "format": "date",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "title": "Issued On"
              }
            },
            "additionalProperties": false,
            "minProperties": 1
          },
          "required": [],
          "required_any": [],
          "input_options": [],
          "conditions": [
            {
              "when": {
                "target_entity_type": "product"
              },
              "excluded": [
                "comment"
              ]
            },
            {
              "when": {
                "target_entity_type": "assembly"
              },
              "excluded": [
                "name"
              ]
            }
          ],
          "allow_empty_grant": false
        }
      }
    },
    "assembly_composition": {
      "label": "Позиции состава сборки",
      "fields": {
        "quantity": {
          "label": "Количество",
          "schema": {
            "title": "Quantity",
            "type": "integer"
          },
          "classification": "business",
          "readable": true,
          "write_reason": "Количество задаётся через assembly_composition.replace.items.quantity."
        },
        "component_type": {
          "label": "Тип компонента",
          "schema": {
            "default": "board",
            "enum": [
              "board",
              "assembly"
            ],
            "title": "Component Type",
            "type": "string"
          },
          "classification": "computed",
          "readable": true,
          "write_reason": "Определяется выбором board_id или nested_assembly_id в позиции состава."
        },
        "position": {
          "label": "Порядок позиции",
          "schema": {
            "type": "integer",
            "minimum": 0
          },
          "classification": "computed",
          "readable": true,
          "write_reason": "Порядок определяется последовательностью элементов assembly_composition.replace.items."
        },
        "assembly_id": {
          "label": "Связанная сборка",
          "schema": {
            "type": "string",
            "format": "uuid"
          },
          "classification": "reference",
          "readable": true,
          "write_reason": "Сборка выбирается целью assembly_composition.replace."
        },
        "assembly_execution_id": {
          "label": "Исполнение сборки-владельца",
          "schema": {
            "anyOf": [
              {
                "type": "string",
                "format": "uuid"
              },
              {
                "type": "null"
              }
            ]
          },
          "classification": "reference",
          "readable": true,
          "write_reason": "Исполнение сборки выбирается через assembly_composition.replace.execution_id."
        },
        "board_id": {
          "label": "Ревизия платы",
          "schema": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Board Id"
          },
          "classification": "reference",
          "readable": true,
          "write_reason": "Ревизия платы задаётся через assembly_composition.replace.items.board_id."
        },
        "board_execution_id": {
          "label": "Исполнение платы",
          "schema": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Board Execution Id"
          },
          "classification": "reference",
          "readable": true,
          "write_reason": "Исполнение платы задаётся через assembly_composition.replace.items.board_execution_id."
        },
        "nested_assembly_id": {
          "label": "Вложенная сборка",
          "schema": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Nested Assembly Id"
          },
          "classification": "reference",
          "readable": true,
          "write_reason": "Вложенная сборка задаётся через assembly_composition.replace.items.nested_assembly_id."
        },
        "nested_assembly_execution_id": {
          "label": "Исполнение вложенной сборки",
          "schema": {
            "anyOf": [
              {
                "format": "uuid",
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "default": null,
            "title": "Nested Assembly Execution Id"
          },
          "classification": "reference",
          "readable": true,
          "write_reason": "Исполнение вложенной сборки задаётся через assembly_composition.replace.items.nested_assembly_execution_id."
        },
        "id": {
          "label": "Идентификатор",
          "schema": {
            "format": "uuid",
            "title": "Id",
            "type": "string"
          },
          "classification": "protocol",
          "readable": false,
          "reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер.",
          "write_reason": "Непрозрачный идентификатор или ссылка, которой управляет сервер."
        },
        "project_number": {
          "label": "Номер связанного проекта",
          "schema": {
            "title": "Project Number",
            "type": "integer"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "project_name": {
          "label": "Название связанного проекта",
          "schema": {
            "title": "Project Name",
            "type": "string"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "designation": {
          "label": "Обозначение",
          "schema": {
            "title": "Designation",
            "type": "string"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "board_name": {
          "label": "Название связанной платы",
          "schema": {
            "title": "Board Name",
            "type": "string"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        },
        "execution_description": {
          "label": "Описание связанного исполнения",
          "schema": {
            "anyOf": [
              {
                "type": "string"
              },
              {
                "type": "null"
              }
            ],
            "title": "Execution Description"
          },
          "classification": "relationship",
          "readable": false,
          "reason": "Значение принадлежит связанной записи и требует её собственных прав чтения.",
          "write_reason": "Значение принадлежит связанной записи и требует её собственных прав чтения."
        }
      },
      "actions": {
        "replace": {
          "label": "Заменить состав сборки",
          "description": "Пустой список очищает состав. Пропущенные позиции удаляются. В существующей позиции пропуск значения сохраняет его. Для повторяющегося компонента укажите items.id из заменяемого исполнения. Добавление требует разрешения на количество даже при значении по умолчанию. При прежнем порядке тех же позиций сохранённые индексы не меняются. Удаление и изменение порядка или сохранённого индекса требуют разрешений на компонент, количество и указанное исполнение компонента. Недоступная позиция блокирует всю замену. При расхождении позиций со старыми связями плат замена прекращается. Изменение родительской записи ЕСКД и добавление платы в изделие также требуют разрешений на соответствующие действия и поля. Картотека проверяет соответствие исполнений, количество и циклы вложения.",
          "target": "eskd_entry",
          "result": "eskd_entry",
          "available": true,
          "mode": "action",
          "inputs": {
            "execution_id": {
              "label": "Исполнение",
              "schema": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Execution Id"
              },
              "required": false
            },
            "items": {
              "label": "Состав исполнения",
              "schema": {
                "items": {
                  "properties": {
                    "id": {
                      "anyOf": [
                        {
                          "format": "uuid",
                          "type": "string"
                        },
                        {
                          "type": "null"
                        }
                      ],
                      "default": null,
                      "title": "Id"
                    },
                    "board_id": {
                      "anyOf": [
                        {
                          "format": "uuid",
                          "type": "string"
                        },
                        {
                          "type": "null"
                        }
                      ],
                      "default": null,
                      "title": "Board Id"
                    },
                    "board_execution_id": {
                      "anyOf": [
                        {
                          "format": "uuid",
                          "type": "string"
                        },
                        {
                          "type": "null"
                        }
                      ],
                      "default": null,
                      "title": "Board Execution Id"
                    },
                    "nested_assembly_id": {
                      "anyOf": [
                        {
                          "format": "uuid",
                          "type": "string"
                        },
                        {
                          "type": "null"
                        }
                      ],
                      "default": null,
                      "title": "Nested Assembly Id"
                    },
                    "nested_assembly_execution_id": {
                      "anyOf": [
                        {
                          "format": "uuid",
                          "type": "string"
                        },
                        {
                          "type": "null"
                        }
                      ],
                      "default": null,
                      "title": "Nested Assembly Execution Id"
                    },
                    "quantity": {
                      "default": 1,
                      "maximum": 999999,
                      "minimum": 0,
                      "title": "Quantity",
                      "type": "integer"
                    }
                  },
                  "title": "AssemblyCompositionPosition",
                  "type": "object",
                  "additionalProperties": false
                },
                "maxItems": 1000,
                "title": "Items",
                "type": "array"
              },
              "required": true
            },
            "items.id": {
              "label": "Идентификатор существующей позиции",
              "schema": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Id"
              },
              "required": false
            },
            "items.board_id": {
              "label": "Ревизия платы",
              "schema": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Board Id"
              },
              "required": false
            },
            "items.board_execution_id": {
              "label": "Исполнение платы",
              "schema": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Board Execution Id"
              },
              "required": false
            },
            "items.nested_assembly_id": {
              "label": "Вложенная сборка",
              "schema": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Nested Assembly Id"
              },
              "required": false
            },
            "items.nested_assembly_execution_id": {
              "label": "Исполнение вложенной сборки",
              "schema": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Nested Assembly Execution Id"
              },
              "required": false
            },
            "items.quantity": {
              "label": "Количество",
              "schema": {
                "default": 1,
                "maximum": 999999,
                "minimum": 0,
                "title": "Quantity",
                "type": "integer"
              },
              "required": false
            }
          },
          "input_schema": {
            "type": "object",
            "properties": {
              "execution_id": {
                "anyOf": [
                  {
                    "format": "uuid",
                    "type": "string"
                  },
                  {
                    "type": "null"
                  }
                ],
                "default": null,
                "title": "Execution Id"
              },
              "items": {
                "items": {
                  "properties": {
                    "id": {
                      "anyOf": [
                        {
                          "format": "uuid",
                          "type": "string"
                        },
                        {
                          "type": "null"
                        }
                      ],
                      "default": null,
                      "title": "Id"
                    },
                    "board_id": {
                      "anyOf": [
                        {
                          "format": "uuid",
                          "type": "string"
                        },
                        {
                          "type": "null"
                        }
                      ],
                      "default": null,
                      "title": "Board Id"
                    },
                    "board_execution_id": {
                      "anyOf": [
                        {
                          "format": "uuid",
                          "type": "string"
                        },
                        {
                          "type": "null"
                        }
                      ],
                      "default": null,
                      "title": "Board Execution Id"
                    },
                    "nested_assembly_id": {
                      "anyOf": [
                        {
                          "format": "uuid",
                          "type": "string"
                        },
                        {
                          "type": "null"
                        }
                      ],
                      "default": null,
                      "title": "Nested Assembly Id"
                    },
                    "nested_assembly_execution_id": {
                      "anyOf": [
                        {
                          "format": "uuid",
                          "type": "string"
                        },
                        {
                          "type": "null"
                        }
                      ],
                      "default": null,
                      "title": "Nested Assembly Execution Id"
                    },
                    "quantity": {
                      "default": 1,
                      "maximum": 999999,
                      "minimum": 0,
                      "title": "Quantity",
                      "type": "integer"
                    }
                  },
                  "title": "AssemblyCompositionPosition",
                  "type": "object",
                  "additionalProperties": false
                },
                "maxItems": 1000,
                "title": "Items",
                "type": "array"
              }
            },
            "additionalProperties": false,
            "required": [
              "items"
            ]
          },
          "required": [
            "items"
          ],
          "required_any": [],
          "input_options": [],
          "conditions": [
            {
              "when": {
                "execution_id": null
              },
              "minimum": {
                "items.quantity": 1
              }
            },
            {
              "when": {
                "items.id": null
              },
              "exactly_one": [
                "items.board_id",
                "items.nested_assembly_id"
              ]
            },
            {
              "when": {
                "items.id": "existing_position_id"
              },
              "id_scope": "selected_execution",
              "omitted_fields": "preserve"
            },
            {
              "when": {
                "position_effect": "create"
              },
              "required_grants": [
                "items.quantity"
              ]
            },
            {
              "when": {
                "side_effect": "legacy_board_membership_change"
              },
              "required_grants": [
                "items.quantity"
              ]
            },
            {
              "when": {
                "side_effect": "reparent_board_entry"
              },
              "required_action_grants": {
                "eskd_entry.update": [
                  "parent_id"
                ]
              }
            },
            {
              "when": {
                "side_effect": "add_product_board"
              },
              "required_action_grants": {
                "product_board.add": [
                  "board_id",
                  "quantity"
                ]
              }
            }
          ],
          "allow_empty_grant": false
        },
        "add_legacy_board": {
          "label": "Добавить плату через старую связь",
          "description": "Для добавления платы и изменения её количества используется замена состава.",
          "reason": "Для добавления платы и изменения её количества используется замена состава.",
          "target": null,
          "result": null,
          "available": false,
          "mode": "action",
          "inputs": {},
          "input_schema": {
            "type": "object",
            "additionalProperties": false
          },
          "required": [],
          "required_any": [],
          "input_options": [],
          "conditions": [],
          "allow_empty_grant": false
        }
      }
    }
  }
}
~~~

## V1 OpenAPI 3.1 contract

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
