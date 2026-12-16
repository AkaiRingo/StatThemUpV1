#!/usr/bin/env python3
"""Template initialization & project rename CLI.

Replaces template placeholders (display name, bundle ID, Apple Team ID,
Xcode scheme/assembly name, slug, creator signature, version, build number)
idempotently across project.godot, export_presets.cfg, strings.csv,
README.md, and docs/folder_structure.md.

Zero third-party dependencies (Python 3 stdlib only).
"""

from __future__ import annotations

import argparse
import csv
import difflib
import io
import os
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass
from typing import Dict, Iterable, List, Optional, Tuple

DEFAULT_ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

RE_BUNDLE_ID = re.compile(r"^[A-Za-z][A-Za-z0-9-]*(\.[A-Za-z][A-Za-z0-9-]*)+$")
RE_TEAM_ID = re.compile(r"^[A-Z0-9]{10}$")
RE_SCHEME = re.compile(r"^[A-Za-z][A-Za-z0-9_]*$")
RE_SLUG = re.compile(r"^[a-z0-9][a-z0-9-]*$")
RE_SIGNATURE = re.compile(r"^[A-Za-z0-9]{4}$")
RE_VERSION = re.compile(r"^\d+\.\d+(\.\d+)?$")
RE_BUILD_NUM = re.compile(r"^[1-9]\d*$")


@dataclass
class CurrentConfig:
    name: str
    bundle_id: str
    team_id: str
    scheme: str
    slug: str
    signature: str
    version: str
    build_number: str


def find_executable(candidates: Iterable[Optional[str]]) -> Optional[str]:
    for cand in candidates:
        if not cand:
            continue
        expanded = os.path.expanduser(cand)
        if os.path.isfile(expanded) and os.access(expanded, os.X_OK):
            return expanded
    return None


def find_godot_bin(override: Optional[str] = None) -> Optional[str]:
    return find_executable(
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


def _read_text(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def _extract_first(pattern: str, text: str, default: str = "") -> str:
    m = re.search(pattern, text, flags=re.MULTILINE)
    return m.group(1) if m else default


def read_current_config(root_dir: str) -> CurrentConfig:
    proj_path = os.path.join(root_dir, "src", "project.godot")
    presets_path = os.path.join(root_dir, "src", "export_presets.cfg")
    readme_path = os.path.join(root_dir, "README.md")

    proj_txt = _read_text(proj_path) if os.path.isfile(proj_path) else ""
    presets_txt = _read_text(presets_path) if os.path.isfile(presets_path) else ""
    readme_txt = _read_text(readme_path) if os.path.isfile(readme_path) else ""

    name = _extract_first(r'^config/name="([^"]*)"$', proj_txt, "Godot Project Template")
    version = _extract_first(r'^config/version="([^"]*)"$', proj_txt, "1.0.0")
    bundle_id = _extract_first(
        r'^application/bundle_identifier="([^"]*)"$',
        presets_txt,
        "de.example.game",
    )
    team_id = _extract_first(r'^application/app_store_team_id="([^"]*)"$', presets_txt, "")
    signature = _extract_first(r'^application/signature="([^"]*)"$', presets_txt, "GAME")
    build_number = _extract_first(r'^application/version="([^"]*)"$', presets_txt, "1")
    export_path = _extract_first(r'^export_path="([^"]*)"$', presets_txt, "../build/ios/GodotGame.xcodeproj")
    scheme = os.path.splitext(os.path.basename(export_path))[0] or "GodotGame"
    slug = _extract_first(r"^#\s+([a-z0-9][a-z0-9-]*)\s*$", readme_txt, "godot-game")

    return CurrentConfig(
        name=name,
        bundle_id=bundle_id,
        team_id=team_id,
        scheme=scheme,
        slug=slug,
        signature=signature,
        version=version,
        build_number=build_number,
    )


def derive_scheme(name: str) -> str:
    words = re.findall(r"[A-Za-z0-9]+", name)
    if not words:
        return "GodotGame"
    joined = "".join(w[0].upper() + w[1:] for w in words if w)
    if not joined or not joined[0].isalpha():
        joined = "App" + joined
    return joined


def derive_slug(name: str) -> str:
    words = [w.lower() for w in re.findall(r"[A-Za-z0-9]+", name) if w]
    return "-".join(words) if words else "godot-game"


def derive_signature(scheme: str) -> str:
    uppers = [ch for ch in scheme if ch.isupper() or ch.isdigit()]
    chars = list(uppers)
    for ch in scheme.upper():
        if ch.isalnum() and len(chars) < 4 and ch not in chars:
            chars.append(ch)
    if len(chars) < 4:
        for ch in scheme.upper():
            if ch.isalnum():
                chars.append(ch)
            if len(chars) >= 4:
                break
    while len(chars) < 4:
        chars.append("X")
    return "".join(chars[:4])


def prompt_value(label: str, default: str) -> str:
    suffix = f" [{default}]" if default else ""
    try:
        entered = input(f"{label}{suffix}: ").strip()
    except EOFError:
        raise SystemExit(
            "Error: Non-interactive stdin detected without --name. "
            "Pass --name and --bundle-id via CLI flags."
        )
    return entered if entered else default


def validate_inputs(
    name: str,
    bundle_id: str,
    team_id: Optional[str],
    scheme: str,
    slug: str,
    signature: str,
    version: str,
    build_number: str,
) -> None:
    if not name or "\n" in name or "\r" in name or '"' in name:
        raise SystemExit("Error: --name must be non-empty and cannot contain newlines or double quotes.")
    if not RE_BUNDLE_ID.fullmatch(bundle_id):
        raise SystemExit(
            f"Error: Invalid --bundle-id '{bundle_id}'. Expected reverse-DNS format like 'com.studio.mygame'."
        )
    if team_id is not None and team_id != "" and not RE_TEAM_ID.fullmatch(team_id):
        raise SystemExit(
            f"Error: Invalid --team-id '{team_id}'. Expected 10 uppercase alphanumeric characters (e.g. ABCDE12345)."
        )
    if not RE_SCHEME.fullmatch(scheme):
        raise SystemExit(
            f"Error: Invalid --scheme '{scheme}'. Expected alphanumeric/underscore identifier starting with a letter."
        )
    if not RE_SLUG.fullmatch(slug):
        raise SystemExit(
            f"Error: Invalid --slug '{slug}'. Expected lowercase kebab-case identifier (e.g. pixel-quest)."
        )
    if not RE_SIGNATURE.fullmatch(signature):
        raise SystemExit(
            f"Error: Invalid --signature '{signature}'. Expected exactly 4 alphanumeric characters (e.g. PXQT)."
        )
    if not RE_VERSION.fullmatch(version):
        raise SystemExit(
            f"Error: Invalid --version '{version}'. Expected X.Y or X.Y.Z (e.g. 1.0.0)."
        )
    if not RE_BUILD_NUM.fullmatch(build_number):
        raise SystemExit(
            f"Error: Invalid --build-number '{build_number}'. Expected positive integer (e.g. 1)."
        )


def _sub_required(pattern: str, repl: str, text: str, flags: int = re.MULTILINE) -> str:
    return re.sub(pattern, repl, text, count=1, flags=flags)


def update_project_godot(text: str, name: str, scheme: str, version: str) -> str:
    out = _sub_required(r'^config/name="[^"]*"$', f'config/name="{name}"', text)
    if re.search(r'^config/version="[^"]*"$', out, flags=re.MULTILINE):
        out = _sub_required(r'^config/version="[^"]*"$', f'config/version="{version}"', out)
    else:
        out = _sub_required(
            r'^config/name="[^"]*"$',
            f'config/name="{name}"\nconfig/version="{version}"',
            out,
        )
    out = _sub_required(r'^project/assembly_name="[^"]*"$', f'project/assembly_name="{scheme}"', out)
    return out


def update_export_presets(
    text: str,
    name: str,
    bundle_id: str,
    team_id: Optional[str],
    scheme: str,
    signature: str,
    version: str,
    build_number: str,
) -> str:
    out = _sub_required(
        r'^export_path="\.\./build/ios/[^"]+\.xcodeproj"$',
        f'export_path="../build/ios/{scheme}.xcodeproj"',
        text,
    )
    out = _sub_required(r'^application/name="[^"]*"$', f'application/name="{name}"', out)
    out = _sub_required(
        r'^application/bundle_identifier="[^"]*"$',
        f'application/bundle_identifier="{bundle_id}"',
        out,
    )
    out = _sub_required(r'^application/signature="[^"]*"$', f'application/signature="{signature}"', out)
    out = _sub_required(r'^application/short_version="[^"]*"$', f'application/short_version="{version}"', out)
    out = _sub_required(r'^application/version="[^"]*"$', f'application/version="{build_number}"', out)
    if team_id:
        out = _sub_required(
            r'^application/app_store_team_id="[^"]*"$',
            f'application/app_store_team_id="{team_id}"',
            out,
        )
    return out


def update_strings_csv(text: str, name: str) -> str:
    reader = csv.reader(io.StringIO(text))
    rows = list(reader)
    if not rows:
        return text
    updated = False
    for row in rows:
        if row and row[0] == "APP_TITLE" and len(row) > 1:
            for i in range(1, len(row)):
                row[i] = name
            updated = True
    if not updated:
        return text
    buf = io.StringIO()
    writer = csv.writer(buf, lineterminator="\n")
    writer.writerows(rows)
    return buf.getvalue()


def update_readme(text: str, slug: str) -> str:
    return re.sub(r"^#\s+.+$", f"# {slug}", text, count=1, flags=re.MULTILINE)


def update_folder_structure(text: str, slug: str) -> str:
    out = re.sub(
        r"^#\s+Ordnerstruktur\s+—\s+.+$",
        f"# Ordnerstruktur — {slug}",
        text,
        count=1,
        flags=re.MULTILINE,
    )
    out = re.sub(
        r"(```text\n)([A-Za-z0-9._-]+/)$",
        rf"\1{slug}/",
        out,
        count=1,
        flags=re.MULTILINE,
    )
    return out


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="init_project.py",
        description="Initialize / rename Godot mobile template identity across config, iOS preset, localization, and docs.",
    )
    parser.add_argument("--name", help="App display name (e.g. 'Pixel Quest'). Prompts interactively if omitted.")
    parser.add_argument("--bundle-id", help="Apple Bundle ID (e.g. de.example.pixelquest).")
    parser.add_argument("--team-id", help="10-char Apple Development Team ID (keeps current if omitted).")
    parser.add_argument("--scheme", help="Xcode scheme & assembly name (default: PascalCase from --name).")
    parser.add_argument("--slug", help="Repo/doc kebab-case slug (default: kebab-case from --name).")
    parser.add_argument("--signature", help="4-char creator code for CFBundleSignature (default: derived from scheme).")
    parser.add_argument("--version", help="Short semantic version string (e.g. 1.0.0; keeps current if omitted).")
    parser.add_argument("--build-number", help="Integer CFBundleVersion build number (keeps current if omitted).")
    parser.add_argument("--root", default=DEFAULT_ROOT_DIR, help="Project root directory (default: repository root).")
    parser.add_argument("--dry-run", action="store_true", help="Show planned diffs without modifying files.")
    parser.add_argument("--clean-build", action="store_true", help="Delete build/ directory after updating.")
    parser.add_argument("--reimport", action="store_true", help="Run Godot --headless --import --quit afterwards.")
    parser.add_argument("--godot-bin", help="Override Godot binary path when --reimport is used.")
    return parser


def main(argv: Optional[List[str]] = None) -> int:
    args = build_parser().parse_args(argv)
    root_dir = os.path.abspath(args.root)
    if not os.path.isdir(os.path.join(root_dir, "src")):
        raise SystemExit(f"Error: '{root_dir}' does not look like the Godot template root (missing src/).")

    current = read_current_config(root_dir)

    if args.name is None:
        name = prompt_value("App display name", current.name)
        default_scheme = derive_scheme(name)
        default_slug = derive_slug(name)
        default_bundle = current.bundle_id
        if "." in current.bundle_id:
            prefix = current.bundle_id.rsplit(".", 1)[0]
            default_bundle = f"{prefix}.{default_slug.replace('-', '')}"
        bundle_id = prompt_value("Bundle ID", args.bundle_id or default_bundle)
        default_team = (
            args.team_id
            if args.team_id is not None
            else (current.team_id or os.environ.get("APPLE_TEAM_ID", ""))
        )
        team_id = prompt_value("Apple Team ID (10 chars, optional)", default_team)
        scheme = prompt_value("Xcode scheme / assembly name", args.scheme or default_scheme)
        slug = prompt_value("Repo / doc slug", args.slug or default_slug)
        signature = prompt_value("4-char bundle signature", args.signature or derive_signature(scheme))
        version = prompt_value("Short version", args.version or current.version)
        build_number = prompt_value("Build number", args.build_number or current.build_number)
    else:
        name = args.name.strip()
        scheme = (args.scheme or derive_scheme(name)).strip()
        slug = (args.slug or derive_slug(name)).strip()
        bundle_id = (args.bundle_id or current.bundle_id).strip()
        team_id = args.team_id.strip() if args.team_id is not None else None
        signature = (args.signature or derive_signature(scheme)).strip()
        version = (args.version or current.version).strip()
        build_number = (args.build_number or current.build_number).strip()

    validate_inputs(name, bundle_id, team_id, scheme, slug, signature, version, build_number)

    targets: List[Tuple[str, str]] = []
    file_transforms: List[Tuple[str, Any]] = [
        (
            os.path.join(root_dir, "src", "project.godot"),
            lambda txt: update_project_godot(txt, name, scheme, version),
        ),
        (
            os.path.join(root_dir, "src", "export_presets.cfg"),
            lambda txt: update_export_presets(
                txt, name, bundle_id, team_id, scheme, signature, version, build_number
            ),
        ),
        (
            os.path.join(root_dir, "src", "assets", "localization", "strings.csv"),
            lambda txt: update_strings_csv(txt, name),
        ),
        (
            os.path.join(root_dir, "README.md"),
            lambda txt: update_readme(txt, slug),
        ),
        (
            os.path.join(root_dir, "docs", "folder_structure.md"),
            lambda txt: update_folder_structure(txt, slug),
        ),
    ]

    changed_files: List[str] = []
    unchanged_files: List[str] = []

    for abs_path, transform in file_transforms:
        if not os.path.isfile(abs_path):
            continue
        rel_path = os.path.relpath(abs_path, root_dir)
        old_text = _read_text(abs_path)
        new_text = transform(old_text)
        if new_text == old_text:
            unchanged_files.append(rel_path)
            continue
        changed_files.append(rel_path)
        targets.append((abs_path, new_text))
        if args.dry_run:
            diff = difflib.unified_diff(
                old_text.splitlines(keepends=True),
                new_text.splitlines(keepends=True),
                fromfile=f"a/{rel_path}",
                tofile=f"b/{rel_path}",
            )
            sys.stdout.writelines(diff)

    if args.dry_run:
        print(
            f"\nDry-run summary: {len(changed_files)} file(s) would change "
            f"({', '.join(changed_files) if changed_files else 'none'}), "
            f"{len(unchanged_files)} unchanged."
        )
        return 0

    for abs_path, new_text in targets:
        with open(abs_path, "w", encoding="utf-8") as f:
            f.write(new_text)

    if args.clean_build:
        build_dir = os.path.join(root_dir, "build")
        if os.path.isdir(build_dir):
            shutil.rmtree(build_dir)
            print("Removed existing build/ directory.")

    if args.reimport:
        godot = find_godot_bin(args.godot_bin)
        if not godot:
            raise SystemExit("Error: Godot binary not found for --reimport. Pass --godot-bin or set GODOT_BIN.")
        src_dir = os.path.join(root_dir, "src")
        print("==> Re-importing Godot project resources...")
        rc = subprocess.run([godot, "--headless", "--path", src_dir, "--import", "--quit"]).returncode
        if rc != 0:
            return rc

    print(
        f"Initialized project '{name}' ({bundle_id}, scheme={scheme}, slug={slug}, "
        f"sig={signature}, version={version} ({build_number}))."
    )
    print(f"Updated {len(changed_files)} file(s): {', '.join(changed_files) if changed_files else 'none'}")
    print("\nNext steps:")
    print("  1. ./tools/setup_addons.py --check")
    print("  2. Replace raw/branding/{app_icon,splash_logo}.png and run ./tools/branding_tool.py build")
    print("  3. ./tools/branding_tool.py check --godot --test")
    print("  4. ./tools/ios_deploy.py")
    return 0


if __name__ == "__main__":
    sys.exit(main())
