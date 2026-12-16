#!/usr/bin/env python3
"""App-Icon & Launch-Screen branding pipeline CLI (pure Python stdlib).

Reads raw/branding/{app_icon,splash_logo}.png + branding.build.json, generates
opaque RGB iOS/App-Store icon PNGs (color_type=2, no alpha) and crisp pixel
splash logos (@2x/@3x) in src/assets/branding/, and validates project.godot /
export_presets.cfg integration.

Zero third-party dependencies (Python 3 stdlib only).
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import zlib
from typing import Any, Dict, Iterable, List, Optional, Tuple

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST_PATH = os.path.join(ROOT_DIR, "branding.build.json")
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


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


def parse_hex_color(hex_str: str) -> Tuple[int, int, int]:
    cleaned = hex_str.strip()
    if cleaned.startswith("#"):
        cleaned = cleaned[1:]
    if len(cleaned) != 6 or not re.fullmatch(r"[0-9a-fA-F]{6}", cleaned):
        raise ValueError(f"Invalid hex color '{hex_str}': expected #RRGGBB.")
    return (
        int(cleaned[0:2], 16),
        int(cleaned[2:4], 16),
        int(cleaned[4:6], 16),
    )


def _paeth_predictor(a: int, b: int, c: int) -> int:
    p = a + b - c
    pa = abs(p - a)
    pb = abs(p - b)
    pc = abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c


def _png_chunk(tag: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(tag + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)


def read_png_header(path: str) -> Tuple[int, int, int, int]:
    """Return (width, height, bit_depth, color_type) from a PNG file header."""
    if not os.path.isfile(path):
        raise ValueError(f"PNG file not found: {path}")
    with open(path, "rb") as f:
        sig = f.read(8)
        if sig != PNG_SIGNATURE:
            raise ValueError(f"Invalid PNG signature in {path}")
        raw_len = f.read(4)
        tag = f.read(4)
        if len(raw_len) < 4 or tag != b"IHDR":
            raise ValueError(f"Missing IHDR chunk in {path}")
        ihdr_len = struct.unpack(">I", raw_len)[0]
        ihdr_data = f.read(ihdr_len)
        if ihdr_len != 13 or len(ihdr_data) != 13:
            raise ValueError(f"Invalid IHDR chunk size in {path}")
        width, height, bit_depth, color_type, compression, filt, interlace = struct.unpack(
            ">IIBBBBB", ihdr_data
        )
        if compression != 0 or filt != 0:
            raise ValueError(f"Unsupported PNG compression/filter method in {path}")
        if interlace != 0:
            raise ValueError(f"Interlaced PNG is not supported: {path}")
        return width, height, bit_depth, color_type


def read_png(path: str) -> Tuple[int, int, int, bytearray]:
    """Decode an 8-bit non-interlaced PNG to (width, height, color_type, rgba_bytes)."""
    if not os.path.isfile(path):
        raise ValueError(f"PNG file not found: {path}")
    with open(path, "rb") as f:
        data = f.read()

    if len(data) < 8 or data[:8] != PNG_SIGNATURE:
        raise ValueError(f"Invalid PNG signature in {path}")

    pos = 8
    width = 0
    height = 0
    bit_depth = 0
    color_type = -1
    palette: List[Tuple[int, int, int]] = []
    trns_data = b""
    idat_chunks: List[bytes] = []
    saw_ihdr = False
    saw_iend = False

    while pos + 8 <= len(data):
        chunk_len = struct.unpack(">I", data[pos : pos + 4])[0]
        chunk_tag = data[pos + 4 : pos + 8]
        chunk_start = pos + 8
        chunk_end = chunk_start + chunk_len
        if chunk_end + 4 > len(data):
            raise ValueError(f"Truncated PNG chunk {chunk_tag!r} in {path}")
        chunk_data = data[chunk_start:chunk_end]
        pos = chunk_end + 4

        if chunk_tag == b"IHDR":
            if chunk_len != 13:
                raise ValueError(f"Invalid IHDR length in {path}")
            width, height, bit_depth, color_type, comp, filt, interlace = struct.unpack(
                ">IIBBBBB", chunk_data
            )
            if width <= 0 or height <= 0:
                raise ValueError(f"Invalid dimensions {width}x{height} in {path}")
            if bit_depth != 8:
                raise ValueError(f"Only 8-bit PNGs are supported (got {bit_depth}-bit) in {path}")
            if color_type not in (0, 2, 3, 4, 6):
                raise ValueError(f"Unsupported PNG color_type {color_type} in {path}")
            if comp != 0 or filt != 0 or interlace != 0:
                raise ValueError(f"Unsupported PNG compression/filter/interlace in {path}")
            saw_ihdr = True
        elif chunk_tag == b"PLTE":
            if chunk_len % 3 != 0:
                raise ValueError(f"Invalid PLTE chunk length in {path}")
            palette = [
                (chunk_data[i], chunk_data[i + 1], chunk_data[i + 2])
                for i in range(0, chunk_len, 3)
            ]
        elif chunk_tag == b"tRNS":
            trns_data = chunk_data
        elif chunk_tag == b"IDAT":
            idat_chunks.append(chunk_data)
        elif chunk_tag == b"IEND":
            saw_iend = True
            break

    if not saw_ihdr or not saw_iend or not idat_chunks:
        raise ValueError(f"Incomplete PNG structure in {path}")

    bpp_map = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}
    bpp = bpp_map[color_type]
    stride = width * bpp
    raw = zlib.decompress(b"".join(idat_chunks))
    expected_len = height * (1 + stride)
    if len(raw) != expected_len:
        raise ValueError(f"Unexpected decompressed PNG size in {path}: {len(raw)} != {expected_len}")

    unfiltered = bytearray(height * stride)
    prev_row = bytearray(stride)

    for y in range(height):
        row_in_start = y * (1 + stride)
        ftype = raw[row_in_start]
        src_row = raw[row_in_start + 1 : row_in_start + 1 + stride]
        dst_row = bytearray(stride)

        if ftype == 0:
            dst_row[:] = src_row
        elif ftype == 1:
            for x in range(stride):
                a = dst_row[x - bpp] if x >= bpp else 0
                dst_row[x] = (src_row[x] + a) & 0xFF
        elif ftype == 2:
            for x in range(stride):
                dst_row[x] = (src_row[x] + prev_row[x]) & 0xFF
        elif ftype == 3:
            for x in range(stride):
                a = dst_row[x - bpp] if x >= bpp else 0
                b = prev_row[x]
                dst_row[x] = (src_row[x] + ((a + b) >> 1)) & 0xFF
        elif ftype == 4:
            for x in range(stride):
                a = dst_row[x - bpp] if x >= bpp else 0
                b = prev_row[x]
                c = prev_row[x - bpp] if x >= bpp else 0
                dst_row[x] = (src_row[x] + _paeth_predictor(a, b, c)) & 0xFF
        else:
            raise ValueError(f"Unsupported PNG filter type {ftype} in {path}")

        unfiltered[y * stride : (y + 1) * stride] = dst_row
        prev_row = dst_row

    rgba = bytearray(width * height * 4)
    if color_type == 6:
        rgba[:] = unfiltered
    elif color_type == 2:
        trans_rgb: Optional[Tuple[int, int, int]] = None
        if len(trns_data) >= 6:
            r_k, g_k, b_k = struct.unpack(">HHH", trns_data[:6])
            trans_rgb = (r_k & 0xFF, g_k & 0xFF, b_k & 0xFF)
        for i in range(width * height):
            r = unfiltered[i * 3]
            g = unfiltered[i * 3 + 1]
            b = unfiltered[i * 3 + 2]
            a = 0 if trans_rgb is not None and (r, g, b) == trans_rgb else 255
            rgba[i * 4 : i * 4 + 4] = bytes((r, g, b, a))
    elif color_type == 0:
        trans_g: Optional[int] = None
        if len(trns_data) >= 2:
            trans_g = struct.unpack(">H", trns_data[:2])[0] & 0xFF
        for i in range(width * height):
            g = unfiltered[i]
            a = 0 if trans_g is not None and g == trans_g else 255
            rgba[i * 4 : i * 4 + 4] = bytes((g, g, g, a))
    elif color_type == 4:
        for i in range(width * height):
            g = unfiltered[i * 2]
            a = unfiltered[i * 2 + 1]
            rgba[i * 4 : i * 4 + 4] = bytes((g, g, g, a))
    elif color_type == 3:
        if not palette:
            raise ValueError(f"Indexed PNG missing PLTE chunk in {path}")
        for i in range(width * height):
            idx = unfiltered[i]
            if idx >= len(palette):
                raise ValueError(f"Palette index {idx} out of range in {path}")
            r, g, b = palette[idx]
            a = trns_data[idx] if idx < len(trns_data) else 255
            rgba[i * 4 : i * 4 + 4] = bytes((r, g, b, a))

    return width, height, color_type, rgba


def _write_png(path: str, width: int, height: int, color_type: int, pixel_bytes: bytes, bpp: int) -> None:
    stride = width * bpp
    if len(pixel_bytes) != height * stride:
        raise ValueError("Pixel buffer size mismatch while writing PNG.")
    raw = bytearray(height * (1 + stride))
    for y in range(height):
        raw[y * (1 + stride)] = 0
        raw[y * (1 + stride) + 1 : (y + 1) * (1 + stride)] = pixel_bytes[y * stride : (y + 1) * stride]

    ihdr = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    compressed = zlib.compress(bytes(raw), level=9)
    png_bytes = PNG_SIGNATURE + _png_chunk(b"IHDR", ihdr) + _png_chunk(b"IDAT", compressed) + _png_chunk(b"IEND", b"")

    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png_bytes)


def write_png_rgb(path: str, width: int, height: int, rgb_bytes: bytes) -> None:
    _write_png(path, width, height, 2, rgb_bytes, 3)


def write_png_rgba(path: str, width: int, height: int, rgba_bytes: bytes) -> None:
    _write_png(path, width, height, 6, rgba_bytes, 4)


def scale_rgba(rgba: bytes, src_w: int, src_h: int, dst_w: int, dst_h: int, mode: str = "nearest") -> bytearray:
    if dst_w <= 0 or dst_h <= 0:
        raise ValueError(f"Invalid target size {dst_w}x{dst_h}")
    if src_w == dst_w and src_h == dst_h:
        return bytearray(rgba)

    out = bytearray(dst_w * dst_h * 4)
    if mode == "nearest":
        for dy in range(dst_h):
            sy = min(src_h - 1, (dy * src_h) // dst_h)
            src_row_off = sy * src_w * 4
            dst_row_off = dy * dst_w * 4
            for dx in range(dst_w):
                sx = min(src_w - 1, (dx * src_w) // dst_w)
                si = src_row_off + sx * 4
                di = dst_row_off + dx * 4
                out[di : di + 4] = rgba[si : si + 4]
        return out

    if mode == "bilinear":
        scale_x = float(src_w - 1) / float(max(1, dst_w - 1)) if dst_w > 1 else 0.0
        scale_y = float(src_h - 1) / float(max(1, dst_h - 1)) if dst_h > 1 else 0.0
        for dy in range(dst_h):
            fy = dy * scale_y
            y0 = int(fy)
            y1 = min(src_h - 1, y0 + 1)
            wy = fy - y0
            for dx in range(dst_w):
                fx = dx * scale_x
                x0 = int(fx)
                x1 = min(src_w - 1, x0 + 1)
                wx = fx - x0
                i00 = (y0 * src_w + x0) * 4
                i10 = (y0 * src_w + x1) * 4
                i01 = (y1 * src_w + x0) * 4
                i11 = (y1 * src_w + x1) * 4
                di = (dy * dst_w + dx) * 4
                for c in range(4):
                    top = rgba[i00 + c] * (1.0 - wx) + rgba[i10 + c] * wx
                    bot = rgba[i01 + c] * (1.0 - wx) + rgba[i11 + c] * wx
                    out[di + c] = min(255, max(0, int(round(top * (1.0 - wy) + bot * wy))))
        return out

    raise ValueError(f"Unsupported scaling mode '{mode}'. Use 'nearest' or 'bilinear'.")


def flatten_rgba_to_rgb(rgba: bytes, width: int, height: int, bg_rgb: Tuple[int, int, int]) -> bytearray:
    """Alpha-composite RGBA buffer onto opaque bg_rgb and return packed RGB bytes."""
    bg_r, bg_g, bg_b = bg_rgb
    rgb = bytearray(width * height * 3)
    for i in range(width * height):
        r = rgba[i * 4]
        g = rgba[i * 4 + 1]
        b = rgba[i * 4 + 2]
        a = rgba[i * 4 + 3]
        if a == 255:
            rgb[i * 3] = r
            rgb[i * 3 + 1] = g
            rgb[i * 3 + 2] = b
        elif a == 0:
            rgb[i * 3] = bg_r
            rgb[i * 3 + 1] = bg_g
            rgb[i * 3 + 2] = bg_b
        else:
            inv = 255 - a
            rgb[i * 3] = (r * a + bg_r * inv + 127) // 255
            rgb[i * 3 + 1] = (g * a + bg_g * inv + 127) // 255
            rgb[i * 3 + 2] = (b * a + bg_b * inv + 127) // 255
    return rgb


def _draw_starter_emblem(rgba: bytearray, size: int, include_frame: bool) -> None:
    """Draw a crisp 64x64 pixel-art diamond/spark emblem on a 2px pixel grid."""
    center = (size - 1) / 2.0
    bg_dark = (19, 19, 19, 255)
    frame_outer = (44, 44, 54, 255)
    frame_inner = (29, 29, 36, 255)
    border_col = (92, 22, 43, 255)
    crimson = (193, 43, 80, 255)
    highlight = (240, 86, 122, 255)
    core = (244, 244, 246, 255)

    def set_px(x: int, y: int, col: Tuple[int, int, int, int]) -> None:
        if 0 <= x < size and 0 <= y < size:
            idx = (y * size + x) * 4
            rgba[idx : idx + 4] = bytes(col)

    for gy in range(0, size, 2):
        for gx in range(0, size, 2):
            dx = (gx + 0.5) - center
            dy = (gy + 0.5) - center
            dist = abs(dx) + abs(dy)
            col: Optional[Tuple[int, int, int, int]] = None

            if include_frame:
                margin = min(gx, gy, size - 2 - gx, size - 2 - gy)
                if margin == 4:
                    col = frame_outer
                elif margin == 6:
                    col = frame_inner
                else:
                    col = bg_dark

            if dist <= 18.0:
                if dist > 15.0:
                    col = border_col
                elif dist <= 5.5:
                    col = core
                elif dx <= -1.0 and dy <= -1.0:
                    col = highlight
                elif dist <= 10.5 and (dx <= 1.0 or dy <= 1.0):
                    col = highlight if (dx + dy) < 2.0 else crimson
                else:
                    col = crimson
            elif abs(abs(dx) - 14.0) <= 1.5 and abs(abs(dy) - 14.0) <= 1.5:
                col = core if (dx < 0 and dy < 0) else highlight

            if col is not None:
                set_px(gx, gy, col)
                set_px(gx + 1, gy, col)
                set_px(gx, gy + 1, col)
                set_px(gx + 1, gy + 1, col)


def generate_starter_sources(manifest: Dict[str, Any], force: bool = False) -> Tuple[int, int]:
    icon_rel = str(manifest.get("source_icon", "raw/branding/app_icon.png"))
    splash_rel = str(manifest.get("source_splash", "raw/branding/splash_logo.png"))
    bg_rgb = parse_hex_color(str(manifest.get("bg_color", "#131313")))

    icon_abs = os.path.abspath(os.path.join(ROOT_DIR, icon_rel))
    splash_abs = os.path.abspath(os.path.join(ROOT_DIR, splash_rel))

    created = 0
    skipped = 0
    size = 64

    if not os.path.isfile(icon_abs) or force:
        icon_rgba = bytearray(size * size * 4)
        _draw_starter_emblem(icon_rgba, size, include_frame=True)
        icon_rgb = flatten_rgba_to_rgb(icon_rgba, size, size, bg_rgb)
        write_png_rgb(icon_abs, size, size, bytes(icon_rgb))
        print(f"Generated starter icon source -> {os.path.relpath(icon_abs, ROOT_DIR)} ({size}x{size} RGB)")
        created += 1
    else:
        print(f"Kept existing icon source -> {os.path.relpath(icon_abs, ROOT_DIR)}")
        skipped += 1

    if not os.path.isfile(splash_abs) or force:
        splash_rgba = bytearray(size * size * 4)
        _draw_starter_emblem(splash_rgba, size, include_frame=False)
        write_png_rgba(splash_abs, size, size, bytes(splash_rgba))
        print(f"Generated starter splash source -> {os.path.relpath(splash_abs, ROOT_DIR)} ({size}x{size} RGBA)")
        created += 1
    else:
        print(f"Kept existing splash source -> {os.path.relpath(splash_abs, ROOT_DIR)}")
        skipped += 1

    return created, skipped


def load_manifest() -> Dict[str, Any]:
    if not os.path.isfile(MANIFEST_PATH):
        raise SystemExit(f"Error: Manifest not found at {MANIFEST_PATH}")
    with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
        data = json.load(f)
    if not isinstance(data, dict):
        raise SystemExit(f"Error: Invalid JSON object in {MANIFEST_PATH}")
    return data


def _icon_filename(size: int) -> str:
    return "app_icon_1024.png" if size == 1024 else f"icon_{size}.png"


def _expected_outputs(manifest: Dict[str, Any]) -> Tuple[List[Tuple[int, str]], List[Tuple[int, str]]]:
    icon_sizes = [int(s) for s in manifest.get("icon_sizes", [])]
    if 1024 not in icon_sizes:
        icon_sizes.insert(0, 1024)
    splash_cfg = manifest.get("splash", {}) if isinstance(manifest.get("splash"), dict) else {}
    size_2x = int(splash_cfg.get("size_2x", 384))
    size_3x = int(splash_cfg.get("size_3x", 576))
    icons = [(sz, _icon_filename(sz)) for sz in icon_sizes]
    splashes = [(size_2x, "splash_logo@2x.png"), (size_3x, "splash_logo@3x.png")]
    return icons, splashes


def _render_all(manifest: Dict[str, Any]) -> Tuple[Dict[str, Tuple[int, bytearray]], Dict[str, Tuple[int, bytearray]]]:
    icon_src_abs = os.path.abspath(os.path.join(ROOT_DIR, str(manifest.get("source_icon", "raw/branding/app_icon.png"))))
    splash_src_abs = os.path.abspath(os.path.join(ROOT_DIR, str(manifest.get("source_splash", "raw/branding/splash_logo.png"))))

    if not os.path.isfile(icon_src_abs) or not os.path.isfile(splash_src_abs):
        missing = [
            os.path.relpath(p, ROOT_DIR)
            for p in (icon_src_abs, splash_src_abs)
            if not os.path.isfile(p)
        ]
        raise SystemExit(
            f"Error: Missing source branding PNG(s): {', '.join(missing)}.\n"
            "Run `./tools/branding_tool.py init-starter` or place your source PNGs in raw/branding/."
        )

    bg_rgb = parse_hex_color(str(manifest.get("bg_color", "#131313")))
    scaling = str(manifest.get("scaling", "nearest")).strip().lower()

    src_icon_w, src_icon_h, _, src_icon_rgba = read_png(icon_src_abs)
    src_splash_w, src_splash_h, _, src_splash_rgba = read_png(splash_src_abs)

    icons_spec, splashes_spec = _expected_outputs(manifest)

    rendered_icons: Dict[str, Tuple[int, bytearray]] = {}
    for size, fname in icons_spec:
        scaled_rgba = scale_rgba(src_icon_rgba, src_icon_w, src_icon_h, size, size, scaling)
        rgb = flatten_rgba_to_rgb(scaled_rgba, size, size, bg_rgb)
        rendered_icons[fname] = (size, rgb)

    rendered_splashes: Dict[str, Tuple[int, bytearray]] = {}
    for size, fname in splashes_spec:
        scaled_rgba = scale_rgba(src_splash_rgba, src_splash_w, src_splash_h, size, size, scaling)
        rendered_splashes[fname] = (size, scaled_rgba)

    return rendered_icons, rendered_splashes


def cmd_init_starter(args: argparse.Namespace) -> int:
    manifest = load_manifest()
    generate_starter_sources(manifest, force=bool(args.force))
    return 0


def cmd_build(args: argparse.Namespace) -> int:
    manifest = load_manifest()
    output_dir = os.path.abspath(os.path.join(ROOT_DIR, str(manifest.get("output_dir", "src/assets/branding"))))
    rendered_icons, rendered_splashes = _render_all(manifest)

    os.makedirs(output_dir, exist_ok=True)
    for fname, (size, rgb) in rendered_icons.items():
        out_path = os.path.join(output_dir, fname)
        write_png_rgb(out_path, size, size, bytes(rgb))

    for fname, (size, rgba) in rendered_splashes.items():
        out_path = os.path.join(output_dir, fname)
        write_png_rgba(out_path, size, size, bytes(rgba))

    print(
        f"Built {len(rendered_icons)} opaque RGB icon PNGs and "
        f"{len(rendered_splashes)} splash PNGs -> {os.path.relpath(output_dir, ROOT_DIR)}/"
    )
    return 0


def _parse_godot_color(raw: str) -> Optional[Tuple[float, float, float, float]]:
    m = re.search(
        r"Color\(\s*([0-9.eE+-]+)\s*,\s*([0-9.eE+-]+)\s*,\s*([0-9.eE+-]+)\s*,\s*([0-9.eE+-]+)\s*\)",
        raw,
    )
    if not m:
        return None
    return (float(m.group(1)), float(m.group(2)), float(m.group(3)), float(m.group(4)))


def _check_config_wiring(manifest: Dict[str, Any]) -> List[str]:
    issues: List[str] = []
    bg_r, bg_g, bg_b = parse_hex_color(str(manifest.get("bg_color", "#131313")))
    exp_rgb = (bg_r / 255.0, bg_g / 255.0, bg_b / 255.0)

    proj_path = os.path.join(ROOT_DIR, "src", "project.godot")
    if not os.path.isfile(proj_path):
        issues.append("Missing src/project.godot")
    else:
        with open(proj_path, "r", encoding="utf-8") as f:
            proj_txt = f.read()
        for needle in (
            'config/icon="res://assets/branding/app_icon_1024.png"',
            'boot_splash/image="res://assets/branding/splash_logo@3x.png"',
            "boot_splash/use_filter=false",
        ):
            if needle not in proj_txt:
                issues.append(f"src/project.godot missing '{needle}'")

        m_col = re.search(r"^boot_splash/bg_color=(.+)$", proj_txt, flags=re.MULTILINE)
        if not m_col:
            issues.append("src/project.godot missing boot_splash/bg_color")
        else:
            parsed_col = _parse_godot_color(m_col.group(1))
            if not parsed_col or any(abs(parsed_col[i] - exp_rgb[i]) > 0.005 for i in range(3)):
                issues.append(
                    f"src/project.godot boot_splash/bg_color does not match branding.build.json bg_color {manifest.get('bg_color')}"
                )

    presets_path = os.path.join(ROOT_DIR, "src", "export_presets.cfg")
    if not os.path.isfile(presets_path):
        issues.append("Missing src/export_presets.cfg")
    else:
        with open(presets_path, "r", encoding="utf-8") as f:
            presets_txt = f.read()
        for needle in (
            "application/targeted_device_family=0",
            'icons/icon_1024x1024="res://assets/branding/app_icon_1024.png"',
            'icons/app_store_1024x1024="res://assets/branding/app_icon_1024.png"',
            'storyboard/custom_image@2x="res://assets/branding/splash_logo@2x.png"',
            'storyboard/custom_image@3x="res://assets/branding/splash_logo@3x.png"',
            "storyboard/use_custom_bg_color=true",
        ):
            if needle not in presets_txt:
                issues.append(f"src/export_presets.cfg missing '{needle}'")

        m_scol = re.search(r"^storyboard/custom_bg_color=(.+)$", presets_txt, flags=re.MULTILINE)
        if not m_scol:
            issues.append("src/export_presets.cfg missing storyboard/custom_bg_color")
        else:
            parsed_scol = _parse_godot_color(m_scol.group(1))
            if not parsed_scol or any(abs(parsed_scol[i] - exp_rgb[i]) > 0.005 for i in range(3)):
                issues.append(
                    f"src/export_presets.cfg storyboard/custom_bg_color does not match branding.build.json bg_color {manifest.get('bg_color')}"
                )

    return issues


def cmd_check(args: argparse.Namespace) -> int:
    manifest = load_manifest()
    output_dir = os.path.abspath(os.path.join(ROOT_DIR, str(manifest.get("output_dir", "src/assets/branding"))))
    rendered_icons, rendered_splashes = _render_all(manifest)

    issues: List[str] = []

    for fname, (size, expected_rgb) in rendered_icons.items():
        fpath = os.path.join(output_dir, fname)
        rel = os.path.relpath(fpath, ROOT_DIR)
        if not os.path.isfile(fpath):
            issues.append(f"Missing built icon PNG: {rel} (run `./tools/branding_tool.py build`)")
            continue
        try:
            w, h, bit_depth, color_type = read_png_header(fpath)
            if (w, h) != (size, size):
                issues.append(f"{rel}: expected {size}x{size}, got {w}x{h}")
            elif bit_depth != 8 or color_type != 2:
                issues.append(
                    f"{rel}: iOS app icons must be opaque 8-bit RGB (color_type=2, no alpha); "
                    f"got bit_depth={bit_depth}, color_type={color_type}"
                )
            else:
                _, _, _, disk_rgba = read_png(fpath)
                disk_rgb = flatten_rgba_to_rgb(disk_rgba, w, h, (0, 0, 0))
                if disk_rgb != expected_rgb:
                    issues.append(f"{rel}: out of date with source/manifest (run `./tools/branding_tool.py build`)")
        except ValueError as exc:
            issues.append(str(exc))

    for fname, (size, expected_rgba) in rendered_splashes.items():
        fpath = os.path.join(output_dir, fname)
        rel = os.path.relpath(fpath, ROOT_DIR)
        if not os.path.isfile(fpath):
            issues.append(f"Missing built splash PNG: {rel} (run `./tools/branding_tool.py build`)")
            continue
        try:
            w, h, bit_depth, color_type = read_png_header(fpath)
            if (w, h) != (size, size):
                issues.append(f"{rel}: expected {size}x{size}, got {w}x{h}")
            elif bit_depth != 8 or color_type not in (2, 6):
                issues.append(f"{rel}: expected 8-bit RGB/RGBA PNG, got bit_depth={bit_depth}, color_type={color_type}")
            else:
                _, _, _, disk_rgba = read_png(fpath)
                if disk_rgba != expected_rgba:
                    issues.append(f"{rel}: out of date with source/manifest (run `./tools/branding_tool.py build`)")
        except ValueError as exc:
            issues.append(str(exc))

    issues.extend(_check_config_wiring(manifest))

    if issues:
        for issue in issues:
            print(f"ERROR: {issue}", file=sys.stderr)
        return 1

    print(
        f"Validated {len(rendered_icons)} opaque RGB icon PNGs, "
        f"{len(rendered_splashes)} splash PNGs, and Godot/iOS config wiring."
    )

    if args.godot or args.test:
        godot = find_godot_bin(args.godot_bin)
        if not godot:
            raise SystemExit("Error: Godot binary not found. Pass --godot-bin or set GODOT_BIN.")
        src_dir = os.path.join(ROOT_DIR, "src")

        print("==> Running Godot headless --import --quit...")
        rc = subprocess.run([godot, "--headless", "--path", src_dir, "--import", "--quit"]).returncode
        if rc != 0:
            return rc

        print("==> Running main.tscn smoke check...")
        rc = subprocess.run(
            [godot, "--headless", "--path", src_dir, "res://scenes/main.tscn", "--quit-after", "60"]
        ).returncode
        if rc != 0:
            return rc

        if args.test:
            gut_script = os.path.join(src_dir, "addons", "gut", "gut_cmdln.gd")
            if not os.path.isfile(gut_script):
                raise SystemExit(
                    f"Error: GUT test runner not found at {os.path.relpath(gut_script, ROOT_DIR)}."
                )
            print("==> Running full GUT test suite...")
            rc = subprocess.run(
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
            ).returncode
            if rc != 0:
                return rc

    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="branding_tool.py",
        description="App-Icon & Launch-Screen pipeline CLI (raw/branding/ -> src/assets/branding/).",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_init = sub.add_parser("init-starter", help="Generate starter pixel-art icon & splash PNGs in raw/branding/.")
    p_init.add_argument("--force", action="store_true", help="Overwrite existing source PNGs in raw/branding/.")
    p_init.set_defaults(func=cmd_init_starter)

    p_build = sub.add_parser("build", help="Generate all opaque RGB iOS icons and splash PNGs into src/assets/branding/.")
    p_build.set_defaults(func=cmd_build)

    p_chk = sub.add_parser("check", help="Validate branding PNGs, opaque RGB icon compliance, and Godot/iOS wiring.")
    p_chk.add_argument("--godot", action="store_true", help="Run Godot --import --quit and main.tscn smoke check.")
    p_chk.add_argument("--test", action="store_true", help="Run full GUT unit test suite (implies --godot).")
    p_chk.add_argument("--godot-bin", help="Override path to Godot binary for check --godot/--test.")
    p_chk.set_defaults(func=cmd_check)

    return parser


def main(argv: Optional[List[str]] = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    return int(args.func(args))


if __name__ == "__main__":
    sys.exit(main())
