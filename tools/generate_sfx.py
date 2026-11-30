#!/usr/bin/env python3
"""Générateur procédural de bruitages doux & normalisés pour OLBI (stdlib uniquement).

Génère 28 fichiers WAV 16-bit mono 22050 Hz dans assets/audio/sfx/ :
- Pas par surface (3 variantes chacun) : step_snow, step_ice, step_stone, step_wood
- Énigmes : sfx_thaw_tick, sfx_brazier_ignite, sfx_brazier_fail,
            sfx_crystal_cyan/emerald/amber, sfx_chime_large/medium/small, sfx_passage_unlock
- Narration & UI : sfx_echo_whisper, sfx_ui_move/confirm/cancel, sfx_page_turn, sfx_clock_tick

Ne touche jamais à assets/audio/ambient.ogg (la piste musicale principale est conservée intacte).
"""

from __future__ import annotations

import math
import os
import random
import struct
import wave

SAMPLE_RATE = 22050
OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio", "sfx")


def _apply_fades(samples: list[float], fade_in_ms: float = 4.0, fade_out_ms: float = 10.0) -> list[float]:
    n = len(samples)
    if n == 0:
        return samples
    fi = min(n // 2, max(1, int(SAMPLE_RATE * fade_in_ms / 1000.0)))
    fo = min(n // 2, max(1, int(SAMPLE_RATE * fade_out_ms / 1000.0)))
    for i in range(fi):
        g = 0.5 * (1.0 - math.cos(math.pi * i / fi))
        samples[i] *= g
    for i in range(fo):
        idx = n - 1 - i
        g = 0.5 * (1.0 - math.cos(math.pi * i / fo))
        samples[idx] *= g
    return samples


def _normalize(samples: list[float], target_peak: float = 0.78) -> list[float]:
    peak = max((abs(s) for s in samples), default=0.0)
    if peak < 1e-9:
        return samples
    scale = target_peak / peak
    return [max(-0.98, min(0.98, s * scale)) for s in samples]


def _lowpass(samples: list[float], cutoff_hz: float) -> list[float]:
    if not samples:
        return samples
    rc = 1.0 / (2.0 * math.pi * max(20.0, cutoff_hz))
    dt = 1.0 / SAMPLE_RATE
    alpha = dt / (rc + dt)
    out = [0.0] * len(samples)
    y = 0.0
    for i, x in enumerate(samples):
        y += alpha * (x - y)
        out[i] = y
    return out


def _highpass(samples: list[float], cutoff_hz: float) -> list[float]:
    if not samples:
        return samples
    rc = 1.0 / (2.0 * math.pi * max(20.0, cutoff_hz))
    dt = 1.0 / SAMPLE_RATE
    alpha = rc / (rc + dt)
    out = [0.0] * len(samples)
    prev_x = 0.0
    prev_y = 0.0
    for i, x in enumerate(samples):
        y = alpha * (prev_y + x - prev_x)
        out[i] = y
        prev_x = x
        prev_y = y
    return out


def _bandpass(samples: list[float], lo_hz: float, hi_hz: float) -> list[float]:
    return _lowpass(_highpass(samples, lo_hz), hi_hz)


def _write_wav(filename: str, samples: list[float], peak: float = 0.76, fade_in_ms: float = 4.0, fade_out_ms: float = 12.0) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    shaped = _normalize(_apply_fades(list(samples), fade_in_ms, fade_out_ms), peak)
    # Garantir premier et dernier échantillon à 0 (zéro clic garanti)
    if shaped:
        shaped[0] = 0.0
        shaped[-1] = 0.0
    pcm = bytearray(len(shaped) * 2)
    for i, s in enumerate(shaped):
        val = max(-32767, min(32767, int(round(s * 32767.0))))
        struct.pack_into("<h", pcm, i * 2, val)
    out_path = os.path.join(OUT_DIR, filename)
    with wave.open(out_path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(pcm)


# =============================================================================
# 1. PAS PAR SURFACE (3 variantes douces chacun)
# =============================================================================
def gen_step_snow(variant: int) -> list[float]:
    rng = random.Random(1010 + variant * 37)
    dur = 0.095 + variant * 0.008
    n = int(SAMPLE_RATE * dur)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    crunch = _bandpass(raw, 480.0 + variant * 60.0, 2100.0 + variant * 180.0)
    low_body = _lowpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 260.0)
    out = []
    for i in range(n):
        t = i / n
        # Double micro-tassement de neige poudreuse très doux
        env = math.sin(min(1.0, t * 4.0) * math.pi * 0.5) * ((1.0 - t) ** 1.65)
        double_bump = 0.72 + 0.28 * math.sin(t * math.pi * (2.6 + variant * 0.35))
        thump = math.sin(2.0 * math.pi * (86.0 - 22.0 * t + variant * 5.0) * (i / SAMPLE_RATE)) * ((1.0 - t) ** 3.2)
        out.append((crunch[i] * 0.72 * double_bump + low_body[i] * 0.35 + thump * 0.22) * env)
    return out


def gen_step_ice(variant: int) -> list[float]:
    rng = random.Random(2020 + variant * 41)
    dur = 0.078 + variant * 0.006
    n = int(SAMPLE_RATE * dur)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    scrape = _bandpass(raw, 1900.0 + variant * 140.0, 5200.0)
    out = []
    f_ping = 1280.0 + variant * 115.0
    for i in range(n):
        sec = i / SAMPLE_RATE
        t = i / n
        tap = (
            math.sin(2.0 * math.pi * f_ping * sec) * 0.45
            + math.sin(2.0 * math.pi * (f_ping * 1.51) * sec) * 0.22
        ) * math.exp(-sec * 65.0)
        thud = math.sin(2.0 * math.pi * (165.0 - 40.0 * t) * sec) * math.exp(-sec * 52.0)
        env_s = math.sin(min(1.0, t * 5.0) * math.pi * 0.5) * ((1.0 - t) ** 2.1)
        out.append(tap * 0.48 + thud * 0.32 + scrape[i] * env_s * 0.42)
    return out


def gen_step_stone(variant: int) -> list[float]:
    rng = random.Random(3030 + variant * 53)
    dur = 0.088 + variant * 0.007
    n = int(SAMPLE_RATE * dur)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    grit = _bandpass(raw, 620.0 + variant * 70.0, 2600.0)
    out = []
    f0 = 135.0 + variant * 12.0
    for i in range(n):
        sec = i / SAMPLE_RATE
        t = i / n
        body = (
            math.sin(2.0 * math.pi * f0 * sec) * 0.65
            + math.sin(2.0 * math.pi * (f0 * 2.15) * sec) * 0.25
        ) * math.exp(-sec * 44.0)
        env_g = math.sin(min(1.0, t * 6.0) * math.pi * 0.5) * ((1.0 - t) ** 2.2)
        out.append(body * 0.62 + grit[i] * env_g * 0.46)
    return out


def gen_step_wood(variant: int) -> list[float]:
    rng = random.Random(4040 + variant * 59)
    dur = 0.098 + variant * 0.007
    n = int(SAMPLE_RATE * dur)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    brush = _bandpass(raw, 340.0, 1450.0)
    out = []
    f0 = 152.0 + variant * 14.0
    for i in range(n):
        sec = i / SAMPLE_RATE
        t = i / n
        hollow = (
            math.sin(2.0 * math.pi * f0 * sec) * 0.65
            + math.sin(2.0 * math.pi * (f0 * 1.48) * sec) * 0.30
            + math.sin(2.0 * math.pi * (f0 * 2.85) * sec) * 0.12
        ) * math.exp(-sec * 34.0)
        env_b = math.sin(min(1.0, t * 5.0) * math.pi * 0.5) * ((1.0 - t) ** 2.0)
        out.append(hollow * 0.72 + brush[i] * env_b * 0.28)
    return out


# =============================================================================
# 2. ÉNIGMES
# =============================================================================
def gen_thaw_tick() -> list[float]:
    rng = random.Random(5001)
    dur = 0.11
    n = int(SAMPLE_RATE * dur)
    noise = _bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 1800.0, 4800.0)
    out = []
    for i in range(n):
        sec = i / SAMPLE_RATE
        t = i / n
        # Petite goutte tiède montante + léger craquement de givre
        f_drop = 740.0 + 380.0 * (t ** 1.4)
        drop = math.sin(2.0 * math.pi * f_drop * sec) * math.exp(-sec * 36.0)
        sparkle = math.sin(2.0 * math.pi * 1680.0 * sec) * math.exp(-sec * 58.0) * 0.3
        out.append(drop * 0.65 + sparkle + noise[i] * math.exp(-sec * 42.0) * 0.22)
    return out


def gen_brazier_ignite() -> list[float]:
    rng = random.Random(5002)
    dur = 0.52
    n = int(SAMPLE_RATE * dur)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    flame = _bandpass(raw, 220.0, 1650.0)
    rumble = _lowpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 180.0)
    out = []
    for i in range(n):
        sec = i / SAMPLE_RATE
        t = i / n
        whoosh_env = math.sin(min(1.0, t * 4.5) * math.pi * 0.5) * ((1.0 - t) ** 1.55)
        warm_chord = (
            math.sin(2.0 * math.pi * 293.66 * sec) * 0.30
            + math.sin(2.0 * math.pi * 440.00 * sec) * 0.22
        ) * math.sin(min(1.0, t * 5.0) * math.pi * 0.5) * math.exp(-sec * 4.2)
        out.append((flame[i] * 0.72 + rumble[i] * 0.55) * whoosh_env + warm_chord * 0.35)
    return out


def gen_brazier_fail() -> list[float]:
    rng = random.Random(5003)
    dur = 0.46
    n = int(SAMPLE_RATE * dur)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    cold_hiss = _bandpass(raw, 650.0, 3100.0)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / n
        freq = 390.0 * (1.0 - t) + 165.0 * t
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        env = math.sin(min(1.0, t * 6.0) * math.pi * 0.5) * ((1.0 - t) ** 1.6)
        out.append((math.sin(phase) * 0.42 + cold_hiss[i] * 0.58) * env)
    return out


def gen_crystal_note(base_hz: float, seed: int) -> list[float]:
    rng = random.Random(seed)
    dur = 0.88
    n = int(SAMPLE_RATE * dur)
    shimmer = _bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 2600.0, 6200.0)
    out = []
    for i in range(n):
        sec = i / SAMPLE_RATE
        attack = 1.0 - math.exp(-sec * 85.0)
        decay1 = math.exp(-sec * 3.4)
        decay2 = math.exp(-sec * 6.8)
        decay3 = math.exp(-sec * 12.0)
        s = (
            math.sin(2.0 * math.pi * base_hz * sec) * 0.62 * decay1
            + math.sin(2.0 * math.pi * (base_hz * 2.0) * sec) * 0.24 * decay2
            + math.sin(2.0 * math.pi * (base_hz * 3.004) * sec) * 0.11 * decay3
            + math.sin(2.0 * math.pi * (base_hz * 0.5) * sec) * 0.10 * decay1
            + shimmer[i] * math.exp(-sec * 24.0) * 0.06
        )
        out.append(s * attack)
    return out


def gen_chime(base_hz: float, dur: float, decay_rate: float) -> list[float]:
    n = int(SAMPLE_RATE * dur)
    # Partiels doux de cloche en bronze (fondamentale + octave + tierce mineure + quinte + brillance)
    partials = [
        (1.000, 0.56, decay_rate),
        (2.000, 0.26, decay_rate * 1.45),
        (2.400, 0.14, decay_rate * 1.85),
        (3.000, 0.10, decay_rate * 2.30),
        (4.180, 0.05, decay_rate * 3.20),
    ]
    out = []
    for i in range(n):
        sec = i / SAMPLE_RATE
        attack = 1.0 - math.exp(-sec * 110.0)
        s = 0.0
        for ratio, amp, dr in partials:
            s += math.sin(2.0 * math.pi * (base_hz * ratio) * sec) * amp * math.exp(-sec * dr)
        out.append(s * attack)
    return out


def gen_passage_unlock() -> list[float]:
    rng = random.Random(5010)
    dur = 1.15
    n = int(SAMPLE_RATE * dur)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    ice_crack = _bandpass(raw, 1100.0, 4800.0)
    low_rumble = _lowpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 170.0)
    chord_freqs = [261.63, 329.63, 392.00, 523.25]  # Do majeur doux et cristallin
    out = []
    for i in range(n):
        sec = i / SAMPLE_RATE
        t = i / n
        # Craquement de givre initial (0..0.38s) puis résonance ouverte
        crack_env = (
            math.exp(-((sec - 0.07) / 0.05) ** 2) * 0.9
            + math.exp(-((sec - 0.19) / 0.06) ** 2) * 0.7
            + math.exp(-((sec - 0.31) / 0.08) ** 2) * 0.45
        )
        rumble_env = math.sin(min(1.0, t * 4.0) * math.pi * 0.5) * math.exp(-sec * 2.4)
        chord_env = math.sin(min(1.0, max(0.0, (sec - 0.10) * 3.5)) * math.pi * 0.5) * math.exp(-max(0.0, sec - 0.10) * 2.2)
        chord = sum(math.sin(2.0 * math.pi * f * sec) for f in chord_freqs) / len(chord_freqs)
        out.append(ice_crack[i] * crack_env * 0.52 + low_rumble[i] * rumble_env * 0.36 + chord * chord_env * 0.55)
    return out


# =============================================================================
# 3. NARRATION & UI
# =============================================================================
def gen_echo_whisper() -> list[float]:
    rng = random.Random(6001)
    dur = 0.96
    n = int(SAMPLE_RATE * dur)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    airy = _bandpass(raw, 700.0, 2900.0)
    out = []
    for i in range(n):
        sec = i / SAMPLE_RATE
        t = i / n
        env = math.sin(t * math.pi) ** 1.35
        shimmer = (
            math.sin(2.0 * math.pi * 587.33 * sec) * 0.24
            + math.sin(2.0 * math.pi * 880.00 * sec) * 0.14
        ) * (0.65 + 0.35 * math.sin(2.0 * math.pi * 2.6 * sec))
        out.append((airy[i] * 0.56 + shimmer * 0.44) * env)
    return out


def gen_ui_move() -> list[float]:
    dur = 0.042
    n = int(SAMPLE_RATE * dur)
    out = []
    for i in range(n):
        sec = i / SAMPLE_RATE
        s = (
            math.sin(2.0 * math.pi * 640.0 * sec) * 0.72
            + math.sin(2.0 * math.pi * 1280.0 * sec) * 0.22
        ) * math.exp(-sec * 95.0)
        out.append(s)
    return out


def gen_ui_confirm() -> list[float]:
    dur = 0.13
    n = int(SAMPLE_RATE * dur)
    out = []
    for i in range(n):
        sec = i / SAMPLE_RATE
        n1 = math.sin(2.0 * math.pi * 523.25 * sec) * math.exp(-sec * 34.0)
        n2 = 0.0
        if sec >= 0.042:
            s2 = sec - 0.042
            n2 = math.sin(2.0 * math.pi * 659.25 * s2) * (1.0 - math.exp(-s2 * 140.0)) * math.exp(-s2 * 24.0)
        out.append(n1 * 0.55 + n2 * 0.65)
    return out


def gen_ui_cancel() -> list[float]:
    dur = 0.12
    n = int(SAMPLE_RATE * dur)
    out = []
    for i in range(n):
        sec = i / SAMPLE_RATE
        n1 = math.sin(2.0 * math.pi * 440.00 * sec) * math.exp(-sec * 36.0)
        n2 = 0.0
        if sec >= 0.040:
            s2 = sec - 0.040
            n2 = math.sin(2.0 * math.pi * 349.23 * s2) * (1.0 - math.exp(-s2 * 140.0)) * math.exp(-s2 * 26.0)
        out.append(n1 * 0.52 + n2 * 0.62)
    return out


def gen_page_turn() -> list[float]:
    rng = random.Random(6005)
    dur = 0.19
    n = int(SAMPLE_RATE * dur)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    paper = _bandpass(raw, 900.0, 3800.0)
    soft = _bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 420.0, 1400.0)
    out = []
    for i in range(n):
        t = i / n
        # Légère courbe asymétrique de papier qui glisse
        env = math.sin(min(1.0, t * 2.2) * math.pi * 0.5) * ((1.0 - t) ** 1.4)
        swish = 0.65 + 0.35 * math.sin(t * math.pi * 2.0)
        out.append((paper[i] * 0.68 * swish + soft[i] * 0.32) * env)
    return out


def gen_clock_tick() -> list[float]:
    rng = random.Random(6006)
    dur = 0.12
    n = int(SAMPLE_RATE * dur)
    click_noise = _bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 1600.0, 5600.0)
    out = []
    for i in range(n):
        sec = i / SAMPLE_RATE
        # Échappement mécanique précis + petite caisse en bois
        metal = (
            math.sin(2.0 * math.pi * 2150.0 * sec) * 0.45
            + math.sin(2.0 * math.pi * 3420.0 * sec) * 0.25
        ) * math.exp(-sec * 120.0)
        wood_case = math.sin(2.0 * math.pi * 410.0 * sec) * math.exp(-sec * 42.0) * 0.48
        out.append(metal + wood_case + click_noise[i] * math.exp(-sec * 160.0) * 0.55)
    return out


def gen_fox_yap() -> list[float]:
    rng = random.Random(6010)
    dur = 0.19
    n = int(SAMPLE_RATE * dur)
    breath = _bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 900.0, 3200.0)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / n
        # Petit jappement doux de renard : montée légère puis retombée tendre
        pitch_curve = 640.0 + 340.0 * math.sin(min(1.0, t * 1.35) * math.pi) - 90.0 * t
        phase += 2.0 * math.pi * pitch_curve / SAMPLE_RATE
        env = math.sin(min(1.0, t * 5.2) * math.pi * 0.5) * ((1.0 - t) ** 1.55)
        voice = (
            math.sin(phase) * 0.62
            + math.sin(phase * 2.0) * 0.24
            + math.sin(phase * 3.0) * 0.08
        )
        out.append((voice * 0.80 + breath[i] * 0.22) * env)
    return out


def gen_switch_clank() -> list[float]:
    rng = random.Random(6011)
    dur = 0.42
    n = int(SAMPLE_RATE * dur)
    scrape = _bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 500.0, 2600.0)
    out = []
    for i in range(n):
        sec = i / SAMPLE_RATE
        t = i / n
        # Bascule d'aiguillage ferroviaire en fonte : glissement bref puis verrouillage sourd
        slide_env = math.exp(-((sec - 0.06) / 0.045) ** 2)
        lock_t = max(0.0, sec - 0.14)
        lock_env = (1.0 - math.exp(-lock_t * 160.0)) * math.exp(-lock_t * 18.0) if sec >= 0.14 else 0.0
        clank = (
            math.sin(2.0 * math.pi * 178.0 * lock_t) * 0.58
            + math.sin(2.0 * math.pi * 415.0 * lock_t) * 0.28
            + math.sin(2.0 * math.pi * 890.0 * lock_t) * 0.14
        ) * lock_env
        out.append(scrape[i] * slide_env * 0.48 + clank * 0.78)
    return out


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)

    # Pas par surface (3 variantes chacun)
    for v in (1, 2, 3):
        _write_wav(f"step_snow_{v}.wav", gen_step_snow(v), peak=0.66, fade_in_ms=3.0, fade_out_ms=10.0)
        _write_wav(f"step_ice_{v}.wav", gen_step_ice(v), peak=0.64, fade_in_ms=2.0, fade_out_ms=10.0)
        _write_wav(f"step_stone_{v}.wav", gen_step_stone(v), peak=0.66, fade_in_ms=2.0, fade_out_ms=10.0)
        _write_wav(f"step_wood_{v}.wav", gen_step_wood(v), peak=0.68, fade_in_ms=2.0, fade_out_ms=10.0)

    # Énigmes
    _write_wav("sfx_thaw_tick.wav", gen_thaw_tick(), peak=0.64, fade_in_ms=2.0, fade_out_ms=12.0)
    _write_wav("sfx_brazier_ignite.wav", gen_brazier_ignite(), peak=0.76, fade_in_ms=6.0, fade_out_ms=24.0)
    _write_wav("sfx_brazier_fail.wav", gen_brazier_fail(), peak=0.72, fade_in_ms=6.0, fade_out_ms=24.0)

    _write_wav("sfx_crystal_cyan.wav", gen_crystal_note(523.25, 5101), peak=0.74, fade_in_ms=4.0, fade_out_ms=35.0)
    _write_wav("sfx_crystal_emerald.wav", gen_crystal_note(659.25, 5102), peak=0.74, fade_in_ms=4.0, fade_out_ms=35.0)
    _write_wav("sfx_crystal_amber.wav", gen_crystal_note(783.99, 5103), peak=0.74, fade_in_ms=4.0, fade_out_ms=35.0)

    _write_wav("sfx_chime_large.wav", gen_chime(220.00, 1.45, 2.3), peak=0.78, fade_in_ms=4.0, fade_out_ms=45.0)
    _write_wav("sfx_chime_medium.wav", gen_chime(329.63, 1.15, 2.9), peak=0.75, fade_in_ms=4.0, fade_out_ms=40.0)
    _write_wav("sfx_chime_small.wav", gen_chime(523.25, 0.95, 3.6), peak=0.72, fade_in_ms=4.0, fade_out_ms=35.0)

    _write_wav("sfx_passage_unlock.wav", gen_passage_unlock(), peak=0.80, fade_in_ms=5.0, fade_out_ms=45.0)

    # Narration & UI
    _write_wav("sfx_echo_whisper.wav", gen_echo_whisper(), peak=0.68, fade_in_ms=14.0, fade_out_ms=40.0)
    _write_wav("sfx_ui_move.wav", gen_ui_move(), peak=0.52, fade_in_ms=2.0, fade_out_ms=8.0)
    _write_wav("sfx_ui_confirm.wav", gen_ui_confirm(), peak=0.60, fade_in_ms=2.0, fade_out_ms=12.0)
    _write_wav("sfx_ui_cancel.wav", gen_ui_cancel(), peak=0.56, fade_in_ms=2.0, fade_out_ms=12.0)
    _write_wav("sfx_page_turn.wav", gen_page_turn(), peak=0.64, fade_in_ms=4.0, fade_out_ms=16.0)
    _write_wav("sfx_clock_tick.wav", gen_clock_tick(), peak=0.76, fade_in_ms=1.5, fade_out_ms=12.0)
    _write_wav("sfx_fox_yap.wav", gen_fox_yap(), peak=0.62, fade_in_ms=3.0, fade_out_ms=16.0)
    _write_wav("sfx_switch_clank.wav", gen_switch_clank(), peak=0.74, fade_in_ms=2.0, fade_out_ms=22.0)

    files = sorted(f for f in os.listdir(OUT_DIR) if f.endswith(".wav"))
    total_kb = sum(os.path.getsize(os.path.join(OUT_DIR, f)) for f in files) / 1024.0
    print(f"Generated {len(files)} SFX wav files in {OUT_DIR} ({total_kb:.1f} KB total).")


if __name__ == "__main__":
    main()
