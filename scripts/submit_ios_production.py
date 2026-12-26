#!/usr/bin/env python3
"""Create/update an App Store Connect iOS version, attach a build, fill metadata, and submit for review."""

from __future__ import annotations

import base64
import hashlib
import json
import os
import re
import struct
import sys
import time
from pathlib import Path
from typing import Any, Callable

try:
    import jwt
    import requests
    from cryptography.hazmat.primitives import serialization
except ImportError:  # pragma: no cover - optional for offline unit tests
    jwt = None  # type: ignore[assignment]
    requests = None  # type: ignore[assignment]
    serialization = None  # type: ignore[assignment]

ASC_BASE_URL = "https://api.appstoreconnect.apple.com/v1"
FINAL_VERSION_STATES = {
    "WAITING_FOR_REVIEW",
    "IN_REVIEW",
    "PENDING_APPLE_RELEASE",
    "PROCESSING_FOR_APP_STORE",
    "READY_FOR_SALE",
}
REQUIRED_REVIEW_CONTACT_FIELDS = (
    "contactFirstName",
    "contactLastName",
    "contactPhone",
    "contactEmail",
)
IOS_SCREENSHOT_SPECS: tuple[tuple[str, str, set[tuple[int, int]]], ...] = (
    (
        "iphone_67",
        "APP_IPHONE_67",
        {(1260, 2736), (1290, 2796), (1284, 2778), (1320, 2868)},
    ),
    (
        "ipad_pro_129",
        "APP_IPAD_PRO_3GEN_129",
        {(2064, 2752), (2048, 2732)},
    ),
)
MAX_SCREENSHOTS_PER_SET = 10
UPLOAD_POLL_TIMEOUT_SECONDS = 120.0


def _decode_private_key(raw_or_b64: str) -> Any:
    text = raw_or_b64.strip()
    if "BEGIN PRIVATE KEY" in text:
        pem_bytes = text.encode("utf-8")
    else:
        compact = "".join(text.split())
        pem_bytes = base64.b64decode(compact)
    return serialization.load_pem_private_key(pem_bytes, password=None)


def _make_jwt(key_id: str, issuer_id: str, private_key: Any) -> str:
    now = int(time.time())
    payload = {
        "iss": issuer_id,
        "iat": now,
        "exp": now + 900,
        "aud": "appstoreconnect-v1",
    }
    headers = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    token = jwt.encode(payload, private_key, algorithm="ES256", headers=headers)
    return token if isinstance(token, str) else token.decode("utf-8")


def _format_asc_errors(data: dict[str, Any]) -> str:
    errors = data.get("errors")
    if not isinstance(errors, list):
        raw = json.dumps(data, separators=(",", ":"))
        return " ".join(raw.split())
    parts: list[str] = []
    for err in errors:
        if not isinstance(err, dict):
            parts.append(str(err))
            continue
        code = err.get("code", "")
        title = err.get("title", "")
        detail = err.get("detail", "")
        source = err.get("source")
        meta = err.get("meta")
        src_str = f" source={json.dumps(source, separators=(',', ':'))}" if source else ""
        meta_str = f" meta={json.dumps(meta, separators=(',', ':'))}" if meta else ""
        parts.append(f"[{code}] {title}: {detail}{src_str}{meta_str}".strip())
    return " ".join(" | ".join(parts).split())


class AscClient:
    """Thin App Store Connect REST client that never logs credentials."""

    def __init__(self, token: str) -> None:
        self._session = requests.Session()
        self._session.headers.update(
            {
                "Authorization": f"Bearer {token}",
                "Content-Type": "application/json",
                "Accept": "application/json",
            }
        )

    def request(
        self,
        method: str,
        path: str,
        *,
        params: dict[str, Any] | None = None,
        json_body: dict[str, Any] | None = None,
        allow_statuses: tuple[int, ...] = (),
    ) -> tuple[int, dict[str, Any]]:
        url = path if path.startswith("http") else f"{ASC_BASE_URL}{path}"
        resp = self._session.request(
            method, url, params=params, json=json_body, timeout=30
        )
        data: dict[str, Any] = {}
        if resp.text.strip():
            try:
                data = resp.json()
            except ValueError:
                data = {"raw": resp.text}

        if 200 <= resp.status_code < 300 or resp.status_code in allow_statuses:
            return resp.status_code, data

        summary = _format_asc_errors(data)
        print(f"::error::ASC {method} {path} HTTP {resp.status_code}: {summary}")
        sys.exit(1)


def _fetch_previous_metadata(
    client: AscClient, prev_version: dict[str, Any] | None, locale: str
) -> tuple[str, dict[str, Any], dict[str, Any]]:
    if not prev_version:
        return "2026 Vitaly Sokolov", {}, {}

    prev_id = prev_version["id"]
    prev_attrs = prev_version.get("attributes") or {}
    copyright_text = prev_attrs.get("copyright") or "2026 Vitaly Sokolov"

    _, locs_resp = client.request(
        "GET", f"/appStoreVersions/{prev_id}/appStoreVersionLocalizations"
    )
    prev_loc_attrs: dict[str, Any] = {}
    for loc in locs_resp.get("data") or []:
        attrs = loc.get("attributes") or {}
        if attrs.get("locale") == locale:
            prev_loc_attrs = attrs
            break

    status, detail_resp = client.request(
        "GET",
        f"/appStoreVersions/{prev_id}/appStoreReviewDetail",
        allow_statuses=(404,),
    )
    prev_detail_attrs: dict[str, Any] = {}
    if status == 200 and isinstance(detail_resp.get("data"), dict):
        prev_detail_attrs = detail_resp["data"].get("attributes") or {}

    return copyright_text, prev_loc_attrs, prev_detail_attrs


def _ensure_version(
    client: AscClient,
    app_id: str,
    version_string: str,
    release_type: str,
    fallback_copyright: str,
    versions: list[dict[str, Any]],
) -> tuple[str, bool]:
    existing = next(
        (
            v
            for v in versions
            if (v.get("attributes") or {}).get("versionString") == version_string
        ),
        None,
    )
    if existing:
        ver_id = existing["id"]
        attrs = existing.get("attributes") or {}
        state = attrs.get("appStoreState") or "UNKNOWN"
        print(f"::notice::Found existing iOS version {version_string} ({ver_id}) state={state}")
        if state in FINAL_VERSION_STATES:
            print(f"::notice::Version {version_string} is already in state {state}; nothing to submit.")
            return ver_id, True

        patch_attrs: dict[str, Any] = {}
        if not attrs.get("copyright") and fallback_copyright:
            patch_attrs["copyright"] = fallback_copyright
        if attrs.get("releaseType") != release_type:
            patch_attrs["releaseType"] = release_type
        if patch_attrs:
            client.request(
                "PATCH",
                f"/appStoreVersions/{ver_id}",
                json_body={
                    "data": {
                        "type": "appStoreVersions",
                        "id": ver_id,
                        "attributes": patch_attrs,
                    }
                },
            )
            print(f"::notice::Updated version {version_string} attributes={list(patch_attrs.keys())}")
        return ver_id, False

    _, created = client.request(
        "POST",
        "/appStoreVersions",
        json_body={
            "data": {
                "type": "appStoreVersions",
                "attributes": {
                    "platform": "IOS",
                    "versionString": version_string,
                    "releaseType": release_type,
                    "copyright": fallback_copyright,
                },
                "relationships": {
                    "app": {"data": {"type": "apps", "id": app_id}}
                },
            }
        },
    )
    ver_id = created["data"]["id"]
    print(f"::notice::Created iOS App Store version {version_string} ({ver_id})")
    return ver_id, False


def validate_ios_png(path: Path, display_type: str, allowed_sizes: set[tuple[int, int]]) -> tuple[bytes, str]:
    """Validate an App Store PNG screenshot is opaque 24-bit RGB and matches exact dimensions."""
    raw = path.read_bytes()
    if len(raw) < 26 or raw[:8] != b"\x89PNG\r\n\x1a\n" or raw[12:16] != b"IHDR":
        print(f"::error::App Store screenshot {path} is not a valid PNG")
        sys.exit(1)
    width, height, bit_depth, color_type = struct.unpack(">IIBB", raw[16:26])
    if bit_depth != 8 or color_type != 2:
        print(
            f"::error::App Store screenshot {path} must be opaque 24-bit RGB PNG "
            f"(got bit_depth={bit_depth}, color_type={color_type})"
        )
        sys.exit(1)
    if (width, height) not in allowed_sizes and (height, width) not in allowed_sizes:
        print(
            f"::error::App Store screenshot {path} has {width}x{height}, "
            f"expected one of {sorted(allowed_sizes)} for {display_type}"
        )
        sys.exit(1)
    return raw, hashlib.md5(raw).hexdigest()


def load_ios_store_listing(
    repo_root: Path, config: dict[str, Any]
) -> tuple[dict[str, str], str | None]:
    """Load and validate iOS App Store listing fields from storeListingFile."""
    rel_path = str(config.get("storeListingFile") or "").strip()
    if not rel_path:
        return {}, None
    listing_path = repo_root / rel_path
    if not listing_path.exists():
        print(f"::notice::iOS storeListingFile not found ({listing_path}); skipping listing sync")
        return {}, None

    payload = json.loads(listing_path.read_text(encoding="utf-8"))
    ios_cfg = payload.get("ios") or {}
    description = str(payload.get("description") or "").strip()
    subtitle = str(ios_cfg.get("subtitle") or "").strip()
    promotional_text = str(ios_cfg.get("promotionalText") or "").strip()
    keywords = str(ios_cfg.get("keywords") or "").strip()

    if description and not (1 <= len(description) <= 4000):
        print(f"::error::iOS description length {len(description)} outside [1, 4000]")
        sys.exit(1)
    if subtitle and not (1 <= len(subtitle) <= 30):
        print(f"::error::iOS subtitle length {len(subtitle)} outside [1, 30]")
        sys.exit(1)
    if promotional_text and len(promotional_text) > 170:
        print(
            f"::error::iOS promotionalText length {len(promotional_text)} exceeds 170"
        )
        sys.exit(1)
    if keywords and not (1 <= len(keywords) <= 100):
        print(f"::error::iOS keywords length {len(keywords)} outside [1, 100]")
        sys.exit(1)

    version_fields: dict[str, str] = {}
    if description:
        version_fields["description"] = description
    if keywords:
        version_fields["keywords"] = keywords
    if promotional_text:
        version_fields["promotionalText"] = promotional_text
    return version_fields, (subtitle or None)


def _default_upload_chunk(
    method: str, url: str, headers: dict[str, str], chunk: bytes
) -> None:
    """Upload a binary slice directly to Apple's pre-signed URL without ASC auth headers."""
    resp = requests.request(method, url, data=chunk, headers=headers, timeout=60)
    if not (200 <= resp.status_code < 300):
        print(
            f"::error::Pre-signed screenshot chunk {method} HTTP {resp.status_code}: {resp.text[:300]}"
        )
        sys.exit(1)


def _ensure_localization(
    client: AscClient,
    ver_id: str,
    locale: str,
    whats_new: str,
    prev_loc_attrs: dict[str, Any],
    listing_fields: dict[str, str] | None = None,
) -> str:
    _, locs_resp = client.request(
        "GET", f"/appStoreVersions/{ver_id}/appStoreVersionLocalizations"
    )
    target_loc = next(
        (
            loc
            for loc in (locs_resp.get("data") or [])
            if (loc.get("attributes") or {}).get("locale") == locale
        ),
        None,
    )

    extra_fields = listing_fields or {}
    fallback_fields = ("description", "keywords", "supportUrl", "marketingUrl")
    if target_loc:
        loc_id = target_loc["id"]
        current_attrs = target_loc.get("attributes") or {}
        patch_attrs: dict[str, Any] = {"whatsNew": whats_new}
        for key, value in extra_fields.items():
            if value:
                patch_attrs[key] = value
        for key in fallback_fields:
            if key not in patch_attrs and not current_attrs.get(key) and prev_loc_attrs.get(key):
                patch_attrs[key] = prev_loc_attrs[key]
        client.request(
            "PATCH",
            f"/appStoreVersionLocalizations/{loc_id}",
            json_body={
                "data": {
                    "type": "appStoreVersionLocalizations",
                    "id": loc_id,
                    "attributes": patch_attrs,
                }
            },
        )
        print(f"::notice::Updated {locale} localization ({loc_id}) fields={sorted(patch_attrs.keys())}")
    else:
        create_attrs: dict[str, Any] = {"locale": locale, "whatsNew": whats_new}
        for key, value in extra_fields.items():
            if value:
                create_attrs[key] = value
        for key in fallback_fields:
            if key not in create_attrs and prev_loc_attrs.get(key):
                create_attrs[key] = prev_loc_attrs[key]
        _, created = client.request(
            "POST",
            "/appStoreVersionLocalizations",
            json_body={
                "data": {
                    "type": "appStoreVersionLocalizations",
                    "attributes": create_attrs,
                    "relationships": {
                        "appStoreVersion": {
                            "data": {"type": "appStoreVersions", "id": ver_id}
                        }
                    },
                }
            },
        )
        loc_id = created["data"]["id"]
        print(f"::notice::Created {locale} localization ({loc_id})")

    _, sets_resp = client.request(
        "GET",
        f"/appStoreVersionLocalizations/{loc_id}/appScreenshotSets",
        params={
            "fields[appScreenshotSets]": "screenshotDisplayType,appScreenshots",
            "include": "appScreenshots",
            "limit": 50,
        },
        allow_statuses=(404,),
    )
    screenshot_counts: dict[str, int] = {}
    for sset in sets_resp.get("data") or []:
        display_type = (sset.get("attributes") or {}).get("screenshotDisplayType") or "UNKNOWN"
        shots_rel = (
            ((sset.get("relationships") or {}).get("appScreenshots") or {}).get("data")
            or []
        )
        screenshot_counts[display_type] = len(shots_rel)
    print(f"::notice::Screenshot sets for {locale} ({loc_id}): {json.dumps(screenshot_counts, separators=(',', ':'))}")
    return loc_id


def sync_app_info_subtitle(
    client: AscClient, app_id: str, locale: str, subtitle: str | None
) -> None:
    """Update appInfoLocalizations.subtitle on an editable appInfo when changed."""
    if not subtitle:
        return
    _, infos_resp = client.request(
        "GET", f"/apps/{app_id}/appInfos", params={"limit": 10}
    )
    infos = infos_resp.get("data") or []
    if not infos:
        return

    editable_info = next(
        (
            info
            for info in infos
            if (info.get("attributes") or {}).get("appStoreState")
            == "PREPARE_FOR_SUBMISSION"
        ),
        next(
            (
                info
                for info in infos
                if (info.get("attributes") or {}).get("appStoreState")
                not in FINAL_VERSION_STATES
            ),
            infos[0],
        ),
    )
    info_id = editable_info.get("id")
    if not info_id:
        return

    status, locs_resp = client.request(
        "GET", f"/appInfos/{info_id}/appInfoLocalizations", allow_statuses=(404,)
    )
    if status != 200:
        return

    target = next(
        (
            loc
            for loc in (locs_resp.get("data") or [])
            if (loc.get("attributes") or {}).get("locale") == locale
        ),
        None,
    )
    if not target or not target.get("id"):
        return

    current_subtitle = (target.get("attributes") or {}).get("subtitle")
    if current_subtitle == subtitle:
        print(f"::notice::App Store {locale} subtitle already up to date ({subtitle!r})")
        return

    info_loc_id = target["id"]
    patch_status, patch_resp = client.request(
        "PATCH",
        f"/appInfoLocalizations/{info_loc_id}",
        json_body={
            "data": {
                "type": "appInfoLocalizations",
                "id": info_loc_id,
                "attributes": {"subtitle": subtitle},
            }
        },
        allow_statuses=(409, 422),
    )
    if 200 <= patch_status < 300:
        print(
            f"::notice::Updated App Store {locale} subtitle ({info_loc_id}) -> {subtitle!r}"
        )
    else:
        print(
            f"::notice::PATCH /appInfoLocalizations/{info_loc_id} HTTP {patch_status}: "
            f"{_format_asc_errors(patch_resp)}"
        )


def sync_ios_screenshots(
    client: AscClient,
    loc_id: str,
    screenshots_root: Path,
    *,
    upload_chunk_fn: Callable[[str, str, dict[str, str], bytes], None] = _default_upload_chunk,
    sleep_fn: Callable[[float], None] = time.sleep,
) -> None:
    """Idempotently sync iOS/iPad screenshots into App Store Connect without leaving sets empty."""
    if not screenshots_root.is_dir():
        print(
            f"::notice::iOS screenshotsDir not found ({screenshots_root}); skipping screenshot sync"
        )
        return

    _, sets_resp = client.request(
        "GET",
        f"/appStoreVersionLocalizations/{loc_id}/appScreenshotSets",
        params={
            "fields[appScreenshotSets]": "screenshotDisplayType,appScreenshots",
            "include": "appScreenshots",
            "limit": 50,
        },
        allow_statuses=(404,),
    )
    existing_sets: dict[str, dict[str, Any]] = {}
    for sset in sets_resp.get("data") or []:
        display_type = (sset.get("attributes") or {}).get("screenshotDisplayType")
        if display_type:
            existing_sets[str(display_type)] = sset

    included_shots: dict[str, dict[str, Any]] = {
        item["id"]: item
        for item in (sets_resp.get("included") or [])
        if item.get("type") == "appScreenshots" and item.get("id")
    }

    for subdir, display_type, allowed_sizes in IOS_SCREENSHOT_SPECS:
        target_dir = screenshots_root / subdir
        if not target_dir.is_dir():
            print(f"::notice::No {subdir} screenshot folder; skipping {display_type}")
            continue
        png_paths = sorted(target_dir.glob("*.png"))
        if not png_paths:
            print(f"::notice::No PNGs in {target_dir}; skipping {display_type}")
            continue
        if len(png_paths) > MAX_SCREENSHOTS_PER_SET:
            print(
                f"::error::{display_type} supports at most {MAX_SCREENSHOTS_PER_SET} screenshots, found {len(png_paths)}"
            )
            sys.exit(1)

        local_files = [
            (p, *validate_ios_png(p, display_type, allowed_sizes))
            for p in png_paths
        ]
        local_checksums = [(md5_hex, "COMPLETE") for _, _, md5_hex in local_files]

        sset = existing_sets.get(display_type)
        if sset is None:
            _, created_set = client.request(
                "POST",
                "/appScreenshotSets",
                json_body={
                    "data": {
                        "type": "appScreenshotSets",
                        "attributes": {"screenshotDisplayType": display_type},
                        "relationships": {
                            "appStoreVersionLocalization": {
                                "data": {
                                    "type": "appStoreVersionLocalizations",
                                    "id": loc_id,
                                }
                            }
                        },
                    }
                },
            )
            sset = created_set["data"]
            set_id = sset["id"]
            existing_rel: list[dict[str, Any]] = []
            print(f"::notice::Created appScreenshotSet {display_type} ({set_id})")
        else:
            set_id = sset["id"]
            existing_rel = (
                ((sset.get("relationships") or {}).get("appScreenshots") or {}).get("data")
                or []
            )

        existing_ids: list[str] = []
        existing_states: list[tuple[str, str]] = []
        for item in existing_rel:
            sid = str(item.get("id") or "")
            if not sid:
                continue
            existing_ids.append(sid)
            shot_attrs = (included_shots.get(sid) or {}).get("attributes") or {}
            md5_val = str(shot_attrs.get("sourceFileChecksum") or "")
            delivery_state = str(
                ((shot_attrs.get("assetDeliveryState") or {}).get("state") or "")
            )
            existing_states.append((md5_val, delivery_state))

        if existing_states == local_checksums:
            print(
                f"::notice::App Store {display_type} screenshots already up to date ({len(local_files)} files); skipping upload"
            )
            continue

        overflow = max(0, len(existing_ids) + len(local_files) - MAX_SCREENSHOTS_PER_SET)
        if overflow > 0:
            to_trim = existing_ids[-overflow:]
            existing_ids = existing_ids[:-overflow]
            for old_id in to_trim:
                client.request(
                    "DELETE",
                    f"/appScreenshots/{old_id}",
                    allow_statuses=(404, 409),
                )

        new_ids: list[str] = []
        for path, raw_bytes, md5_hex in local_files:
            _, reserved = client.request(
                "POST",
                "/appScreenshots",
                json_body={
                    "data": {
                        "type": "appScreenshots",
                        "attributes": {
                            "fileName": path.name,
                            "fileSize": len(raw_bytes),
                        },
                        "relationships": {
                            "appScreenshotSet": {
                                "data": {"type": "appScreenshotSets", "id": set_id}
                            }
                        },
                    }
                },
            )
            shot_data = reserved["data"]
            shot_id = shot_data["id"]
            upload_ops = (shot_data.get("attributes") or {}).get("uploadOperations") or []
            for op in upload_ops:
                method = str(op.get("method") or "PUT")
                url = str(op["url"])
                offset = int(op.get("offset") or 0)
                length = int(op.get("length") or len(raw_bytes))
                req_headers = {
                    str(h["name"]): str(h["value"])
                    for h in (op.get("requestHeaders") or [])
                    if h.get("name") is not None
                }
                upload_chunk_fn(method, url, req_headers, raw_bytes[offset : offset + length])

            client.request(
                "PATCH",
                f"/appScreenshots/{shot_id}",
                json_body={
                    "data": {
                        "type": "appScreenshots",
                        "id": shot_id,
                        "attributes": {
                            "uploaded": True,
                            "sourceFileChecksum": md5_hex,
                        },
                    }
                },
            )
            new_ids.append(shot_id)

        deadline = time.monotonic() + UPLOAD_POLL_TIMEOUT_SECONDS
        for shot_id in new_ids:
            while True:
                _, shot_resp = client.request("GET", f"/appScreenshots/{shot_id}")
                delivery = (
                    (shot_resp.get("data") or {}).get("attributes") or {}
                ).get("assetDeliveryState") or {}
                state = str(delivery.get("state") or "")
                if state == "COMPLETE":
                    break
                if state == "FAILED":
                    errors = delivery.get("errors") or []
                    print(
                        f"::error::App Store screenshot {shot_id} failed delivery: {errors}"
                    )
                    sys.exit(1)
                if time.monotonic() >= deadline:
                    print(
                        f"::error::Timed out waiting for App Store screenshot {shot_id} processing (state={state})"
                    )
                    sys.exit(1)
                sleep_fn(2.0)

        for old_id in existing_ids:
            client.request(
                "DELETE",
                f"/appScreenshots/{old_id}",
                allow_statuses=(404, 409),
            )

        client.request(
            "PATCH",
            f"/appScreenshotSets/{set_id}/relationships/appScreenshots",
            json_body={
                "data": [{"type": "appScreenshots", "id": sid} for sid in new_ids]
            },
        )
        print(
            f"::notice::Synced {len(new_ids)} App Store {display_type} screenshots into set {set_id}"
        )


def _resolve_and_attach_build(
    client: AscClient,
    app_id: str,
    ver_id: str,
    configured_build_id: str,
    build_version: str,
    build_overridden: bool,
    wait_for_build_seconds: int = 0,
    sleep_fn: Callable[[float], None] = time.sleep,
) -> str:
    build_id = "" if build_overridden else configured_build_id
    build_attrs: dict[str, Any] = {}

    if build_id:
        b_status, build_resp = client.request(
            "GET", f"/builds/{build_id}", allow_statuses=(404,)
        )
        if b_status == 200 and isinstance(build_resp.get("data"), dict):
            build_attrs = build_resp["data"].get("attributes") or {}
            if str(build_attrs.get("version") or "") != str(build_version):
                print(
                    f"::notice::Ignoring stale configured buildId {build_id} "
                    f"(version={build_attrs.get('version')} != {build_version})"
                )
                build_id = ""
                build_attrs = {}
        else:
            print(f"::notice::Configured buildId {build_id} not found (HTTP {b_status}); resolving by build version {build_version}")
            build_id = ""

    if not build_id:
        deadline = time.monotonic() + max(0, wait_for_build_seconds)
        while True:
            params: dict[str, Any] = {
                "filter[app]": app_id,
                "filter[version]": build_version,
                "limit": 5,
            }
            if wait_for_build_seconds <= 0:
                params["filter[processingState]"] = "VALID"
            _, builds_resp = client.request("GET", "/builds", params=params)
            builds = builds_resp.get("data") or []

            valid_build = next(
                (
                    b
                    for b in builds
                    if (b.get("attributes") or {}).get("processingState") == "VALID"
                ),
                None,
            )
            if valid_build is not None:
                build_id = valid_build["id"]
                build_attrs = valid_build.get("attributes") or {}
                break

            failed_build = next(
                (
                    b
                    for b in builds
                    if (b.get("attributes") or {}).get("processingState")
                    in {"INVALID", "FAILED"}
                ),
                None,
            )
            if failed_build is not None:
                failed_state = (failed_build.get("attributes") or {}).get(
                    "processingState"
                )
                print(
                    f"::error::Build {failed_build.get('id')} (version={build_version}) failed Apple processing with state={failed_state}"
                )
                sys.exit(1)

            if time.monotonic() >= deadline:
                print(
                    f"::error::No VALID build found for app={app_id} version={build_version}"
                )
                sys.exit(1)

            seen_states = [
                (b.get("attributes") or {}).get("processingState") for b in builds
            ]
            print(
                f"::notice::Waiting for build {build_version} to finish Apple processing (seen_states={seen_states})..."
            )
            sleep_fn(30.0)

    if build_attrs.get("processingState") != "VALID":
        print(
            f"::error::Build {build_id} processingState is {build_attrs.get('processingState')}, expected VALID"
        )
        sys.exit(1)

    if build_attrs.get("usesNonExemptEncryption") is None:
        client.request(
            "PATCH",
            f"/builds/{build_id}",
            json_body={
                "data": {
                    "type": "builds",
                    "id": build_id,
                    "attributes": {"usesNonExemptEncryption": False},
                }
            },
        )
        print(f"::notice::Set usesNonExemptEncryption=false on build {build_id}")

    client.request(
        "PATCH",
        f"/appStoreVersions/{ver_id}/relationships/build",
        json_body={"data": {"type": "builds", "id": build_id}},
    )
    print(
        f"::notice::Attached build {build_id} (version={build_attrs.get('version')}) to version {ver_id}"
    )
    return build_id


def _ensure_beta_build_localization(
    client: AscClient, build_id: str, locale: str, whats_new: str
) -> None:
    status, locs_resp = client.request(
        "GET",
        f"/builds/{build_id}/betaBuildLocalizations",
        allow_statuses=(404,),
    )
    if status != 200:
        print(
            f"::notice::Skipping TestFlight betaBuildLocalizations for build {build_id} (HTTP {status})"
        )
        return

    existing = next(
        (
            loc
            for loc in (locs_resp.get("data") or [])
            if (loc.get("attributes") or {}).get("locale") == locale
        ),
        None,
    )
    if existing and existing.get("id"):
        loc_id = existing["id"]
        patch_status, patch_resp = client.request(
            "PATCH",
            f"/betaBuildLocalizations/{loc_id}",
            json_body={
                "data": {
                    "type": "betaBuildLocalizations",
                    "id": loc_id,
                    "attributes": {"whatsNew": whats_new},
                }
            },
            allow_statuses=(409, 422),
        )
        if 200 <= patch_status < 300:
            print(f"::notice::Updated TestFlight {locale} betaBuildLocalization ({loc_id})")
        else:
            print(
                f"::notice::PATCH /betaBuildLocalizations/{loc_id} HTTP {patch_status}: {_format_asc_errors(patch_resp)}"
            )
        return

    post_status, post_resp = client.request(
        "POST",
        "/betaBuildLocalizations",
        json_body={
            "data": {
                "type": "betaBuildLocalizations",
                "attributes": {"locale": locale, "whatsNew": whats_new},
                "relationships": {
                    "build": {"data": {"type": "builds", "id": build_id}}
                },
            }
        },
        allow_statuses=(409, 422),
    )
    if 200 <= post_status < 300:
        created_id = (post_resp.get("data") or {}).get("id")
        print(f"::notice::Created TestFlight {locale} betaBuildLocalization ({created_id})")
    else:
        print(
            f"::notice::POST /betaBuildLocalizations HTTP {post_status}: {_format_asc_errors(post_resp)}"
        )


def _ensure_review_detail(
    client: AscClient,
    ver_id: str,
    review_notes: str,
    prev_detail_attrs: dict[str, Any],
) -> None:
    status, detail_resp = client.request(
        "GET",
        f"/appStoreVersions/{ver_id}/appStoreReviewDetail",
        allow_statuses=(404,),
    )
    existing = (
        detail_resp.get("data")
        if status == 200 and isinstance(detail_resp.get("data"), dict)
        else None
    )
    existing_attrs = (existing or {}).get("attributes") or {}

    attrs: dict[str, Any] = {
        "demoAccountRequired": False,
        "notes": review_notes,
    }
    for key in REQUIRED_REVIEW_CONTACT_FIELDS:
        val = existing_attrs.get(key) or prev_detail_attrs.get(key)
        if val:
            attrs[key] = val

    if existing and existing.get("id"):
        detail_id = existing["id"]
        _, patch_resp = client.request(
            "PATCH",
            f"/appStoreReviewDetails/{detail_id}",
            json_body={
                "data": {
                    "type": "appStoreReviewDetails",
                    "id": detail_id,
                    "attributes": attrs,
                }
            },
        )
        final_attrs = (
            (patch_resp.get("data") or {}).get("attributes")
            or {**existing_attrs, **attrs}
        )
        present_fields = sorted(
            k for k, v in final_attrs.items() if v is not None and v != ""
        )
        print(f"::notice::Updated appStoreReviewDetail ({detail_id}) present_fields={present_fields}")
        return

    if not all(attrs.get(k) for k in REQUIRED_REVIEW_CONTACT_FIELDS):
        missing = [k for k in REQUIRED_REVIEW_CONTACT_FIELDS if not attrs.get(k)]
        print(
            f"::notice::Skipping optional appStoreReviewDetails POST (missing prior fields: {missing})"
        )
        return

    post_status, post_resp = client.request(
        "POST",
        "/appStoreReviewDetails",
        json_body={
            "data": {
                "type": "appStoreReviewDetails",
                "attributes": attrs,
                "relationships": {
                    "appStoreVersion": {
                        "data": {"type": "appStoreVersions", "id": ver_id}
                    }
                },
            }
        },
        allow_statuses=(409, 422),
    )
    if 200 <= post_status < 300:
        final_attrs = (post_resp.get("data") or {}).get("attributes") or attrs
        present_fields = sorted(
            k for k, v in final_attrs.items() if v is not None and v != ""
        )
        print(
            f"::notice::Created appStoreReviewDetail ({post_resp['data']['id']}) present_fields={present_fields}"
        )
    else:
        print(
            f"::notice::appStoreReviewDetails POST returned HTTP {post_status}: {_format_asc_errors(post_resp)}"
        )


def _patch_age_rating_if_needed(
    client: AscClient, age_id: str, age_attrs: dict[str, Any], *, label: str
) -> None:
    # BikeSpotNYC is a read-only NYC DOT bicycle parking map: no social media,
    # user-to-user location sharing, or dating/relationship features.
    factual_false_fields = (
        "datingAndRelationships",
        "sharedLocation",
        "socialMedia",
        "socialMediaAgeRestricted",
    )
    missing_age_patch = {
        k: False for k in factual_false_fields if age_attrs.get(k) is None
    }
    if not age_id or not missing_age_patch:
        return

    patch_status, patch_resp = client.request(
        "PATCH",
        f"/ageRatingDeclarations/{age_id}",
        json_body={
            "data": {
                "type": "ageRatingDeclarations",
                "id": age_id,
                "attributes": missing_age_patch,
            }
        },
        allow_statuses=(404, 409, 410, 422),
    )
    if 200 <= patch_status < 300:
        print(
            f"::notice::Patched {label} ageRatingDeclaration ({age_id}) fields={sorted(missing_age_patch.keys())}"
        )
        return

    print(
        f"::notice::PATCH /ageRatingDeclarations/{age_id} ({label}) HTTP {patch_status}: {_format_asc_errors(patch_resp)}"
    )
    if patch_status in (409, 422):
        fallback_patch = {
            k: v
            for k, v in missing_age_patch.items()
            if k != "socialMediaAgeRestricted"
        }
        if fallback_patch and len(fallback_patch) < len(missing_age_patch):
            fb_status, fb_resp = client.request(
                "PATCH",
                f"/ageRatingDeclarations/{age_id}",
                json_body={
                    "data": {
                        "type": "ageRatingDeclarations",
                        "id": age_id,
                        "attributes": fallback_patch,
                    }
                },
                allow_statuses=(404, 409, 410, 422),
            )
            print(
                f"::notice::Fallback PATCH /ageRatingDeclarations/{age_id} ({label}) HTTP {fb_status} fields={sorted(fallback_patch.keys())}: {_format_asc_errors(fb_resp)}"
            )


def _inspect_app_infos_and_age_rating(
    client: AscClient, app_id: str, ver_id: str
) -> None:
    _, infos_resp = client.request(
        "GET", f"/apps/{app_id}/appInfos", params={"limit": 10}
    )
    for info in infos_resp.get("data") or []:
        info_id = info.get("id")
        if not info_id:
            continue
        state = (info.get("attributes") or {}).get("appStoreState") or "UNKNOWN"
        if state != "PREPARE_FOR_SUBMISSION":
            continue

        info_status, info_detail = client.request(
            "GET",
            f"/appInfos/{info_id}",
            params={"include": "primaryCategory"},
            allow_statuses=(404,),
        )
        primary_cat_id = None
        if info_status == 200:
            rels = (info_detail.get("data") or {}).get("relationships") or {}
            primary_cat_id = (
                ((rels.get("primaryCategory") or {}).get("data") or {}).get("id")
            )

        age_status, age_resp = client.request(
            "GET",
            f"/appInfos/{info_id}/ageRatingDeclaration",
            allow_statuses=(404,),
        )
        null_age_rating_fields: list[str] = []
        age_id = None
        age_attrs: dict[str, Any] = {}
        if age_status == 200 and isinstance(age_resp.get("data"), dict):
            age_id = age_resp["data"].get("id")
            age_attrs = age_resp["data"].get("attributes") or {}
            null_age_rating_fields = sorted(
                k for k, v in age_attrs.items() if v is None
            )

        print(
            "::notice::"
            f"appInfo={info_id} state={state} primaryCategory={primary_cat_id} "
            f"ageRatingId={age_id} null_age_rating_fields={null_age_rating_fields}"
        )
        if age_id:
            _patch_age_rating_if_needed(client, age_id, age_attrs, label="appInfo")

    ver_age_status, ver_age_resp = client.request(
        "GET",
        f"/appStoreVersions/{ver_id}/ageRatingDeclaration",
        allow_statuses=(404, 410),
    )
    if ver_age_status == 200 and isinstance(ver_age_resp.get("data"), dict):
        ver_age_id = ver_age_resp["data"].get("id") or ver_id
        ver_age_attrs = ver_age_resp["data"].get("attributes") or {}
        null_ver_fields = sorted(k for k, v in ver_age_attrs.items() if v is None)
        print(
            f"::notice::version ageRatingDeclaration ({ver_age_id}) null_fields={null_ver_fields}"
        )
        _patch_age_rating_if_needed(client, ver_age_id, ver_age_attrs, label="version")
    else:
        print(
            f"::notice::GET /appStoreVersions/{ver_id}/ageRatingDeclaration HTTP {ver_age_status}; trying best-effort PATCH /ageRatingDeclarations/{ver_id}"
        )
        best_status, best_resp = client.request(
            "PATCH",
            f"/ageRatingDeclarations/{ver_id}",
            json_body={
                "data": {
                    "type": "ageRatingDeclarations",
                    "id": ver_id,
                    "attributes": {
                        "datingAndRelationships": False,
                        "sharedLocation": False,
                        "socialMedia": False,
                    },
                }
            },
            allow_statuses=(404, 409, 410, 422),
        )
        print(
            f"::notice::Best-effort PATCH /ageRatingDeclarations/{ver_id} HTTP {best_status}: {_format_asc_errors(best_resp) if best_status >= 400 else 'ok'}"
        )


def _get_active_submission_items(
    client: AscClient, sub_id: str
) -> list[tuple[str, str, str | None]]:
    _, items_resp = client.request(
        "GET",
        f"/reviewSubmissions/{sub_id}/items",
        params={
            "fields[reviewSubmissionItems]": "state,appStoreVersion",
            "include": "appStoreVersion",
            "limit": 50,
        },
    )
    items: list[tuple[str, str, str | None]] = []
    for item in items_resp.get("data") or []:
        item_id = item.get("id")
        if not item_id:
            continue
        item_state = (item.get("attributes") or {}).get("state") or "UNKNOWN"
        if item_state == "REMOVED":
            continue
        rel_ver_id = (
            ((item.get("relationships") or {}).get("appStoreVersion") or {}).get("data")
            or {}
        ).get("id")
        items.append((item_id, item_state, rel_ver_id))
    return items


def _create_review_submission(
    client: AscClient, app_id: str, *, allow_statuses: tuple[int, ...] = ()
) -> tuple[int, dict[str, Any]]:
    return client.request(
        "POST",
        "/reviewSubmissions",
        json_body={
            "data": {
                "type": "reviewSubmissions",
                "attributes": {"platform": "IOS"},
                "relationships": {
                    "app": {"data": {"type": "apps", "id": app_id}}
                },
            }
        },
        allow_statuses=allow_statuses,
    )


def _add_submission_item(
    client: AscClient, sub_id: str, ver_id: str
) -> tuple[int, dict[str, Any]]:
    return client.request(
        "POST",
        "/reviewSubmissionItems",
        json_body={
            "data": {
                "type": "reviewSubmissionItems",
                "relationships": {
                    "reviewSubmission": {
                        "data": {"type": "reviewSubmissions", "id": sub_id}
                    },
                    "appStoreVersion": {
                        "data": {"type": "appStoreVersions", "id": ver_id}
                    },
                },
            }
        },
        allow_statuses=(409, 422),
    )


def _submit_for_review(client: AscClient, app_id: str, ver_id: str) -> None:
    _, subs_resp = client.request(
        "GET",
        f"/apps/{app_id}/reviewSubmissions",
        params={"filter[platform]": "IOS", "limit": 50},
    )
    submissions = subs_resp.get("data") or []
    open_subs = [
        (s.get("id"), (s.get("attributes") or {}).get("state"))
        for s in submissions
        if (s.get("attributes") or {}).get("state") not in {"COMPLETE", "CANCELED"}
    ]
    print(f"::notice::Open reviewSubmissions: {open_subs}")

    active = next(
        (
            s
            for s in submissions
            if (s.get("attributes") or {}).get("state")
            in {"WAITING_FOR_REVIEW", "IN_REVIEW"}
        ),
        None,
    )
    if active:
        state = (active.get("attributes") or {}).get("state")
        print(f"::notice::Review submission {active['id']} is already {state}.")
        return

    for stale in submissions:
        if (stale.get("attributes") or {}).get("state") == "UNRESOLVED_ISSUES":
            client.request(
                "PATCH",
                f"/reviewSubmissions/{stale['id']}",
                json_body={
                    "data": {
                        "type": "reviewSubmissions",
                        "id": stale["id"],
                        "attributes": {"canceled": True},
                    }
                },
                allow_statuses=(409, 422),
            )
            print(f"::notice::Canceled UNRESOLVED_ISSUES submission {stale['id']}")

    ready = next(
        (
            s
            for s in submissions
            if (s.get("attributes") or {}).get("state") == "READY_FOR_REVIEW"
        ),
        None,
    )
    attached = False
    if ready:
        sub_id = ready["id"]
        print(f"::notice::Reusing READY_FOR_REVIEW submission {sub_id}")
        active_items = _get_active_submission_items(client, sub_id)
        print(f"::notice::Active items in {sub_id}: {active_items}")
        for item_id, _, rel_ver_id in active_items:
            if rel_ver_id is not None and rel_ver_id != ver_id:
                client.request(
                    "DELETE",
                    f"/reviewSubmissionItems/{item_id}",
                    allow_statuses=(404, 409),
                )
                print(
                    f"::notice::Removed stale item {item_id} (version={rel_ver_id}) from {sub_id}"
                )
            elif rel_ver_id == ver_id:
                attached = True
    else:
        _, created = _create_review_submission(client, app_id)
        sub_id = created["data"]["id"]
        print(f"::notice::Created reviewSubmission {sub_id}")

    if not attached:
        item_status, item_resp = _add_submission_item(client, sub_id, ver_id)
        if 200 <= item_status < 300:
            print(f"::notice::Added appStoreVersion {ver_id} to reviewSubmission {sub_id}")
            attached = True
        else:
            print(
                f"::notice::POST /reviewSubmissionItems HTTP {item_status}: {_format_asc_errors(item_resp)}"
            )
            rechecked = _get_active_submission_items(client, sub_id)
            if any(rel_ver_id == ver_id for _, _, rel_ver_id in rechecked):
                attached = True

        if not attached:
            client.request(
                "PATCH",
                f"/reviewSubmissions/{sub_id}",
                json_body={
                    "data": {
                        "type": "reviewSubmissions",
                        "id": sub_id,
                        "attributes": {"canceled": True},
                    }
                },
                allow_statuses=(409, 422),
            )
            print(f"::notice::Canceled empty/blocked submission {sub_id} before retry")
            new_status, new_sub = _create_review_submission(
                client, app_id, allow_statuses=(409, 422)
            )
            if 200 <= new_status < 300 and isinstance(new_sub.get("data"), dict):
                sub_id = new_sub["data"]["id"]
                print(f"::notice::Created fresh reviewSubmission {sub_id}")
                retry_status, retry_resp = _add_submission_item(client, sub_id, ver_id)
                if 200 <= retry_status < 300:
                    print(
                        f"::notice::Added appStoreVersion {ver_id} to fresh reviewSubmission {sub_id}"
                    )
                    attached = True
                else:
                    item_resp = retry_resp
                    print(
                        f"::notice::Retry POST /reviewSubmissionItems HTTP {retry_status}: {_format_asc_errors(retry_resp)}"
                    )
            else:
                print(
                    f"::notice::Fresh POST /reviewSubmissions HTTP {new_status}: {_format_asc_errors(new_sub)}"
                )

        if not attached:
            leg_status, leg_resp = client.request(
                "POST",
                "/appStoreVersionSubmissions",
                json_body={
                    "data": {
                        "type": "appStoreVersionSubmissions",
                        "relationships": {
                            "appStoreVersion": {
                                "data": {"type": "appStoreVersions", "id": ver_id}
                            }
                        },
                    }
                },
                allow_statuses=(400, 403, 404, 409, 410, 422),
            )
            if 200 <= leg_status < 300:
                print(
                    f"::notice::Submitted via legacy appStoreVersionSubmissions for version {ver_id}"
                )
                return
            print(
                "::error::Failed to attach version "
                f"{ver_id} to reviewSubmission: reviewSubmissionItems={_format_asc_errors(item_resp)} "
                f"| legacy={leg_status}:{_format_asc_errors(leg_resp)}"
            )
            sys.exit(1)

    _, submitted_resp = client.request(
        "PATCH",
        f"/reviewSubmissions/{sub_id}",
        json_body={
            "data": {
                "type": "reviewSubmissions",
                "id": sub_id,
                "attributes": {"submitted": True},
            }
        },
    )
    final_state = ((submitted_resp.get("data") or {}).get("attributes") or {}).get(
        "state"
    )
    print(f"::notice::Submitted reviewSubmission {sub_id}; state={final_state}")


def _parse_pubspec_version(repo_root: Path) -> tuple[str | None, str | None]:
    pubspec_path = repo_root / "pubspec.yaml"
    if not pubspec_path.exists():
        return None, None
    for line in pubspec_path.read_text(encoding="utf-8").splitlines():
        match = re.match(r"^version:\s*([^\s+#]+)\+(\d+)", line.strip())
        if match:
            return match.group(1), match.group(2)
    return None, None


def main() -> int:
    key_raw = os.environ.get("APP_STORE_CONNECT_API_KEY_P8", "")
    key_id = os.environ.get("APP_STORE_CONNECT_KEY_ID", "").strip()
    issuer_id = os.environ.get("APP_STORE_CONNECT_ISSUER_ID", "").strip()
    if not key_raw.strip() or not key_id or not issuer_id:
        print(
            "::error::Missing APP_STORE_CONNECT_API_KEY_P8, APP_STORE_CONNECT_KEY_ID, or APP_STORE_CONNECT_ISSUER_ID"
        )
        return 1

    if jwt is None or requests is None or serialization is None:
        print("::error::Missing required packages: pyjwt cryptography requests")
        return 1

    repo_root = Path(__file__).resolve().parent.parent
    config_path = repo_root / "distribution" / "ios_release.json"
    config = json.loads(config_path.read_text(encoding="utf-8"))

    app_id = str(config["appId"])
    mode = os.environ.get("IOS_MODE", "").strip() or "submit_for_review"
    if mode not in {"prepare_only", "submit_for_review"}:
        print(f"::error::Unsupported IOS_MODE '{mode}', expected prepare_only or submit_for_review")
        return 1

    version_override = os.environ.get("IOS_VERSION_STRING", "").strip()
    build_override = os.environ.get("IOS_BUILD_VERSION", "").strip()
    whats_new_override = os.environ.get("IOS_WHATS_NEW", "").strip()
    review_notes_override = os.environ.get("IOS_REVIEW_NOTES", "").strip()

    cfg_ver = str(config["versionString"])
    cfg_build = str(config["buildVersion"])
    configured_build_id = str(config.get("buildId", ""))
    pubspec_ver, pubspec_build = _parse_pubspec_version(repo_root)

    if (
        pubspec_build is not None
        and not build_override
        and int(pubspec_build) > int(cfg_build)
    ):
        print(
            f"::notice::pubspec.yaml version {pubspec_ver}+{pubspec_build} superseded distribution/ios_release.json ({cfg_ver}+{cfg_build}); using pubspec.yaml defaults and resolving build dynamically"
        )
        default_ver = pubspec_ver or cfg_ver
        default_build = pubspec_build
        configured_build_id = ""
    else:
        default_ver = cfg_ver
        default_build = cfg_build

    version_string = version_override or default_ver
    build_version = build_override or default_build
    release_type = str(config.get("releaseType", "AFTER_APPROVAL"))
    locale = str(config.get("locale", "en-US"))

    whats_new_path = repo_root / "distribution" / "whatsnew" / f"whatsnew-{locale}"
    fallback_whats_new = (
        str(config.get("whatsNew") or "").strip()
        or (
            whats_new_path.read_text(encoding="utf-8").strip()
            if whats_new_path.exists()
            else ""
        )
    )
    whats_new = whats_new_override or fallback_whats_new
    review_notes = review_notes_override or str(config["reviewNotes"])
    sync_listing_flag = os.environ.get("IOS_SYNC_LISTING", "true").strip().lower() != "false"
    sync_screenshots_flag = (
        os.environ.get("IOS_SYNC_SCREENSHOTS", "true").strip().lower() != "false"
    )
    raw_wait = os.environ.get("IOS_WAIT_FOR_BUILD_SECONDS", "0").strip()
    try:
        wait_for_build_seconds = max(0, int(raw_wait)) if raw_wait else 0
    except ValueError:
        print(f"::error::Invalid IOS_WAIT_FOR_BUILD_SECONDS '{raw_wait}', expected integer")
        return 1
    listing_fields: dict[str, str] = {}
    subtitle: str | None = None
    if sync_listing_flag:
        listing_fields, subtitle = load_ios_store_listing(repo_root, config)

    private_key = _decode_private_key(key_raw)
    token = _make_jwt(key_id, issuer_id, private_key)
    client = AscClient(token)

    _, versions_resp = client.request(
        "GET",
        f"/apps/{app_id}/appStoreVersions",
        params={"filter[platform]": "IOS", "limit": 20},
    )
    versions = versions_resp.get("data") or []
    prev_version = next(
        (
            v
            for v in versions
            if (v.get("attributes") or {}).get("appStoreState") == "READY_FOR_SALE"
        ),
        None,
    )
    fallback_copyright, prev_loc_attrs, prev_detail_attrs = _fetch_previous_metadata(
        client, prev_version, locale
    )

    ver_id, already_submitted = _ensure_version(
        client,
        app_id,
        version_string,
        release_type,
        fallback_copyright,
        versions,
    )
    if already_submitted:
        return 0

    loc_id = _ensure_localization(
        client, ver_id, locale, whats_new, prev_loc_attrs, listing_fields=listing_fields
    )
    if sync_listing_flag:
        sync_app_info_subtitle(client, app_id, locale, subtitle)
    if sync_screenshots_flag:
        rel_shots_dir = str(config.get("screenshotsDir") or "").strip()
        if rel_shots_dir:
            sync_ios_screenshots(client, loc_id, repo_root / rel_shots_dir)
    build_id = _resolve_and_attach_build(
        client,
        app_id,
        ver_id,
        configured_build_id,
        build_version,
        bool(build_override),
        wait_for_build_seconds=wait_for_build_seconds,
    )
    _ensure_beta_build_localization(client, build_id, locale, whats_new)
    _ensure_review_detail(client, ver_id, review_notes, prev_detail_attrs)
    _inspect_app_infos_and_age_rating(client, app_id, ver_id)
    if mode == "prepare_only":
        print(
            f"::notice::Prepared iOS version {version_string} (build={build_version}, buildId={build_id}) in PREPARE_FOR_SUBMISSION (mode=prepare_only); skipping review submission."
        )
        return 0

    _submit_for_review(client, app_id, ver_id)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
