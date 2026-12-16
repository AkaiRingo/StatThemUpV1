#!/usr/bin/env python3
"""Unified Pixelbolt + Aseprite art pipeline CLI.

Zero third-party dependencies (Python 3 stdlib only).
"""

from __future__ import annotations

import argparse
import difflib
import json
import os
import platform
import shutil
import subprocess
import sys
from typing import Any, Dict, Iterable, List, Optional, Tuple

DEFAULT_PIXELBOLT_VERSION = "0.24.0"
ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST_PATH = os.path.join(ROOT_DIR, "pixelbolt.build.json")


def dedupe_preserve_order(items: Iterable[str]) -> List[str]:
    """Return unique non-empty strings while preserving first-seen order."""
    seen: set[str] = set()
    result: List[str] = []
    for item in items:
        if item and item not in seen:
            seen.add(item)
            result.append(item)
    return result


def find_executable(candidates: Iterable[Optional[str]]) -> Optional[str]:
    """Return the first existing executable path from candidate strings."""
    for cand in candidates:
        if not cand:
            continue
        expanded = os.path.expanduser(cand)
        if os.path.isfile(expanded) and os.access(expanded, os.X_OK):
            return expanded
    return None


def find_aseprite_bin(override: Optional[str] = None) -> Optional[str]:
    """Locate the Aseprite executable from override, env, PATH, or standard macOS/Linux paths."""
    return find_executable(
        [
            override,
            os.environ.get("ASEPRITE_BIN"),
            shutil.which("aseprite"),
            "/Applications/Aseprite.app/Contents/MacOS/aseprite",
            "~/Applications/Aseprite.app/Contents/MacOS/aseprite",
            "~/Library/Application Support/Steam/steamapps/common/Aseprite/Aseprite.app/Contents/MacOS/aseprite",
        ]
    )


def find_godot_bin(override: Optional[str] = None) -> Optional[str]:
    """Locate the Godot executable from override, env, PATH, or standard macOS app paths."""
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
        return json.load(f)


def get_pixelbolt_version(manifest: Optional[Dict[str, Any]] = None) -> str:
    """Resolve the Pixelbolt CLI version from pixelbolt.build.json, falling back to DEFAULT_PIXELBOLT_VERSION."""
    data = manifest
    if data is None and os.path.isfile(MANIFEST_PATH):
        with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
            loaded = json.load(f)
        if isinstance(loaded, dict):
            data = loaded
    if isinstance(data, dict):
        ver = data.get("pixelbolt")
        if isinstance(ver, str) and ver.strip():
            return ver.strip()
    return DEFAULT_PIXELBOLT_VERSION


def resolve_entry(manifest: Dict[str, Any], name: str) -> Dict[str, Any]:
    entries: List[Dict[str, Any]] = manifest.get("entries", [])
    for entry in entries:
        if entry.get("name") == name:
            return entry
    all_names = [str(e.get("name", "")) for e in entries]
    matches = difflib.get_close_matches(name, all_names, n=5, cutoff=0.4)
    hint = f" Similar: {', '.join(matches)}" if matches else ""
    raise SystemExit(
        f"Error: Unknown asset '{name}' in pixelbolt.build.json.{hint}\nRun `./tools/art_tool.py list` to see valid names."
    )


def entry_kind_and_paths(entry: Dict[str, Any]) -> Tuple[str, Optional[str], Optional[str], Optional[Dict[str, Any]]]:
    """Return (kind, primary_png_rel, aseprite_rel, sheet_out_dict)."""
    outputs: List[Dict[str, Any]] = entry.get("outputs", [])
    still_rel: Optional[str] = None
    sheet_rel: Optional[str] = None
    sheet_out: Optional[Dict[str, Any]] = None
    aseprite_rel: Optional[str] = None

    for out in outputs:
        if "still" in out:
            still_rel = str(out["still"])
        elif "sheet" in out:
            sheet_out = out
            fname = str(out.get("filename", f"{entry.get('name', 'asset')}.png"))
            sheet_rel = os.path.join(str(out["sheet"]), fname).replace(os.sep, "/")
        elif "aseprite" in out:
            aseprite_rel = str(out["aseprite"])

    if sheet_rel is not None:
        return ("sheet", sheet_rel, aseprite_rel, sheet_out)
    if still_rel is not None:
        return ("still", still_rel, aseprite_rel, None)
    return ("aseprite-only", None, aseprite_rel, None)


def entry_ignored_layers(entry: Dict[str, Any]) -> List[str]:
    """Return names of Aseprite layers marked visible: false in the manifest entry."""
    layers_to_ignore: List[str] = []
    for out in entry.get("outputs", []):
        if not isinstance(out, dict) or "aseprite" not in out:
            continue
        layers = out.get("layers")
        if not isinstance(layers, list):
            continue
        for layer in layers:
            if isinstance(layer, dict) and layer.get("visible") is False:
                name = layer.get("name")
                if isinstance(name, str) and name:
                    layers_to_ignore.append(name)
    return dedupe_preserve_order(layers_to_ignore)


def default_aseprite_rel(entry: Dict[str, Any]) -> str:
    _, _, asep_rel, _ = entry_kind_and_paths(entry)
    if asep_rel:
        return asep_rel
    rec = str(entry.get("file", ""))
    if rec.startswith("raw/") and rec.endswith(".pixel.json"):
        subpath = rec[len("raw/") : -len(".pixel.json")]
        return f"raw/work/{subpath}.aseprite"
    if rec.startswith("art/") and rec.endswith(".pixel.json"):
        subpath = rec[len("art/") : -len(".pixel.json")]
        return f"raw/work/{subpath}.aseprite"
    return f"raw/work/{entry['name']}.aseprite"


def is_multi_frame_entry(entry: Dict[str, Any], recipe_abs: str) -> bool:
    kind, _, _, _ = entry_kind_and_paths(entry)
    if kind == "sheet":
        return True
    if os.path.isfile(recipe_abs):
        with open(recipe_abs, "r", encoding="utf-8") as f:
            rec = json.load(f)
        if isinstance(rec.get("sheet"), dict):
            return True
        if len(rec.get("frames", [])) > 1:
            return True
    return False


def run_cmd(cmd: List[str], capture: bool = False) -> subprocess.CompletedProcess[str]:
    res = subprocess.run(
        cmd,
        cwd=ROOT_DIR,
        capture_output=capture,
        text=True,
    )
    if res.returncode != 0:
        if capture:
            if res.stdout:
                print(res.stdout, file=sys.stderr)
            if res.stderr:
                print(res.stderr, file=sys.stderr)
        raise SystemExit(res.returncode)
    return res


def run_pixelbolt(
    args: List[str],
    capture: bool = False,
    version: Optional[str] = None,
) -> subprocess.CompletedProcess[str]:
    ver = version or get_pixelbolt_version()
    return run_cmd(["npx", "-y", f"pixelbolt@{ver}"] + args, capture=capture)


def normalize_imported_recipe(
    recipe_path: str,
    multi_frame: bool,
    sheet_columns: int,
    sheet_padding: int = 0,
    sheet_scale: int = 1,
    preserve_palette_ref: Optional[str] = None,
) -> None:
    with open(recipe_path, "r", encoding="utf-8") as f:
        data = json.load(f)

    if preserve_palette_ref and isinstance(data.get("palette"), dict):
        # Keep imported colors intact; only re-attach $ref if missing, preserving $ref first.
        if "$ref" not in data["palette"]:
            new_pal: Dict[str, Any] = {"$ref": preserve_palette_ref}
            for k, v in data["palette"].items():
                new_pal[k] = v
            data["palette"] = new_pal

    if not multi_frame:
        data["animations"] = {}
    else:
        data["sheet"] = {
            "columns": sheet_columns,
            "padding": sheet_padding,
            "scale": sheet_scale,
        }

    with open(recipe_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
        f.write("\n")


def cmd_list(args: argparse.Namespace) -> None:
    manifest = load_manifest()
    entries: List[Dict[str, Any]] = manifest.get("entries", [])
    filt = (args.filter or "").strip().lower()

    rows: List[Tuple[str, str, str, str]] = []
    for entry in entries:
        name = str(entry.get("name", ""))
        rec = str(entry.get("file", ""))
        kind, png_rel, asep_rel, _ = entry_kind_and_paths(entry)
        target_str = png_rel or "(exemplar only)"
        if filt and filt not in name.lower() and filt not in rec.lower() and filt not in kind.lower():
            continue
        rows.append((name, kind, asep_rel or "-", target_str))

    if not rows:
        if filt:
            print(f"No manifest entries matching '{args.filter}'.")
        else:
            print("No manifest entries found in pixelbolt.build.json.")
        return

    w0 = max(len("NAME"), max(len(r[0]) for r in rows))
    w1 = max(len("KIND"), max(len(r[1]) for r in rows))
    w2 = max(len("ASEPRITE"), max(len(r[2]) for r in rows))
    print(f"{'NAME':<{w0}}  {'KIND':<{w1}}  {'ASEPRITE':<{w2}}  PNG OUTPUT")
    print(f"{'-' * w0}  {'-' * w1}  {'-' * w2}  {'-' * 30}")
    for r in rows:
        print(f"{r[0]:<{w0}}  {r[1]:<{w1}}  {r[2]:<{w2}}  {r[3]}")
    print(f"\nTotal: {len(rows)} entries")


def cmd_edit(args: argparse.Namespace) -> None:
    manifest = load_manifest()
    pb_ver = get_pixelbolt_version(manifest)
    entry = resolve_entry(manifest, args.name)
    asep_rel = default_aseprite_rel(entry)
    asep_abs = os.path.join(ROOT_DIR, asep_rel)

    if not os.path.isfile(asep_abs):
        print(f"{asep_rel} not found yet — building via Pixelbolt...")
        run_pixelbolt(["build", "--only", args.name], version=pb_ver)

    if not os.path.isfile(asep_abs):
        raise SystemExit(f"Error: Expected Aseprite file still missing at {asep_abs}")

    if not args.aseprite_bin and platform.system() == "Darwin":
        app_path = "/Applications/Aseprite.app"
        if os.path.isdir(app_path):
            subprocess.Popen(["open", "-a", app_path, asep_abs])
            print(f"Opened in Aseprite: {asep_rel}")
            return

    aseprite_bin = find_aseprite_bin(args.aseprite_bin)
    if not aseprite_bin:
        raise SystemExit(
            f"Error: Aseprite executable not found. Open manually: {asep_abs}"
        )
    subprocess.Popen([aseprite_bin, asep_abs])
    print(f"Launched Aseprite for: {asep_rel}")


def cmd_sync(args: argparse.Namespace) -> None:
    manifest = load_manifest()
    pb_ver = get_pixelbolt_version(manifest)
    entry = resolve_entry(manifest, args.name)
    rec_rel = str(entry["file"])
    rec_abs = os.path.join(ROOT_DIR, rec_rel)
    _, _, asep_rel, sheet_out = entry_kind_and_paths(entry)
    multi_frame = is_multi_frame_entry(entry, rec_abs)

    existing_ref: Optional[str] = None
    existing_size: Optional[str] = None
    existing_frame_count: Optional[int] = None
    existing_sheet: Dict[str, Any] = {}
    if os.path.isfile(rec_abs):
        with open(rec_abs, "r", encoding="utf-8") as f:
            old_rec = json.load(f)
        pal = old_rec.get("palette", {})
        if isinstance(pal, dict) and isinstance(pal.get("$ref"), str):
            existing_ref = str(pal["$ref"])
        size_val = old_rec.get("size")
        if (
            isinstance(size_val, list)
            and len(size_val) == 2
            and all(isinstance(v, int) and not isinstance(v, bool) and v > 0 for v in size_val)
        ):
            existing_size = f"{size_val[0]}x{size_val[1]}"
        old_frames = old_rec.get("frames", [])
        if isinstance(old_frames, list) and len(old_frames) > 0:
            existing_frame_count = len(old_frames)
        old_sheet = old_rec.get("sheet")
        if isinstance(old_sheet, dict):
            existing_sheet = old_sheet

    sheet_cols = (
        int(sheet_out["columns"])
        if (sheet_out and "columns" in sheet_out)
        else int(existing_sheet.get("columns", 4))
    )
    sheet_padding = (
        args.padding
        if args.padding is not None
        else (
            int(sheet_out["padding"])
            if (sheet_out and "padding" in sheet_out)
            else int(existing_sheet.get("padding", 0))
        )
    )
    sheet_scale = (
        int(sheet_out["scale"])
        if (sheet_out and "scale" in sheet_out)
        else int(existing_sheet.get("scale", 1))
    )

    ignored_layers = dedupe_preserve_order(
        entry_ignored_layers(entry) + (args.ignore_layer or [])
    )
    ignore_layer_args: List[str] = []
    for layer_name in ignored_layers:
        ignore_layer_args.extend(["--ignore-layer", layer_name])

    tmp_rel = os.path.join("raw", ".tmp", f"sync_{args.name}")
    tmp_abs = os.path.join(ROOT_DIR, tmp_rel)
    if os.path.exists(tmp_abs):
        shutil.rmtree(tmp_abs)
    os.makedirs(tmp_abs, exist_ok=True)

    try:
        tmp_recipe_rel = os.path.join(tmp_rel, f"{args.name}.imported.pixel.json").replace(os.sep, "/")
        tmp_recipe_abs = os.path.join(ROOT_DIR, tmp_recipe_rel)

        if args.from_png:
            src_png_abs = os.path.abspath(args.from_png)
            if not os.path.isfile(src_png_abs):
                raise SystemExit(f"Error: PNG file not found: {src_png_abs}")
            import_args = ["import", src_png_abs, "--out", tmp_recipe_rel, "--name", args.name, "--force"]
            if args.from_atlas:
                atlas_abs = os.path.abspath(args.from_atlas)
                if not os.path.isfile(atlas_abs):
                    raise SystemExit(f"Error: Atlas file not found: {atlas_abs}")
                import_args.extend(["--atlas", atlas_abs])
            elif multi_frame:
                frame_size = args.frame_size or existing_size
                frame_count = args.frames if args.frames is not None else existing_frame_count
                if not frame_size:
                    raise SystemExit(
                        "Error: Multi-frame --from-png without --from-atlas requires --frame-size WxH "
                        "(e.g. --frame-size 32x32) when no existing recipe defines 'size'."
                    )
                import_args.extend(["--frame", frame_size, "--padding", str(sheet_padding)])
                if frame_count is not None and frame_count > 0:
                    import_args.extend(["--frames", str(frame_count)])
            run_pixelbolt(import_args, version=pb_ver)
        else:
            asep_rel_resolved = asep_rel or default_aseprite_rel(entry)
            asep_abs = os.path.join(ROOT_DIR, asep_rel_resolved)
            if not os.path.isfile(asep_abs):
                raise SystemExit(
                    f"Error: Working file {asep_rel_resolved} not found. Run `./tools/art_tool.py edit {args.name}` first."
                )
            aseprite_bin = find_aseprite_bin(args.aseprite_bin)
            if not aseprite_bin:
                raise SystemExit(
                    "Error: Aseprite CLI binary not found. Pass --aseprite-bin or export PNG+JSON manually and pass --from-png."
                )

            png_tmp_rel = os.path.join(tmp_rel, f"{args.name}.png").replace(os.sep, "/")
            png_tmp_abs = os.path.join(ROOT_DIR, png_tmp_rel)

            if multi_frame:
                json_tmp_rel = os.path.join(tmp_rel, f"{args.name}.json").replace(os.sep, "/")
                json_tmp_abs = os.path.join(ROOT_DIR, json_tmp_rel)
                run_cmd(
                    [aseprite_bin, "-b", asep_abs]
                    + ignore_layer_args
                    + [
                        "--sheet",
                        png_tmp_abs,
                        "--data",
                        json_tmp_abs,
                        "--format",
                        "json-hash",
                        "--sheet-type",
                        "rows",
                        "--sheet-columns",
                        str(sheet_cols),
                        "--border-padding",
                        "0",
                        "--shape-padding",
                        str(sheet_padding),
                        "--inner-padding",
                        "0",
                        "--list-tags",
                    ]
                )
                run_pixelbolt(
                    [
                        "import",
                        png_tmp_rel,
                        "--atlas",
                        json_tmp_rel,
                        "--out",
                        tmp_recipe_rel,
                        "--name",
                        args.name,
                        "--force",
                    ],
                    version=pb_ver,
                )
            else:
                run_cmd(
                    [aseprite_bin, "-b", asep_abs]
                    + ignore_layer_args
                    + ["--save-as", png_tmp_abs]
                )
                run_pixelbolt(
                    [
                        "import",
                        png_tmp_rel,
                        "--out",
                        tmp_recipe_rel,
                        "--name",
                        args.name,
                        "--force",
                    ],
                    version=pb_ver,
                )

        normalize_imported_recipe(
            tmp_recipe_abs,
            multi_frame=multi_frame,
            sheet_columns=sheet_cols,
            sheet_padding=sheet_padding,
            sheet_scale=sheet_scale,
            preserve_palette_ref=existing_ref,
        )
        run_pixelbolt(["validate", tmp_recipe_rel], version=pb_ver)

        os.makedirs(os.path.dirname(rec_abs), exist_ok=True)
        shutil.copyfile(tmp_recipe_abs, rec_abs)
        print(f"Updated recipe: {rec_rel}")

        if not args.no_build:
            run_pixelbolt(["build", "--only", args.name], version=pb_ver)
            run_pixelbolt(["build", "--check"], version=pb_ver)
            print(f"Synced and built '{args.name}' cleanly.")
    finally:
        if not args.keep_tmp and os.path.exists(tmp_abs):
            shutil.rmtree(tmp_abs)


def cmd_studio(args: argparse.Namespace) -> None:
    manifest = load_manifest()
    pb_ver = get_pixelbolt_version(manifest)
    entry = resolve_entry(manifest, args.name)
    rec_rel = str(entry["file"])
    pb_args = ["preview", rec_rel, "--open"]
    if args.port is not None:
        pb_args.extend(["--port", str(args.port)])
    run_pixelbolt(pb_args, version=pb_ver)


def cmd_inspect(args: argparse.Namespace) -> None:
    manifest = load_manifest()
    pb_ver = get_pixelbolt_version(manifest)
    entry = resolve_entry(manifest, args.name)
    rec_rel = str(entry["file"])
    rec_abs = os.path.join(ROOT_DIR, rec_rel)
    out_dir_rel = args.out or os.path.join("raw", ".tmp", f"inspect_{args.name}")
    out_dir_abs = os.path.join(ROOT_DIR, out_dir_rel)
    os.makedirs(out_dir_abs, exist_ok=True)

    run_pixelbolt(["validate", rec_rel], version=pb_ver)
    native_out = os.path.join(out_dir_rel, f"{args.name}.frames.png").replace(os.sep, "/")
    run_pixelbolt(["inspect", rec_rel, "--out", native_out, "--native", "--diagnostics"], version=pb_ver)

    view = args.view
    anim = args.animation
    if view == "onion" and not anim:
        animations: Any = None
        if os.path.isfile(rec_abs):
            with open(rec_abs, "r", encoding="utf-8") as f:
                rec = json.load(f)
            animations = rec.get("animations")
        if isinstance(animations, dict) and animations:
            anim = str(next(iter(animations.keys())))
            print(f"No --animation specified for onion view; using first animation '{anim}'.")
        else:
            raise SystemExit(
                f"Error: '{args.name}' defines no animations in {rec_rel}; --view onion requires an animation."
            )

    if view != "color" or anim:
        suffix = f"{anim}_{view}" if anim else view
        view_out = os.path.join(out_dir_rel, f"{args.name}.{suffix}.png").replace(os.sep, "/")
        view_args = ["inspect", rec_rel, "--out", view_out, "--view", view]
        if anim:
            view_args.extend(["--animation", anim])
        run_pixelbolt(view_args, version=pb_ver)


def cmd_build(args: argparse.Namespace) -> None:
    manifest = load_manifest()
    if not manifest.get("entries"):
        print("No entries in pixelbolt.build.json yet — nothing to build.")
        return

    pb_args = ["build"]
    if args.only:
        pb_args.extend(["--only", args.only])
    if args.force:
        pb_args.append("--force")
    if args.adopt:
        pb_args.append("--adopt")
    run_pixelbolt(pb_args, version=get_pixelbolt_version(manifest))


def cmd_check(args: argparse.Namespace) -> None:
    manifest = load_manifest()
    if not manifest.get("entries"):
        print("==> Skipping Pixelbolt build --check (pixelbolt.build.json has no entries yet).")
    else:
        print("==> Checking Pixelbolt manifest & lockfile...")
        run_pixelbolt(["build", "--check"], version=get_pixelbolt_version(manifest))

    if args.godot or args.test:
        godot_bin = find_godot_bin(args.godot_bin)
        if not godot_bin:
            raise SystemExit(
                "Error: Godot executable not found. Set GODOT_BIN, add 'godot' to PATH, or pass --godot-bin."
            )
        print("==> Running Godot headless --import --quit...")
        run_cmd([godot_bin, "--headless", "--path", "src", "--import", "--quit"])
        main_scene_abs = os.path.join(ROOT_DIR, "src", "scenes", "main.tscn")
        if os.path.isfile(main_scene_abs):
            print("==> Running main.tscn smoke check...")
            run_cmd([godot_bin, "--headless", "--path", "src", "res://scenes/main.tscn", "--quit-after", "60"])
        else:
            print("==> Note: src/scenes/main.tscn not found; skipping smoke scene boot.")

        if args.test:
            gut_script_abs = os.path.join(ROOT_DIR, "src", "addons", "gut", "gut_cmdln.gd")
            if not os.path.isfile(gut_script_abs):
                raise SystemExit(
                    "Error: GUT addon not found at src/addons/gut/gut_cmdln.gd. "
                    "Install GUT into src/addons/gut/ before running `check --test`."
                )
            print("==> Running full GUT test suite...")
            gut_cmd = [
                godot_bin,
                "--headless",
                "--path",
                "src",
                "-s",
                "addons/gut/gut_cmdln.gd",
            ]
            if os.path.isfile(os.path.join(ROOT_DIR, "src", ".gutconfig.json")):
                gut_cmd.append("-gconfig=res://.gutconfig.json")
            gut_cmd.append("-gexit")
            run_cmd(gut_cmd)


def cmd_reset_aseprite(args: argparse.Namespace) -> None:
    manifest = load_manifest()
    pb_ver = get_pixelbolt_version(manifest)
    entry = resolve_entry(manifest, args.name)
    asep_rel = default_aseprite_rel(entry)
    asep_abs = os.path.join(ROOT_DIR, asep_rel)
    if os.path.isfile(asep_abs):
        os.remove(asep_abs)
        print(f"Removed old Aseprite file: {asep_rel}")
    run_pixelbolt(["build", "--only", args.name], version=pb_ver)
    print(f"Regenerated clean Aseprite working file from recipe: {asep_rel}")


TOP_LEVEL_EXAMPLES = """Beispiele:
  # Alle Assets (oder gefiltert) mit Aseprite- & PNG-Pfaden auflisten
  ./tools/art_tool.py list
  ./tools/art_tool.py list player
  ./tools/art_tool.py list icon

  # Arbeitsdatei direkt in Aseprite öffnen
  ./tools/art_tool.py edit player_sheet
  ./tools/art_tool.py edit icon_coin

  # Nach Änderungen in Aseprite: Export -> Pixelbolt-Import -> Validate -> Build
  ./tools/art_tool.py sync player_sheet
  ./tools/art_tool.py sync fx_spark
  ./tools/art_tool.py sync icon_coin

  # Alternative bei manuellem Export:
  ./tools/art_tool.py sync player_sheet --from-png export.png --from-atlas export.json

  # Im Browser-Studio prüfen oder Prüf-PNGs (Silhouette/Grayscale/Onion) erzeugen
  ./tools/art_tool.py studio player_sheet
  ./tools/art_tool.py inspect player_sheet --view silhouette
  ./tools/art_tool.py inspect player_sheet --view onion --animation walk

  # Manuell geänderte .aseprite verwerfen und frisch aus dem .pixel.json neu bauen
  ./tools/art_tool.py reset-aseprite fx_spark

  # Pixelbolt-Build gezielt anstoßen
  ./tools/art_tool.py build --only fx_spark

  # Gesamtprüfung (Pixelbolt + Godot Import + main.tscn + komplette GUT-Suite)
  ./tools/art_tool.py check --godot --test

  # Hilfe zu einem Unterbefehl anzeigen
  ./tools/art_tool.py help sync
  ./tools/art_tool.py sync --help
"""


def build_parser() -> Tuple[argparse.ArgumentParser, Dict[str, argparse.ArgumentParser]]:
    parser = argparse.ArgumentParser(
        prog="art_tool.py",
        description="Unified Aseprite + Pixelbolt workflow CLI.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=TOP_LEVEL_EXAMPLES,
    )
    sub = parser.add_subparsers(dest="command", required=False)
    subparsers_map: Dict[str, argparse.ArgumentParser] = {}

    p_list = sub.add_parser(
        "list",
        help="List manifest entries (optionally filtered).",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""Beispiele:
  ./tools/art_tool.py list
  ./tools/art_tool.py list player
  ./tools/art_tool.py list icon""",
    )
    p_list.add_argument("filter", nargs="?", help="Optional substring filter.")
    p_list.set_defaults(func=cmd_list)
    subparsers_map["list"] = p_list

    p_edit = sub.add_parser(
        "edit",
        help="Open an asset's .aseprite working file in Aseprite.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""Beispiele:
  ./tools/art_tool.py edit player_sheet
  ./tools/art_tool.py edit icon_coin""",
    )
    p_edit.add_argument("name", help="Manifest entry name.")
    p_edit.add_argument("--aseprite-bin", help="Override path to aseprite binary.")
    p_edit.set_defaults(func=cmd_edit)
    subparsers_map["edit"] = p_edit

    p_sync = sub.add_parser(
        "sync",
        help="Export edits from Aseprite -> Pixelbolt import -> validate -> rebuild PNG.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""Beispiele:
  ./tools/art_tool.py sync player_sheet
  ./tools/art_tool.py sync fx_spark
  ./tools/art_tool.py sync icon_coin
  ./tools/art_tool.py sync player_sheet --from-png export.png --from-atlas export.json
  ./tools/art_tool.py sync player_sheet --from-png sheet.png --frame-size 32x32 --frames 8""",
    )
    p_sync.add_argument("name", help="Manifest entry name.")
    p_sync.add_argument("--from-png", help="Import directly from an exported PNG instead of invoking Aseprite CLI.")
    p_sync.add_argument("--from-atlas", help="Optional JSON atlas companion for --from-png.")
    p_sync.add_argument("--frame-size", help="Frame dimensions WxH (e.g. 32x32) for --from-png sheets without --from-atlas.")
    p_sync.add_argument("--frames", type=int, help="Frame count for --from-png sheets without --from-atlas.")
    p_sync.add_argument("--padding", type=int, help="Override sheet padding (pixels) for import/export.")
    p_sync.add_argument(
        "--ignore-layer",
        action="append",
        help="Aseprite layer name to exclude during export (repeatable; manifest layers with visible=false are ignored automatically).",
    )
    p_sync.add_argument("--no-build", action="store_true", help="Update recipe & validate without running build.")
    p_sync.add_argument("--keep-tmp", action="store_true", help="Keep raw/.tmp/sync_<name>/ for inspection.")
    p_sync.add_argument("--aseprite-bin", help="Override path to aseprite binary.")
    p_sync.set_defaults(func=cmd_sync)
    subparsers_map["sync"] = p_sync

    p_studio = sub.add_parser(
        "studio",
        help="Open an asset's recipe in Pixelbolt Studio browser preview.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""Beispiele:
  ./tools/art_tool.py studio player_sheet
  ./tools/art_tool.py studio fx_spark --port 4848""",
    )
    p_studio.add_argument("name", help="Manifest entry name.")
    p_studio.add_argument("--port", type=int, help="Optional port (default 4747).")
    p_studio.set_defaults(func=cmd_studio)
    subparsers_map["studio"] = p_studio

    p_inspect = sub.add_parser(
        "inspect",
        help="Validate & render diagnostic/silhouette/onion inspection PNGs.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""Beispiele:
  ./tools/art_tool.py inspect player_sheet --view silhouette
  ./tools/art_tool.py inspect player_sheet --view grayscale
  ./tools/art_tool.py inspect player_sheet --view onion --animation walk""",
    )
    p_inspect.add_argument("name", help="Manifest entry name.")
    p_inspect.add_argument(
        "--view",
        default="color",
        choices=["color", "silhouette", "grayscale", "onion"],
        help="Pixelbolt inspection view mode.",
    )
    p_inspect.add_argument("--animation", help="Optional animation name (defaults to first recipe animation for --view onion).")
    p_inspect.add_argument("--out", help="Output folder (default raw/.tmp/inspect_<name>).")
    p_inspect.set_defaults(func=cmd_inspect)
    subparsers_map["inspect"] = p_inspect

    p_build = sub.add_parser(
        "build",
        help="Run Pixelbolt manifest build.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""Beispiele:
  ./tools/art_tool.py build
  ./tools/art_tool.py build --only fx_spark""",
    )
    p_build.add_argument("--only", help="Comma-separated entry names.")
    p_build.add_argument("--force", action="store_true", help="Overwrite hand-edited PNGs.")
    p_build.add_argument("--adopt", action="store_true", help="Adopt existing matching PNGs.")
    p_build.set_defaults(func=cmd_build)
    subparsers_map["build"] = p_build

    p_check = sub.add_parser(
        "check",
        help="Run pixelbolt build --check (optionally --godot / --test).",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""Beispiele:
  ./tools/art_tool.py check
  ./tools/art_tool.py check --godot
  ./tools/art_tool.py check --godot --test""",
    )
    p_check.add_argument("--godot", action="store_true", help="Also run Godot --import and main.tscn smoke test.")
    p_check.add_argument("--test", action="store_true", help="Also run Godot smoke check + full GUT test suite.")
    p_check.add_argument("--godot-bin", help="Override path to Godot executable.")
    p_check.set_defaults(func=cmd_check)
    subparsers_map["check"] = p_check

    p_reset = sub.add_parser(
        "reset-aseprite",
        help="Delete modified .aseprite working file and regenerate cleanly from its .pixel.json recipe.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""Beispiele:
  ./tools/art_tool.py reset-aseprite fx_spark""",
    )
    p_reset.add_argument("name", help="Manifest entry name.")
    p_reset.set_defaults(func=cmd_reset_aseprite)
    subparsers_map["reset-aseprite"] = p_reset

    p_help = sub.add_parser(
        "help",
        help="Show full help and examples (or help for a specific subcommand).",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""Beispiele:
  ./tools/art_tool.py help
  ./tools/art_tool.py help sync""",
    )
    p_help.add_argument("topic", nargs="?", help="Optional subcommand name.")
    subparsers_map["help"] = p_help

    return parser, subparsers_map


def main() -> None:
    parser, subparsers_map = build_parser()
    args = parser.parse_args()
    if args.command is None:
        parser.print_help()
        return
    if args.command == "help":
        topic = getattr(args, "topic", None)
        if topic is None:
            parser.print_help()
            return
        if topic in subparsers_map:
            subparsers_map[topic].print_help()
            return
        raise SystemExit(
            f"Error: Unknown command '{topic}'. Available: {', '.join(sorted(subparsers_map.keys()))}"
        )
    args.func(args)


if __name__ == "__main__":
    main()
