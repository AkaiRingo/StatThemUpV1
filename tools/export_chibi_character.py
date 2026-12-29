#!/usr/bin/env python3
"""Export modular 64x64 chibi character layers and cropped inventory icons from Aseprite.

Zero third-party dependencies (Python 3 stdlib only).
"""

from __future__ import annotations

import os
import shutil
import struct
import subprocess
import sys
import zlib
from typing import List, Optional, Tuple

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE_ASEPRITE = os.path.join(ROOT_DIR, "raw", "work", "sprites", "chibi-character.aseprite")

SPRITE_EXPORTS: List[Tuple[str, str]] = [
    ("Outline", "src/assets/sprites/characters/chibi/base_outline.png"),
    ("Skin", "src/assets/sprites/characters/chibi/base_skin.png"),
    ("Eyes", "src/assets/sprites/characters/chibi/base_eyes.png"),
    ("Cloth", "src/assets/sprites/characters/chibi/base_cloth.png"),
    ("hair_01", "src/assets/sprites/characters/chibi/hair_01.png"),
    ("hair_equipment", "src/assets/sprites/characters/chibi/hair_equipment.png"),
    ("viking_helm", "src/assets/sprites/equipment/chibi/viking_helm.png"),
    ("viking_chest", "src/assets/sprites/equipment/chibi/viking_chest.png"),
    ("viking_hands", "src/assets/sprites/equipment/chibi/viking_hands.png"),
    ("viking_feet", "src/assets/sprites/equipment/chibi/viking_feet.png"),
    ("sword", "src/assets/sprites/equipment/chibi/viking_sword.png"),
    ("shield", "src/assets/sprites/equipment/chibi/viking_shield.png"),
    ("mage_helm", "src/assets/sprites/equipment/chibi/mage_helm.png"),
    ("mage_chest", "src/assets/sprites/equipment/chibi/mage_chest.png"),
    ("mage_hands", "src/assets/sprites/equipment/chibi/mage_hands.png"),
    ("mage_feet", "src/assets/sprites/equipment/chibi/mage_feet.png"),
    ("priest_helm", "src/assets/sprites/equipment/chibi/priest_helm.png"),
    ("priest_chest", "src/assets/sprites/equipment/chibi/priest_chest.png"),
    ("priest_hands", "src/assets/sprites/equipment/chibi/priest_hands.png"),
    ("priest_feet", "src/assets/sprites/equipment/chibi/priest_feet.png"),
    ("ranger_helm", "src/assets/sprites/equipment/chibi/ranger_helm.png"),
    ("ranger_chest", "src/assets/sprites/equipment/chibi/ranger_chest.png"),
    ("ranger_hands", "src/assets/sprites/equipment/chibi/ranger_hands.png"),
    ("ranger_feet", "src/assets/sprites/equipment/chibi/ranger_feet.png"),
]

ICON_EXPORTS: List[Tuple[str, str]] = [
    ("src/assets/sprites/equipment/chibi/viking_helm.png", "src/assets/icons/icon_viking_helm.png"),
    ("src/assets/sprites/equipment/chibi/viking_chest.png", "src/assets/icons/icon_viking_chest.png"),
    ("src/assets/sprites/equipment/chibi/viking_hands.png", "src/assets/icons/icon_viking_hands.png"),
    ("src/assets/sprites/equipment/chibi/viking_feet.png", "src/assets/icons/icon_viking_feet.png"),
    ("src/assets/sprites/equipment/chibi/viking_sword.png", "src/assets/icons/icon_viking_sword.png"),
    ("src/assets/sprites/equipment/chibi/viking_shield.png", "src/assets/icons/icon_viking_shield.png"),
    ("src/assets/sprites/equipment/chibi/mage_helm.png", "src/assets/icons/icon_mage_helm.png"),
    ("src/assets/sprites/equipment/chibi/mage_chest.png", "src/assets/icons/icon_mage_chest.png"),
    ("src/assets/sprites/equipment/chibi/mage_hands.png", "src/assets/icons/icon_mage_hands.png"),
    ("src/assets/sprites/equipment/chibi/mage_feet.png", "src/assets/icons/icon_mage_feet.png"),
    ("src/assets/sprites/equipment/chibi/priest_helm.png", "src/assets/icons/icon_priest_helm.png"),
    ("src/assets/sprites/equipment/chibi/priest_chest.png", "src/assets/icons/icon_priest_chest.png"),
    ("src/assets/sprites/equipment/chibi/priest_hands.png", "src/assets/icons/icon_priest_hands.png"),
    ("src/assets/sprites/equipment/chibi/priest_feet.png", "src/assets/icons/icon_priest_feet.png"),
    ("src/assets/sprites/equipment/chibi/ranger_helm.png", "src/assets/icons/icon_ranger_helm.png"),
    ("src/assets/sprites/equipment/chibi/ranger_chest.png", "src/assets/icons/icon_ranger_chest.png"),
    ("src/assets/sprites/equipment/chibi/ranger_hands.png", "src/assets/icons/icon_ranger_hands.png"),
    ("src/assets/sprites/equipment/chibi/ranger_feet.png", "src/assets/icons/icon_ranger_feet.png"),
]


def find_aseprite_bin() -> Optional[str]:
    candidates = [
        os.environ.get("ASEPRITE_BIN"),
        shutil.which("aseprite"),
        "/Applications/Aseprite.app/Contents/MacOS/aseprite",
        os.path.expanduser("~/Applications/Aseprite.app/Contents/MacOS/aseprite"),
        os.path.expanduser(
            "~/Library/Application Support/Steam/steamapps/common/Aseprite/Aseprite.app/Contents/MacOS/aseprite"
        ),
    ]
    for cand in candidates:
        if cand and os.path.isfile(cand) and os.access(cand, os.X_OK):
            return cand
    return None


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


def read_png_rgba(path: str) -> Tuple[int, int, bytearray]:
    """Read an 8-bit non-interlaced RGBA, RGB, or indexed PNG into raw RGBA bytes."""
    with open(path, "rb") as f:
        data = f.read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"Not a valid PNG file: {path}")

    pos = 8
    width = 0
    height = 0
    bit_depth = 0
    color_type = 0
    interlace = 0
    idat = bytearray()
    palette: bytes = b""
    trns: bytes = b""

    while pos < len(data):
        length, ctype = struct.unpack_from(">I4s", data, pos)
        cdata = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if ctype == b"IHDR":
            width, height, bit_depth, color_type, _comp, _filt, interlace = struct.unpack(
                ">IIBBBBB", cdata
            )
        elif ctype == b"PLTE":
            palette = cdata
        elif ctype == b"tRNS":
            trns = cdata
        elif ctype == b"IDAT":
            idat.extend(cdata)
        elif ctype == b"IEND":
            break

    if bit_depth != 8 or interlace != 0:
        raise ValueError(f"Unsupported PNG format (bit_depth={bit_depth}, interlace={interlace}): {path}")
    if color_type == 6:
        bpp = 4
    elif color_type == 2:
        bpp = 3
    elif color_type == 3:
        bpp = 1
    else:
        raise ValueError(f"Unsupported PNG color_type={color_type}: {path}")

    raw = zlib.decompress(bytes(idat))
    stride = width * bpp
    recon = bytearray(height * stride)
    src_pos = 0

    for y in range(height):
        filt = raw[src_pos]
        src_pos += 1
        row_start = y * stride
        prev_start = (y - 1) * stride
        for x in range(stride):
            val = raw[src_pos]
            src_pos += 1
            a = recon[row_start + x - bpp] if x >= bpp else 0
            b = recon[prev_start + x] if y > 0 else 0
            c = recon[prev_start + x - bpp] if (y > 0 and x >= bpp) else 0
            if filt == 0:
                out = val
            elif filt == 1:
                out = (val + a) & 0xFF
            elif filt == 2:
                out = (val + b) & 0xFF
            elif filt == 3:
                out = (val + ((a + b) >> 1)) & 0xFF
            elif filt == 4:
                out = (val + _paeth_predictor(a, b, c)) & 0xFF
            else:
                raise ValueError(f"Unsupported PNG filter {filt} in {path}")
            recon[row_start + x] = out

    rgba = bytearray(width * height * 4)
    if color_type == 6:
        rgba[:] = recon
    elif color_type == 2:
        for i in range(width * height):
            si = i * 3
            di = i * 4
            rgba[di] = recon[si]
            rgba[di + 1] = recon[si + 1]
            rgba[di + 2] = recon[si + 2]
            rgba[di + 3] = 255
    else:
        for i in range(width * height):
            idx = recon[i]
            di = i * 4
            rgba[di] = palette[idx * 3]
            rgba[di + 1] = palette[idx * 3 + 1]
            rgba[di + 2] = palette[idx * 3 + 2]
            rgba[di + 3] = trns[idx] if idx < len(trns) else 255

    return width, height, rgba


def _png_chunk(ctype: bytes, payload: bytes) -> bytes:
    crc = zlib.crc32(ctype + payload) & 0xFFFFFFFF
    return struct.pack(">I", len(payload)) + ctype + payload + struct.pack(">I", crc)


def write_png_rgba(path: str, width: int, height: int, rgba: bytes | bytearray) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)
        start = y * stride
        raw.extend(rgba[start : start + stride])
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=9)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(_png_chunk(b"IHDR", ihdr))
        f.write(_png_chunk(b"IDAT", idat))
        f.write(_png_chunk(b"IEND", b""))


def create_centered_icon(src_png: str, dst_png: str) -> Tuple[int, int]:
    width, height, rgba = read_png_rgba(src_png)
    min_x, min_y = width, height
    max_x, max_y = -1, -1
    for y in range(height):
        for x in range(width):
            if rgba[(y * width + x) * 4 + 3] > 0:
                if x < min_x:
                    min_x = x
                if y < min_y:
                    min_y = y
                if x > max_x:
                    max_x = x
                if y > max_y:
                    max_y = y
    if max_x < min_x or max_y < min_y:
        raise ValueError(f"Source sprite layer is completely transparent: {src_png}")

    bw = max_x - min_x + 1
    bh = max_y - min_y + 1
    side = max(24, max(bw, bh) + 4)
    if side % 2 == 1:
        side += 1

    out = bytearray(side * side * 4)
    ox = (side - bw) // 2
    oy = (side - bh) // 2
    for sy in range(bh):
        for sx in range(bw):
            si = ((min_y + sy) * width + (min_x + sx)) * 4
            di = ((oy + sy) * side + (ox + sx)) * 4
            out[di : di + 4] = rgba[si : si + 4]

    write_png_rgba(dst_png, side, side, out)
    return side, side


def main() -> int:
    aseprite_bin = find_aseprite_bin()
    if not aseprite_bin:
        print("Error: Aseprite CLI binary not found. Set ASEPRITE_BIN or add aseprite to PATH.", file=sys.stderr)
        return 1
    if not os.path.isfile(SOURCE_ASEPRITE):
        print(f"Error: Source Aseprite file missing: {SOURCE_ASEPRITE}", file=sys.stderr)
        return 1

    print(f"Exporting layers from {os.path.relpath(SOURCE_ASEPRITE, ROOT_DIR)}...")
    for layer_name, out_rel in SPRITE_EXPORTS:
        out_abs = os.path.join(ROOT_DIR, out_rel)
        os.makedirs(os.path.dirname(out_abs), exist_ok=True)
        cmd = [
            aseprite_bin,
            "-b",
            SOURCE_ASEPRITE,
            "--all-layers",
            "--layer",
            layer_name,
            "--crop",
            "0,0,64,64",
            "--save-as",
            out_abs,
        ]
        res = subprocess.run(cmd, cwd=ROOT_DIR, capture_output=True, text=True)
        if res.returncode != 0:
            print(f"Error exporting layer '{layer_name}':\n{res.stdout}\n{res.stderr}", file=sys.stderr)
            return res.returncode
        w, h, _rgba = read_png_rgba(out_abs)
        if (w, h) != (64, 64):
            print(f"Error: Expected 64x64 for {out_rel}, got {w}x{h}", file=sys.stderr)
            return 1
        print(f"  sprite {layer_name:16s} -> {out_rel} ({w}x{h})")

    print("Generating cropped square item icons...")
    for src_rel, dst_rel in ICON_EXPORTS:
        src_abs = os.path.join(ROOT_DIR, src_rel)
        dst_abs = os.path.join(ROOT_DIR, dst_rel)
        w, h = create_centered_icon(src_abs, dst_abs)
        print(f"  icon   {os.path.basename(src_rel):16s} -> {dst_rel} ({w}x{h})")

    print("Done.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
