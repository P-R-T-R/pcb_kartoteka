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
