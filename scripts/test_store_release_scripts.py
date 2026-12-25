#!/usr/bin/env python3
"""Unit and asset-contract tests for Google Play and App Store Connect release scripts."""

from __future__ import annotations

import hashlib
import json
import struct
import sys
import tempfile
import unittest
import zlib
from pathlib import Path
from typing import Any

SCRIPTS_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPTS_DIR.parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

import promote_play_production as play_mod  # noqa: E402
import submit_ios_production as ios_mod  # noqa: E402


def _make_png_bytes(width: int, height: int, *, color_type: int = 2) -> bytes:
    row_bytes = width * (3 if color_type == 2 else 4)
    raw_scanlines = b"\x00" + (b"\x20" * row_bytes)
    compressed = zlib.compress(raw_scanlines * height)

    def _chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    return (
        b"\x89PNG\r\n\x1a\n"
        + _chunk(b"IHDR", ihdr)
        + _chunk(b"IDAT", compressed)
        + _chunk(b"IEND", b"")
    )


class _MockPlayClient:
    def __init__(self, responses: dict[tuple[str, str], tuple[int, dict[str, Any]]]) -> None:
        self._responses = responses
        self.calls: list[dict[str, Any]] = []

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
        self.calls.append(
            {
                "method": method,
                "path": path,
                "json_body": json_body,
                "data": data,
                "headers": headers,
                "params": params,
                "upload": upload,
                "allow_statuses": allow_statuses,
            }
        )
        return self._responses.get((method, path), (200, {}))


class _MockAscClient:
    def __init__(self, handler: Any) -> None:
        self._handler = handler
        self.calls: list[dict[str, Any]] = []

    def request(
        self,
        method: str,
        path: str,
        *,
        params: dict[str, Any] | None = None,
        json_body: dict[str, Any] | None = None,
        allow_statuses: tuple[int, ...] = (),
    ) -> tuple[int, dict[str, Any]]:
        self.calls.append(
            {
                "method": method,
                "path": path,
                "params": params,
                "json_body": json_body,
                "allow_statuses": allow_statuses,
            }
        )
        return self._handler(method, path, params=params, json_body=json_body)


class StoreAssetsContractTest(unittest.TestCase):
    def test_store_listing_en_us_respects_all_limits(self) -> None:
        listing_path = REPO_ROOT / "distribution" / "store_listing" / "en-US.json"
        self.assertTrue(listing_path.exists(), f"Missing {listing_path}")
        data = json.loads(listing_path.read_text(encoding="utf-8"))

        play_cfg = data["play"]
        ios_cfg = data["ios"]
        desc = data["description"]

        self.assertGreaterEqual(len(play_cfg["title"]), 1)
        self.assertLessEqual(len(play_cfg["title"]), 30)
        self.assertGreaterEqual(len(play_cfg["shortDescription"]), 1)
        self.assertLessEqual(len(play_cfg["shortDescription"]), 80)

        self.assertGreaterEqual(len(ios_cfg["subtitle"]), 1)
        self.assertLessEqual(len(ios_cfg["subtitle"]), 30)
        self.assertLessEqual(len(ios_cfg["promotionalText"]), 170)
        self.assertGreaterEqual(len(ios_cfg["keywords"]), 1)
        self.assertLessEqual(len(ios_cfg["keywords"]), 100)

        self.assertGreaterEqual(len(desc), 1)
        self.assertLessEqual(len(desc), 4000)

        # Release notes limit check as well
        whats_new = (REPO_ROOT / "distribution" / "whatsnew" / "whatsnew-en-US").read_text(
            encoding="utf-8"
        ).strip()
        self.assertLessEqual(len(whats_new), 500)

    def test_release_screenshots_exist_and_are_opaque_rgb_with_exact_dimensions(self) -> None:
        shots_root = REPO_ROOT / "distribution" / "screenshots" / "en-US"
        android_expected_names = [
            "01_nyc_overview.png",
            "02_street_spot_details.png",
            "03_bike_corrals_filter.png",
            "04_dark_mode_night_ride.png",
            "05_sheltered_secure_parking.png",
        ]
        ios_expected_names = [
            "01_nyc_overview.png",
            "02_street_spot_details.png",
            "03_bike_corrals_filter.png",
            "04_dark_mode_night_ride.png",
        ]

        android_dir = shots_root / "android"
        self.assertEqual([p.name for p in sorted(android_dir.glob("*.png"))], android_expected_names)
        for p in sorted(android_dir.glob("*.png")):
            raw, sha = play_mod.validate_play_png(p)
            self.assertEqual(len(sha), 64)
            w, h = struct.unpack(">II", raw[16:24])
            self.assertEqual((w, h), (1080, 1920))

        iphone_dir = shots_root / "ios" / "iphone_67"
        self.assertEqual([p.name for p in sorted(iphone_dir.glob("*.png"))], ios_expected_names)
        for p in sorted(iphone_dir.glob("*.png")):
            raw, md5_hex = ios_mod.validate_ios_png(
                p, "APP_IPHONE_67", {(1260, 2736), (1290, 2796)}
            )
            self.assertEqual(len(md5_hex), 32)
            w, h = struct.unpack(">II", raw[16:24])
            self.assertEqual((w, h), (1260, 2736))

        ipad_dir = shots_root / "ios" / "ipad_pro_129"
        self.assertEqual([p.name for p in sorted(ipad_dir.glob("*.png"))], ios_expected_names)
        for p in sorted(ipad_dir.glob("*.png")):
            raw, md5_hex = ios_mod.validate_ios_png(
                p, "APP_IPAD_PRO_3GEN_129", {(2064, 2752), (2048, 2732)}
            )
            self.assertEqual(len(md5_hex), 32)
            w, h = struct.unpack(">II", raw[16:24])
            self.assertEqual((w, h), (2064, 2752))


class PlaySyncTest(unittest.TestCase):
    def test_sync_play_listing_preserves_video_and_puts_updated_copy(self) -> None:
        client = _MockPlayClient(
            {
                ("GET", "/edits/edit-1/listings/en-US"): (
                    200,
                    {"language": "en-US", "video": "https://youtu.be/abc"},
                )
            }
        )
        config = json.loads(
            (REPO_ROOT / "distribution" / "play_release.json").read_text(encoding="utf-8")
        )
        play_mod.sync_play_listing(client, REPO_ROOT, config, "edit-1", "en-US")

        put_calls = [c for c in client.calls if c["method"] == "PUT"]
        self.assertEqual(len(put_calls), 1)
        body = put_calls[0]["json_body"]
        self.assertEqual(body["video"], "https://youtu.be/abc")
        self.assertEqual(body["title"], "BikeSpot NYC")
        self.assertLessEqual(len(body["shortDescription"]), 80)

    def test_sync_play_screenshots_skips_when_sha256_matches(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            shots_dir = root / "shots"
            shots_dir.mkdir()
            png1 = _make_png_bytes(1080, 1920)
            png2 = _make_png_bytes(1080, 1920)
            (shots_dir / "01.png").write_bytes(png1)
            (shots_dir / "02.png").write_bytes(png2)
            sha1 = hashlib.sha256(png1).hexdigest()
            sha2 = hashlib.sha256(png2).hexdigest()

            client = _MockPlayClient(
                {
                    ("GET", "/edits/e1/listings/en-US/phoneScreenshots"): (
                        200,
                        {"images": [{"sha256": sha1}, {"sha256": sha2}]},
                    )
                }
            )
            play_mod.sync_play_screenshots(
                client, root, {"screenshotsDir": "shots"}, "e1", "en-US"
            )
            self.assertEqual([c["method"] for c in client.calls], ["GET"])

    def test_sync_play_screenshots_deletes_and_uploads_when_changed(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            shots_dir = root / "shots"
            shots_dir.mkdir()
            (shots_dir / "01.png").write_bytes(_make_png_bytes(1080, 1920))
            (shots_dir / "02.png").write_bytes(_make_png_bytes(1080, 1920))

            client = _MockPlayClient(
                {
                    ("GET", "/edits/e1/listings/en-US/phoneScreenshots"): (
                        200,
                        {"images": [{"sha256": "old-hash"}]},
                    )
                }
            )
            play_mod.sync_play_screenshots(
                client, root, {"screenshotsDir": "shots"}, "e1", "en-US"
            )
            self.assertEqual([c["method"] for c in client.calls], ["GET", "DELETE", "POST", "POST"])
            # Android Publisher v3 discovery: edits.images.{list,deleteall,upload} live at
            # /edits/{editId}/listings/{language}/{imageType} (no /images/ segment).
            for call in client.calls:
                self.assertEqual(call["path"], "/edits/e1/listings/en-US/phoneScreenshots")
            for post_call in client.calls[2:]:
                self.assertTrue(post_call["upload"])
                self.assertEqual(post_call["params"], {"uploadType": "media"})
                self.assertEqual(post_call["headers"], {"Content-Type": "image/png"})


class IosSyncTest(unittest.TestCase):
    def test_sync_app_info_subtitle_patches_editable_info(self) -> None:
        def handler(method: str, path: str, **kwargs: Any) -> tuple[int, dict[str, Any]]:
            if (method, path) == ("GET", "/apps/6753570808/appInfos"):
                return 200, {
                    "data": [
                        {"id": "info-live", "attributes": {"appStoreState": "READY_FOR_SALE"}},
                        {"id": "info-edit", "attributes": {"appStoreState": "PREPARE_FOR_SUBMISSION"}},
                    ]
                }
            if (method, path) == ("GET", "/appInfos/info-edit/appInfoLocalizations"):
                return 200, {
                    "data": [
                        {
                            "id": "ail-1",
                            "attributes": {
                                "locale": "en-US",
                                "subtitle": "Find bike parking in NYC",
                            },
                        }
                    ]
                }
            return 200, {}

        client = _MockAscClient(handler)
        ios_mod.sync_app_info_subtitle(
            client, "6753570808", "en-US", "NYC Bike Racks & Corrals Map"
        )
        patches = [c for c in client.calls if c["method"] == "PATCH"]
        self.assertEqual(len(patches), 1)
        self.assertEqual(patches[0]["path"], "/appInfoLocalizations/ail-1")
        self.assertEqual(
            patches[0]["json_body"]["data"]["attributes"]["subtitle"],
            "NYC Bike Racks & Corrals Map",
        )

    def test_sync_ios_screenshots_skips_when_checksums_complete_and_equal(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            iphone_dir = root / "iphone_67"
            iphone_dir.mkdir()
            png = _make_png_bytes(1260, 2736)
            (iphone_dir / "01.png").write_bytes(png)
            md5_hex = hashlib.md5(png).hexdigest()

            def handler(method: str, path: str, **kwargs: Any) -> tuple[int, dict[str, Any]]:
                return 200, {
                    "data": [
                        {
                            "id": "set-iphone",
                            "attributes": {"screenshotDisplayType": "APP_IPHONE_67"},
                            "relationships": {
                                "appScreenshots": {
                                    "data": [{"type": "appScreenshots", "id": "s1"}]
                                }
                            },
                        }
                    ],
                    "included": [
                        {
                            "type": "appScreenshots",
                            "id": "s1",
                            "attributes": {
                                "sourceFileChecksum": md5_hex,
                                "assetDeliveryState": {"state": "COMPLETE"},
                            },
                        }
                    ],
                }

            client = _MockAscClient(handler)
            ios_mod.sync_ios_screenshots(client, "loc-1", root)
            self.assertEqual([c["method"] for c in client.calls], ["GET"])

    def test_sync_ios_screenshots_uploads_polls_deletes_old_and_reorders(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            iphone_dir = root / "iphone_67"
            iphone_dir.mkdir()
            png1 = _make_png_bytes(1260, 2736)
            png2 = _make_png_bytes(1260, 2736)
            (iphone_dir / "01.png").write_bytes(png1)
            (iphone_dir / "02.png").write_bytes(png2)

            chunk_uploads: list[tuple[str, str, dict[str, str], int]] = []
            created_counter = {"n": 0}
            poll_counts = {"new-1": 0, "new-2": 0}

            def upload_chunk(method: str, url: str, headers: dict[str, str], chunk: bytes) -> None:
                chunk_uploads.append((method, url, headers, len(chunk)))

            def handler(method: str, path: str, **kwargs: Any) -> tuple[int, dict[str, Any]]:
                if method == "GET" and path.endswith("/appScreenshotSets"):
                    return 200, {
                        "data": [
                            {
                                "id": "set-iphone",
                                "attributes": {"screenshotDisplayType": "APP_IPHONE_67"},
                                "relationships": {
                                    "appScreenshots": {
                                        "data": [{"type": "appScreenshots", "id": "old-1"}]
                                    }
                                },
                            }
                        ],
                        "included": [
                            {
                                "type": "appScreenshots",
                                "id": "old-1",
                                "attributes": {
                                    "sourceFileChecksum": "stale-md5",
                                    "assetDeliveryState": {"state": "COMPLETE"},
                                },
                            }
                        ],
                    }
                if (method, path) == ("POST", "/appScreenshots"):
                    created_counter["n"] += 1
                    sid = f"new-{created_counter['n']}"
                    size = kwargs["json_body"]["data"]["attributes"]["fileSize"]
                    return 201, {
                        "data": {
                            "id": sid,
                            "attributes": {
                                "uploadOperations": [
                                    {
                                        "method": "PUT",
                                        "url": f"https://upload.example/{sid}",
                                        "offset": 0,
                                        "length": size,
                                        "requestHeaders": [
                                            {"name": "Content-Type", "value": "image/png"}
                                        ],
                                    }
                                ]
                            },
                        }
                    }
                if method == "GET" and path.startswith("/appScreenshots/"):
                    sid = path.rsplit("/", 1)[-1]
                    poll_counts[sid] += 1
                    state = "PROCESSING" if poll_counts[sid] == 1 else "COMPLETE"
                    return 200, {
                        "data": {
                            "id": sid,
                            "attributes": {"assetDeliveryState": {"state": state}},
                        }
                    }
                return 200, {}

            client = _MockAscClient(handler)
            ios_mod.sync_ios_screenshots(
                client,
                "loc-1",
                root,
                upload_chunk_fn=upload_chunk,
                sleep_fn=lambda _: None,
            )

            self.assertEqual(len(chunk_uploads), 2)
            for _, _, hdrs, _ in chunk_uploads:
                self.assertEqual(hdrs, {"Content-Type": "image/png"})
                self.assertNotIn("Authorization", hdrs)

            ops = [(c["method"], c["path"]) for c in client.calls]
            delete_idx = ops.index(("DELETE", "/appScreenshots/old-1"))
            commit_new2_idx = ops.index(("PATCH", "/appScreenshots/new-2"))
            self.assertGreater(delete_idx, commit_new2_idx)
            self.assertEqual(
                ops[-1], ("PATCH", "/appScreenshotSets/set-iphone/relationships/appScreenshots")
            )
            self.assertEqual(
                client.calls[-1]["json_body"],
                {
                    "data": [
                        {"type": "appScreenshots", "id": "new-1"},
                        {"type": "appScreenshots", "id": "new-2"},
                    ]
                },
            )

    def test_resolve_and_attach_build_polls_processing_until_valid(self) -> None:
        polls = {"n": 0}
        sleeps: list[float] = []

        def handler(method: str, path: str, **kwargs: Any) -> tuple[int, dict[str, Any]]:
            if (method, path) == ("GET", "/builds"):
                polls["n"] += 1
                state = "PROCESSING" if polls["n"] == 1 else "VALID"
                return 200, {
                    "data": [
                        {
                            "id": "build-20",
                            "attributes": {
                                "version": "20",
                                "processingState": state,
                                "usesNonExemptEncryption": False,
                            },
                        }
                    ]
                }
            return 200, {}

        client = _MockAscClient(handler)
        resolved = ios_mod._resolve_and_attach_build(
            client,
            "6753570808",
            "ver-140",
            "",
            "20",
            False,
            wait_for_build_seconds=120,
            sleep_fn=sleeps.append,
        )
        self.assertEqual(resolved, "build-20")
        self.assertEqual(polls["n"], 2)
        self.assertEqual(sleeps, [30.0])

    def test_resolve_and_attach_build_fails_fast_on_invalid(self) -> None:
        def handler(method: str, path: str, **kwargs: Any) -> tuple[int, dict[str, Any]]:
            if (method, path) == ("GET", "/builds"):
                return 200, {
                    "data": [
                        {
                            "id": "build-bad",
                            "attributes": {"version": "20", "processingState": "INVALID"},
                        }
                    ]
                }
            return 200, {}

        client = _MockAscClient(handler)
        with self.assertRaises(SystemExit) as ctx:
            ios_mod._resolve_and_attach_build(
                client,
                "6753570808",
                "ver-140",
                "",
                "20",
                False,
                wait_for_build_seconds=120,
                sleep_fn=lambda _: None,
            )
        self.assertEqual(ctx.exception.code, 1)


if __name__ == "__main__":
    unittest.main()
