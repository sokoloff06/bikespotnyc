#!/usr/bin/env python3
"""Create/update an App Store Connect iOS version, attach a build, fill metadata, and submit for review."""

from __future__ import annotations

import base64
import json
import os
import sys
import time
from pathlib import Path
from typing import Any

import jwt
import requests
from cryptography.hazmat.primitives import serialization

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
        return json.dumps(data, separators=(",", ":"))
    parts: list[str] = []
    for err in errors:
        if not isinstance(err, dict):
            parts.append(str(err))
            continue
        code = err.get("code", "")
        title = err.get("title", "")
        detail = err.get("detail", "")
        source = err.get("source")
        src_str = f" source={json.dumps(source, separators=(',', ':'))}" if source else ""
        parts.append(f"[{code}] {title}: {detail}{src_str}".strip())
    return " | ".join(parts)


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


def _ensure_localization(
    client: AscClient,
    ver_id: str,
    locale: str,
    whats_new: str,
    prev_loc_attrs: dict[str, Any],
) -> None:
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

    fallback_fields = ("description", "keywords", "supportUrl", "marketingUrl")
    if target_loc:
        loc_id = target_loc["id"]
        current_attrs = target_loc.get("attributes") or {}
        patch_attrs: dict[str, Any] = {"whatsNew": whats_new}
        for key in fallback_fields:
            if not current_attrs.get(key) and prev_loc_attrs.get(key):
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
        print(f"::notice::Updated {locale} localization ({loc_id}) fields={list(patch_attrs.keys())}")
    else:
        create_attrs: dict[str, Any] = {"locale": locale, "whatsNew": whats_new}
        for key in fallback_fields:
            if prev_loc_attrs.get(key):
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
        print(f"::notice::Created {locale} localization ({created['data']['id']})")


def _resolve_and_attach_build(
    client: AscClient,
    app_id: str,
    ver_id: str,
    configured_build_id: str,
    build_version: str,
    build_overridden: bool,
) -> str:
    build_id = configured_build_id
    if build_overridden or not build_id:
        _, builds_resp = client.request(
            "GET",
            "/builds",
            params={
                "filter[app]": app_id,
                "filter[version]": build_version,
                "filter[processingState]": "VALID",
                "limit": 5,
            },
        )
        builds = builds_resp.get("data") or []
        if not builds:
            print(f"::error::No VALID build found for app={app_id} version={build_version}")
            sys.exit(1)
        build_id = builds[0]["id"]

    _, build_resp = client.request("GET", f"/builds/{build_id}")
    build_attrs = build_resp["data"].get("attributes") or {}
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
        client.request(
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
        print(f"::notice::Updated appStoreReviewDetail ({detail_id})")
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
        print(f"::notice::Created appStoreReviewDetail ({post_resp['data']['id']})")
    else:
        print(
            f"::notice::appStoreReviewDetails POST returned HTTP {post_status}: {_format_asc_errors(post_resp)}"
        )


def _submit_for_review(client: AscClient, app_id: str, ver_id: str) -> None:
    _, subs_resp = client.request(
        "GET",
        f"/apps/{app_id}/reviewSubmissions",
        params={"filter[platform]": "IOS", "limit": 20},
    )
    submissions = subs_resp.get("data") or []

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
    if ready:
        sub_id = ready["id"]
        print(f"::notice::Reusing READY_FOR_REVIEW submission {sub_id}")
        _, items_resp = client.request(
            "GET",
            f"/reviewSubmissions/{sub_id}/items",
            params={"include": "appStoreVersion", "limit": 50},
        )
        for item in items_resp.get("data") or []:
            rel_ver = (
                ((item.get("relationships") or {}).get("appStoreVersion") or {}).get("data")
                or {}
            ).get("id")
            if rel_ver != ver_id:
                client.request(
                    "DELETE",
                    f"/reviewSubmissionItems/{item['id']}",
                    allow_statuses=(404, 409),
                )
    else:
        _, created = client.request(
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
        )
        sub_id = created["data"]["id"]
        print(f"::notice::Created reviewSubmission {sub_id}")

    item_status, _ = client.request(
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
        allow_statuses=(409,),
    )
    if item_status == 409:
        print(f"::notice::appStoreVersion {ver_id} already attached to submission {sub_id}")
    else:
        print(f"::notice::Added appStoreVersion {ver_id} to reviewSubmission {sub_id}")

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


def main() -> int:
    key_raw = os.environ.get("APP_STORE_CONNECT_API_KEY_P8", "")
    key_id = os.environ.get("APP_STORE_CONNECT_KEY_ID", "").strip()
    issuer_id = os.environ.get("APP_STORE_CONNECT_ISSUER_ID", "").strip()
    if not key_raw.strip() or not key_id or not issuer_id:
        print(
            "::error::Missing APP_STORE_CONNECT_API_KEY_P8, APP_STORE_CONNECT_KEY_ID, or APP_STORE_CONNECT_ISSUER_ID"
        )
        return 1

    config_path = (
        Path(__file__).resolve().parent.parent / "distribution" / "ios_release.json"
    )
    config = json.loads(config_path.read_text(encoding="utf-8"))

    app_id = str(config["appId"])
    version_override = os.environ.get("IOS_VERSION_STRING", "").strip()
    build_override = os.environ.get("IOS_BUILD_VERSION", "").strip()
    version_string = version_override or str(config["versionString"])
    build_version = build_override or str(config["buildVersion"])
    release_type = str(config.get("releaseType", "AFTER_APPROVAL"))
    locale = str(config.get("locale", "en-US"))
    whats_new = str(config["whatsNew"])
    review_notes = str(config["reviewNotes"])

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

    _ensure_localization(client, ver_id, locale, whats_new, prev_loc_attrs)
    _resolve_and_attach_build(
        client,
        app_id,
        ver_id,
        str(config.get("buildId", "")),
        build_version,
        bool(build_override),
    )
    _ensure_review_detail(client, ver_id, review_notes, prev_detail_attrs)
    _submit_for_review(client, app_id, ver_id)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
