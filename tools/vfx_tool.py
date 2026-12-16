#!/usr/bin/env python3
"""Unified pixelfx VFX pipeline CLI alongside tools/art_tool.py.

Uses a global pixelfx installation (e.g. ~/.local/share/pixelfx) while keeping
project-specific custom effects in raw/vfx/ and built sheets in src/assets/vfx/.

Zero third-party dependencies (Python 3 stdlib only).
"""

from __future__ import annotations

import argparse
import contextlib
import difflib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from typing import Any, Dict, Iterable, Iterator, List, Optional

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST_PATH = os.path.join(ROOT_DIR, "vfx.build.json")


def dedupe_preserve_order(items: Iterable[str]) -> List[str]:
    seen: set[str] = set()
    out: List[str] = []
    for item in items:
        if item and item not in seen:
            seen.add(item)
            out.append(item)
    return out


def find_executable(candidates: Iterable[Optional[str]]) -> Optional[str]:
    for cand in candidates:
        if not cand:
            continue
        expanded = os.path.expanduser(cand)
        if os.path.isfile(expanded) and os.access(expanded, os.X_OK):
            return expanded
    return None


def find_node_bin(override: Optional[str] = None) -> str:
    node = find_executable(
        [
            override,
            os.environ.get("NODE_BIN"),
            shutil.which("node"),
            "/opt/homebrew/bin/node",
            "/usr/local/bin/node",
        ]
    )
    if not node:
        raise SystemExit("Error: Node.js (>= 18) binary not found. Pass --node-bin or set NODE_BIN.")
    return node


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


def load_manifest() -> Dict[str, Any]:
    if not os.path.isfile(MANIFEST_PATH):
        raise SystemExit(f"Error: Manifest not found at {MANIFEST_PATH}")
    with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
        data = json.load(f)
    if not isinstance(data, dict):
        raise SystemExit(f"Error: Invalid manifest JSON object in {MANIFEST_PATH}")
    return data


def _is_valid_pixelfx_dir(path: Optional[str]) -> Optional[str]:
    if not path:
        return None
    expanded = os.path.abspath(os.path.expanduser(path))
    if os.path.isfile(os.path.join(expanded, "package.json")) and os.path.isdir(
        os.path.join(expanded, "src", "core")
    ):
        return expanded
    return None


def resolve_pixelfx_dir(manifest: Dict[str, Any], override: Optional[str] = None) -> str:
    candidates: List[Optional[str]] = [
        override,
        os.environ.get("PIXELFX_DIR"),
    ]
    manifest_pfx = manifest.get("pixelfx")
    if isinstance(manifest_pfx, str) and manifest_pfx.strip():
        raw_pfx = manifest_pfx.strip()
        if not os.path.isabs(raw_pfx) and not raw_pfx.startswith("~"):
            candidates.append(os.path.join(ROOT_DIR, raw_pfx))
        else:
            candidates.append(raw_pfx)
    candidates.extend(
        [
            "~/.local/share/pixelfx",
            "~/tools/pixelfx",
        ]
    )
    for cand in candidates:
        valid = _is_valid_pixelfx_dir(cand)
        if valid:
            return valid

    npm_bin = find_executable([shutil.which("npm")])
    if npm_bin:
        res = subprocess.run([npm_bin, "root", "-g"], capture_output=True, text=True)
        if res.returncode == 0:
            npm_pfx = _is_valid_pixelfx_dir(os.path.join(res.stdout.strip(), "pixelfx"))
            if npm_pfx:
                return npm_pfx

    raise SystemExit(
        "Error: Global pixelfx installation not found.\n"
        "Install once via:\n"
        "  git clone --depth 1 https://github.com/patch-gg/pixelfx.git ~/.local/share/pixelfx\n"
        "Or pass --pixelfx-dir / set PIXELFX_DIR."
    )


def resolve_custom_dir(manifest: Dict[str, Any]) -> str:
    rel = str(manifest.get("custom_dir", "raw/vfx"))
    return os.path.abspath(os.path.join(ROOT_DIR, rel))


def resolve_output_dir(manifest: Dict[str, Any]) -> str:
    rel = str(manifest.get("output_dir", "src/assets/vfx"))
    return os.path.abspath(os.path.join(ROOT_DIR, rel))


def find_manifest_entry(manifest: Dict[str, Any], name: str) -> Optional[Dict[str, Any]]:
    for entry in manifest.get("entries", []):
        if isinstance(entry, dict) and entry.get("name") == name:
            return entry
    return None


def merged_entry_options(entry: Dict[str, Any], extra_opts_json: Optional[str] = None) -> Dict[str, Any]:
    opts: Dict[str, Any] = {}
    raw_opts = entry.get("options")
    if isinstance(raw_opts, dict):
        opts.update(raw_opts)
    if "palette" in entry and entry["palette"] is not None:
        opts["palette"] = entry["palette"]
    if extra_opts_json:
        parsed = json.loads(extra_opts_json)
        if not isinstance(parsed, dict):
            raise SystemExit("Error: --opts must decode to a JSON object.")
        opts.update(parsed)
    return opts


def run_cmd(cmd: List[str], cwd: str = ROOT_DIR) -> int:
    proc = subprocess.run(cmd, cwd=cwd)
    return proc.returncode


def custom_effect_ids(custom_dir: str) -> List[str]:
    if not os.path.isdir(custom_dir):
        return []
    ids: List[str] = []
    for fname in sorted(os.listdir(custom_dir)):
        if fname.endswith(".js") and not fname.startswith("_"):
            ids.append(f"custom/{fname[:-3]}")
    return ids


@contextlib.contextmanager
def staged_pixelfx_workspace(pixelfx_dir: str, custom_dir: str) -> Iterator[str]:
    """Create a temporary pixelfx workspace linking global core/fx plus project raw/vfx/."""
    with tempfile.TemporaryDirectory(prefix="pixelfx_stage_") as stage:
        shutil.copy2(os.path.join(pixelfx_dir, "package.json"), os.path.join(stage, "package.json"))
        shutil.copytree(os.path.join(pixelfx_dir, "tools"), os.path.join(stage, "tools"))

        stage_src = os.path.join(stage, "src")
        stage_fx = os.path.join(stage_src, "fx")
        stage_custom = os.path.join(stage_fx, "custom")
        os.makedirs(stage_custom, exist_ok=True)

        os.symlink(os.path.join(pixelfx_dir, "src", "core"), os.path.join(stage_src, "core"))

        builtin_fx_dir = os.path.join(pixelfx_dir, "src", "fx")
        if os.path.isdir(builtin_fx_dir):
            for item in sorted(os.listdir(builtin_fx_dir)):
                if item == "custom":
                    continue
                src_item = os.path.join(builtin_fx_dir, item)
                if os.path.isdir(src_item):
                    os.symlink(src_item, os.path.join(stage_fx, item))

        if os.path.isdir(custom_dir):
            for fname in sorted(os.listdir(custom_dir)):
                if fname.endswith(".js"):
                    shutil.copy2(os.path.join(custom_dir, fname), os.path.join(stage_custom, fname))

        yield stage


def cmd_list(args: argparse.Namespace) -> int:
    manifest = load_manifest()
    if args.manifest:
        entries: List[Dict[str, Any]] = [e for e in manifest.get("entries", []) if isinstance(e, dict)]
        if not entries:
            print("No manifest entries found in vfx.build.json.")
            return 0
        out_dir_rel = str(manifest.get("output_dir", "src/assets/vfx"))
        for entry in entries:
            name = str(entry.get("name", ""))
            effect = str(entry.get("effect", ""))
            fps = entry.get("fps", "meta")
            seed = entry.get("seed", "meta")
            print(f"{name:<24} {effect:<28} fps={fps:<6} seed={seed:<6} -> {out_dir_rel}/{name}.png")
        return 0

    node = find_node_bin(args.node_bin)
    pixelfx_dir = resolve_pixelfx_dir(manifest, args.pixelfx_dir)
    custom_dir = resolve_custom_dir(manifest)
    with staged_pixelfx_workspace(pixelfx_dir, custom_dir) as stage:
        list_mjs = os.path.join(stage, "tools", "list.mjs")
        return run_cmd([node, list_mjs, *args.query], cwd=stage)


def cmd_new(args: argparse.Namespace) -> int:
    manifest = load_manifest()
    raw_name = args.effect_id.strip()
    if raw_name.startswith("custom/"):
        raw_name = raw_name[len("custom/") :]
    if not re.fullmatch(r"[a-z0-9-]+", raw_name):
        raise SystemExit(
            f"Error: Invalid effect name '{args.effect_id}'. Use kebab-case like 'my-burst' or 'custom/my-burst'."
        )

    custom_dir = resolve_custom_dir(manifest)
    dest_file = os.path.join(custom_dir, f"{raw_name}.js")
    if os.path.exists(dest_file):
        raise SystemExit(f"Error: Custom effect already exists at {os.path.relpath(dest_file, ROOT_DIR)}")

    node = find_node_bin(args.node_bin)
    pixelfx_dir = resolve_pixelfx_dir(manifest, args.pixelfx_dir)
    with staged_pixelfx_workspace(pixelfx_dir, custom_dir) as stage:
        new_mjs = os.path.join(stage, "tools", "new.mjs")
        cmd = [node, new_mjs, f"custom/{raw_name}"]
        if args.loop:
            cmd.append("--loop")
        rc = run_cmd(cmd, cwd=stage)
        if rc != 0:
            return rc
        generated = os.path.join(stage, "src", "fx", "custom", f"{raw_name}.js")
        if not os.path.isfile(generated):
            raise SystemExit(f"Error: Expected generated effect missing at {generated}")
        os.makedirs(custom_dir, exist_ok=True)
        shutil.copy2(generated, dest_file)
    print(f"Created custom effect: {os.path.relpath(dest_file, ROOT_DIR)}")
    return 0


def cmd_preview(args: argparse.Namespace) -> int:
    manifest = load_manifest()
    node = find_node_bin(args.node_bin)
    pixelfx_dir = resolve_pixelfx_dir(manifest, args.pixelfx_dir)
    custom_dir = resolve_custom_dir(manifest)

    entry = find_manifest_entry(manifest, args.target)
    effect_id = str(entry["effect"]) if entry else args.target
    out_dir = os.path.join(ROOT_DIR, "raw", ".tmp", "vfx")
    os.makedirs(out_dir, exist_ok=True)

    with staged_pixelfx_workspace(pixelfx_dir, custom_dir) as stage:
        render_mjs = os.path.join(stage, "tools", "render.mjs")
        cmd = [node, render_mjs, effect_id, "--out", out_dir]
        fps = args.fps if args.fps is not None else (entry.get("fps") if entry else None)
        seed = args.seed if args.seed is not None else (entry.get("seed") if entry else None)
        if fps is not None:
            cmd.extend(["--fps", str(fps)])
        if seed is not None:
            cmd.extend(["--seed", str(seed)])
        if args.scale is not None:
            cmd.extend(["--scale", str(args.scale)])
        if args.gif:
            cmd.append("--gif")
        if args.mp4:
            cmd.append("--mp4")
        if args.all:
            cmd.append("--all")
        if entry and entry.get("no_actor", False):
            cmd.append("--no-actor")
        opts = merged_entry_options(entry or {}, args.opts)
        if opts:
            cmd.extend(["--opts", json.dumps(opts)])

        rc = run_cmd(cmd, cwd=stage)
    if rc == 0:
        print(f"Preview written under {os.path.relpath(out_dir, ROOT_DIR)}")
    return rc


def build_entry(
    node: str,
    stage_dir: str,
    output_dir: str,
    entry: Dict[str, Any],
) -> None:
    name = str(entry.get("name", "")).strip()
    effect = str(entry.get("effect", "")).strip()
    if not name or not effect or "/" not in effect:
        raise SystemExit(f"Error: Invalid vfx.build.json entry: {entry}")

    render_mjs = os.path.join(stage_dir, "tools", "render.mjs")
    effect_stem = effect.split("/", 1)[1]

    with tempfile.TemporaryDirectory(prefix="pixelfx_build_") as tmpdir:
        cmd = [node, render_mjs, effect, "--sheet", "--out", tmpdir]
        if entry.get("fps") is not None:
            cmd.extend(["--fps", str(entry["fps"])])
        if entry.get("seed") is not None:
            cmd.extend(["--seed", str(entry["seed"])])
        if entry.get("no_actor", False) or entry.get("actor") is False:
            cmd.append("--no-actor")
        opts = merged_entry_options(entry)
        if opts:
            cmd.extend(["--opts", json.dumps(opts)])

        proc = subprocess.run(cmd, cwd=stage_dir)
        if proc.returncode != 0:
            raise SystemExit(proc.returncode)

        rendered_dir = os.path.join(tmpdir, *effect.split("/"))
        src_png = os.path.join(rendered_dir, f"{effect_stem}.png")
        src_json = os.path.join(rendered_dir, f"{effect_stem}.json")
        if not os.path.isfile(src_png) or not os.path.isfile(src_json):
            raise SystemExit(
                f"Error: Expected sheet outputs missing for '{name}' ({effect}): {src_png}, {src_json}"
            )

        os.makedirs(output_dir, exist_ok=True)
        dst_png = os.path.join(output_dir, f"{name}.png")
        dst_json = os.path.join(output_dir, f"{name}.json")
        shutil.copy2(src_png, dst_png)

        with open(src_json, "r", encoding="utf-8") as f:
            sheet_data = json.load(f)
        if not isinstance(sheet_data, dict):
            raise SystemExit(f"Error: Invalid sheet JSON generated for '{name}'")
        meta = sheet_data.setdefault("meta", {})
        if isinstance(meta, dict):
            meta["image"] = f"{name}.png"
        with open(dst_json, "w", encoding="utf-8") as f:
            json.dump(sheet_data, f, indent=1)
            f.write("\n")

        print(
            f"Built '{name}' ({effect}) -> "
            f"{os.path.relpath(dst_png, ROOT_DIR)}, {os.path.relpath(dst_json, ROOT_DIR)}"
        )


def cmd_build(args: argparse.Namespace) -> int:
    manifest = load_manifest()
    entries: List[Dict[str, Any]] = [e for e in manifest.get("entries", []) if isinstance(e, dict)]
    if not entries:
        print("No entries in vfx.build.json yet — nothing to build.")
        return 0

    if args.only:
        entry = find_manifest_entry(manifest, args.only)
        if entry is None:
            names = [str(e.get("name", "")) for e in entries]
            matches = difflib.get_close_matches(args.only, names, n=5, cutoff=0.4)
            hint = f" Similar: {', '.join(matches)}" if matches else ""
            raise SystemExit(f"Error: Unknown VFX manifest entry '{args.only}'.{hint}")
        selected = [entry]
    else:
        selected = entries

    node = find_node_bin(args.node_bin)
    pixelfx_dir = resolve_pixelfx_dir(manifest, args.pixelfx_dir)
    custom_dir = resolve_custom_dir(manifest)
    output_dir = resolve_output_dir(manifest)
    with staged_pixelfx_workspace(pixelfx_dir, custom_dir) as stage:
        for entry in selected:
            build_entry(node, stage, output_dir, entry)
    return 0


def validate_import_file(import_path: str) -> List[str]:
    issues: List[str] = []
    with open(import_path, "r", encoding="utf-8") as f:
        text = f.read()
    if "mipmaps/generate=false" not in text:
        issues.append(f"{os.path.relpath(import_path, ROOT_DIR)}: expected mipmaps/generate=false")
    if "compress/mode=0" not in text:
        issues.append(f"{os.path.relpath(import_path, ROOT_DIR)}: expected compress/mode=0")
    return issues


def validate_built_outputs(manifest: Dict[str, Any], output_dir: str) -> List[str]:
    issues: List[str] = []
    entries: List[Dict[str, Any]] = [e for e in manifest.get("entries", []) if isinstance(e, dict)]
    for entry in entries:
        name = str(entry.get("name", "")).strip()
        png_path = os.path.join(output_dir, f"{name}.png")
        json_path = os.path.join(output_dir, f"{name}.json")
        if not os.path.isfile(png_path) or os.path.getsize(png_path) == 0:
            issues.append(f"Missing or empty PNG for '{name}': {os.path.relpath(png_path, ROOT_DIR)}")
        if not os.path.isfile(json_path):
            issues.append(f"Missing JSON for '{name}': {os.path.relpath(json_path, ROOT_DIR)}")
            continue
        try:
            with open(json_path, "r", encoding="utf-8") as f:
                data = json.load(f)
        except Exception as exc:
            issues.append(f"Invalid JSON in {os.path.relpath(json_path, ROOT_DIR)}: {exc}")
            continue

        if not isinstance(data, dict):
            issues.append(f"{os.path.relpath(json_path, ROOT_DIR)}: root must be a JSON object")
            continue
        frames = data.get("frames")
        if not isinstance(frames, list) or not frames:
            issues.append(f"{os.path.relpath(json_path, ROOT_DIR)}: 'frames' must be a non-empty list")
        meta = data.get("meta")
        if not isinstance(meta, dict):
            issues.append(f"{os.path.relpath(json_path, ROOT_DIR)}: missing 'meta' object")
            continue
        if meta.get("image") != f"{name}.png":
            issues.append(
                f"{os.path.relpath(json_path, ROOT_DIR)}: meta.image is '{meta.get('image')}', expected '{name}.png'"
            )
        pfx = meta.get("pixelfx")
        if not isinstance(pfx, dict):
            issues.append(f"{os.path.relpath(json_path, ROOT_DIR)}: missing 'meta.pixelfx'")
        else:
            for req_key in ("fps", "frames", "frameSize", "pivot"):
                if req_key not in pfx:
                    issues.append(
                        f"{os.path.relpath(json_path, ROOT_DIR)}: missing 'meta.pixelfx.{req_key}'"
                    )

        import_path = f"{png_path}.import"
        if os.path.isfile(import_path):
            issues.extend(validate_import_file(import_path))
    return issues


def cmd_check(args: argparse.Namespace) -> int:
    manifest = load_manifest()
    node = find_node_bin(args.node_bin)
    pixelfx_dir = resolve_pixelfx_dir(manifest, args.pixelfx_dir)
    custom_dir = resolve_custom_dir(manifest)
    output_dir = resolve_output_dir(manifest)

    entries: List[Dict[str, Any]] = [e for e in manifest.get("entries", []) if isinstance(e, dict)]
    with staged_pixelfx_workspace(pixelfx_dir, custom_dir) as stage:
        check_mjs = os.path.join(stage, "tools", "check.mjs")
        if args.all_effects:
            print("==> Running pixelfx check.mjs across all library effects...")
            rc = run_cmd([node, check_mjs], cwd=stage)
            if rc != 0:
                return rc
        else:
            target_ids = dedupe_preserve_order(
                [*custom_effect_ids(custom_dir), *(str(e.get("effect", "")) for e in entries)]
            )
            if target_ids:
                print(f"==> Running pixelfx check.mjs for: {', '.join(target_ids)}")
                rc = run_cmd([node, check_mjs, *target_ids], cwd=stage)
                if rc != 0:
                    return rc
            else:
                print("==> Skipping pixelfx check.mjs (no custom effects or vfx.build.json entries).")

    print("==> Validating vfx.build.json outputs...")
    issues = validate_built_outputs(manifest, output_dir)
    if issues:
        for issue in issues:
            print(f"ERROR: {issue}", file=sys.stderr)
        return 1
    print(f"Validated {len(entries)} VFX manifest entr{'y' if len(entries) == 1 else 'ies'}.")

    if args.godot or args.test:
        godot = find_godot_bin(args.godot_bin)
        if not godot:
            raise SystemExit("Error: Godot binary not found. Pass --godot-bin or set GODOT_BIN.")
        src_dir = os.path.join(ROOT_DIR, "src")

        print("==> Running Godot headless --import --quit...")
        rc = run_cmd([godot, "--headless", "--path", src_dir, "--import", "--quit"])
        if rc != 0:
            return rc

        post_issues = validate_built_outputs(manifest, output_dir)
        if post_issues:
            for issue in post_issues:
                print(f"ERROR: {issue}", file=sys.stderr)
            return 1

        print("==> Running main.tscn smoke check...")
        rc = run_cmd([godot, "--headless", "--path", src_dir, "res://scenes/main.tscn", "--quit-after", "60"])
        if rc != 0:
            return rc

        if args.test:
            gut_script = os.path.join(src_dir, "addons", "gut", "gut_cmdln.gd")
            if not os.path.isfile(gut_script):
                raise SystemExit(
                    f"Error: GUT test runner not found at {os.path.relpath(gut_script, ROOT_DIR)}."
                )
            print("==> Running full GUT test suite...")
            rc = run_cmd(
                [
                    godot,
                    "--headless",
                    "--path",
                    src_dir,
                    "-s",
                    "addons/gut/gut_cmdln.gd",
                    "-gconfig=res://.gutconfig.json",
                    "-gexit",
                ]
            )
            if rc != 0:
                return rc

    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="vfx_tool.py",
        description="Wrapper for global pixelfx VFX authoring, previewing, sheet building, and Godot verification.",
    )
    parser.add_argument("--pixelfx-dir", help="Override path to global pixelfx installation.")
    parser.add_argument("--node-bin", help="Override path to Node.js (>= 18) binary.")
    parser.add_argument("--godot-bin", help="Override path to Godot binary for check --godot/--test.")

    sub = parser.add_subparsers(dest="command", required=True)

    p_list = sub.add_parser("list", help="List pixelfx library effects or vfx.build.json entries.")
    p_list.add_argument("query", nargs="*", help="Optional search words (forwarded to pixelfx list.mjs).")
    p_list.add_argument("--manifest", action="store_true", help="List configured entries in vfx.build.json.")
    p_list.set_defaults(func=cmd_list)

    p_new = sub.add_parser("new", help="Scaffold a new custom pixelfx effect script under raw/vfx/.")
    p_new.add_argument("effect_id", help="Effect name in kebab-case (e.g. my-burst or custom/my-burst).")
    p_new.add_argument("--loop", action="store_true", help="Scaffold a seamless looping effect.")
    p_new.set_defaults(func=cmd_new)

    p_prev = sub.add_parser("preview", help="Render contact sheet / GIF / MP4 into raw/.tmp/vfx/.")
    p_prev.add_argument("target", help="Manifest entry name (vfx.build.json) or pixelfx id/pattern.")
    p_prev.add_argument("--gif", action="store_true", help="Also export animated GIF.")
    p_prev.add_argument("--mp4", action="store_true", help="Also export MP4 video.")
    p_prev.add_argument("--all", action="store_true", help="Include every frame in contact.png.")
    p_prev.add_argument("--scale", type=int, help="Upscale factor for GIF/MP4.")
    p_prev.add_argument("--fps", type=int, help="Override render FPS.")
    p_prev.add_argument("--seed", type=int, help="Override RNG seed.")
    p_prev.add_argument("--opts", help="JSON object of effect options (e.g. '{\"palette\": [...]}').")
    p_prev.set_defaults(func=cmd_preview)

    p_build = sub.add_parser("build", help="Render configured vfx.build.json sprite sheets into src/assets/vfx/.")
    p_build.add_argument("--only", help="Build only the named entry from vfx.build.json.")
    p_build.set_defaults(func=cmd_build)

    p_chk = sub.add_parser("check", help="Validate custom/manifest effects, sheet outputs, and optional Godot checks.")
    p_chk.add_argument("--all-effects", action="store_true", help="Run pixelfx check.mjs across all library effects.")
    p_chk.add_argument("--godot", action="store_true", help="Run Godot --import --quit and main.tscn smoke check.")
    p_chk.add_argument("--test", action="store_true", help="Run full GUT unit test suite (implies --godot).")
    p_chk.set_defaults(func=cmd_check)

    return parser


def main(argv: Optional[List[str]] = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    return int(args.func(args))


if __name__ == "__main__":
    sys.exit(main())
