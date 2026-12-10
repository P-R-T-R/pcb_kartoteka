"""Publish the verified PCB Kartoteka 0.10.1 package from a temporary branch."""

import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
from urllib.error import HTTPError
from urllib.parse import quote
from urllib.request import HTTPRedirectHandler, Request, build_opener


REPO = "P-R-T-R/pcb_kartoteka"
OWNER = "P-R-T-R"
WEB = f"https://github.com/{REPO}"
API = f"https://api.github.com/repos/{REPO}"
UPLOAD = f"https://uploads.github.com/repos/{REPO}"
BRANCH = "refs/heads/codex/v0101-distribution"
BASE = "f45c166495e4bb19afc4f50010f87a8c50ce5a77"
COMMIT = "262a410d3c5d662fc158a7b09ca547b8ecee106d"
TREE = "2f48579b9898710260c0018372ceb1c18506287c"
OLD_TAG = "v0.10.0"
NEW_TAG = "v0.10.1"
OLD_TAG_OBJECT = "68ce22a6055873d64f86cafba2ceaaecb9418992"
NEW_TAG_OBJECT = "abbb9666f0290e08f6dc48305d28a3a055b472dc"
OLD_ID = 476722922
TITLE = "PCB Kartoteka v0.10.1"
HERE = Path(__file__).resolve().parent
GUIDE_PATH = "docs/api/PCB_KARTOTEKA_API_AGENT.md"
ZIP = "PCB-Kartoteka-0.10.1-linux-amd64.zip"
OSS = "pcb-kartoteka-0.10.0-oss-corresponding-source.tar.gz"
GUIDE = "PCB_KARTOTEKA_API_AGENT.md"
NOTES_SHA = "bc515e34107702b8a9dd293a0db1b712fa1aabe956023f6dea32a9032b5c404e"
OLD_BODY_SHA = "fca01ca47a62f280d849a112836ef34575fb45e815cb324ef9a5cb600d18eac2"
OLD_ASSETS = {
    "PCB-Kartoteka-0.10.0-linux-amd64.zip": (860548079, 2156688, "6a3736b0f23ac36a4ba573b330f843201977ffc48afe1fcde2d619f61796e3e2"),
    "PCB-Kartoteka-0.10.0-linux-amd64.zip.sha256": (860552221, 103, "e12bfa7e8c7f38963e060d78ea4a7835d944ae0778a36dc76ee6d45b51b1dc28"),
    OSS: (860911367, 337864550, "62367f2d17a64210c8560ad8234631b621bd2cf6c0e304f7ca2548d73ca59934"),
    OSS + ".sha256": (860621065, 119, "1ada4747dd29a9e8d473e29764396c58319825dba838b83043b55f37060f468b"),
}
ASSETS = {
    ZIP: (2169657, "1a63c3743b862137d8a7524034f39f78d39f0314a108fb914dfdccb67531c72c"),
    ZIP + ".sha256": (103, "d7c1fd84cca7470fafb4ac0429bc8d7d2b7aa4438ec85964b02b03b7f71d0492"),
    OSS: OLD_ASSETS[OSS][1:],
    OSS + ".sha256": OLD_ASSETS[OSS + ".sha256"][1:],
    GUIDE: (113552, "fdb855b13efa524349c7856b77da927b78fcdfcd911bd78c06a30aec9dd3c08e"),
}
APPROVAL = ".github/release-v0101/latest.json"
NOTICE = (
    "\n\n### Известная проблема установки\n\n"
    "При запуске пакета v0.10.0 задачи Activity и аудита могут одновременно выполнить `GRANT CONNECT` "
    "в PostgreSQL. В этом случае `audit-role` завершается с кодом 3. "
    f"Для новой установки используйте [исправленный пакет v0.10.1]({WEB}/releases/tag/{NEW_TAG})."
)


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def api(path, method="GET", body=None):
    headers = {
        "Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28",
        "Content-Type": "application/json", "Authorization": "Bearer " + os.environ["GITHUB_TOKEN"],
        "User-Agent": "pcb-kartoteka-release-v0101",
    }
    data = json.dumps(body).encode() if body is not None else None
    try:
        with build_opener(NoRedirect()).open(Request(API + path, data=data, headers=headers, method=method), timeout=30) as reply:
            require('rel="next"' not in reply.headers.get("Link", ""), "Unexpected additional API pages")
            return json.load(reply)
    except HTTPError as error:
        raise RuntimeError(f"GitHub {method} {path} returned {error.code}; inspect remote state before retrying") from None


def git(*args):
    return subprocess.check_output(["git", *args]).decode().strip()


def hash_file(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def check_file(path, expected):
    size, sha = expected
    require(path.stat().st_size == size and hash_file(path) == sha, f"Size or SHA-256 differs for {path.name}")


def check_ref(tag, tag_object, commit):
    ref = api(f"/git/ref/tags/{tag}")
    require(ref["ref"] == f"refs/tags/{tag}" and ref["object"]["sha"] == tag_object
            and ref["object"]["type"] == "tag", f"Unexpected annotated tag ref for {tag}")
    target = api(f"/git/tags/{tag_object}")
    require(target["tag"] == tag and target["sha"] == tag_object
            and target["object"]["type"] == "commit" and target["object"]["sha"] == commit,
            f"Unexpected annotated tag target for {tag}")


def check_repository():
    facts = api("")
    require(facts["full_name"] == REPO and facts["visibility"] == "public" and facts["default_branch"] == "main",
            "Wrong public repository")
    main = api("/git/ref/heads/main")
    require(main["ref"] == "refs/heads/main" and main["object"]["sha"] == COMMIT
            and main["object"]["type"] == "commit", "Public main does not point to the fixed commit")
    commit = api(f"/git/commits/{COMMIT}")
    require(commit["sha"] == COMMIT and commit["tree"]["sha"] == TREE
            and [parent["sha"] for parent in commit["parents"]] == [BASE], "Unexpected public commit lineage")
    check_ref(OLD_TAG, OLD_TAG_OBJECT, BASE)
    check_ref(NEW_TAG, NEW_TAG_OBJECT, COMMIT)


def assets_by_name(release):
    assets = release["assets"]
    by_name = {asset["name"]: asset for asset in assets}
    ids = {asset["id"] for asset in assets if type(asset["id"]) is int and asset["id"] > 0}
    require(len(by_name) == len(ids) == len(assets), "Duplicate or invalid release asset IDs or names")
    return by_name


def check_asset(asset, expected):
    size, sha = expected
    require(asset["state"] == "uploaded" and asset["size"] == size and asset["digest"] == "sha256:" + sha,
            f"Unexpected uploaded asset: {asset['name']}")


def check_old_release():
    old = api(f"/releases/{OLD_ID}")
    require(old["id"] == OLD_ID and old["tag_name"] == OLD_TAG and old["target_commitish"] == BASE
            and old["draft"] is False and old["prerelease"] is False, "Unexpected earlier release")
    assets = assets_by_name(old)
    require(assets.keys() == OLD_ASSETS.keys(), "Earlier release asset set changed")
    for name, (identifier, size, sha) in OLD_ASSETS.items():
        require(assets[name]["id"] == identifier, f"Earlier asset ID changed: {name}")
        check_asset(assets[name], (size, sha))
    body = old["body"].removesuffix(NOTICE)
    require(hashlib.sha256(body.encode()).hexdigest() == OLD_BODY_SHA, "Earlier release notes changed")
    return old


def check_release(release, notes, *, complete):
    require(type(release["id"]) is int and release["id"] > 0 and release["id"] != OLD_ID
            and release["tag_name"] == NEW_TAG and release["target_commitish"] == COMMIT
            and release["name"] == TITLE and release["body"] == notes and release["prerelease"] is False,
            "Unexpected v0.10.1 release metadata")
    assets = assets_by_name(release)
    require(assets.keys() <= ASSETS.keys() and (not complete or assets.keys() == ASSETS.keys()),
            "Unexpected v0.10.1 release assets")
    for name, asset in assets.items():
        require(asset["id"] not in {a[0] for a in OLD_ASSETS.values()}, "Earlier release asset reused by ID")
        check_asset(asset, ASSETS[name])
    return assets


def download(release, asset, path):
    url = f"{WEB}/releases/download/{release['tag_name']}/{quote(asset['name'])}"
    require(asset["browser_download_url"] == url, "Unexpected browser download destination")
    subprocess.run(["curl", "--disable", "--fail", "--silent", "--show-error", "--location", "--proto", "=https",
                    "--proto-redir", "=https", "--max-redirs", "2", "--max-time", "300", "--output", path, url], check=True)


def upload(release, path):
    release_id = release["id"]
    url = f"{UPLOAD}/releases/{release_id}/assets"
    require(release["upload_url"] == url + "{?name,label}", "Unexpected GitHub release upload endpoint")
    headers = f"Authorization: Bearer {os.environ['GITHUB_TOKEN']}\nContent-Type: application/octet-stream\n"
    result = subprocess.run(["curl", "--disable", "--fail", "--silent", "--show-error", "--proto", "=https",
                             "--max-time", "600", "--header", "@-", "--data-binary", f"@{path}",
                             f"{url}?name={quote(path.name)}"], input=headers.encode(), capture_output=True, check=True)
    asset = json.loads(result.stdout)
    require(asset["name"] == path.name and type(asset["id"]) is int and asset["id"] > 0, "Wrong upload response")
    check_asset(asset, ASSETS[path.name])
    return asset["id"]


def read_approval(head):
    path = HERE / "latest.json"
    if not path.exists():
        require(git("rev-parse", "HEAD^") == COMMIT, "Initial stage must be one commit above the public release")
        return None
    require(git("diff", "--name-only", "HEAD^", head) == APPROVAL, "Latest stage can only add the installation attestation")
    approval = json.loads(path.read_bytes())
    require(set(approval) == {"release_id", "zip_sha256", "public_commit", "installation_result",
                              "installation_receipt_sha256", "stage_commit"}
            and type(approval["release_id"]) is int and approval["release_id"] > 0
            and approval["zip_sha256"] == ASSETS[ZIP][1] and approval["public_commit"] == COMMIT
            and approval["installation_result"] == "pass"
            and re.fullmatch(r"[0-9a-f]{64}", approval["installation_receipt_sha256"])
            and approval["stage_commit"] == git("rev-parse", "HEAD^"), "Invalid installation attestation")
    return approval


def stage(old, release, notes, work):
    require(api("/releases/latest")["id"] == OLD_ID, "Earlier release is not Latest")
    files = {ZIP: HERE / ZIP, ZIP + ".sha256": HERE / (ZIP + ".sha256"), GUIDE: Path(GUIDE_PATH)}
    old_assets = assets_by_name(old)
    for name in (OSS, OSS + ".sha256"):
        files[name] = work / name
        download(old, old_assets[name], files[name])
    for name, path in files.items():
        check_file(path, ASSETS[name])
    for name in (ZIP, OSS):
        require(files[name + ".sha256"].read_bytes() == f"{ASSETS[name][1]}  {name}\n".encode(), "Bad checksum sidecar")
    if release is None:
        release = api("/releases", "POST", {
            "tag_name": NEW_TAG, "target_commitish": COMMIT, "name": TITLE, "body": notes,
            "draft": True, "prerelease": False, "make_latest": "false",
        })
        require(release["draft"] is True and not release["assets"], "New draft was not empty")
    current = check_release(release, notes, complete=not release["draft"])
    release_route = f"/releases/{release['id']}"
    ids = {name: asset["id"] for name, asset in current.items()}
    if release["draft"]:
        for name, path in files.items():
            if name not in ids:
                ids[name] = upload(release, path)
        draft = api(release_route)
        require(draft["draft"] is True and draft["id"] == release["id"]
                and {n: a["id"] for n, a in check_release(draft, notes, complete=True).items()} == ids,
                "Draft changed before publication")
        check_repository()
        require(api("/releases/latest")["id"] == OLD_ID, "Latest changed before publication")
        api(release_route, "PATCH", {"draft": False, "make_latest": "false"})
    public = api(release_route)
    assets = check_release(public, notes, complete=True)
    require(public["id"] == release["id"] and public["draft"] is False
            and {n: a["id"] for n, a in assets.items()} == ids, "Published release changed")
    for name, asset in assets.items():
        path = work / ("published-" + name)
        download(public, asset, path)
        check_file(path, ASSETS[name])
    old_after = check_old_release()
    if not old_after["body"].endswith(NOTICE):
        api(f"/releases/{OLD_ID}", "PATCH", {"body": old_after["body"] + NOTICE})
    require(check_old_release()["body"].endswith(NOTICE) and api("/releases/latest")["id"] == OLD_ID,
            "Old release notice or Latest status differs")
    return public


def latest(release, notes, approval):
    require(release and release["id"] == approval["release_id"] and release["draft"] is False,
            "Installation attestation release does not match the published release")
    assets = check_release(release, notes, complete=True)
    require(check_old_release()["body"].endswith(NOTICE), "Earlier release notice is missing")
    latest_id = api("/releases/latest")["id"]
    require(latest_id in {OLD_ID, release["id"]}, "Unrelated release is Latest")
    if latest_id == OLD_ID:
        api(f"/releases/{release['id']}", "PATCH", {"make_latest": "true"})
    public = api("/releases/latest")
    latest_assets = check_release(public, notes, complete=True)
    require(public["id"] == release["id"] and public["draft"] is False
            and {n: a["id"] for n, a in latest_assets.items()} == {n: a["id"] for n, a in assets.items()},
            "Latest promotion changed release assets")
    check_repository()
    check_old_release()
    return public


def main():
    require(os.environ.get("GITHUB_REPOSITORY") == REPO and os.environ.get("GITHUB_REF") == BRANCH
            and os.environ.get("GITHUB_EVENT_NAME") == "push" and os.environ.get("GITHUB_ACTOR") == OWNER
            and os.environ.get("GITHUB_TRIGGERING_ACTOR") == OWNER, "Unapproved release workflow event")
    head = git("rev-parse", "HEAD")
    require(head == os.environ.get("GITHUB_SHA"), "Checkout does not match the triggering commit")
    approval = read_approval(head)
    notes_file = HERE / "release-body.ru.md"
    require(hash_file(notes_file) == NOTES_SHA, "Unexpected v0.10.1 release notes")
    notes = notes_file.read_bytes().decode()
    check_repository()
    old = check_old_release()
    matches = [r for r in api("/releases?per_page=100") if r["tag_name"] == NEW_TAG]
    require(len(matches) <= 1, "Multiple releases target v0.10.1")
    release = matches[0] if matches else None
    if approval:
        public = latest(release, notes, approval)
    else:
        with tempfile.TemporaryDirectory() as work:
            public = stage(old, release, notes, Path(work))
    print(json.dumps({"stage": "latest" if approval else "nonlatest", "releaseId": public["id"],
                      "url": public["html_url"], "publicCommit": COMMIT, "zipSha256": ASSETS[ZIP][1],
                      "assetIds": {name: asset["id"] for name, asset in assets_by_name(public).items()}}, sort_keys=True))


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as error:
        annotation = str(error).replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
        print(f"::error::{annotation}")
        raise SystemExit(1) from None
