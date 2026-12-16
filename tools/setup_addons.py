#!/usr/bin/env python3
"""Setup and verify native GDExtension binaries (godot-sqlite) outside of Git.

Populates src/addons/godot-sqlite/bin/ either from a local reusable cache
(~/.local/share/godot-addons/godot-sqlite-4.9/bin/) or by downloading the pinned
2shady4u/godot-sqlite v4.9 release archive from GitHub.

Zero third-party dependencies (Python 3 stdlib only).
"""

from __future__ import annotations

import argparse
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request
import zipfile
from pathlib import Path
from typing import Optional

REPO_ROOT = Path(__file__).resolve().parent.parent
GODOT_SQLITE_VERSION = "4.9"
GODOT_SQLITE_URL = (
    f"https://github.com/2shady4u/godot-sqlite/releases/download/"
    f"v{GODOT_SQLITE_VERSION}/addons.zip"
)
TARGET_BIN_DIR = REPO_ROOT / "src" / "addons" / "godot-sqlite" / "bin"
DEFAULT_CACHE_ROOT = Path(
    os.environ.get(
        "GODOT_ADDONS_CACHE_DIR",
        str(Path.home() / ".local" / "share" / "godot-addons"),
    )
).expanduser()
DEFAULT_CACHE_BIN = DEFAULT_CACHE_ROOT / f"godot-sqlite-{GODOT_SQLITE_VERSION}" / "bin"
KEEP_FILES = {"binaries_here.txt"}
ZIP_BIN_PREFIX = "addons/godot-sqlite/bin/"

REQUIRED_ENTRIES = (
    "libgdsqlite.macos.template_debug.framework/libgdsqlite.macos.template_debug",
    "libgdsqlite.macos.template_release.framework/libgdsqlite.macos.template_release",
    "libgdsqlite.windows.template_debug.x86_64.dll",
    "libgdsqlite.windows.template_release.x86_64.dll",
    "libgdsqlite.linux.template_debug.x86_64.so",
    "libgdsqlite.linux.template_release.x86_64.so",
    "libgdsqlite.android.template_debug.arm64.so",
    "libgdsqlite.android.template_release.arm64.so",
    "libgdsqlite.android.template_debug.x86_64.so",
    "libgdsqlite.android.template_release.x86_64.so",
    "libgdsqlite.ios.template_debug.xcframework/ios-arm64/libgdsqlite.ios.template_debug.a",
    "libgdsqlite.ios.template_release.xcframework/ios-arm64/libgdsqlite.ios.template_release.a",
    "libgdsqlite.web.template_debug.wasm32.wasm",
    "libgdsqlite.web.template_release.wasm32.wasm",
    "libgdsqlite.web.template_debug.wasm32.nothreads.wasm",
    "libgdsqlite.web.template_release.wasm32.nothreads.wasm",
    "libgodot-cpp.ios.template_debug.xcframework/ios-arm64/libgodot-cpp.ios.template_debug.arm64.a",
    "libgodot-cpp.ios.template_release.xcframework/ios-arm64/libgodot-cpp.ios.template_release.arm64.a",
)


def missing_entries(root: Path) -> list[str]:
    """Return required GDExtension binary paths missing under ``root``."""
    if not root.is_dir():
        return list(REQUIRED_ENTRIES)
    return [rel for rel in REQUIRED_ENTRIES if not (root / rel).exists()]


def copy_entry(src: Path, dst: Path) -> None:
    """Copy a file or directory, preferring APFS copy-on-write clones on macOS."""
    if sys.platform == "darwin":
        result = subprocess.run(
            ["cp", "-cR", str(src), str(dst)],
            capture_output=True,
            text=True,
        )
        if result.returncode == 0:
            return
        if dst.is_symlink() or dst.is_file():
            dst.unlink(missing_ok=True)
        elif dst.is_dir():
            shutil.rmtree(dst, ignore_errors=True)

    if src.is_symlink():
        os.symlink(os.readlink(src), dst)
    elif src.is_dir():
        shutil.copytree(src, dst, symlinks=True)
    else:
        shutil.copy2(src, dst)


def clean_bin_dir(target_dir: Path, keep_files: set[str] | None = None) -> int:
    """Remove all entries in ``target_dir`` except ``keep_files``. Returns removed count."""
    if not target_dir.exists():
        return 0
    keep = KEEP_FILES if keep_files is None else keep_files
    removed = 0
    for child in list(target_dir.iterdir()):
        if child.name in keep:
            continue
        if child.is_symlink() or child.is_file():
            child.unlink()
        elif child.is_dir():
            shutil.rmtree(child)
        removed += 1
    return removed


def populate_dir(src_dir: Path, dst_dir: Path, keep_files: set[str]) -> int:
    """Replace contents of ``dst_dir`` from ``src_dir``, preserving ``keep_files``."""
    if not src_dir.is_dir():
        raise FileNotFoundError(f"Source binary directory not found: {src_dir}")
    dst_dir.mkdir(parents=True, exist_ok=True)
    if src_dir.resolve() == dst_dir.resolve():
        raise ValueError("Source and destination directories must differ.")

    clean_bin_dir(dst_dir, keep_files)
    copied = 0
    for child in sorted(src_dir.iterdir()):
        if child.name in keep_files or child.name == ".DS_Store":
            continue
        copy_entry(child, dst_dir / child.name)
        copied += 1
    return copied


def download_and_extract_to_cache(cache_bin: Path, url: str) -> None:
    """Download ``godot-sqlite`` release archive and extract binaries into ``cache_bin``."""
    cache_bin.parent.mkdir(parents=True, exist_ok=True)
    staging_dir = Path(tempfile.mkdtemp(prefix=".staging-", dir=str(cache_bin.parent)))
    tmp_zip_fd, tmp_zip_str = tempfile.mkstemp(
        prefix=".godot-sqlite-", suffix=".zip", dir=str(cache_bin.parent)
    )
    os.close(tmp_zip_fd)
    tmp_zip = Path(tmp_zip_str)

    try:
        print(f"Downloading godot-sqlite v{GODOT_SQLITE_VERSION} from {url} ...")
        req = urllib.request.Request(
            url,
            headers={"User-Agent": "godot-pixel-project-template-setup"},
        )
        try:
            with urllib.request.urlopen(req, timeout=120) as resp, tmp_zip.open("wb") as out:
                total_hdr = resp.headers.get("Content-Length")
                total_bytes = int(total_hdr) if total_hdr and total_hdr.isdigit() else 0
                downloaded = 0
                chunk_size = 1024 * 1024
                while True:
                    chunk = resp.read(chunk_size)
                    if not chunk:
                        break
                    out.write(chunk)
                    downloaded += len(chunk)
                    if total_bytes > 0:
                        pct = int(downloaded * 100 / total_bytes)
                        mb_done = downloaded / (1024 * 1024)
                        mb_total = total_bytes / (1024 * 1024)
                        print(
                            f"\r  {mb_done:.1f} / {mb_total:.1f} MiB ({pct}%)",
                            end="",
                            flush=True,
                        )
                if total_bytes > 0:
                    print()
        except urllib.error.URLError as exc:
            raise RuntimeError(f"Failed to download {url}: {exc}") from exc

        staging_root = staging_dir.resolve()
        with zipfile.ZipFile(tmp_zip, "r") as zf:
            for info in zf.infolist():
                if info.is_dir():
                    continue
                if not info.filename.startswith(ZIP_BIN_PREFIX):
                    continue
                rel_str = info.filename[len(ZIP_BIN_PREFIX) :]
                if not rel_str:
                    continue
                rel = Path(rel_str)
                if rel.is_absolute() or ".." in rel.parts:
                    raise ValueError(f"Unsafe path in archive: {info.filename}")
                if (
                    rel.name in KEEP_FILES
                    or rel.name == ".DS_Store"
                    or "__MACOSX" in rel.parts
                ):
                    continue

                dest_path = (staging_dir / rel).resolve()
                if not dest_path.is_relative_to(staging_root):
                    raise ValueError(f"Archive path escapes staging dir: {info.filename}")
                dest_path.parent.mkdir(parents=True, exist_ok=True)

                unix_mode = info.external_attr >> 16
                if stat.S_ISLNK(unix_mode):
                    link_target = zf.read(info).decode("utf-8")
                    os.symlink(link_target, dest_path)
                else:
                    with zf.open(info, "r") as src_f, dest_path.open("wb") as dst_f:
                        shutil.copyfileobj(src_f, dst_f)
                    perm = unix_mode & 0o777
                    if perm:
                        os.chmod(dest_path, perm)

        missing = missing_entries(staging_dir)
        if missing:
            raise RuntimeError(
                f"Downloaded archive missing {len(missing)} expected entries: "
                + ", ".join(missing[:5])
            )

        if cache_bin.exists():
            shutil.rmtree(cache_bin)
        staging_dir.rename(cache_bin)
        print(f"Cached godot-sqlite v{GODOT_SQLITE_VERSION} binaries in {cache_bin}")
    except Exception:
        shutil.rmtree(staging_dir, ignore_errors=True)
        raise
    finally:
        tmp_zip.unlink(missing_ok=True)


def parse_args(argv: Optional[list[str]] = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Install, cache, or verify native GDExtension binaries (godot-sqlite).",
    )
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument(
        "--check",
        action="store_true",
        help="Verify src/addons/godot-sqlite/bin/ has all required binaries.",
    )
    mode.add_argument(
        "--clean",
        action="store_true",
        help="Remove installed binaries from src/addons/godot-sqlite/bin/ (keeps binaries_here.txt and cache).",
    )
    mode.add_argument(
        "--seed-cache",
        action="store_true",
        help="Populate local cache from existing src/addons/godot-sqlite/bin/ binaries.",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Re-populate src/addons/godot-sqlite/bin/ from cache even if already present.",
    )
    parser.add_argument(
        "--redownload",
        action="store_true",
        help="Re-download godot-sqlite archive into the local cache before installing.",
    )
    parser.add_argument(
        "--cache-dir",
        type=Path,
        default=DEFAULT_CACHE_BIN,
        help=f"Override local binary cache directory (default: {DEFAULT_CACHE_BIN}).",
    )
    return parser.parse_args(argv)


def main(argv: Optional[list[str]] = None) -> int:
    args = parse_args(argv)
    cache_bin = args.cache_dir.expanduser()

    if args.check:
        missing = missing_entries(TARGET_BIN_DIR)
        if missing:
            print(
                f"FAIL: {len(missing)}/{len(REQUIRED_ENTRIES)} godot-sqlite binaries missing "
                f"in {TARGET_BIN_DIR}:",
                file=sys.stderr,
            )
            for rel in missing:
                print(f"  - {rel}", file=sys.stderr)
            print("Run ./tools/setup_addons.py to restore them.", file=sys.stderr)
            return 1
        print(
            f"OK: All {len(REQUIRED_ENTRIES)} required godot-sqlite v{GODOT_SQLITE_VERSION} "
            f"binaries present in {TARGET_BIN_DIR}"
        )
        return 0

    if args.clean:
        removed = clean_bin_dir(TARGET_BIN_DIR, KEEP_FILES)
        print(f"Cleaned {removed} entries from {TARGET_BIN_DIR} (cache preserved at {cache_bin}).")
        return 0

    if args.seed_cache:
        missing = missing_entries(TARGET_BIN_DIR)
        if missing:
            print(
                f"Error: cannot seed cache; {len(missing)} binaries missing in {TARGET_BIN_DIR}:",
                file=sys.stderr,
            )
            for rel in missing:
                print(f"  - {rel}", file=sys.stderr)
            return 1
        copied = populate_dir(TARGET_BIN_DIR, cache_bin, KEEP_FILES)
        print(f"Seeded {copied} entries into cache: {cache_bin}")
        return 0

    if not args.force and not args.redownload and not missing_entries(TARGET_BIN_DIR):
        if missing_entries(cache_bin):
            copied = populate_dir(TARGET_BIN_DIR, cache_bin, KEEP_FILES)
            print(f"Seeded local cache ({copied} entries) at {cache_bin}")
        print(
            f"OK: All {len(REQUIRED_ENTRIES)} required godot-sqlite v{GODOT_SQLITE_VERSION} "
            f"binaries already present in {TARGET_BIN_DIR}"
        )
        return 0

    if args.redownload or missing_entries(cache_bin):
        download_and_extract_to_cache(cache_bin, GODOT_SQLITE_URL)

    copied = populate_dir(cache_bin, TARGET_BIN_DIR, KEEP_FILES)
    missing = missing_entries(TARGET_BIN_DIR)
    if missing:
        print(
            f"Error: restore incomplete; missing {len(missing)} entries: {', '.join(missing)}",
            file=sys.stderr,
        )
        return 1

    print(
        f"Installed {copied} entries ({len(REQUIRED_ENTRIES)} required checks OK) "
        f"into {TARGET_BIN_DIR} from {cache_bin}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
