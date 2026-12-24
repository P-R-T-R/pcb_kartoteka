"""Python 3.10 or later; standard library only."""
import argparse
import getpass
import http.client
import json
import math
import os
import re
import ssl
import sys
import time
import warnings
from ipaddress import ip_address, ip_network
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, urlsplit
from urllib.request import HTTPRedirectHandler, ProxyHandler, Request, build_opener, getproxies, proxy_bypass
from uuid import UUID

PREFIX = "/api/integration/v1"
GROUP = {"assembly": "assemblies", "complex": "complexes", "product": "products"}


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


class ClientError(RuntimeError):
    """Safe error message for the CLI and calling code."""


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


class Client:
    def __init__(self):
        origin = os.getenv("PCB_KARTOTEKA_BASE_URL", "")
        origin_error = "Use an HTTPS origin, a loopback tunnel or explicitly enabled trusted-LAN HTTP"
        if not re.fullmatch(r"[!-~]+", origin) or "\\" in origin or "?" in origin or "#" in origin:
            raise ClientError(origin_error)
        parts = None
        try:
            parts = urlsplit(origin)
            parts.port  # Validate the port format and range.
        except ValueError:
            parts = None
        if parts is None:
            raise ClientError(origin_error)
        local = parts.hostname in {"localhost", "127.0.0.1", "::1"}
        http = parts.scheme == "http"
        lan = http and os.getenv("PCB_KARTOTEKA_ALLOW_LAN_HTTP") == "1" and is_lan_authority(parts)
        if (not parts.hostname or parts.username is not None or parts.password is not None
                or parts.path not in {"", "/"}
                or not re.fullmatch(r"(?:\[[^\[\]]+\]|[^:\[\]]+)(?::[0-9]+)?", parts.netloc)
                or not (parts.scheme == "https" or (http and (local or lan)))):
            raise ClientError(origin_error)
        self.origin = origin.rstrip("/")
        if http and local and getproxies().get("http") and not proxy_bypass(parts.netloc):
            raise ClientError("The local HTTP tunnel requires an agreed proxy-free local route")
        try:
            self.timeout = float(os.getenv("PCB_KARTOTEKA_TIMEOUT", "15"))
            self.size = int(os.getenv("PCB_KARTOTEKA_PAGE_SIZE", "100"))
            self.retries = int(os.getenv("PCB_KARTOTEKA_RETRIES", "2"))
        except ValueError:
            self.timeout = float("nan")
        if (not math.isfinite(self.timeout) or self.timeout <= 0
                or not 1 <= self.size <= 200 or not 0 <= self.retries <= 5):
            raise ClientError("Check the numeric client settings")
        token = os.getenv("PCB_KARTOTEKA_API_TOKEN")
        if not token and sys.stdin.isatty():
            with warnings.catch_warnings():
                warnings.simplefilter("error", getpass.GetPassWarning)
                try:
                    token = getpass.getpass("API key: ")
                except (EOFError, getpass.GetPassWarning):
                    token = None
            if not token:
                raise ClientError("Supply an API key from a secret store")
        if not token:
            raise ClientError("An API key issued by the installation owner is required")
        if not re.fullmatch(r"[A-Za-z0-9._~+/-]+=*", token):
            raise ClientError("Invalid API key format")
        self._token = token
        self.http = build_opener(ProxyHandler({}), NoRedirect()) if http else build_opener(NoRedirect())

    def get(self, path, **params):
        if not re.fullmatch(r"/[a-zA-Z0-9-]+(?:/[a-zA-Z0-9-]+)*", path):
            raise ClientError("Use a relative path from the API reference")
        url = self.origin + PREFIX + path
        if params:
            url += "?" + urlencode(params)
        for attempt in range(self.retries + 1):
            delay = 2 ** attempt
            failure = None
            try:
                req = Request(url, headers={"Authorization": "Bearer " + self._token,
                                            "Accept": "application/json"})
                with self.http.open(req, timeout=self.timeout) as response:
                    if response.status != 200 or response.headers.get_content_type() != "application/json":
                        raise ClientError("Expected HTTP 200 and application/json")
                    data = json.load(response)
                    if not isinstance(data, dict):
                        raise ClientError("Expected a JSON object")
                    if (path == "/projects" or "api_version" in data) and data.get("api_version") != "v1":
                        raise ClientError("Expected API version v1 in the response")
                    return data
            except HTTPError as exc:
                code = exc.code
                retry_after = exc.headers.get("Retry-After")
                exc.close()
                if code not in {429, 500, 502, 503, 504} or attempt == self.retries:
                    failure = f"Request returned HTTP {code}"
                elif retry_after is not None:
                    if re.fullmatch(r"[0-9]{1,9}", retry_after) and int(retry_after) <= 60:
                        delay = max(delay, int(retry_after))
                    else:
                        failure = f"Defer the retry after HTTP {code}"
                elif code == 429:
                    delay = 60
            except ssl.SSLCertVerificationError:
                failure = "TLS certificate validation failed"
            except (URLError, TimeoutError, ConnectionError, http.client.IncompleteRead) as exc:
                if isinstance(getattr(exc, "reason", None), ssl.SSLCertVerificationError):
                    failure = "TLS certificate validation failed"
                elif attempt == self.retries:
                    failure = "Network request failed"
            except (ValueError, OSError, http.client.HTTPException):
                failure = "Could not send request or read response"
            if failure:
                raise ClientError(failure)
            time.sleep(delay)

    def rows(self, path, **filters):
        if {"limit", "offset"} & filters.keys():
            raise ValueError("The rows method manages pagination")
        offset, initial_total = 0, None
        while offset <= 1_000_000:
            page = self.get(path, limit=self.size, offset=offset, **filters)
            items, total = page["items"], page["total"]
            if (page.get("api_version") != "v1" or page["offset"] != offset
                    or page["limit"] != self.size or not isinstance(items, list)
                    or type(total) is not int or total < 0
                    or len(items) != min(self.size, max(0, total - offset))
                    or (initial_total is not None and initial_total != total)):
                raise RuntimeError("Pages changed or are incomplete; abort the refresh")
            initial_total = total
            yield from items
            offset += len(items)
            if offset >= total:
                return
        raise RuntimeError("Offset range exhausted; partition the query by project")


def tree(client, kind, object_id, execution_id=None):
    """Paths retain separate occurrences. An unknown selection is shown separately as a base preview."""
    if kind not in GROUP or (execution_id and kind != "assembly"):
        raise ValueError("A selected execution requires an assembly")
    object_id = str(UUID(object_id))
    execution_id = str(UUID(execution_id)) if execution_id else None
    branches = []
    visited_edges = 0

    def visit(node_kind, node_id, selected, trail, ancestors, qty, basis):
        nonlocal visited_edges
        identity = (node_kind, node_id, selected)
        if identity in ancestors:
            raise RuntimeError("Cycle detected in the current composition path")
        if len(trail) >= 32:
            raise RuntimeError("Example depth limit reached")
        query = {"execution_id": selected} if selected else {}
        path = f"/{GROUP[node_kind]}/{node_id}/composition"
        for edge in client.rows(path, **query):
            visited_edges += 1
            if visited_edges > 5000:
                raise RuntimeError("Example occurrence limit reached")
            child = edge["component"]
            quantity = edge["quantity"]
            product = qty * quantity if qty is not None and quantity is not None else None
            step = {"parent_view": basis, "relation": edge["relation"],
                    "position_id": edge["position_id"], "position": edge["position"],
                    "parent": edge["parent"], "component": child, "quantity": quantity}
            current = trail + [step]
            branches.append({"path": current, "quantity_along_path": product})
            if child["object_type"] in GROUP:
                selected_child = child["execution_id"] if child["object_type"] == "assembly" else None
                if child["object_type"] != "assembly":
                    child_basis = "object"
                elif selected_child:
                    child_basis = "selected"
                elif child["execution_number"] == 0:
                    child_basis = "base"
                else:
                    child_basis = "base_preview_unspecified"
                visit(child["object_type"], child["id"], selected_child, current,
                      ancestors | {identity}, product, child_basis)

    root_view = "selected" if execution_id else ("base" if kind == "assembly" else "object")
    visit(kind, object_id, execution_id, [], set(), 1, root_view)
    return branches


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("get", "pages"):
        sub = commands.add_parser(name)
        sub.add_argument("path")
        sub.add_argument("params", nargs="*", metavar="name=value")
    branch = commands.add_parser("tree")
    branch.add_argument("kind", choices=GROUP)
    branch.add_argument("id")
    branch.add_argument("--execution")
    args = parser.parse_args()
    client = Client()
    if args.command == "tree":
        value = tree(client, args.kind, args.id, args.execution)
    else:
        params = dict(item.split("=", 1) for item in args.params)
        value = client.get(args.path, **params) if args.command == "get" else list(client.rows(args.path, **params))
    print(json.dumps(value, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    try:
        main()
    except ClientError as exc:
        sys.exit(str(exc))
    except (KeyError, ValueError, RuntimeError, OSError):
        sys.exit("Check command arguments and response format")
