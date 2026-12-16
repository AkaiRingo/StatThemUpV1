#!/usr/bin/env python3
"""Declarative procedural SFX & UI sound pipeline CLI alongside art_tool.py & vfx_tool.py.

Synthesizes 16-bit mono PCM WAV files from raw/audio/*.sfx.json recipes (or
normalizes raw WAV files), generates src/assets/audio/audio_manifest.json for
AudioManager, and previews sounds via afplay/aplay/paplay.

Zero third-party dependencies (Python 3 stdlib only).
"""

from __future__ import annotations

import argparse
import difflib
import json
import math
import os
import platform
import random
import shutil
import struct
import subprocess
import sys
import tempfile
import wave
from typing import Any, Dict, Iterable, List, Optional, Tuple

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST_PATH = os.path.join(ROOT_DIR, "sfx.build.json")
DEFAULT_SAMPLE_RATE = 44100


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


def find_audio_player() -> Optional[str]:
    if platform.system() == "Darwin":
        return find_executable([shutil.which("afplay"), "/usr/bin/afplay"])
    return find_executable([shutil.which("aplay"), shutil.which("paplay"), shutil.which("ffplay")])


def load_manifest() -> Dict[str, Any]:
    if not os.path.isfile(MANIFEST_PATH):
        raise SystemExit(f"Error: Manifest not found at {MANIFEST_PATH}")
    with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
        data = json.load(f)
    if not isinstance(data, dict):
        raise SystemExit(f"Error: Invalid manifest JSON object in {MANIFEST_PATH}")
    return data


def save_manifest(manifest: Dict[str, Any]) -> None:
    with open(MANIFEST_PATH, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")


def resolve_output_dir(manifest: Dict[str, Any]) -> str:
    rel = str(manifest.get("output_dir", "src/assets/audio"))
    return os.path.abspath(os.path.join(ROOT_DIR, rel))


def find_manifest_entry(manifest: Dict[str, Any], name: str) -> Optional[Dict[str, Any]]:
    for entry in manifest.get("entries", []):
        if isinstance(entry, dict) and entry.get("name") == name:
            return entry
    return None


def _one_pole_lowpass(samples: List[float], cutoff_hz: float, sr: int) -> List[float]:
    if cutoff_hz <= 0.0 or not samples:
        return samples
    dt = 1.0 / float(sr)
    rc = 1.0 / (2.0 * math.pi * cutoff_hz)
    alpha = dt / (rc + dt)
    out: List[float] = []
    prev = 0.0
    for x in samples:
        prev = prev + alpha * (x - prev)
        out.append(prev)
    return out


def _one_pole_highpass(samples: List[float], cutoff_hz: float, sr: int) -> List[float]:
    if cutoff_hz <= 0.0 or not samples:
        return samples
    dt = 1.0 / float(sr)
    rc = 1.0 / (2.0 * math.pi * cutoff_hz)
    alpha = rc / (rc + dt)
    out: List[float] = []
    prev_y = 0.0
    prev_x = 0.0
    for x in samples:
        y = alpha * (prev_y + x - prev_x)
        prev_y = y
        prev_x = x
        out.append(y)
    return out


def _adsr_envelope(
    t: float,
    dur: float,
    attack: float,
    decay: float,
    sustain: float,
    release: float,
) -> float:
    if dur <= 0.0 or t < 0.0 or t > dur:
        return 0.0
    rel = min(max(0.0, release), dur)
    body_dur = max(0.0, dur - rel)
    atk = min(max(0.0, attack), body_dur)
    dec = min(max(0.0, decay), max(0.0, body_dur - atk))
    sus = max(0.0, min(1.0, sustain))

    if t < atk and atk > 0.0:
        return t / atk
    if t < atk + dec and dec > 0.0:
        return 1.0 - (1.0 - sus) * ((t - atk) / dec)
    if t <= body_dur:
        return sus if (atk + dec) > 0.0 or dec == 0.0 else 1.0
    if rel <= 0.0:
        return 0.0
    # Continuous release from body end level
    if body_dur < atk and atk > 0.0:
        end_level = body_dur / atk
    elif body_dur < atk + dec and dec > 0.0:
        end_level = 1.0 - (1.0 - sus) * ((body_dur - atk) / dec)
    else:
        end_level = sus
    return max(0.0, end_level * (1.0 - (t - body_dur) / rel))


def _layer_freq(layer: Dict[str, Any], local_t: float, dur: float) -> float:
    steps = layer.get("pitch_steps")
    f_start = float(layer.get("freq_start", 440.0))
    f_end = float(layer.get("freq_end", f_start))
    if isinstance(steps, list) and steps:
        chosen = f_start
        for item in sorted(steps, key=lambda pair: float(pair[0])):
            if local_t >= float(item[0]):
                chosen = float(item[1])
        freq = chosen
    else:
        u = max(0.0, min(1.0, local_t / max(1e-9, dur)))
        curve = str(layer.get("freq_curve", "exp")).lower()
        if curve == "exp" and f_start > 0.0 and f_end > 0.0:
            freq = f_start * ((f_end / f_start) ** u)
        else:
            freq = f_start + (f_end - f_start) * u

    vib_hz = float(layer.get("vibrato_hz", 0.0))
    vib_depth = float(layer.get("vibrato_depth", 0.0))
    if vib_hz > 0.0 and vib_depth != 0.0:
        freq *= 1.0 + vib_depth * math.sin(2.0 * math.pi * vib_hz * local_t)
    return max(1.0, freq)


def _oscillator(wave_kind: str, phase: float, duty: float, rng: random.Random, pink_state: List[float]) -> float:
    frac = phase % 1.0
    if wave_kind == "sine":
        return math.sin(2.0 * math.pi * frac)
    if wave_kind == "triangle":
        return 4.0 * abs(frac - 0.5) - 1.0
    if wave_kind == "square":
        return 1.0 if frac < max(0.05, min(0.95, duty)) else -1.0
    if wave_kind == "saw":
        return 2.0 * frac - 1.0
    if wave_kind == "noise":
        return rng.uniform(-1.0, 1.0)
    if wave_kind == "pink_noise":
        white = rng.uniform(-1.0, 1.0)
        b0, b1, b2 = pink_state
        b0 = 0.99765 * b0 + white * 0.0990460
        b1 = 0.96300 * b1 + white * 0.2965164
        b2 = 0.57000 * b2 + white * 1.0526913
        pink_state[0], pink_state[1], pink_state[2] = b0, b1, b2
        return max(-1.0, min(1.0, (b0 + b1 + b2 + white * 0.1848) * 0.25))
    raise ValueError(f"Unsupported wave type: '{wave_kind}'")


def synthesize_recipe(recipe: Dict[str, Any]) -> Tuple[List[float], int]:
    sr = int(recipe.get("sample_rate", DEFAULT_SAMPLE_RATE))
    if sr < 8000 or sr > 96000:
        raise ValueError(f"sample_rate out of range (8000..96000): {sr}")
    seed = int(recipe.get("seed", 1))
    layers = recipe.get("layers")
    if not isinstance(layers, list) or not layers:
        raise ValueError("Recipe must define a non-empty 'layers' list.")

    total_dur = 0.0
    for idx, layer in enumerate(layers):
        if not isinstance(layer, dict):
            raise ValueError(f"Layer {idx} must be a JSON object.")
        delay = max(0.0, float(layer.get("delay", 0.0)))
        dur = float(layer.get("duration", 0.0))
        if dur <= 0.0:
            raise ValueError(f"Layer {idx} 'duration' must be > 0.")
        total_dur = max(total_dur, delay + dur)

    post = recipe.get("post") if isinstance(recipe.get("post"), dict) else {}
    echo_delay = max(0.0, float(post.get("echo_delay", 0.0)))
    echo_decay = max(0.0, min(0.95, float(post.get("echo_decay", 0.0))))
    if echo_delay > 0.0 and echo_decay > 0.0:
        total_dur += echo_delay * 2.5

    total_samples = max(1, int(math.ceil(total_dur * sr)))
    mix = [0.0] * total_samples

    for idx, layer in enumerate(layers):
        wave_kind = str(layer.get("wave", "sine")).lower()
        delay = max(0.0, float(layer.get("delay", 0.0)))
        dur = float(layer.get("duration", 0.0))
        gain = float(layer.get("gain", 0.8))
        duty = float(layer.get("duty", 0.5))
        attack = float(layer.get("attack", 0.002))
        decay = float(layer.get("decay", 0.03))
        sustain = float(layer.get("sustain", 0.5))
        release = float(layer.get("release", 0.02))

        n_layer = max(1, int(math.ceil(dur * sr)))
        layer_buf: List[float] = [0.0] * n_layer
        rng = random.Random(seed * 977 + idx * 131 + 17)
        pink_state = [0.0, 0.0, 0.0]
        phase = 0.0

        for i in range(n_layer):
            local_t = float(i) / float(sr)
            freq = _layer_freq(layer, local_t, dur)
            phase = (phase + freq / float(sr)) % 1.0
            osc = _oscillator(wave_kind, phase, duty, rng, pink_state)
            env = _adsr_envelope(local_t, dur, attack, decay, sustain, release)
            layer_buf[i] = osc * env * gain

        lp_hz = layer.get("lowpass_hz")
        hp_hz = layer.get("highpass_hz")
        if hp_hz is not None:
            layer_buf = _one_pole_highpass(layer_buf, float(hp_hz), sr)
        if lp_hz is not None:
            layer_buf = _one_pole_lowpass(layer_buf, float(lp_hz), sr)

        start_idx = int(round(delay * sr))
        for i, val in enumerate(layer_buf):
            pos = start_idx + i
            if 0 <= pos < total_samples:
                mix[pos] += val

    if post.get("highpass_hz") is not None:
        mix = _one_pole_highpass(mix, float(post["highpass_hz"]), sr)
    if post.get("lowpass_hz") is not None:
        mix = _one_pole_lowpass(mix, float(post["lowpass_hz"]), sr)

    drive = float(post.get("drive", 0.0))
    if drive > 0.0:
        norm_denom = math.tanh(drive) if drive > 0.001 else 1.0
        mix = [math.tanh(x * drive) / norm_denom for x in mix]

    bits = int(post.get("bitcrush_bits", 0))
    if 1 <= bits <= 12:
        levels = float((1 << bits) - 1)
        mix = [round(max(-1.0, min(1.0, x)) * levels) / levels for x in mix]

    if echo_delay > 0.0 and echo_decay > 0.0:
        delay_samples = max(1, int(round(echo_delay * sr)))
        echo_buf = list(mix)
        for i in range(delay_samples, total_samples):
            echo_buf[i] += echo_buf[i - delay_samples] * echo_decay
        mix = echo_buf

    return _finalize_samples(mix, sr, float(recipe.get("target_peak", 0.85))), sr


def _finalize_samples(samples: List[float], sr: int, target_peak: float) -> List[float]:
    if not samples:
        return [0.0]
    fade_len = min(max(1, int(0.0015 * sr)), len(samples) // 4)
    out = list(samples)
    for i in range(fade_len):
        k = float(fade_len - 1 - i) / float(max(1, fade_len))
        out[len(out) - 1 - i] *= k

    peak = max(abs(x) for x in out)
    clamped_target = max(0.05, min(0.98, target_peak))
    if peak > 1e-6:
        scale = clamped_target / peak
        out = [max(-0.98, min(0.98, x * scale)) for x in out]
    return out


def load_and_normalize_wav(src_path: str, target_peak: float = 0.85) -> Tuple[List[float], int]:
    with wave.open(src_path, "rb") as wf:
        channels = wf.getnchannels()
        sampwidth = wf.getsampwidth()
        sr = wf.getframerate()
        nframes = wf.getnframes()
        raw = wf.readframes(nframes)

    if sampwidth != 2:
        raise ValueError(f"{src_path}: only 16-bit PCM WAV supported (got sampwidth={sampwidth}).")

    total_vals = len(raw) // 2
    ints = struct.unpack(f"<{total_vals}h", raw)
    mono: List[float] = []
    for i in range(0, total_vals, channels):
        frame_sum = 0.0
        for ch in range(channels):
            frame_sum += float(ints[i + ch]) / 32768.0
        mono.append(frame_sum / float(channels))

    # Trim leading/trailing near-silence
    thresh = 0.002
    first = 0
    while first < len(mono) and abs(mono[first]) < thresh:
        first += 1
    last = len(mono) - 1
    while last > first and abs(mono[last]) < thresh:
        last -= 1
    trimmed = mono[first : last + 1] if first <= last else mono

    # Gentle 1.5ms fade-in to keep trimmed edge click-free
    fade_in = min(max(1, int(0.0015 * sr)), len(trimmed) // 4)
    for i in range(fade_in):
        trimmed[i] *= float(i + 1) / float(fade_in)

    return _finalize_samples(trimmed, sr, target_peak), sr


def write_wav_16bit_mono(path: str, samples: List[float], sr: int) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    pcm = bytearray()
    for s in samples:
        clamped = max(-0.98, min(0.98, s))
        pcm.extend(struct.pack("<h", int(round(clamped * 32767.0))))
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(bytes(pcm))


def validate_wav_file(path: str) -> Tuple[float, float, int]:
    if not os.path.isfile(path) or os.path.getsize(path) == 0:
        raise ValueError(f"Missing or empty WAV file: {os.path.relpath(path, ROOT_DIR)}")
    with wave.open(path, "rb") as wf:
        channels = wf.getnchannels()
        sampwidth = wf.getsampwidth()
        sr = wf.getframerate()
        nframes = wf.getnframes()
        raw = wf.readframes(nframes)
    if channels != 1 or sampwidth != 2 or nframes <= 0:
        raise ValueError(
            f"{os.path.relpath(path, ROOT_DIR)}: expected non-empty 16-bit mono WAV "
            f"(got ch={channels}, width={sampwidth}, frames={nframes})."
        )
    vals = struct.unpack(f"<{len(raw) // 2}h", raw)
    peak = max(abs(v) for v in vals) / 32767.0
    if peak < 0.01:
        raise ValueError(f"{os.path.relpath(path, ROOT_DIR)}: audio appears silent (peak={peak:.4f}).")
    if peak > 0.99:
        raise ValueError(f"{os.path.relpath(path, ROOT_DIR)}: audio exceeds peak guard (peak={peak:.4f}).")
    duration = float(nframes) / float(sr)
    return duration, peak, sr


PRESETS: Dict[str, Dict[str, Any]] = {
    "click": {
        "version": 1,
        "description": "Crisp tactile pixel UI button click.",
        "seed": 11,
        "sample_rate": 44100,
        "target_peak": 0.78,
        "layers": [
            {
                "wave": "triangle",
                "delay": 0.0,
                "duration": 0.042,
                "gain": 0.75,
                "freq_start": 1050.0,
                "freq_end": 420.0,
                "freq_curve": "exp",
                "attack": 0.001,
                "decay": 0.025,
                "sustain": 0.05,
                "release": 0.012,
                "lowpass_hz": 4200.0,
            },
            {
                "wave": "noise",
                "delay": 0.0,
                "duration": 0.016,
                "gain": 0.35,
                "attack": 0.001,
                "decay": 0.012,
                "sustain": 0.0,
                "release": 0.003,
                "highpass_hz": 1200.0,
                "lowpass_hz": 6500.0,
            },
        ],
    },
    "confirm": {
        "version": 1,
        "description": "Bright ascending two-note confirmation chime.",
        "seed": 13,
        "sample_rate": 44100,
        "target_peak": 0.82,
        "layers": [
            {
                "wave": "triangle",
                "delay": 0.0,
                "duration": 0.065,
                "gain": 0.65,
                "freq_start": 587.3,
                "freq_end": 587.3,
                "attack": 0.002,
                "decay": 0.04,
                "sustain": 0.25,
                "release": 0.02,
            },
            {
                "wave": "triangle",
                "delay": 0.048,
                "duration": 0.11,
                "gain": 0.8,
                "freq_start": 880.0,
                "freq_end": 880.0,
                "attack": 0.002,
                "decay": 0.07,
                "sustain": 0.18,
                "release": 0.035,
            },
        ],
        "post": {"lowpass_hz": 5500.0},
    },
    "cancel": {
        "version": 1,
        "description": "Soft descending cancel/error tone.",
        "seed": 17,
        "sample_rate": 44100,
        "target_peak": 0.78,
        "layers": [
            {
                "wave": "square",
                "duty": 0.35,
                "delay": 0.0,
                "duration": 0.11,
                "gain": 0.5,
                "freq_start": 380.0,
                "freq_end": 210.0,
                "freq_curve": "exp",
                "attack": 0.002,
                "decay": 0.06,
                "sustain": 0.2,
                "release": 0.04,
                "lowpass_hz": 2200.0,
            }
        ],
    },
    "open": {
        "version": 1,
        "description": "Warm ascending UI panel/dialog open pop.",
        "seed": 21,
        "sample_rate": 44100,
        "target_peak": 0.8,
        "layers": [
            {
                "wave": "sine",
                "delay": 0.0,
                "duration": 0.06,
                "gain": 0.55,
                "freq_start": 392.0,
                "freq_end": 523.25,
                "freq_curve": "exp",
                "attack": 0.003,
                "decay": 0.03,
                "sustain": 0.4,
                "release": 0.02,
            },
            {
                "wave": "triangle",
                "delay": 0.035,
                "duration": 0.075,
                "gain": 0.7,
                "freq_start": 659.25,
                "freq_end": 783.99,
                "freq_curve": "exp",
                "attack": 0.003,
                "decay": 0.045,
                "sustain": 0.25,
                "release": 0.025,
                "lowpass_hz": 4500.0,
            },
        ],
    },
    "close": {
        "version": 1,
        "description": "Gentle descending UI panel/dialog dismiss sound.",
        "seed": 23,
        "sample_rate": 44100,
        "target_peak": 0.76,
        "layers": [
            {
                "wave": "triangle",
                "delay": 0.0,
                "duration": 0.095,
                "gain": 0.7,
                "freq_start": 640.0,
                "freq_end": 310.0,
                "freq_curve": "exp",
                "attack": 0.002,
                "decay": 0.055,
                "sustain": 0.2,
                "release": 0.035,
                "lowpass_hz": 3200.0,
            },
            {
                "wave": "sine",
                "delay": 0.0,
                "duration": 0.075,
                "gain": 0.4,
                "freq_start": 320.0,
                "freq_end": 180.0,
                "freq_curve": "exp",
                "attack": 0.002,
                "decay": 0.045,
                "sustain": 0.15,
                "release": 0.025,
            },
        ],
    },
    "hit": {
        "version": 1,
        "description": "Punchy impact thud + crisp transient snap.",
        "seed": 31,
        "sample_rate": 44100,
        "target_peak": 0.88,
        "layers": [
            {
                "wave": "sine",
                "delay": 0.0,
                "duration": 0.11,
                "gain": 0.9,
                "freq_start": 210.0,
                "freq_end": 58.0,
                "freq_curve": "exp",
                "attack": 0.001,
                "decay": 0.065,
                "sustain": 0.1,
                "release": 0.035,
            },
            {
                "wave": "noise",
                "delay": 0.0,
                "duration": 0.06,
                "gain": 0.55,
                "attack": 0.001,
                "decay": 0.04,
                "sustain": 0.05,
                "release": 0.018,
                "highpass_hz": 600.0,
                "lowpass_hz": 4800.0,
            },
        ],
        "post": {"drive": 1.6},
    },
    "spark": {
        "version": 1,
        "description": "Spark burst impact: punchy low pop, filtered crackle tail, and bright shimmer.",
        "seed": 37,
        "sample_rate": 44100,
        "target_peak": 0.88,
        "layers": [
            {
                "wave": "sine",
                "delay": 0.0,
                "duration": 0.085,
                "gain": 0.85,
                "freq_start": 340.0,
                "freq_end": 85.0,
                "freq_curve": "exp",
                "attack": 0.001,
                "decay": 0.055,
                "sustain": 0.08,
                "release": 0.025,
            },
            {
                "wave": "noise",
                "delay": 0.004,
                "duration": 0.22,
                "gain": 0.65,
                "attack": 0.002,
                "decay": 0.12,
                "sustain": 0.15,
                "release": 0.085,
                "highpass_hz": 1600.0,
                "lowpass_hz": 7500.0,
            },
            {
                "wave": "triangle",
                "delay": 0.01,
                "duration": 0.16,
                "gain": 0.45,
                "freq_start": 1320.0,
                "freq_end": 1980.0,
                "freq_curve": "exp",
                "vibrato_hz": 28.0,
                "vibrato_depth": 0.04,
                "attack": 0.004,
                "decay": 0.09,
                "sustain": 0.12,
                "release": 0.06,
                "lowpass_hz": 6800.0,
            },
        ],
        "post": {"drive": 1.3, "lowpass_hz": 8500.0},
    },
    "coin": {
        "version": 1,
        "description": "Classic 2-step pickup chime (B5 -> E6).",
        "seed": 41,
        "sample_rate": 44100,
        "target_peak": 0.84,
        "layers": [
            {
                "wave": "square",
                "duty": 0.5,
                "delay": 0.0,
                "duration": 0.24,
                "gain": 0.55,
                "freq_start": 987.77,
                "pitch_steps": [[0.0, 987.77], [0.065, 1318.51]],
                "attack": 0.002,
                "decay": 0.12,
                "sustain": 0.25,
                "release": 0.1,
                "lowpass_hz": 5500.0,
            }
        ],
    },
}


def load_recipe_from_path(path: str) -> Dict[str, Any]:
    with open(path, "r", encoding="utf-8") as f:
        data = json.load(f)
    if not isinstance(data, dict):
        raise SystemExit(f"Error: Recipe {path} must be a JSON object.")
    return data


def render_entry_to_samples(entry: Dict[str, Any]) -> Tuple[List[float], int]:
    if entry.get("recipe"):
        rec_abs = os.path.abspath(os.path.join(ROOT_DIR, str(entry["recipe"])))
        if not os.path.isfile(rec_abs):
            raise SystemExit(f"Error: Recipe not found at {entry['recipe']}")
        recipe = load_recipe_from_path(rec_abs)
        return synthesize_recipe(recipe)
    if entry.get("source_wav"):
        wav_abs = os.path.abspath(os.path.join(ROOT_DIR, str(entry["source_wav"])))
        if not os.path.isfile(wav_abs):
            raise SystemExit(f"Error: Source WAV not found at {entry['source_wav']}")
        target_peak = float(entry.get("target_peak", 0.85))
        return load_and_normalize_wav(wav_abs, target_peak=target_peak)
    raise SystemExit(f"Error: sfx.build.json entry '{entry.get('name')}' needs 'recipe' or 'source_wav'.")


def write_audio_manifest(manifest: Dict[str, Any], output_dir: str) -> str:
    manifest_name = str(manifest.get("manifest_file", "audio_manifest.json"))
    out_path = os.path.join(output_dir, manifest_name)
    out_dir_rel = str(manifest.get("output_dir", "src/assets/audio")).strip("/")
    res_prefix = "res://" + out_dir_rel[len("src/") :] if out_dir_rel.startswith("src/") else "res://assets/audio"

    sounds: List[Dict[str, Any]] = []
    for entry in manifest.get("entries", []):
        if not isinstance(entry, dict):
            continue
        name = str(entry.get("name", "")).strip()
        if not name:
            continue
        sounds.append(
            {
                "id": name,
                "path": f"{res_prefix}/{name}.wav",
                "bus": str(entry.get("bus", "SFX")),
                "cooldown_ms": int(entry.get("cooldown_ms", 0)),
            }
        )

    payload = {"version": 1, "sounds": sounds}
    os.makedirs(output_dir, exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=2)
        f.write("\n")
    return out_path


def cmd_list(_args: argparse.Namespace) -> int:
    manifest = load_manifest()
    entries: List[Dict[str, Any]] = [e for e in manifest.get("entries", []) if isinstance(e, dict)]
    if not entries:
        print("No manifest entries found in sfx.build.json.")
        return 0
    output_dir = resolve_output_dir(manifest)
    out_rel = str(manifest.get("output_dir", "src/assets/audio"))
    for entry in entries:
        name = str(entry.get("name", ""))
        bus = str(entry.get("bus", "SFX"))
        cd = int(entry.get("cooldown_ms", 0))
        src = str(entry.get("recipe") or entry.get("source_wav") or "-")
        wav_abs = os.path.join(output_dir, f"{name}.wav")
        status = "missing"
        if os.path.isfile(wav_abs):
            try:
                dur, _, sr = validate_wav_file(wav_abs)
                status = f"{int(round(dur * 1000))}ms@{sr}Hz"
            except ValueError as exc:
                status = f"invalid({exc})"
        print(f"{name:<20} bus={bus:<7} cd={cd:<4}ms  {src:<34} -> {out_rel}/{name}.wav [{status}]")
    return 0


def cmd_presets(_args: argparse.Namespace) -> int:
    for name in sorted(PRESETS.keys()):
        desc = str(PRESETS[name].get("description", ""))
        print(f"{name:<12} {desc}")
    return 0


def cmd_new(args: argparse.Namespace) -> int:
    name = args.name.strip()
    if not name or "/" in name or "\\" in name:
        raise SystemExit("Error: Sound name must be a simple filename stem (e.g. 'ui_hover').")
    preset_name = args.preset
    if preset_name not in PRESETS:
        raise SystemExit(f"Error: Unknown preset '{preset_name}'. Run `./tools/sfx_tool.py presets`.")

    rec_rel = os.path.join("raw", "audio", f"{name}.sfx.json").replace(os.sep, "/")
    rec_abs = os.path.join(ROOT_DIR, rec_rel)
    if os.path.exists(rec_abs) and not args.force:
        raise SystemExit(f"Error: Recipe already exists at {rec_rel} (pass --force to overwrite).")

    os.makedirs(os.path.dirname(rec_abs), exist_ok=True)
    recipe = json.loads(json.dumps(PRESETS[preset_name]))
    with open(rec_abs, "w", encoding="utf-8") as f:
        json.dump(recipe, f, indent=2)
        f.write("\n")
    print(f"Created SFX recipe: {rec_rel} (preset={preset_name})")

    if args.add:
        manifest = load_manifest()
        if find_manifest_entry(manifest, name) is not None:
            print(f"Note: '{name}' is already in sfx.build.json.")
        else:
            entries = manifest.setdefault("entries", [])
            entries.append(
                {
                    "name": name,
                    "recipe": rec_rel,
                    "bus": args.bus,
                    "cooldown_ms": args.cooldown_ms,
                }
            )
            save_manifest(manifest)
            print(f"Added '{name}' to sfx.build.json (bus={args.bus}, cooldown_ms={args.cooldown_ms}).")
    return 0


def cmd_play(args: argparse.Namespace) -> int:
    target = args.target
    if os.path.isfile(target):
        samples, sr = synthesize_recipe(load_recipe_from_path(os.path.abspath(target)))
        label = target
    elif os.path.isfile(os.path.join(ROOT_DIR, target)):
        samples, sr = synthesize_recipe(load_recipe_from_path(os.path.join(ROOT_DIR, target)))
        label = target
    else:
        manifest = load_manifest()
        entry = find_manifest_entry(manifest, target)
        if entry is not None:
            samples, sr = render_entry_to_samples(entry)
            label = str(entry.get("name", target))
        else:
            candidate = os.path.join(ROOT_DIR, "raw", "audio", f"{target}.sfx.json")
            if os.path.isfile(candidate):
                samples, sr = synthesize_recipe(load_recipe_from_path(candidate))
                label = os.path.relpath(candidate, ROOT_DIR)
            else:
                raise SystemExit(
                    f"Error: Could not find '{target}' in sfx.build.json or raw/audio/{target}.sfx.json."
                )

    dur_ms = int(round((len(samples) / float(sr)) * 1000.0))
    peak = max(abs(x) for x in samples)

    if args.out:
        out_abs = os.path.abspath(args.out)
        write_wav_16bit_mono(out_abs, samples, sr)
        print(f"Rendered '{label}' ({dur_ms}ms @ {sr}Hz, peak={peak:.2f}) -> {args.out}")
        if args.no_play:
            return 0
        play_path = out_abs
        player = find_audio_player()
        if not player:
            print("Note: No CLI audio player (afplay/aplay/paplay) found; saved WAV only.")
            return 0
        return subprocess.run([player, play_path]).returncode

    with tempfile.TemporaryDirectory(prefix="sfx_play_") as tmpdir:
        tmp_wav = os.path.join(tmpdir, "preview.wav")
        write_wav_16bit_mono(tmp_wav, samples, sr)
        print(f"Rendered '{label}' ({dur_ms}ms @ {sr}Hz, peak={peak:.2f})")
        if args.no_play:
            return 0
        player = find_audio_player()
        if not player:
            print("Note: No CLI audio player (afplay/aplay/paplay) found.")
            return 0
        return subprocess.run([player, tmp_wav]).returncode


def cmd_build(args: argparse.Namespace) -> int:
    manifest = load_manifest()
    entries: List[Dict[str, Any]] = [e for e in manifest.get("entries", []) if isinstance(e, dict)]
    output_dir = resolve_output_dir(manifest)

    if not entries:
        manifest_path = write_audio_manifest(manifest, output_dir)
        print(f"No entries in sfx.build.json yet — wrote empty {os.path.relpath(manifest_path, ROOT_DIR)}.")
        return 0

    if args.only:
        entry = find_manifest_entry(manifest, args.only)
        if entry is None:
            names = [str(e.get("name", "")) for e in entries]
            matches = difflib.get_close_matches(args.only, names, n=5, cutoff=0.4)
            hint = f" Similar: {', '.join(matches)}" if matches else ""
            raise SystemExit(f"Error: Unknown SFX manifest entry '{args.only}'.{hint}")
        selected = [entry]
    else:
        selected = entries

    for entry in selected:
        name = str(entry.get("name", "")).strip()
        if not name:
            raise SystemExit(f"Error: Entry missing 'name': {entry}")
        samples, sr = render_entry_to_samples(entry)
        out_wav = os.path.join(output_dir, f"{name}.wav")
        write_wav_16bit_mono(out_wav, samples, sr)
        dur_ms = int(round((len(samples) / float(sr)) * 1000.0))
        print(f"Built '{name}' ({dur_ms}ms @ {sr}Hz) -> {os.path.relpath(out_wav, ROOT_DIR)}")

    manifest_out = write_audio_manifest(manifest, output_dir)
    print(f"Wrote audio manifest -> {os.path.relpath(manifest_out, ROOT_DIR)}")
    return 0


def cmd_check(args: argparse.Namespace) -> int:
    manifest = load_manifest()
    output_dir = resolve_output_dir(manifest)
    entries: List[Dict[str, Any]] = [e for e in manifest.get("entries", []) if isinstance(e, dict)]

    issues: List[str] = []
    expected_ids: List[str] = []

    raw_audio_dir = os.path.join(ROOT_DIR, "raw", "audio")
    if os.path.isdir(raw_audio_dir):
        for fname in sorted(os.listdir(raw_audio_dir)):
            if fname.endswith(".sfx.json"):
                rec_path = os.path.join(raw_audio_dir, fname)
                try:
                    samples, _ = synthesize_recipe(load_recipe_from_path(rec_path))
                    if not samples:
                        issues.append(f"{os.path.relpath(rec_path, ROOT_DIR)}: synthesized empty buffer")
                except Exception as exc:
                    issues.append(f"{os.path.relpath(rec_path, ROOT_DIR)}: {exc}")

    for entry in entries:
        name = str(entry.get("name", "")).strip()
        if not name:
            issues.append(f"sfx.build.json entry missing 'name': {entry}")
            continue
        expected_ids.append(name)
        wav_path = os.path.join(output_dir, f"{name}.wav")
        try:
            validate_wav_file(wav_path)
        except ValueError as exc:
            issues.append(str(exc))

    manifest_name = str(manifest.get("manifest_file", "audio_manifest.json"))
    manifest_out = os.path.join(output_dir, manifest_name)
    if not os.path.isfile(manifest_out):
        issues.append(f"Missing built audio manifest: {os.path.relpath(manifest_out, ROOT_DIR)}")
    else:
        try:
            with open(manifest_out, "r", encoding="utf-8") as f:
                built_manifest = json.load(f)
            built_ids = [
                str(s.get("id", ""))
                for s in built_manifest.get("sounds", [])
                if isinstance(s, dict)
            ]
            if built_ids != expected_ids:
                issues.append(
                    f"{os.path.relpath(manifest_out, ROOT_DIR)}: sound ids {built_ids} != sfx.build.json {expected_ids}"
                )
        except Exception as exc:
            issues.append(f"Invalid JSON in {os.path.relpath(manifest_out, ROOT_DIR)}: {exc}")

    if issues:
        for issue in issues:
            print(f"ERROR: {issue}", file=sys.stderr)
        return 1

    print(f"Validated {len(entries)} SFX manifest entr{'y' if len(entries) == 1 else 'ies'}.")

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
        prog="sfx_tool.py",
        description="Procedural SFX & UI sound pipeline CLI (recipes in raw/audio/ -> WAV + manifest in src/assets/audio/).",
    )
    parser.add_argument("--godot-bin", help="Override path to Godot binary for check --godot/--test.")

    sub = parser.add_subparsers(dest="command", required=True)

    p_list = sub.add_parser("list", help="List entries in sfx.build.json and built WAV status.")
    p_list.set_defaults(func=cmd_list)

    p_presets = sub.add_parser("presets", help="List starter SFX presets available for `new`.")
    p_presets.set_defaults(func=cmd_presets)

    p_new = sub.add_parser("new", help="Create a new .sfx.json recipe under raw/audio/.")
    p_new.add_argument("name", help="Sound id / filename stem (e.g. ui_hover).")
    p_new.add_argument("--preset", default="click", help="Starter preset name (default: click).")
    p_new.add_argument("--bus", default="UI", choices=["Master", "Music", "SFX", "UI", "Ambient", "Voice"])
    p_new.add_argument("--cooldown-ms", type=int, default=40, help="Cooldown in ms for sfx.build.json when --add is set.")
    p_new.add_argument("--add", action="store_true", help="Also append entry to sfx.build.json.")
    p_new.add_argument("--force", action="store_true", help="Overwrite existing .sfx.json recipe.")
    p_new.set_defaults(func=cmd_new)

    p_play = sub.add_parser("play", help="Synthesize and audition a sound from sfx.build.json or a .sfx.json file.")
    p_play.add_argument("target", help="Manifest entry name, recipe name in raw/audio/, or file path.")
    p_play.add_argument("--no-play", action="store_true", help="Render & print metrics without playing audio.")
    p_play.add_argument("--out", help="Optional WAV output file path.")
    p_play.set_defaults(func=cmd_play)

    p_build = sub.add_parser("build", help="Render sfx.build.json WAVs and audio_manifest.json into src/assets/audio/.")
    p_build.add_argument("--only", help="Build only the named entry from sfx.build.json.")
    p_build.set_defaults(func=cmd_build)

    p_chk = sub.add_parser("check", help="Validate SFX recipes, WAVs, manifest, and optional Godot checks.")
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
