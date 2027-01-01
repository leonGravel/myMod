#!/usr/bin/env python3
"""
Portable NexusMods v3 Upload API & GitHub Releases Helper (CLI & MCP Stdio Server).

Zero external dependencies (Python 3.10+ standard library only).
All credentials are read from environment variables or the current user's home directory
(`~/.config/mymod/credentials.json` or `~/.gemini/antigravity/plugin_data/nexusmods-publisher/credentials.json`)
and are NEVER stored inside the repository.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any

SERVER_NAME = "nexusmods-publisher"
SERVER_VERSION = "1.0.0"
NEXUS_API_BASE = os.environ.get("NEXUSMODS_API_BASE", "https://api.nexusmods.com/v3").rstrip("/")
GITHUB_API_BASE = "https://api.github.com"


def _candidate_cred_paths() -> list[Path]:
    home = Path.home()
    return [
        home / ".gemini" / "antigravity" / "plugin_data" / "nexusmods-publisher" / "credentials.json",
        home / ".config" / "mymod" / "credentials.json",
    ]


def load_stored_credentials() -> tuple[dict[str, str], Path]:
    paths = _candidate_cred_paths()
    for p in paths:
        if p.is_file():
            try:
                data = json.loads(p.read_text(encoding="utf-8"))
                if isinstance(data, dict):
                    return {str(k): str(v) for k, v in data.items() if v}, p
            except Exception:
                pass
    return {}, paths[0]


def save_stored_credentials(updates: dict[str, str]) -> Path:
    cur, target = load_stored_credentials()
    target.parent.mkdir(parents=True, exist_ok=True)
    for k, v in updates.items():
        if v is not None:
            v_clean = v.strip()
            if v_clean:
                cur[k] = v_clean
            elif k in cur:
                del cur[k]
    target.write_text(json.dumps(cur, indent=2), encoding="utf-8")
    try:
        os.chmod(target, 0o600)
    except Exception:
        pass
    return target


def get_nexus_api_key(explicit: str | None = None) -> str:
    stored, _ = load_stored_credentials()
    key = (
        (explicit or "").strip()
        or os.environ.get("NEXUSMODS_API_KEY", "").strip()
        or os.environ.get("NEXUS_API_KEY", "").strip()
        or stored.get("nexusmods_api_key", "").strip()
    )
    if not key:
        raise ValueError(
            "NexusMods API key is not configured. Generate a Personal API Key at "
            "https://next.nexusmods.com/settings/api-keys and pass it to `configure_credentials` "
            "or set NEXUSMODS_API_KEY."
        )
    return key


def get_github_token(explicit: str | None = None) -> str:
    stored, _ = load_stored_credentials()
    tok = (
        (explicit or "").strip()
        or os.environ.get("GITHUB_TOKEN", "").strip()
        or os.environ.get("GH_TOKEN", "").strip()
        or stored.get("github_token", "").strip()
    )
    if not tok:
        raise ValueError(
            "GitHub token is not configured. Create a PAT with `Contents: Read and write` at "
            "https://github.com/settings/tokens and pass it to `configure_credentials` or set GITHUB_TOKEN."
        )
    return tok


def _http_request(
    url: str,
    method: str = "GET",
    headers: dict[str, str] | None = None,
    body: bytes | None = None,
    timeout: float = 60.0,
) -> tuple[int, dict[str, str], bytes]:
    req_headers = {"User-Agent": f"{SERVER_NAME}/{SERVER_VERSION}"}
    if headers:
        req_headers.update(headers)
    req = urllib.request.Request(url, data=body, headers=req_headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.getcode(), {k.lower(): v for k, v in resp.headers.items()}, resp.read()
    except urllib.error.HTTPError as e:
        err_body = e.read().decode("utf-8", errors="replace")
        raise RuntimeError(f"HTTP {e.code} on {method} {url}: {err_body}") from e
    except urllib.error.URLError as e:
        raise RuntimeError(f"Network error on {method} {url}: {e}") from e


def nexus_json(
    path: str,
    method: str = "GET",
    payload: dict[str, Any] | None = None,
    api_key: str | None = None,
    timeout: float = 60.0,
) -> dict[str, Any]:
    key = get_nexus_api_key(api_key)
    headers = {"apikey": key, "Accept": "application/json"}
    raw_body: bytes | None = None
    if payload is not None:
        headers["Content-Type"] = "application/json"
        raw_body = json.dumps(payload).encode("utf-8")
    _, _, raw = _http_request(f"{NEXUS_API_BASE}{path}", method=method, headers=headers, body=raw_body, timeout=timeout)
    return json.loads(raw.decode("utf-8")) if raw else {}


def github_json(
    url_or_path: str,
    method: str = "GET",
    payload: dict[str, Any] | None = None,
    token: str | None = None,
    extra_headers: dict[str, str] | None = None,
    raw_body: bytes | None = None,
    timeout: float = 120.0,
) -> Any:
    tok = get_github_token(token)
    url = url_or_path if url_or_path.startswith("http") else f"{GITHUB_API_BASE}{url_or_path}"
    headers = {
        "Authorization": f"Bearer {tok}",
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
    }
    if extra_headers:
        headers.update(extra_headers)
    body = raw_body
    if payload is not None:
        headers["Content-Type"] = "application/json"
        body = json.dumps(payload).encode("utf-8")
    _, _, raw = _http_request(url, method=method, headers=headers, body=body, timeout=timeout)
    return json.loads(raw.decode("utf-8")) if raw else {}


def resolve_mod_id(
    mod_id: str | None = None,
    game_domain: str | None = None,
    game_scoped_id: str | int | None = None,
    mod_url: str | None = None,
) -> tuple[str, dict[str, Any]]:
    if mod_url and not (game_domain and game_scoped_id):
        m = re.search(r"nexusmods\.com/(?:games/)?([a-zA-Z0-9_-]+)/mods/(\d+)", mod_url)
        if m:
            game_domain, game_scoped_id = m.group(1), m.group(2)
    if mod_id:
        res = nexus_json(f"/mods/{urllib.parse.quote(str(mod_id))}")
        mod = res.get("data", res)
        return str(mod["id"]), mod
    if game_domain and game_scoped_id is not None:
        gd = urllib.parse.quote(str(game_domain).strip())
        gs = urllib.parse.quote(str(game_scoped_id).strip())
        res = nexus_json(f"/games/{gd}/mods/{gs}")
        mod = res.get("data", res)
        return str(mod["id"]), mod
    raise ValueError("Provide `mod_id`, `mod_url`, or both `game_domain` and `game_scoped_id`.")


def upload_archive_to_nexus_v3(file_path: Path) -> str:
    if not file_path.is_file():
        raise FileNotFoundError(f"Archive file not found: {file_path}")
    size_bytes = file_path.stat().st_size
    if size_bytes <= 0:
        raise ValueError(f"Archive file is empty: {file_path}")

    init_res = nexus_json(
        "/uploads/multipart",
        method="POST",
        payload={"filename": file_path.name, "size_bytes": str(size_bytes)},
    )
    data = init_res["data"]
    upload_id: str = data["id"]
    part_urls: list[str] = data["part_presigned_urls"]
    part_size: int = int(data["part_size_bytes"])
    complete_url: str = data["complete_presigned_url"]

    completed_parts: list[tuple[int, str]] = []
    with file_path.open("rb") as fh:
        for idx, part_url in enumerate(part_urls, start=1):
            chunk = fh.read(part_size)
            _, resp_headers, _ = _http_request(
                part_url,
                method="PUT",
                headers={"Content-Type": "application/octet-stream", "Content-Length": str(len(chunk))},
                body=chunk,
                timeout=300.0,
            )
            etag = resp_headers.get("etag", "").replace('"', "").strip()
            if not etag:
                raise RuntimeError(f"Missing ETag header on part {idx}/{len(part_urls)}")
            completed_parts.append((idx, etag))

    parts_xml = "\n".join(
        f"  <Part>\n    <PartNumber>{pnum}</PartNumber>\n    <ETag>{etag}</ETag>\n  </Part>"
        for pnum, etag in completed_parts
    )
    complete_xml = f"<CompleteMultipartUpload>\n{parts_xml}\n</CompleteMultipartUpload>".encode("utf-8")
    _http_request(complete_url, method="POST", headers={"Content-Type": "application/xml"}, body=complete_xml, timeout=120.0)

    nexus_json(f"/uploads/{urllib.parse.quote(upload_id)}/finalise", method="POST")

    delay = 1.5
    for _ in range(45):
        st_res = nexus_json(f"/uploads/{urllib.parse.quote(upload_id)}", method="GET")
        state = (st_res.get("data") or {}).get("state")
        if state == "available":
            return upload_id
        if state in ("failed", "rejected", "error"):
            raise RuntimeError(f"Upload {upload_id} failed: {st_res}")
        time.sleep(delay)
        delay = min(delay * 1.4, 15.0)
    raise TimeoutError(f"Timed out waiting for NexusMods upload {upload_id} to become available.")


def tool_configure_credentials(args: dict[str, Any]) -> dict[str, Any]:
    updates: dict[str, str] = {}
    if args.get("nexusmods_api_key") is not None:
        updates["nexusmods_api_key"] = str(args["nexusmods_api_key"])
    if args.get("github_token") is not None:
        updates["github_token"] = str(args["github_token"])
    if updates:
        save_stored_credentials(updates)
    stored, active_path = load_stored_credentials()
    return {
        "credentials_stored_in_user_home": True,
        "credentials_filename": active_path.name,
        "nexusmods_api_key_configured": bool(
            os.environ.get("NEXUSMODS_API_KEY") or os.environ.get("NEXUS_API_KEY") or stored.get("nexusmods_api_key")
        ),
        "github_token_configured": bool(
            os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN") or stored.get("github_token")
        ),
    }


def tool_nexus_list_my_mods(args: dict[str, Any]) -> dict[str, Any]:
    params = {"page": str(args.get("page", 1)), "page_size": str(args.get("page_size", 50))}
    if args.get("affiliation"):
        params["affiliation"] = str(args["affiliation"])
    return nexus_json(f"/team-mods?{urllib.parse.urlencode(params)}")


def tool_nexus_get_mod(args: dict[str, Any]) -> dict[str, Any]:
    mod_id, mod = resolve_mod_id(args.get("mod_id"), args.get("game_domain"), args.get("game_scoped_id"), args.get("mod_url"))
    files_res = nexus_json(f"/mods/{urllib.parse.quote(mod_id)}/files")
    return {"mod_id": mod_id, "mod": mod, "files": (files_res.get("data") or {}).get("mod_files", [])}


def tool_nexus_edit_mod(args: dict[str, Any]) -> dict[str, Any]:
    mod_id, _ = resolve_mod_id(args.get("mod_id"), args.get("game_domain"), args.get("game_scoped_id"), args.get("mod_url"))
    payload: dict[str, Any] = {}
    if args.get("summary"):
        payload["summary"] = str(args["summary"]).strip()
    desc = Path(args["description_file"]).read_text(encoding="utf-8") if args.get("description_file") else args.get("description")
    if desc:
        payload["description"] = str(desc)
    if not payload:
        raise ValueError("Provide `summary` and/or `description` (or `description_file`).")
    return nexus_json(f"/mods/{urllib.parse.quote(mod_id)}", method="PATCH", payload=payload)


def tool_nexus_publish_file(args: dict[str, Any]) -> dict[str, Any]:
    file_path = Path(args["file_path"]).expanduser().resolve()
    version = str(args["version"]).strip()
    display_name = re.sub(r"[^a-zA-Z0-9 _'().-]", " ", str(args.get("display_name") or file_path.stem))[:50].strip()
    if not re.match(r"^[a-zA-Z0-9.-]+$", version):
        raise ValueError(f"Invalid version '{version}': must match ^[a-zA-Z0-9.-]+$")

    description = str(args["description"]).strip() if args.get("description") is not None else None
    if description and len(description) > 255:
        raise ValueError(f"File description is {len(description)} chars (max 255).")

    category = str(args.get("category", "main")).lower()
    mod_id, mod = resolve_mod_id(args.get("mod_id"), args.get("game_domain"), args.get("game_scoped_id"), args.get("mod_url"))

    target_file_id = args.get("file_id")
    if not target_file_id and args.get("auto_detect_file_slot", True) and category == "main":
        files_res = nexus_json(f"/mods/{urllib.parse.quote(mod_id)}/files")
        active_files = [f for f in (files_res.get("data") or {}).get("mod_files", []) if f.get("is_active")]
        if len(active_files) == 1:
            target_file_id = str(active_files[0]["id"])

    upload_id = upload_archive_to_nexus_v3(file_path)
    allow_mm = bool(args.get("allow_mod_manager_download", True))
    primary_mm = bool(args.get("primary_mod_manager_download", category == "main")) if category == "main" else False
    show_req = bool(args.get("show_requirements_pop_up", False))
    update_ver = bool(args.get("update_mod_version", category == "main"))

    if target_file_id:
        action_taken = "created_new_version_on_existing_file"
        payload_ver: dict[str, Any] = {
            "upload_id": upload_id,
            "name": display_name,
            "version": version,
            "file_category": category,
            "allow_mod_manager_download": allow_mm,
            "primary_mod_manager_download": primary_mm,
            "show_requirements_pop_up": show_req,
            "update_mod_version": update_ver,
            "archive_existing_file": bool(args.get("archive_existing_file", True)),
        }
        if description:
            payload_ver["description"] = description
        file_res = nexus_json(f"/mod-files/{urllib.parse.quote(str(target_file_id))}/versions", method="POST", payload=payload_ver)
    else:
        action_taken = "created_first_mod_file_slot"
        payload_new: dict[str, Any] = {
            "upload_id": upload_id,
            "mod_id": mod_id,
            "name": display_name,
            "version": version,
            "file_category": category,
            "allow_mod_manager_download": allow_mm,
            "primary_mod_manager_download": primary_mm,
            "show_requirements_pop_up": show_req,
            "update_mod_version": update_ver,
        }
        if description:
            payload_new["description"] = description
        file_res = nexus_json("/mod-files", method="POST", payload=payload_new)

    changelog_res = None
    if args.get("changelog"):
        changelog_res = nexus_json(
            f"/mods/{urllib.parse.quote(mod_id)}/changelogs",
            method="POST",
            payload={"version": version, "changelog": str(args["changelog"])},
        )

    return {
        "action": action_taken,
        "mod_id": mod_id,
        "game_scoped_id": mod.get("game_scoped_id"),
        "upload_id": upload_id,
        "file_result": file_res,
        "changelog_result": changelog_res,
    }


def tool_nexus_add_changelog(args: dict[str, Any]) -> dict[str, Any]:
    mod_id, _ = resolve_mod_id(args.get("mod_id"), args.get("game_domain"), args.get("game_scoped_id"), args.get("mod_url"))
    return nexus_json(
        f"/mods/{urllib.parse.quote(mod_id)}/changelogs",
        method="POST",
        payload={"version": str(args["version"]).strip(), "changelog": str(args["changelog"])},
    )


def tool_github_publish_release(args: dict[str, Any]) -> dict[str, Any]:
    repo = str(args["repo"]).strip()
    tag_name = str(args["tag_name"]).strip()
    title = str(args.get("title") or tag_name).strip()
    notes = Path(args["notes_file"]).read_text(encoding="utf-8") if args.get("notes_file") else str(args.get("notes") or "")
    target_commitish = str(args.get("target_commitish") or "main").strip()
    draft = bool(args.get("draft", False))
    prerelease = bool(args.get("prerelease", False))

    rel = None
    try:
        rel = github_json(f"/repos/{repo}/releases/tags/{urllib.parse.quote(tag_name)}")
    except RuntimeError as e:
        if "HTTP 404" not in str(e):
            raise

    if rel and rel.get("id"):
        rel = github_json(
            f"/repos/{repo}/releases/{rel['id']}",
            method="PATCH",
            payload={"tag_name": tag_name, "name": title, "body": notes, "draft": draft, "prerelease": prerelease},
        )
    else:
        rel = github_json(
            f"/repos/{repo}/releases",
            method="POST",
            payload={
                "tag_name": tag_name,
                "target_commitish": target_commitish,
                "name": title,
                "body": notes,
                "draft": draft,
                "prerelease": prerelease,
            },
        )

    uploaded_assets: list[dict[str, Any]] = []
    for raw_asset in args.get("asset_paths") or []:
        ap = Path(raw_asset).expanduser().resolve()
        for existing in rel.get("assets") or []:
            if existing.get("name") == ap.name:
                github_json(f"/repos/{repo}/releases/assets/{existing['id']}", method="DELETE")
        upload_tmpl = str(rel["upload_url"]).split("{")[0]
        asset_res = github_json(
            f"{upload_tmpl}?name={urllib.parse.quote(ap.name)}",
            method="POST",
            extra_headers={"Content-Type": "application/zip"},
            raw_body=ap.read_bytes(),
            timeout=300.0,
        )
        uploaded_assets.append(
            {"name": asset_res.get("name"), "size": asset_res.get("size"), "browser_download_url": asset_res.get("browser_download_url")}
        )

    return {"release_id": rel.get("id"), "html_url": rel.get("html_url"), "tag_name": rel.get("tag_name"), "assets": uploaded_assets}


TOOL_HANDLERS = {
    "configure_credentials": tool_configure_credentials,
    "nexus_list_my_mods": tool_nexus_list_my_mods,
    "nexus_get_mod": tool_nexus_get_mod,
    "nexus_edit_mod": tool_nexus_edit_mod,
    "nexus_publish_file": tool_nexus_publish_file,
    "nexus_add_changelog": tool_nexus_add_changelog,
    "github_publish_release": tool_github_publish_release,
}


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Portable NexusMods v3 & GitHub Release Publisher CLI")
    parser.add_argument("--cli", required=True, choices=list(TOOL_HANDLERS.keys()), help="Tool to invoke")
    parser.add_argument("--args", default="{}", help="JSON object of arguments")
    parser.add_argument("--args-file", help="Path to UTF-8 JSON file containing arguments")
    parsed = parser.parse_args(argv)

    targs = json.loads(Path(parsed.args_file).read_text(encoding="utf-8")) if parsed.args_file else json.loads(parsed.args)
    out = TOOL_HANDLERS[parsed.cli](targs)
    print(json.dumps(out, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
