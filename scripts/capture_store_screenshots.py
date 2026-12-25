#!/usr/bin/env python3
"""Capture deterministic, opaque 24-bit sRGB store screenshots for App Store & Google Play."""

from __future__ import annotations

import argparse
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

APP_ID = "com.visokolov.bikespotnyc"
DRIVER_TARGET = "scripts/screenshot_driver.dart"
DRIVER_URL = "http://127.0.0.1:8765"

IPHONE_AIR_UDID = "B8A11A39-6D31-461B-A1C0-D6511437391D"  # 1260x2736 (APP_IPHONE_67)
IPAD_PRO_13_UDID = "DA26B361-F0C3-491E-86E3-CE4A3BFF4140"  # 2064x2752 (APP_IPAD_PRO_3GEN_129)
ANDROID_AVD_NAME = "bikespot_x86"

SCENES = (
    {
        "scene": "1_overview",
        "filename": "01_nyc_overview.png",
        "appearance": "light",
        "lat": 40.7280,
        "lon": -74.0000,
        "wait_s": 6.0,
    },
    {
        "scene": "2_corral_sheet",
        "filename": "02_street_spot_details.png",
        "appearance": "light",
        "lat": 40.7425,
        "lon": -74.0042,
        "wait_s": 7.5,
    },
    {
        "scene": "3_corrals_filter",
        "filename": "03_bike_corrals_filter.png",
        "appearance": "light",
        "lat": 40.7320,
        "lon": -73.9960,
        "wait_s": 6.5,
    },
    {
        "scene": "4_dark_sheet",
        "filename": "04_dark_mode_night_ride.png",
        "appearance": "dark",
        "lat": 40.7395,
        "lon": -74.0022,
        "wait_s": 8.5,
    },
    {
        "scene": "5_sheltered_pod",
        "filename": "05_sheltered_secure_parking.png",
        "appearance": "light",
        "lat": 40.7359,
        "lon": -73.9936,
        "wait_s": 7.5,
    },
)

SWIFT_FLATTEN_RGB = r"""
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 3 else {
    fputs("Usage: flatten <src> <dst>\n", stderr)
    exit(2)
}
let srcUrl = URL(fileURLWithPath: args[1])
let dstUrl = URL(fileURLWithPath: args[2])

guard let src = CGImageSourceCreateWithURL(srcUrl as CFURL, nil),
      let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
    fputs("Failed to load image: \(args[1])\n", stderr)
    exit(1)
}

let w = img.width
let h = img.height
guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
      let ctx = CGContext(
        data: nil,
        width: w,
        height: h,
        bitsPerComponent: 8,
        bytesPerRow: w * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
      ) else {
    fputs("Failed to create sRGB CGContext\n", stderr)
    exit(1)
}

ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))

guard let outImg = ctx.makeImage(),
      let dst = CGImageDestinationCreateWithURL(dstUrl as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}

CGImageDestinationAddImage(dst, outImg, nil)
if !CGImageDestinationFinalize(dst) {
    fputs("Failed to write PNG: \(args[2])\n", stderr)
    exit(1)
}
"""


def _run(cmd: list[str], *, cwd: Path | None = None, check: bool = True) -> subprocess.CompletedProcess[str]:
    print(f"+ {' '.join(cmd)}", flush=True)
    res = subprocess.run(cmd, cwd=cwd, text=True, capture_output=True)
    if check and res.returncode != 0:
        if res.stdout:
            print(res.stdout, file=sys.stderr)
        if res.stderr:
            print(res.stderr, file=sys.stderr)
        raise subprocess.CalledProcessError(res.returncode, cmd, res.stdout, res.stderr)
    return res


def _flatten_to_opaque_rgb_png(src: Path, dst: Path) -> tuple[int, int]:
    dst.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", suffix=".swift", delete=False) as tf:
        tf.write(SWIFT_FLATTEN_RGB)
        swift_path = Path(tf.name)
    try:
        res = subprocess.run(
            ["swift", str(swift_path), str(src), str(dst)],
            capture_output=True,
            text=True,
        )
        if res.returncode != 0:
            raise RuntimeError(f"PNG flatten failed: {res.stderr or res.stdout}")
    finally:
        swift_path.unlink(missing_ok=True)

    return _verify_opaque_png(dst)


def _verify_opaque_png(path: Path) -> tuple[int, int]:
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        raise ValueError(f"{path} is not a valid PNG")
    width, height, bit_depth, color_type = struct.unpack(">IIBB", data[16:26])
    if color_type != 2 or bit_depth != 8:
        raise ValueError(
            f"{path} must be opaque 24-bit RGB PNG (got color_type={color_type}, bit_depth={bit_depth})"
        )
    print(f"Verified PNG: {path} -> {width}x{height} (RGB 24-bit, no alpha, {len(data)} bytes)")
    return width, height


def _wait_driver_ready(timeout_s: float = 120.0) -> None:
    deadline = time.monotonic() + timeout_s
    while time.monotonic() < deadline:
        try:
            with urllib.request.urlopen(f"{DRIVER_URL}/health", timeout=10.0) as resp:
                payload = json.loads(resp.read().decode("utf-8"))
                if payload.get("ready") is True:
                    print("Screenshot driver ready.")
                    return
        except (urllib.error.URLError, TimeoutError, OSError, json.JSONDecodeError):
            pass
        time.sleep(1.5)
    raise TimeoutError("Timed out waiting for screenshot driver /health readiness")


def _trigger_scene(scene_name: str) -> None:
    body = json.dumps({"scene": scene_name}).encode("utf-8")
    req = urllib.request.Request(
        f"{DRIVER_URL}/scene",
        data=body,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=90.0) as resp:
        payload = json.loads(resp.read().decode("utf-8"))
        if not payload.get("ok"):
            raise RuntimeError(f"Scene {scene_name} failed: {payload}")


def _capture_ios_target(
    repo_root: Path,
    app_path: Path,
    udid: str,
    out_dir: Path,
    expected_size: tuple[int, int],
) -> None:
    already_booted = "Booted" in subprocess.run(
        ["xcrun", "simctl", "list", "devices", udid],
        capture_output=True,
        text=True,
        check=True,
    ).stdout
    if not already_booted:
        _run(["xcrun", "simctl", "boot", udid])
    _run(["xcrun", "simctl", "bootstatus", udid, "-b"])

    try:
        _run(
            [
                "xcrun",
                "simctl",
                "status_bar",
                udid,
                "override",
                "--time",
                "9:41",
                "--dataNetwork",
                "wifi",
                "--wifiMode",
                "active",
                "--wifiBars",
                "3",
                "--cellularMode",
                "active",
                "--cellularBars",
                "4",
                "--batteryState",
                "charged",
                "--batteryLevel",
                "100",
            ]
        )
        _run(["xcrun", "simctl", "ui", udid, "appearance", "light"])
        _run(["xcrun", "simctl", "location", udid, "set", "40.7128,-74.0060"])
        _run(["xcrun", "simctl", "uninstall", udid, APP_ID], check=False)
        _run(["xcrun", "simctl", "install", udid, str(app_path)])
        _run(["xcrun", "simctl", "privacy", udid, "grant", "location-always", APP_ID])
        _run(["xcrun", "simctl", "launch", udid, APP_ID])

        _wait_driver_ready(90.0)
        time.sleep(5.0)

        with tempfile.TemporaryDirectory() as tmp_dir:
            for item in SCENES:
                _run(["xcrun", "simctl", "ui", udid, "appearance", str(item["appearance"])])
                _run(
                    [
                        "xcrun",
                        "simctl",
                        "location",
                        udid,
                        "set",
                        f"{item['lat']},{item['lon']}",
                    ]
                )
                time.sleep(1.5)
                _trigger_scene(str(item["scene"]))
                time.sleep(float(item["wait_s"]))

                raw_png = Path(tmp_dir) / str(item["filename"])
                _run(["xcrun", "simctl", "io", udid, "screenshot", str(raw_png)])
                final_png = out_dir / str(item["filename"])
                w, h = _flatten_to_opaque_rgb_png(raw_png, final_png)
                if (w, h) != expected_size:
                    raise RuntimeError(
                        f"Expected {expected_size} for {final_png}, got {(w, h)}"
                    )
    finally:
        _run(["xcrun", "simctl", "terminate", udid, APP_ID], check=False)
        _run(["xcrun", "simctl", "ui", udid, "appearance", "light"], check=False)
        _run(["xcrun", "simctl", "status_bar", udid, "clear"], check=False)
        if not already_booted:
            _run(["xcrun", "simctl", "shutdown", udid], check=False)


def capture_ios(repo_root: Path, api_keys: Path, flutter_bin: str) -> None:
    _run(
        [
            flutter_bin,
            "build",
            "ios",
            "--simulator",
            "--debug",
            "-t",
            DRIVER_TARGET,
            f"--dart-define-from-file={api_keys}",
        ],
        cwd=repo_root,
    )
    app_path = repo_root / "build" / "ios" / "iphonesimulator" / "Runner.app"
    if not app_path.exists():
        raise FileNotFoundError(f"Built simulator app not found: {app_path}")

    ios_shots_root = repo_root / "distribution" / "screenshots" / "en-US" / "ios"
    _capture_ios_target(
        repo_root,
        app_path,
        IPHONE_AIR_UDID,
        ios_shots_root / "iphone_67",
        (1260, 2736),
    )
    _capture_ios_target(
        repo_root,
        app_path,
        IPAD_PRO_13_UDID,
        ios_shots_root / "ipad_pro_129",
        (2064, 2752),
    )


def _find_android_tool(name: str) -> str:
    sdk_root = Path.home() / "Library" / "Android" / "sdk"
    candidates = [
        sdk_root / "platform-tools" / name,
        sdk_root / "emulator" / name,
        Path(shutil.which(name) or ""),
    ]
    for cand in candidates:
        if cand and cand.is_file():
            return str(cand)
    raise FileNotFoundError(f"Android SDK tool not found: {name}")


def _wait_android_boot(adb: str, timeout_s: float = 150.0) -> None:
    _run([adb, "wait-for-device"])
    deadline = time.monotonic() + timeout_s
    while time.monotonic() < deadline:
        boot = subprocess.run(
            [adb, "shell", "getprop", "sys.boot_completed"],
            capture_output=True,
            text=True,
        )
        pm = subprocess.run(
            [adb, "shell", "pm", "path", "android"],
            capture_output=True,
            text=True,
        )
        if boot.stdout.strip() == "1" and "package:" in pm.stdout:
            return
        time.sleep(2.0)
    raise TimeoutError("Android emulator boot timed out")


def _apply_android_demo_statusbar(adb: str) -> None:
    _run([adb, "shell", "settings", "put", "global", "sysui_demo_allowed", "1"], check=False)
    _run([adb, "shell", "settings", "put", "global", "sys_ui_demo_enabled", "1"], check=False)
    for cmd in (
        ["enter"],
        ["clock", "-e", "hhmm", "0941"],
        ["notifications", "-e", "visible", "false"],
        [
            "status",
            "-e",
            "location",
            "hide",
            "-e",
            "alarm",
            "hide",
            "-e",
            "bluetooth",
            "hide",
            "-e",
            "volume",
            "hide",
        ],
        ["battery", "-e", "level", "100", "-e", "plugged", "false"],
        [
            "network",
            "-e",
            "wifi",
            "show",
            "-e",
            "level",
            "4",
            "-e",
            "mobile",
            "show",
            "-e",
            "level",
            "4",
            "-e",
            "datatype",
            "none",
            "-e",
            "nosim",
            "hide",
        ],
    ):
        _run(
            [adb, "shell", "am", "broadcast", "-a", "com.android.systemui.demo", "-e", "command", *cmd],
            check=False,
        )


def capture_android(repo_root: Path, api_keys: Path, flutter_bin: str) -> None:
    adb = _find_android_tool("adb")
    emulator_bin = _find_android_tool("emulator")

    _run(
        [
            flutter_bin,
            "build",
            "apk",
            "--profile",
            "--android-skip-build-dependency-validation",
            "-t",
            DRIVER_TARGET,
            f"--dart-define-from-file={api_keys}",
        ],
        cwd=repo_root,
    )
    apk_path = repo_root / "build" / "app" / "outputs" / "flutter-apk" / "app-profile.apk"
    if not apk_path.exists():
        raise FileNotFoundError(f"Built APK not found: {apk_path}")

    devices_out = subprocess.run([adb, "devices"], capture_output=True, text=True, check=True).stdout
    has_device = any("\tdevice" in line for line in devices_out.splitlines())
    emu_proc: subprocess.Popen[str] | None = None
    if not has_device:
        print(f"+ Starting AVD {ANDROID_AVD_NAME} headless...")
        emu_proc = subprocess.Popen(
            [emulator_bin, "-avd", ANDROID_AVD_NAME, "-no-window", "-no-audio", "-no-boot-anim"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            text=True,
        )

    out_dir = repo_root / "distribution" / "screenshots" / "en-US" / "android"
    try:
        _wait_android_boot(adb)
        _run([adb, "shell", "wm", "size", "1080x1920"])
        _run([adb, "shell", "wm", "density", "420"])
        _run([adb, "shell", "cmd", "uimode", "night", "no"], check=False)
        _apply_android_demo_statusbar(adb)

        _run([adb, "shell", "input", "keyevent", "82"], check=False)
        _run([adb, "emu", "geo", "fix", "-74.0060", "40.7128"])
        _run([adb, "uninstall", APP_ID], check=False)
        _run([adb, "install", "-r", str(apk_path)])
        _run([adb, "shell", "pm", "grant", APP_ID, "android.permission.ACCESS_FINE_LOCATION"])
        _run([adb, "shell", "pm", "grant", APP_ID, "android.permission.ACCESS_COARSE_LOCATION"])
        _run([adb, "forward", "tcp:8765", "tcp:8765"])
        _run([adb, "shell", "am", "start", "-W", "-n", f"{APP_ID}/.MainActivity"])

        _wait_driver_ready(90.0)
        time.sleep(5.0)

        with tempfile.TemporaryDirectory() as tmp_dir:
            for item in SCENES:
                night_mode = "yes" if item["appearance"] == "dark" else "no"
                _run([adb, "shell", "cmd", "uimode", "night", night_mode], check=False)
                _run([adb, "emu", "geo", "fix", str(item["lon"]), str(item["lat"])])
                time.sleep(1.5)
                _trigger_scene(str(item["scene"]))
                _apply_android_demo_statusbar(adb)
                time.sleep(1.5)
                time.sleep(float(item["wait_s"]))

                raw_png = Path(tmp_dir) / str(item["filename"])
                with raw_png.open("wb") as fh:
                    subprocess.run([adb, "exec-out", "screencap", "-p"], stdout=fh, check=True)
                final_png = out_dir / str(item["filename"])
                w, h = _flatten_to_opaque_rgb_png(raw_png, final_png)
                if (w, h) != (1080, 1920):
                    raise RuntimeError(f"Expected (1080, 1920) for {final_png}, got {(w, h)}")
    finally:
        _run([adb, "shell", "am", "force-stop", APP_ID], check=False)
        _run([adb, "shell", "cmd", "uimode", "night", "no"], check=False)
        _run([adb, "shell", "am", "broadcast", "-a", "com.android.systemui.demo", "-e", "command", "exit"], check=False)
        _run([adb, "shell", "wm", "size", "reset"], check=False)
        _run([adb, "shell", "wm", "density", "reset"], check=False)
        _run([adb, "forward", "--remove", "tcp:8765"], check=False)
        if emu_proc is not None:
            _run([adb, "emu", "kill"], check=False)
            try:
                emu_proc.wait(timeout=20)
            except subprocess.TimeoutExpired:
                emu_proc.kill()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--platform",
        choices=("all", "ios", "android"),
        default="all",
        help="Target store screenshot platform(s) to capture.",
    )
    parser.add_argument(
        "--repo-root",
        type=Path,
        default=Path(__file__).resolve().parent.parent,
        help="Repository or worktree root path.",
    )
    parser.add_argument(
        "--api-keys",
        type=Path,
        default=None,
        help="Path to api_keys.json for --dart-define-from-file.",
    )
    parser.add_argument(
        "--flutter-bin",
        default="/Users/homac/dev/flutter/bin/flutter",
        help="Path to flutter executable.",
    )
    args = parser.parse_args()

    repo_root = args.repo_root.resolve()
    api_keys = args.api_keys
    if api_keys is None:
        candidate = repo_root / "api_keys.json"
        if not candidate.exists():
            candidate = Path("/Users/homac/bikespotnyc/api_keys.json")
        api_keys = candidate
    if not api_keys.exists():
        print(f"ERROR: api_keys.json not found at {api_keys}", file=sys.stderr)
        return 1

    if args.platform in ("all", "ios"):
        capture_ios(repo_root, api_keys, args.flutter_bin)
    if args.platform in ("all", "android"):
        capture_android(repo_root, api_keys, args.flutter_bin)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
