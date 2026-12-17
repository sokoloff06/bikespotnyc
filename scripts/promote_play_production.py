#!/usr/bin/env python3
"""Promote an existing Google Play App Bundle versionCode to production (or specified track)."""

from __future__ import annotations

import base64
import json
import os
import re
import sys
from pathlib import Path
from typing import Any

from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

PLAY_BASE_URL = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications"
PLAY_SCOPE = "https://www.googleapis.com/auth/androidpublisher"


def _load_service_account_info(raw_or_b64: str) -> dict[str, Any]:
    text = raw_or_b64.strip()
    if text.startswith("{"):
        return json.loads(text)
    decoded = base64.b64decode("".join(text.split())).decode("utf-8")
    return json.loads(decoded)


class PlayClient:
    """Thin Google Play Android Publisher v3 client that never logs credentials."""

    def __init__(self, session: AuthorizedSession, package_name: str) -> None:
        self._session = session
        self._base = f"{PLAY_BASE_URL}/{package_name}"

    def request(
        self,
        method: str,
        path: str,
        *,
        json_body: dict[str, Any] | None = None,
        allow_statuses: tuple[int, ...] = (),
    ) -> tuple[int, dict[str, Any]]:
        url = f"{self._base}{path}"
        resp = self._session.request(method, url, json=json_body, timeout=30)
        data: dict[str, Any] = {}
        if resp.text.strip():
            try:
                data = resp.json()
            except ValueError:
                data = {"raw": resp.text}

        if 200 <= resp.status_code < 300 or resp.status_code in allow_statuses:
            return resp.status_code, data

        err = data.get("error", data)
        summary = json.dumps(err, separators=(",", ":"))
        print(f"::error::Google Play API {method} {path} HTTP {resp.status_code}: {summary}")
        sys.exit(1)


def _parse_pubspec_version(repo_root: Path) -> tuple[str | None, int | None]:
    pubspec_path = repo_root / "pubspec.yaml"
    if not pubspec_path.exists():
        return None, None
    for line in pubspec_path.read_text(encoding="utf-8").splitlines():
        match = re.match(r"^version:\s*([^\s+#]+)\+(\d+)", line.strip())
        if match:
            return match.group(1), int(match.group(2))
    return None, None


def main() -> int:
    sa_raw = os.environ.get("DEPLOY_SERVICE_ACCOUNT_JSON", "")
    if not sa_raw.strip():
        print("::error::Missing DEPLOY_SERVICE_ACCOUNT_JSON secret")
        return 1

    repo_root = Path(__file__).resolve().parent.parent
    config = json.loads((repo_root / "distribution" / "play_release.json").read_text(encoding="utf-8"))

    package_name = str(config["packageName"])
    track_override = os.environ.get("PLAY_TRACK", "").strip()
    vc_override = os.environ.get("PLAY_VERSION_CODE", "").strip()
    release_name_override = os.environ.get("PLAY_RELEASE_NAME", "").strip()
    whats_new_override = os.environ.get("PLAY_WHATS_NEW", "").strip()

    cfg_vc = int(config["versionCode"])
    cfg_name = str(config.get("releaseName", "1.2.0"))
    pubspec_name, pubspec_vc = _parse_pubspec_version(repo_root)

    if pubspec_vc is not None and pubspec_vc > cfg_vc:
        print(
            f"::notice::pubspec.yaml version {pubspec_name}+{pubspec_vc} superseded distribution/play_release.json ({cfg_name}+{cfg_vc}); using pubspec.yaml defaults"
        )
        default_vc = pubspec_vc
        default_name = pubspec_name or cfg_name
    else:
        default_vc = cfg_vc
        default_name = cfg_name

    track = track_override or str(config.get("track", "production"))
    target_vc = int(vc_override) if vc_override else default_vc
    release_name = release_name_override or default_name
    status_val = str(config.get("status", "completed"))
    locale = str(config.get("locale", "en-US"))
    whats_new = whats_new_override or (
        (repo_root / str(config["whatsNewFile"])).read_text(encoding="utf-8").strip()
    )
    if len(whats_new) > 500:
        print(f"::error::Google Play release notes exceed 500 characters ({len(whats_new)} chars)")
        return 1

    sa_info = _load_service_account_info(sa_raw)
    creds = service_account.Credentials.from_service_account_info(
        sa_info, scopes=[PLAY_SCOPE]
    )
    session = AuthorizedSession(creds)
    client = PlayClient(session, package_name)

    _, edit_resp = client.request("POST", "/edits", json_body={})
    edit_id = edit_resp["id"]

    chosen_vc = target_vc
    track_status, track_resp = client.request(
        "GET", f"/edits/{edit_id}/tracks/{track}", allow_statuses=(404,)
    )
    if track_status == 200:
        existing_vcs: list[int] = []
        for rel in track_resp.get("releases") or []:
            for vc in rel.get("versionCodes") or []:
                existing_vcs.append(int(vc))
        if existing_vcs:
            max_vc = max(existing_vcs)
            if max_vc > target_vc:
                print(
                    f"::notice::Play {track} already has newer versionCode {max_vc}; updating releaseNotes on versionCode {max_vc}"
                )
                chosen_vc = max_vc

    client.request(
        "PUT",
        f"/edits/{edit_id}/tracks/{track}",
        json_body={
            "track": track,
            "releases": [
                {
                    "name": release_name,
                    "versionCodes": [str(chosen_vc)],
                    "status": status_val,
                    "releaseNotes": [{"language": locale, "text": whats_new}],
                }
            ],
        },
    )
    client.request("POST", f"/edits/{edit_id}:commit")
    print(
        f"::notice::Google Play {track} release committed: versionCode={chosen_vc} ({release_name}) status={status_val}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
