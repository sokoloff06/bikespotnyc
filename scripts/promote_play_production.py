#!/usr/bin/env python3
"""Promote an existing Google Play App Bundle and sync Play listing & screenshots."""

from __future__ import annotations

import base64
import hashlib
import json
import os
import re
import struct
import sys
from pathlib import Path
from typing import TYPE_CHECKING, Any

if TYPE_CHECKING:
    from google.auth.transport.requests import AuthorizedSession
else:
    AuthorizedSession = Any

try:
    from google.auth.transport.requests import AuthorizedSession as _AuthorizedSession
    from google.oauth2 import service_account as _service_account
except ImportError:  # pragma: no cover - optional for offline unit tests
    _AuthorizedSession = None
    _service_account = None

PLAY_BASE_URL = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications"
PLAY_UPLOAD_BASE_URL = (
    "https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications"
)
PLAY_SCOPE = "https://www.googleapis.com/auth/androidpublisher"
MAX_PLAY_IMAGE_BYTES = 8 * 1024 * 1024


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
        self._upload_base = f"{PLAY_UPLOAD_BASE_URL}/{package_name}"

    def request(
        self,
        method: str,
        path: str,
        *,
        json_body: dict[str, Any] | None = None,
        data: bytes | None = None,
        headers: dict[str, str] | None = None,
        params: dict[str, Any] | None = None,
        upload: bool = False,
        allow_statuses: tuple[int, ...] = (),
    ) -> tuple[int, dict[str, Any]]:
        base = self._upload_base if upload else self._base
        url = f"{base}{path}"
        resp = self._session.request(
            method,
            url,
            json=json_body,
            data=data,
            headers=headers,
            params=params,
            timeout=60,
        )
        parsed: dict[str, Any] = {}
        if resp.text.strip():
            try:
                parsed = resp.json()
            except ValueError:
                parsed = {"raw": resp.text}

        if 200 <= resp.status_code < 300 or resp.status_code in allow_statuses:
            return resp.status_code, parsed

        err = parsed.get("error", parsed)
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


def validate_play_png(path: Path) -> tuple[bytes, str]:
    """Validate Google Play phoneScreenshots rules: opaque 24-bit RGB PNG, <=2:1 aspect, <=8MB."""
    raw = path.read_bytes()
    if len(raw) > MAX_PLAY_IMAGE_BYTES:
        print(f"::error::Play screenshot {path} exceeds 8MB ({len(raw)} bytes)")
        sys.exit(1)
    if len(raw) < 26 or raw[:8] != b"\x89PNG\r\n\x1a\n" or raw[12:16] != b"IHDR":
        print(f"::error::Play screenshot {path} is not a valid PNG")
        sys.exit(1)
    width, height, bit_depth, color_type = struct.unpack(">IIBB", raw[16:26])
    if bit_depth != 8 or color_type != 2:
        print(
            f"::error::Play screenshot {path} must be opaque 24-bit RGB PNG "
            f"(got bit_depth={bit_depth}, color_type={color_type})"
        )
        sys.exit(1)
    short_side = min(width, height)
    long_side = max(width, height)
    if short_side < 320 or long_side > 3840 or long_side > 2 * short_side:
        print(
            f"::error::Play screenshot {path} dimensions {width}x{height} violate "
            "Google Play [320..3840]px and max 2:1 aspect ratio constraints"
        )
        sys.exit(1)
    return raw, hashlib.sha256(raw).hexdigest()


def sync_play_listing(
    client: Any, repo_root: Path, config: dict[str, Any], edit_id: str, locale: str
) -> None:
    """Sync Play Store title, shortDescription, and fullDescription within the open edit."""
    rel_path = str(config.get("storeListingFile") or "").strip()
    if not rel_path:
        print("::notice::No storeListingFile configured; skipping Play listing sync")
        return
    listing_path = repo_root / rel_path
    if not listing_path.exists():
        print(f"::notice::Play storeListingFile not found ({listing_path}); skipping")
        return

    payload = json.loads(listing_path.read_text(encoding="utf-8"))
    play_cfg = payload.get("play") or {}
    title = str(play_cfg.get("title") or "").strip()
    short_desc = str(play_cfg.get("shortDescription") or "").strip()
    full_desc = str(payload.get("description") or "").strip()

    if not (1 <= len(title) <= 30):
        print(f"::error::Play title length {len(title)} outside [1, 30]")
        sys.exit(1)
    if not (1 <= len(short_desc) <= 80):
        print(f"::error::Play shortDescription length {len(short_desc)} outside [1, 80]")
        sys.exit(1)
    if not (1 <= len(full_desc) <= 4000):
        print(f"::error::Play fullDescription length {len(full_desc)} outside [1, 4000]")
        sys.exit(1)

    status, existing = client.request(
        "GET", f"/edits/{edit_id}/listings/{locale}", allow_statuses=(404,)
    )
    body: dict[str, Any] = {
        "language": locale,
        "title": title,
        "shortDescription": short_desc,
        "fullDescription": full_desc,
    }
    if status == 200 and existing.get("video"):
        body["video"] = existing["video"]

    client.request("PUT", f"/edits/{edit_id}/listings/{locale}", json_body=body)
    print(f"::notice::Synced Google Play listing ({locale}): title={title!r}")


def play_image_path(edit_id: str, locale: str, image_type: str) -> str:
    """Return the Android Publisher v3 edits.images path for list/deleteall/upload.

    Google nests image resources under the listing locale:
    ``/edits/{editId}/listings/{language}/{imageType}`` (there is no ``/images/`` segment).
    """
    return f"/edits/{edit_id}/listings/{locale}/{image_type}"


def sync_play_screenshots(
    client: Any, repo_root: Path, config: dict[str, Any], edit_id: str, locale: str
) -> None:
    """Sync Google Play phoneScreenshots if SHA-256 digests differ from the live store set."""
    rel_dir = str(config.get("screenshotsDir") or "").strip()
    if not rel_dir:
        print("::notice::No screenshotsDir configured; skipping Play screenshot sync")
        return
    shots_dir = repo_root / rel_dir
    if not shots_dir.is_dir():
        print(f"::notice::Play screenshotsDir not found ({shots_dir}); skipping")
        return

    png_paths = sorted(shots_dir.glob("*.png"))
    if not (2 <= len(png_paths) <= 8):
        print(
            f"::error::Play phoneScreenshots requires 2..8 PNGs in {shots_dir}, found {len(png_paths)}"
        )
        sys.exit(1)

    validated = [validate_play_png(p) for p in png_paths]
    local_sha256s = [sha for _, sha in validated]

    images_path = play_image_path(edit_id, locale, "phoneScreenshots")

    # Never tolerate a 404 here: a silently-empty list would skip deleteall and
    # append new screenshots on top of the live set.
    _, existing_resp = client.request("GET", images_path)
    existing_sha256s = [
        str(img.get("sha256") or "") for img in (existing_resp.get("images") or [])
    ]
    if existing_sha256s == local_sha256s:
        print(
            f"::notice::Play phoneScreenshots ({locale}) already up to date ({len(png_paths)} images); skipping upload"
        )
        return

    if existing_sha256s:
        client.request("DELETE", images_path, allow_statuses=(404,))

    for path, (raw_bytes, _) in zip(png_paths, validated):
        client.request(
            "POST",
            images_path,
            params={"uploadType": "media"},
            data=raw_bytes,
            headers={"Content-Type": "image/png"},
            upload=True,
        )
        print(f"::notice::Uploaded Play phoneScreenshot {path.name}")

    print(
        f"::notice::Synced {len(png_paths)} Google Play phoneScreenshots for {locale}"
    )


def main() -> int:
    sa_raw = os.environ.get("DEPLOY_SERVICE_ACCOUNT_JSON", "")
    if not sa_raw.strip():
        print("::error::Missing DEPLOY_SERVICE_ACCOUNT_JSON secret")
        return 1

    repo_root = Path(__file__).resolve().parent.parent
    config = json.loads(
        (repo_root / "distribution" / "play_release.json").read_text(encoding="utf-8")
    )

    package_name = str(config["packageName"])
    track_override = os.environ.get("PLAY_TRACK", "").strip()
    vc_override = os.environ.get("PLAY_VERSION_CODE", "").strip()
    release_name_override = os.environ.get("PLAY_RELEASE_NAME", "").strip()
    whats_new_override = os.environ.get("PLAY_WHATS_NEW", "").strip()
    sync_listing_flag = os.environ.get("PLAY_SYNC_LISTING", "true").strip().lower() != "false"
    sync_screenshots_flag = (
        os.environ.get("PLAY_SYNC_SCREENSHOTS", "true").strip().lower() != "false"
    )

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
        print(
            f"::error::Google Play release notes exceed 500 characters ({len(whats_new)} chars)"
        )
        return 1

    if _AuthorizedSession is None or _service_account is None:
        print("::error::Missing required packages: google-auth requests")
        return 1

    sa_info = _load_service_account_info(sa_raw)
    creds = _service_account.Credentials.from_service_account_info(
        sa_info, scopes=[PLAY_SCOPE]
    )
    session = _AuthorizedSession(creds)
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

    if sync_listing_flag:
        sync_play_listing(client, repo_root, config, edit_id, locale)
    if sync_screenshots_flag:
        sync_play_screenshots(client, repo_root, config, edit_id, locale)

    client.request("POST", f"/edits/{edit_id}:commit")
    print(
        f"::notice::Google Play {track} release committed: versionCode={chosen_vc} ({release_name}) status={status_val}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
