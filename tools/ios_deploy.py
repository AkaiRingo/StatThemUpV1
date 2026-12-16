#!/usr/bin/env python3
"""One-command Godot 4.8 iOS export, Xcode build/sign, install, and launch CLI.

Reads preset configuration from src/export_presets.cfg and automatically
discovers paired physical iPhones/iPads via `xcrun devicectl`.

Zero third-party dependencies (Python 3 stdlib only).
"""

from __future__ import annotations

import argparse
import configparser
import contextlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from typing import Any, Dict, Iterable, Iterator, List, Mapping, Optional, Tuple

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC_DIR = os.path.join(ROOT_DIR, "src")
EXPORT_PRESETS_PATH = os.path.join(SRC_DIR, "export_presets.cfg")
LOCAL_CONFIG_PATH = os.path.join(ROOT_DIR, ".ios_local.json")


@dataclass
class IosPreset:
    name: str
    xcodeproj_abs: str
    scheme: str
    pck_abs: str
    bundle_id: str
    team_id: str
    options_section: str = "preset.0.options"


@dataclass
class IosDevice:
    identifier: str
    udid: str
    name: str
    model: str
    os_version: str
    transport: str
    pairing_state: str
    tunnel_state: str

    @property
    def sort_key(self) -> tuple[int, int, int, str]:
        return (
            0 if self.tunnel_state == "connected" else 1,
            0 if self.transport == "wired" else 1,
            0 if self.pairing_state == "paired" else 1,
            self.name.lower(),
        )


def find_executable(candidates: Iterable[Optional[str]]) -> Optional[str]:
    for cand in candidates:
        if not cand:
            continue
        expanded = os.path.expanduser(cand)
        if os.path.isfile(expanded) and os.access(expanded, os.X_OK):
            return expanded
    return None


def find_godot_bin(override: Optional[str] = None) -> str:
    godot = find_executable(
        [
            override,
            os.environ.get("GODOT_BIN"),
            shutil.which("godot"),
            shutil.which("godot4"),
            "/Applications/Godot_mono.app/Contents/MacOS/Godot",
            "/Applications/Godot.app/Contents/MacOS/Godot",
            "~/Applications/Godot_mono.app/Contents/MacOS/Godot",
            "~/Applications/Godot.app/Contents/MacOS/Godot",
        ]
    )
    if not godot:
        raise SystemExit("Error: Godot binary not found. Pass --godot-bin or set GODOT_BIN.")
    return godot


def _unquote(value: str) -> str:
    stripped = value.strip()
    if len(stripped) >= 2 and stripped.startswith('"') and stripped.endswith('"'):
        return stripped[1:-1]
    return stripped


def parse_ios_preset(preset_name: str = "iOS") -> IosPreset:
    if not os.path.isfile(EXPORT_PRESETS_PATH):
        raise SystemExit(
            f"Error: {os.path.relpath(EXPORT_PRESETS_PATH, ROOT_DIR)} not found. "
            "Configure an iOS export preset first."
        )

    cp = configparser.RawConfigParser(strict=False)
    cp.optionxform = str  # type: ignore[assignment]
    cp.read(EXPORT_PRESETS_PATH, encoding="utf-8")

    selected_prefix: Optional[str] = None
    first_ios_prefix: Optional[str] = None

    for section in cp.sections():
        if not section.startswith("preset.") or section.endswith(".options"):
            continue
        platform_val = _unquote(cp.get(section, "platform", fallback=""))
        if platform_val != "iOS":
            continue
        if first_ios_prefix is None:
            first_ios_prefix = section
        name_val = _unquote(cp.get(section, "name", fallback=""))
        if name_val == preset_name:
            selected_prefix = section
            break

    section_prefix = selected_prefix or first_ios_prefix
    if not section_prefix:
        raise SystemExit(f"Error: No iOS preset found in {os.path.relpath(EXPORT_PRESETS_PATH, ROOT_DIR)}.")

    options_section = f"{section_prefix}.options"
    resolved_name = _unquote(cp.get(section_prefix, "name", fallback=preset_name))
    export_path_raw = _unquote(
        cp.get(section_prefix, "export_path", fallback="../build/ios/GodotProjectTemplate.xcodeproj")
    )
    xcodeproj_abs = os.path.abspath(os.path.join(SRC_DIR, export_path_raw))
    if not xcodeproj_abs.endswith(".xcodeproj"):
        xcodeproj_abs = f"{xcodeproj_abs}.xcodeproj"

    scheme = os.path.splitext(os.path.basename(xcodeproj_abs))[0]
    pck_abs = os.path.join(os.path.dirname(xcodeproj_abs), f"{scheme}.pck")
    bundle_id = _unquote(cp.get(options_section, "application/bundle_identifier", fallback=""))
    team_id = _unquote(cp.get(options_section, "application/app_store_team_id", fallback=""))

    return IosPreset(
        name=resolved_name,
        xcodeproj_abs=xcodeproj_abs,
        scheme=scheme,
        pck_abs=pck_abs,
        bundle_id=bundle_id,
        team_id=team_id,
        options_section=options_section,
    )


def load_local_config(path: str = LOCAL_CONFIG_PATH) -> Dict[str, str]:
    if not os.path.isfile(path):
        return {}
    try:
        with open(path, "r", encoding="utf-8") as f:
            raw = json.load(f)
    except Exception as exc:
        raise SystemExit(f"Error reading {os.path.relpath(path, ROOT_DIR)}: {exc}")
    if not isinstance(raw, dict):
        raise SystemExit(f"Error: Expected JSON object in {os.path.relpath(path, ROOT_DIR)}.")
    out: Dict[str, str] = {}
    for key in ("team_id", "bundle_id", "device"):
        val = raw.get(key)
        if isinstance(val, str) and val.strip():
            out[key] = val.strip()
    return out


def resolve_deploy_settings(
    args: argparse.Namespace,
    preset: IosPreset,
    local_cfg: Mapping[str, str],
    env: Optional[Mapping[str, str]] = None,
) -> Tuple[str, str, Optional[str]]:
    env_map = env if env is not None else os.environ
    team_id = (
        args.team_id
        or env_map.get("APPLE_TEAM_ID")
        or local_cfg.get("team_id")
        or preset.team_id
        or ""
    ).strip()
    bundle_id = (
        args.bundle_id
        or env_map.get("APPLE_BUNDLE_ID")
        or local_cfg.get("bundle_id")
        or preset.bundle_id
        or ""
    ).strip()
    device_raw = (
        args.device
        if args.device is not None
        else (env_map.get("IOS_DEVICE") or local_cfg.get("device") or "")
    )
    device = device_raw.strip() or None
    return team_id, bundle_id, device


def _patch_options_section(
    text: str,
    options_section: str,
    team_id: str,
    bundle_id: str,
) -> str:
    lines = text.splitlines(keepends=True)
    in_section = False
    found_section = False
    replaced_team = False
    replaced_bundle = False
    insert_at = len(lines)

    for idx, line in enumerate(lines):
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if in_section:
                insert_at = idx
                break
            in_section = stripped[1:-1] == options_section
            if in_section:
                found_section = True
            continue
        if not in_section:
            continue
        if stripped.startswith("application/app_store_team_id="):
            lines[idx] = f'application/app_store_team_id="{team_id}"\n'
            replaced_team = True
        elif stripped.startswith("application/bundle_identifier="):
            lines[idx] = f'application/bundle_identifier="{bundle_id}"\n'
            replaced_bundle = True

    if found_section:
        extra: List[str] = []
        if not replaced_team:
            extra.append(f'application/app_store_team_id="{team_id}"\n')
        if not replaced_bundle:
            extra.append(f'application/bundle_identifier="{bundle_id}"\n')
        if extra:
            lines[insert_at:insert_at] = extra
        return "".join(lines)

    out = re.sub(
        r'^application/app_store_team_id="[^"]*"$',
        f'application/app_store_team_id="{team_id}"',
        text,
        count=1,
        flags=re.MULTILINE,
    )
    out = re.sub(
        r'^application/bundle_identifier="[^"]*"$',
        f'application/bundle_identifier="{bundle_id}"',
        out,
        count=1,
        flags=re.MULTILINE,
    )
    return out


@contextlib.contextmanager
def temporary_export_preset_override(
    team_id: str,
    bundle_id: str,
    preset: IosPreset,
    presets_path: str = EXPORT_PRESETS_PATH,
) -> Iterator[None]:
    """Temporarily inject resolved team_id/bundle_id for Godot export, then restore."""
    if team_id == preset.team_id and bundle_id == preset.bundle_id:
        yield
        return

    with open(presets_path, "rb") as f:
        original_bytes = f.read()

    patched_text = _patch_options_section(
        original_bytes.decode("utf-8"),
        preset.options_section,
        team_id,
        bundle_id,
    )
    try:
        with open(presets_path, "wb") as f:
            f.write(patched_text.encode("utf-8"))
        yield
    finally:
        with open(presets_path, "wb") as f:
            f.write(original_bytes)


def discover_ios_devices() -> List[IosDevice]:
    with tempfile.TemporaryDirectory(prefix="devicectl_list_") as tmpdir:
        out_json = os.path.join(tmpdir, "devices.json")
        proc = subprocess.run(
            ["xcrun", "devicectl", "list", "devices", "--json-output", out_json],
            capture_output=True,
            text=True,
        )
        if proc.returncode != 0:
            msg = proc.stderr.strip() or proc.stdout.strip() or "xcrun devicectl failed"
            raise SystemExit(f"Error listing iOS devices: {msg}")
        with open(out_json, "r", encoding="utf-8") as f:
            payload = json.load(f)

    raw_devices = payload.get("result", {}).get("devices", [])
    devices: List[IosDevice] = []
    for dev in raw_devices:
        if not isinstance(dev, dict):
            continue
        hw: Dict[str, Any] = dev.get("hardwareProperties") or {}
        dp: Dict[str, Any] = dev.get("deviceProperties") or {}
        cp: Dict[str, Any] = dev.get("connectionProperties") or {}
        if hw.get("reality") != "physical":
            continue
        if hw.get("platform") not in ("iOS", "iPadOS"):
            continue
        udid = str(hw.get("udid") or dev.get("identifier") or "")
        if not udid:
            continue
        devices.append(
            IosDevice(
                identifier=str(dev.get("identifier") or udid),
                udid=udid,
                name=str(dp.get("name") or "iOS Device"),
                model=str(hw.get("marketingName") or hw.get("productType") or ""),
                os_version=str(dp.get("osVersionNumber") or ""),
                transport=str(cp.get("transportType") or ""),
                pairing_state=str(cp.get("pairingState") or ""),
                tunnel_state=str(cp.get("tunnelState") or ""),
            )
        )

    devices.sort(key=lambda d: d.sort_key)
    return devices


def select_device(devices: List[IosDevice], query: Optional[str]) -> IosDevice:
    if not devices:
        raise SystemExit(
            "Error: No paired physical iOS device found via `xcrun devicectl`.\n"
            "Connect your iPhone via cable (or enable Wi-Fi pairing in Xcode -> Devices and Simulators), "
            "unlock it, and confirm 'Trust This Computer'."
        )
    if not query:
        return devices[0]

    needle = query.strip().lower()
    for dev in devices:
        if dev.udid.lower() == needle or dev.identifier.lower() == needle:
            return dev
    matches = [d for d in devices if needle in d.name.lower() or needle in d.udid.lower()]
    if len(matches) == 1:
        return matches[0]
    if len(matches) > 1:
        names = ", ".join(f"{d.name} ({d.udid})" for d in matches)
        raise SystemExit(f"Error: Multiple devices match '{query}': {names}")
    raise SystemExit(f"Error: No connected/paired iPhone matching '{query}'. Run --list-devices.")


def run_step(label: str, cmd: List[str], cwd: str = ROOT_DIR) -> None:
    print(f"==> {label}")
    proc = subprocess.run(cmd, cwd=cwd)
    if proc.returncode != 0:
        raise SystemExit(proc.returncode)


def run_asset_builders() -> None:
    for tool_name in ("branding_tool.py", "art_tool.py", "vfx_tool.py", "sfx_tool.py"):
        tool_path = os.path.join(ROOT_DIR, "tools", tool_name)
        if os.path.isfile(tool_path):
            run_step(f"Building assets via tools/{tool_name}", [sys.executable, tool_path, "build"])


def cmd_list_devices() -> int:
    devices = discover_ios_devices()
    if not devices:
        print("No paired physical iOS devices found.")
        return 0
    for dev in devices:
        print(
            f"{dev.name:<22} udid={dev.udid}  iOS={dev.os_version:<7} "
            f"transport={dev.transport:<13} pairing={dev.pairing_state} tunnel={dev.tunnel_state}"
        )
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="ios_deploy.py",
        description="Export Godot iOS project/pack, build signed .app with Xcode, install, and launch on iPhone.",
    )
    parser.add_argument("--preset", default="iOS", help="Export preset name in src/export_presets.cfg (default: iOS).")
    parser.add_argument("--device", help="Target iPhone UDID or name substring (or IOS_DEVICE / .ios_local.json).")
    parser.add_argument("--list-devices", action="store_true", help="List paired physical iOS devices and exit.")
    parser.add_argument(
        "--pack-only",
        "--fast",
        dest="pack_only",
        action="store_true",
        help="Re-export only the .pck into an existing build/ios Xcode project (faster code/asset iteration).",
    )
    parser.add_argument("--build-assets", action="store_true", help="Run branding/art/vfx/sfx build before exporting.")
    parser.add_argument("--skip-import", action="store_true", help="Skip Godot --import --quit before exporting.")
    parser.add_argument("--clean", action="store_true", help="Delete previously built .app before xcodebuild.")
    parser.add_argument("--no-launch", action="store_true", help="Build and install without launching the app.")
    parser.add_argument("--console", action="store_true", help="Attach terminal console to the launched iPhone process.")
    parser.add_argument("--open-xcode", action="store_true", help="Export from Godot and open the Xcode project instead of CLI deploy.")
    parser.add_argument("--team-id", help="Override Apple Team ID (else APPLE_TEAM_ID, .ios_local.json, or export_presets.cfg).")
    parser.add_argument("--bundle-id", help="Override Bundle ID (else APPLE_BUNDLE_ID, .ios_local.json, or export_presets.cfg).")
    parser.add_argument("--godot-bin", help="Override path to Godot binary.")
    return parser


def main(argv: Optional[List[str]] = None) -> int:
    args = build_parser().parse_args(argv)

    if args.list_devices:
        return cmd_list_devices()

    preset = parse_ios_preset(args.preset)
    local_cfg = load_local_config()
    team_id, bundle_id, device_query = resolve_deploy_settings(args, preset, local_cfg)
    if not bundle_id:
        raise SystemExit(
            "Error: Missing Bundle ID.\n"
            "Set it via --bundle-id, APPLE_BUNDLE_ID, .ios_local.json, or src/export_presets.cfg."
        )
    if not team_id:
        raise SystemExit(
            "Error: Missing Apple Development Team ID.\n"
            "Provide it via one of:\n"
            "  1. --team-id <TEAM_ID>\n"
            "  2. APPLE_TEAM_ID=<TEAM_ID> environment variable\n"
            "  3. .ios_local.json (gitignored): {\"team_id\": \"<TEAM_ID>\"}\n"
            "  4. application/app_store_team_id in src/export_presets.cfg"
        )

    if args.build_assets:
        run_asset_builders()

    godot = find_godot_bin(args.godot_bin)
    if not args.skip_import:
        run_step("Importing Godot resources", [godot, "--headless", "--path", SRC_DIR, "--import", "--quit"])

    os.makedirs(os.path.dirname(preset.xcodeproj_abs), exist_ok=True)
    with temporary_export_preset_override(team_id, bundle_id, preset):
        if args.pack_only and os.path.isdir(preset.xcodeproj_abs):
            pck_rel_from_src = os.path.relpath(preset.pck_abs, SRC_DIR)
            run_step(
                f"Exporting updated .pck ({preset.name})",
                [godot, "--headless", "--path", SRC_DIR, "--export-pack", preset.name, pck_rel_from_src],
            )
        else:
            proj_rel_from_src = os.path.relpath(preset.xcodeproj_abs, SRC_DIR)
            run_step(
                f"Exporting Xcode project ({preset.name})",
                [godot, "--headless", "--path", SRC_DIR, "--export-debug", preset.name, proj_rel_from_src],
            )

    if args.open_xcode:
        run_step("Opening Xcode project", ["open", preset.xcodeproj_abs])
        return 0

    devices = discover_ios_devices()
    device = select_device(devices, device_query)
    print(f"Target device: {device.name} (UDID {device.udid}, iOS {device.os_version}, {device.transport})")

    derived_data = os.path.join(os.path.dirname(preset.xcodeproj_abs), "DerivedData")
    app_path = os.path.join(derived_data, "Build", "Products", "Debug-iphoneos", f"{preset.scheme}.app")
    if args.clean and os.path.exists(app_path):
        shutil.rmtree(app_path)

    run_step(
        f"Building & signing {preset.scheme}.app via xcodebuild",
        [
            "xcodebuild",
            "-project",
            preset.xcodeproj_abs,
            "-scheme",
            preset.scheme,
            "-configuration",
            "Debug",
            "-destination",
            f"id={device.udid}",
            "-derivedDataPath",
            derived_data,
            "-allowProvisioningUpdates",
            "CODE_SIGN_STYLE=Automatic",
            f"DEVELOPMENT_TEAM={team_id}",
            f"PRODUCT_BUNDLE_IDENTIFIER={bundle_id}",
            "build",
        ],
    )

    if not os.path.isdir(app_path):
        raise SystemExit(f"Error: Expected built app bundle missing at {app_path}")

    run_step(
        f"Installing {preset.scheme}.app onto {device.name}",
        ["xcrun", "devicectl", "device", "install", "app", "--device", device.udid, app_path],
    )

    if not args.no_launch:
        launch_cmd = ["xcrun", "devicectl", "device", "process", "launch"]
        if args.console:
            launch_cmd.append("--console")
        launch_cmd.extend(["--device", device.udid, bundle_id])
        run_step(f"Launching {bundle_id} on {device.name}", launch_cmd)

    print("Done.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
