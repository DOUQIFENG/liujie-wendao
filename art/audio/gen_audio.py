#!/usr/bin/env python3
"""Guofeng (中国古风 / 仙侠) procedural audio synthesis pipeline for 《六界问道》 v0.6.0.

Generates 3 seamless looping BGM tracks (D-E-G-A-B & C-D-E-G-A pentatonic scales)
and 16 punchy combat / cultivation / UI SFX into `game/assets/audio/` as
22050 Hz 16-bit mono PCM WAV files (~3 MB total footprint).

Pure Python 3 stdlib (`math`, `array`, `wave`, `random`) — deterministic and
zero external dependencies.
"""

from __future__ import annotations

import array
import math
import os
import random
import struct
import time
import wave
from pathlib import Path
from typing import Iterable, List, Optional, Sequence, Tuple

SR = 22050
TWO_PI = 2.0 * math.pi
PI = math.pi

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "game" / "assets" / "audio"

# ---------------------------------------------------------------------------
# Pitch & Musical Scale Helpers (五声音阶)
# ---------------------------------------------------------------------------

_NOTE_OFFSETS = {
    "C": -9,
    "C#": -8,
    "Db": -8,
    "D": -7,
    "D#": -6,
    "Eb": -6,
    "E": -5,
    "F": -4,
    "F#": -3,
    "Gb": -3,
    "G": -2,
    "G#": -1,
    "Ab": -1,
    "A": 0,
    "A#": 1,
    "Bb": 1,
    "B": 2,
}


def note_hz(name: str) -> float:
    """Convert pitch name like 'D4', 'A3', 'E5' to frequency in Hz (A4 = 440)."""
    if len(name) >= 3 and name[1] in ("#", "b"):
        pitch, octave = name[:2], int(name[2:])
    else:
        pitch, octave = name[0], int(name[1:])
    semitones = _NOTE_OFFSETS[pitch] + (octave - 4) * 12
    return 440.0 * (2.0 ** (semitones / 12.0))


def periodic_hz(hz: float, duration: float) -> float:
    """Snap a continuous oscillator frequency to an exact integer cycle count."""
    cycles = max(1, round(hz * duration))
    return cycles / duration


# ---------------------------------------------------------------------------
# Core DSP Utilities & Filters
# ---------------------------------------------------------------------------


def zeros(n: int) -> List[float]:
    return [0.0] * n


def mix_linear(dst: List[float], src: Sequence[float], start: int, gain: float = 1.0) -> None:
    """Mix `src` into `dst` starting at `start` (clamped to bounds)."""
    nd = len(dst)
    ns = len(src)
    i0 = max(0, -start)
    i1 = min(ns, nd - start)
    if i0 >= i1:
        return
    if gain == 1.0:
        for i in range(i0, i1):
            dst[start + i] += src[i]
    else:
        for i in range(i0, i1):
            dst[start + i] += src[i] * gain


def mix_circular(dst: List[float], src: Sequence[float], start: int, gain: float = 1.0) -> None:
    """Mix `src` into `dst` with modulo wrap-around for seamless BGM tails."""
    nd = len(dst)
    if nd == 0:
        return
    s = start % nd
    if gain == 1.0:
        for i, v in enumerate(src):
            idx = s + i
            if idx >= nd:
                idx %= nd
            dst[idx] += v
    else:
        for i, v in enumerate(src):
            idx = s + i
            if idx >= nd:
                idx %= nd
            dst[idx] += v * gain


def _biquad_coeffs(kind: str, fc: float, q: float = 0.707, gain_db: float = 0.0) -> Tuple[float, float, float, float, float]:
    """Compute normalized RBJ Audio EQ Cookbook biquad coefficients."""
    fc = max(20.0, min(fc, SR * 0.44))
    q = max(0.25, q)
    w0 = TWO_PI * fc / SR
    cos_w = math.cos(w0)
    sin_w = math.sin(w0)
    alpha = sin_w / (2.0 * q)

    if kind == "lp":
        b0 = (1.0 - cos_w) * 0.5
        b1 = 1.0 - cos_w
        b2 = b0
        a0 = 1.0 + alpha
        a1 = -2.0 * cos_w
        a2 = 1.0 - alpha
    elif kind == "hp":
        b0 = (1.0 + cos_w) * 0.5
        b1 = -(1.0 + cos_w)
        b2 = b0
        a0 = 1.0 + alpha
        a1 = -2.0 * cos_w
        a2 = 1.0 - alpha
    elif kind == "bp":
        b0 = alpha
        b1 = 0.0
        b2 = -alpha
        a0 = 1.0 + alpha
        a1 = -2.0 * cos_w
        a2 = 1.0 - alpha
    elif kind == "peak":
        A = 10.0 ** (gain_db / 40.0)
        b0 = 1.0 + alpha * A
        b1 = -2.0 * cos_w
        b2 = 1.0 - alpha * A
        a0 = 1.0 + alpha / A
        a1 = -2.0 * cos_w
        a2 = 1.0 - alpha / A
    else:
        raise ValueError(f"Unknown biquad kind: {kind}")

    inv_a0 = 1.0 / a0
    return (b0 * inv_a0, b1 * inv_a0, b2 * inv_a0, a1 * inv_a0, a2 * inv_a0)


def biquad_filter(
    buf: Sequence[float],
    kind: str,
    fc: float,
    q: float = 0.707,
    gain_db: float = 0.0,
    circular: bool = False,
) -> List[float]:
    """Direct Form II Transposed biquad filter (optionally circular warm-up)."""
    b0, b1, b2, a1, a2 = _biquad_coeffs(kind, fc, q, gain_db)
    n = len(buf)
    z1 = 0.0
    z2 = 0.0
    if circular and n > 0:
        warm = min(n, SR * 2)
        start = n - warm
        for i in range(start, n):
            x = buf[i]
            y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
    out = [0.0] * n
    for i in range(n):
        x = buf[i]
        y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        out[i] = y
    return out


def dc_block(buf: Sequence[float], fc: float = 26.0, circular: bool = False) -> List[float]:
    """Gentle 1-pole high-pass DC blocker."""
    n = len(buf)
    if n == 0:
        return []
    r = math.exp(-TWO_PI * fc / SR)
    x_prev = 0.0
    y_prev = 0.0
    if circular:
        warm = min(n, SR)
        for i in range(n - warm, n):
            x = buf[i]
            y = x - x_prev + r * y_prev
            x_prev = x
            y_prev = y
    out = [0.0] * n
    for i in range(n):
        x = buf[i]
        y = x - x_prev + r * y_prev
        x_prev = x
        y_prev = y
        out[i] = y
    return out


def apply_reverb(
    buf: Sequence[float],
    wet: float = 0.24,
    decay: float = 0.56,
    damp: float = 0.38,
    circular: bool = False,
) -> List[float]:
    """Lush mountain-pavilion multi-tap damped comb + allpass reverb.

    When `circular=True`, runs a warm-up pass across the loop so reverberation
    tails wrap seamlessly from end back to sample 0 without discontinuity.
    """
    n = len(buf)
    if n == 0 or wet <= 0.0:
        return list(buf)

    taps = (823, 1171, 1699, 2347)
    gains = (decay, decay * 0.94, decay * 0.88, decay * 0.82)
    inv_taps = 1.0 / len(taps)
    one_m_d = 1.0 - damp
    acc = [0.0] * n

    for tap_len, g in zip(taps, gains):
        delay = [0.0] * tap_len
        ptr = 0
        lp = 0.0
        if circular:
            # Warm up comb state over last 2.5s of loop for seamless boundary
            warm = min(n, int(SR * 2.5))
            for i in range(n - warm, n):
                d = delay[ptr]
                lp = one_m_d * d + damp * lp
                delay[ptr] = buf[i] + lp * g
                ptr += 1
                if ptr == tap_len:
                    ptr = 0
        for i in range(n):
            d = delay[ptr]
            lp = one_m_d * d + damp * lp
            delay[ptr] = buf[i] + lp * g
            acc[i] += lp * inv_taps
            ptr += 1
            if ptr == tap_len:
                ptr = 0

    # 1-stage Schroeder allpass diffuser for silky echo density
    ap_len = 347
    ap_g = 0.48
    ap_buf = [0.0] * ap_len
    ptr = 0
    if circular:
        warm = min(n, SR // 2)
        for i in range(n - warm, n):
            d = ap_buf[ptr]
            x = acc[i]
            ap_buf[ptr] = x + ap_g * d
            ptr += 1
            if ptr == ap_len:
                ptr = 0

    dry = 1.0 - wet * 0.30
    out = [0.0] * n
    for i in range(n):
        d = ap_buf[ptr]
        x = acc[i]
        v = x + ap_g * d
        ap_buf[ptr] = v
        y = d - ap_g * v
        out[i] = buf[i] * dry + y * wet
        ptr += 1
        if ptr == ap_len:
            ptr = 0
    return out


def master_polish(
    buf: Sequence[float],
    target_peak: float = 0.85,
    drive: float = 1.12,
    circular: bool = False,
) -> List[float]:
    """DC block, gentle warm analog soft-saturation, and peak normalization."""
    cleaned = dc_block(buf, fc=24.0, circular=circular)
    peak = max((abs(x) for x in cleaned), default=0.0)
    if peak < 1e-9:
        return [0.0] * len(cleaned)

    # First bring to ~target_peak before gentle soft-knee warmth
    pre_scale = (target_peak / peak) * drive
    inv_tanh = 1.0 / math.tanh(drive) if drive > 0.05 else 1.0
    out = [math.tanh(x * pre_scale) * inv_tanh for x in cleaned]

    # Final exact normalization to target_peak (guaranteed zero clipping)
    peak2 = max((abs(x) for x in out), default=0.0)
    if peak2 > 1e-9:
        s = target_peak / peak2
        out = [x * s for x in out]

    if circular and len(out) > 64:
        # Micro boundary blend across 32 samples only if tiny residual step exists
        gap = out[0] - out[-1]
        if abs(gap) > 1e-4:
            half = 32
            for k in range(half):
                w = 0.5 * (1.0 - k / half)
                out[k] -= gap * w
                out[-(k + 1)] += gap * w
    elif not circular and len(out) > 64:
        # Clean 14ms cosine fade-out so SFX tails end silently with zero pop
        fade_n = min(len(out) // 6, int(0.014 * SR))
        start = len(out) - fade_n
        for k in range(fade_n):
            out[start + k] *= 0.5 * (1.0 + math.cos(PI * (k + 1) / fade_n))
    return out


def write_wav_mono16(path: Path, samples: Sequence[float]) -> None:
    """Write floating-point samples in [-1.0, 1.0] as 22050 Hz 16-bit PCM mono WAV."""
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = array.array("h")
    scale = 32767.0
    for x in samples:
        if x > 0.9999:
            v = 32767
        elif x < -0.9999:
            v = -32767
        else:
            v = int(round(x * scale))
        pcm.append(v)

    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


# ---------------------------------------------------------------------------
# Guofeng Traditional Instruments (古筝 / 琵琶 / 竹笛 / 洞箫 / 战鼓 / 玉磬)
# ---------------------------------------------------------------------------


def synth_plucked_string(
    freq: float,
    duration: float,
    rng: random.Random,
    style: str = "guzheng",
    velocity: float = 0.85,
    decay_time: Optional[float] = None,
    slide_cents: float = 0.0,
) -> List[float]:
    """Karplus-Strong plucked Chinese string with fractional-delay allpass tuning
    and wooden soundboard body resonance.

    Styles:
      - 'guzheng': Warm silk/nylon over steel zither with singing sustain
      - 'pipa':    Crisp percussive lute with bright fingernail transient
      - 'guqin':   Deep meditative mellow zither with dark woody warmth
    """
    n = max(64, int(duration * SR))
    if style == "pipa":
        a = 0.24
        pluck_pos = 0.14
        if decay_time is None:
            decay_time = max(0.45, 1.35 * (300.0 / max(120.0, freq)) ** 0.35)
        exc_lp = 0.45
        body_lo, body_hi = 460.0, 1280.0
    elif style == "guqin":
        a = 0.56
        pluck_pos = 0.32
        if decay_time is None:
            decay_time = max(1.6, 3.2 * (220.0 / max(85.0, freq)) ** 0.25)
        exc_lp = 0.72
        body_lo, body_hi = 210.0, 560.0
    else:  # guzheng
        a = 0.36
        pluck_pos = 0.23
        if decay_time is None:
            decay_time = max(1.1, 2.75 * (300.0 / max(110.0, freq)) ** 0.32)
        exc_lp = 0.56
        body_lo, body_hi = 285.0, 840.0

    # Exact fractional delay period accounting for 1-pole loop LP phase delay `a`
    p_exact = SR / max(50.0, freq)
    L = int(math.floor(p_exact - a))
    frac = (p_exact - a) - L
    if frac < 0.08:
        L -= 1
        frac += 1.0
    L = max(4, L)
    c_target = (1.0 - frac) / (1.0 + frac)

    # Loop decay factor for 60dB decay over `decay_time`
    g = min(0.9982, 0.001 ** (p_exact / (max(0.15, decay_time) * SR)))

    # Warm filtered pluck excitation + slight fundamental half-sine body
    raw = [rng.uniform(-1.0, 1.0) for _ in range(L)]
    exc = [0.0] * L
    st = 0.0
    # Circular warm-up of excitation smoother
    for v in raw:
        st = (1.0 - exc_lp) * v + exc_lp * st
    for i in range(L):
        st = (1.0 - exc_lp) * raw[i] + exc_lp * st
        exc[i] = st + 0.32 * math.sin(TWO_PI * i / L)

    # Pluck-position comb filter for authentic string harmonic spectrum
    pos = max(1, min(L - 1, int(L * pluck_pos)))
    ring = [exc[i] - 0.62 * exc[(i - pos) % L] for i in range(L)]
    mean_r = sum(ring) / L
    ring = [(v - mean_r) for v in ring]
    pk = max((abs(v) for v in ring), default=1.0)
    if pk > 1e-6:
        inv_pk = velocity / pk
        ring = [v * inv_pk for v in ring]

    # Optional slight pitch bend at note onset (古筝上滑音 / 古琴吟)
    slide_samples = int(0.085 * SR) if abs(slide_cents) > 1.0 else 0
    if slide_samples > 0:
        p_start = SR / max(50.0, freq * (2.0 ** (slide_cents / 1200.0)))
        frac_start = max(0.08, min(1.35, (p_start - a) - L))
        c_start = max(-0.82, min(0.82, (1.0 - frac_start) / (1.0 + frac_start)))
    else:
        c_start = c_target

    out = [0.0] * n
    ptr = 0
    prev_lp = 0.0
    prev_ap_x = 0.0
    prev_ap_y = 0.0
    one_m_a = 1.0 - a
    att_n = max(1, int(0.0035 * SR))
    rel_n = min(n // 4, int(0.045 * SR))
    rel_start = n - rel_n

    for i in range(n):
        cur = ring[ptr]
        lp = one_m_a * cur + a * prev_lp
        prev_lp = lp

        if i < slide_samples:
            t_s = i / slide_samples
            c_cur = c_start + (c_target - c_start) * (1.0 - (1.0 - t_s) * (1.0 - t_s))
        else:
            c_cur = c_target

        ap = c_cur * lp + prev_ap_x - c_cur * prev_ap_y
        prev_ap_x = lp
        prev_ap_y = ap
        ring[ptr] = g * ap

        ptr += 1
        if ptr == L:
            ptr = 0

        env = 1.0
        if i < att_n:
            env = i / att_n
        elif i >= rel_start and rel_n > 0:
            env = (n - i) / rel_n
        out[i] = cur * env

    # Wooden soundboard body resonance
    body1 = biquad_filter(out, "bp", body_lo, q=2.1)
    body2 = biquad_filter(out, "bp", body_hi, q=2.4)
    if style == "pipa":
        # Add crisp fingernail plectrum transient (10ms)
        click_n = min(n, int(0.012 * SR))
        click = [rng.uniform(-1.0, 1.0) * math.exp(-i / (0.003 * SR)) for i in range(click_n)]
        click = biquad_filter(click, "bp", 3100.0, q=1.8)
        for i in range(n):
            out[i] = out[i] * 0.72 + body1[i] * 0.22 + body2[i] * 0.18
        for i in range(click_n):
            out[i] += click[i] * 0.34 * velocity
    elif style == "guqin":
        for i in range(n):
            out[i] = out[i] * 0.66 + body1[i] * 0.36 + body2[i] * 0.14
    else:  # guzheng
        for i in range(n):
            out[i] = out[i] * 0.74 + body1[i] * 0.24 + body2[i] * 0.14

    return out


def synth_bamboo_flute(
    freq: float,
    duration: float,
    rng: random.Random,
    style: str = "dizi",
    velocity: float = 0.80,
    slide_from_hz: Optional[float] = None,
    slide_dur: float = 0.065,
    vibrato_rate: float = 5.0,
    vibrato_cents: float = 14.0,
) -> List[float]:
    """Expressive breathy Chinese Dizi (竹笛) or Xiao (洞箫) note.

    Combines smooth harmonic overtone shaping, expressive pitch glide (倚音),
    delayed vibrato (气颤音), and dual-band bamboo air chiff noise.
    """
    n = max(64, int(duration * SR))
    if style == "xiao":
        att_s = min(0.14, duration * 0.25)
        rel_s = min(0.18, duration * 0.30)
        h2_base, h3_base, h4_base = 0.15, 0.055, 0.015
        breath_amt = 0.13
        chiff_amt = 0.22
        vib_delay = 0.24
    else:  # dizi
        att_s = min(0.065, duration * 0.20)
        rel_s = min(0.10, duration * 0.25)
        h2_base, h3_base, h4_base = 0.27, 0.095, 0.032
        breath_amt = 0.075
        chiff_amt = 0.18
        vib_delay = 0.18

    att_n = max(1, int(att_s * SR))
    rel_n = max(1, int(rel_s * SR))
    rel_start = n - rel_n
    slide_n = int(slide_dur * SR) if slide_from_hz is not None else 0

    # Breath turbulence noise shaped to tube resonance + upper air edge
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    air_lo = biquad_filter(noise, "bp", min(freq * 1.04, 3800.0), q=3.4)
    air_hi = biquad_filter(noise, "bp", min(freq * 2.45, 4400.0), q=2.2)

    out = [0.0] * n
    phase = 0.0
    inv_sr = 1.0 / SR
    vib_mul = vibrato_cents / 1200.0 * math.log(2.0)

    for i in range(n):
        t = i * inv_sr
        # Smooth breath pressure envelope with gentle musical arch
        if i < att_n:
            env = 0.5 * (1.0 - math.cos(PI * i / att_n))
        elif i >= rel_start:
            env = 0.5 * (1.0 + math.cos(PI * (i - rel_start) / rel_n))
        else:
            u = (i - att_n) / max(1, rel_start - att_n)
            env = 0.90 + 0.10 * math.sin(PI * u)

        # Pitch contour: smooth glide + delayed vibrato
        if slide_n > 0 and i < slide_n:
            u_s = i / slide_n
            # Cubic ease-out slide
            e_s = 1.0 - (1.0 - u_s) ** 3
            f_cur = slide_from_hz + (freq - slide_from_hz) * e_s
        else:
            f_cur = freq

        vib_env = 0.0
        if t > vib_delay:
            v_u = min(1.0, (t - vib_delay) / 0.28)
            vib_env = v_u * v_u * (3.0 - 2.0 * v_u)
        vib_sin = math.sin(TWO_PI * vibrato_rate * t)
        f_inst = f_cur * (1.0 + vib_env * vib_mul * vib_sin)
        amp_vib = 1.0 + 0.04 * vib_env * vib_sin

        phase += TWO_PI * f_inst * inv_sr
        if phase > TWO_PI:
            phase -= TWO_PI

        # Bamboo Dimo (笛膜) overtone bloom on stronger breath pressure
        bloom = 0.78 + 0.35 * env
        tone = (
            math.sin(phase)
            + (h2_base * bloom) * math.sin(2.0 * phase + 0.3)
            + (h3_base * bloom) * math.sin(3.0 * phase + 0.7)
            + (h4_base * bloom) * math.sin(4.0 * phase)
        )

        chiff = math.exp(-t / 0.048) * chiff_amt
        air = (air_lo[i] * 0.65 + air_hi[i] * 0.35) * (breath_amt + chiff)
        out[i] = (tone * 0.64 + air) * env * amp_vib * velocity

    # Warm wood-flute roll-off above 5.5 kHz so tone is silky never shrill
    return biquad_filter(out, "lp", 5200.0, q=0.72)


def synth_war_drum(
    rng: random.Random,
    f_start: float = 148.0,
    f_end: float = 55.0,
    duration: float = 0.48,
    velocity: float = 1.0,
) -> List[float]:
    """Resonant Chinese war drum (大鼓 / 战鼓) with leather slap & Bessel mode."""
    n = int(duration * SR)
    slap_raw = [rng.uniform(-1.0, 1.0) * math.exp(-i / (0.016 * SR)) for i in range(n)]
    slap = biquad_filter(slap_raw, "bp", 760.0, q=1.1)

    out = [0.0] * n
    ph1 = 0.0
    ph2 = 0.0
    inv_sr = 1.0 / SR
    for i in range(n):
        t = i * inv_sr
        f = f_end + (f_start - f_end) * math.exp(-t / 0.045)
        ph1 += TWO_PI * f * inv_sr
        ph2 += TWO_PI * (f * 1.59) * inv_sr
        env_body = (1.0 - math.exp(-t / 0.003)) * math.exp(-t / 0.18)
        env_mode = math.exp(-t / 0.075)
        body = math.sin(ph1) * env_body + 0.26 * math.sin(ph2) * env_mode
        s = body * 0.88 + slap[i] * 0.42
        out[i] = math.tanh(s * 1.45) * velocity
    return out


def synth_wood_rim(rng: random.Random, freq: float = 1320.0, velocity: float = 0.65) -> List[float]:
    """Crisp Chinese wooden rim / clapper (鼓边 / 梆子) accent."""
    n = int(0.08 * SR)
    noise = [rng.uniform(-1.0, 1.0) * math.exp(-i / (0.008 * SR)) for i in range(n)]
    hit = biquad_filter(noise, "bp", freq * 1.6, q=2.5)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        env = math.exp(-t / 0.016)
        tone = math.sin(TWO_PI * freq * t) + 0.48 * math.sin(TWO_PI * freq * 1.72 * t)
        out[i] = (tone * 0.55 * env + hit[i] * 0.50) * velocity
    return out


def synth_bell_chime(
    base_hz: float,
    duration: float,
    velocity: float = 0.6,
    kind: str = "jade",
) -> List[float]:
    """Jade chime (玉磬), temple bell (古钟), or bronze gong (大锣)."""
    n = int(duration * SR)
    if kind == "gong":
        partials = [
            (1.00, 1.00, 0.82),
            (1.41, 0.68, 0.66),
            (1.98, 0.52, 0.50),
            (2.67, 0.36, 0.36),
            (3.48, 0.24, 0.24),
            (4.31, 0.16, 0.18),
        ]
        att = 0.025
    elif kind == "temple_bell":
        partials = [
            (1.00, 1.00, 0.90),
            (1.003, 0.45, 0.86),
            (2.00, 0.42, 0.58),
            (2.76, 0.28, 0.42),
            (3.98, 0.15, 0.26),
        ]
        att = 0.008
    else:  # jade chime
        partials = [
            (1.00, 1.00, 0.72),
            (1.002, 0.35, 0.68),
            (2.00, 0.30, 0.45),
            (3.01, 0.16, 0.28),
            (4.52, 0.08, 0.16),
        ]
        att = 0.005

    out = [0.0] * n
    inv_sr = 1.0 / SR
    for ratio, amp, rel_dec in partials:
        f = base_hz * ratio
        if f >= SR * 0.45:
            continue
        tau = max(0.06, duration * rel_dec * 0.48)
        w = TWO_PI * f
        for i in range(n):
            t = i * inv_sr
            env = (1.0 - math.exp(-t / att)) * math.exp(-t / tau)
            out[i] += amp * env * math.sin(w * t)

    # Smooth tail fade-out
    tail = min(n // 5, int(0.08 * SR))
    for k in range(tail):
        out[n - 1 - k] *= k / tail

    pk = max((abs(v) for v in out), default=1.0)
    if pk > 1e-6:
        s = velocity / pk
        out = [v * s for v in out]
    return out


def synth_drone_pad(
    duration: float,
    root_notes: Sequence[Tuple[float, float, str, str]],
    lfo_cycles: int = 2,
    amp: float = 0.22,
    lp_hz: float = 420.0,
) -> List[float]:
    """Warm, breathing circular low fifth drone pad across chord sections.

    `root_notes`: list of `(start_sec, end_sec, root_note, fifth_note)`.
    Crossfades smoothly between chord roots and wraps cleanly around loop end.
    """
    n = int(round(duration * SR))
    out = zeros(n)
    xfade = 0.45  # smooth 450ms crossfade between harmonic pads

    for idx, (t0, t1, r_note, f_note) in enumerate(root_notes):
        seg_dur = (t1 - t0) + xfade
        sn = int(round(seg_dur * SR))
        f1 = note_hz(r_note)
        f2 = note_hz(f_note)
        f3 = f1 * 2.0
        seg = [0.0] * sn
        xf_n = max(1, int(xfade * SR))
        for i in range(sn):
            t = i / SR
            env = 1.0
            if i < xf_n:
                env = 0.5 * (1.0 - math.cos(PI * i / xf_n))
            elif i > sn - xf_n:
                env = 0.5 * (1.0 + math.cos(PI * (i - (sn - xf_n)) / xf_n))
            # Soft warm harmonic blend
            v = (
                0.55 * math.sin(TWO_PI * f1 * t)
                + 0.22 * math.sin(TWO_PI * f1 * 2.0 * t + 0.4)
                + 0.34 * math.sin(TWO_PI * f2 * t + 0.8)
                + 0.14 * math.sin(TWO_PI * f3 * t + 1.1)
            )
            seg[i] = v * env
        mix_circular(out, seg, int(round((t0 - xfade * 0.5) * SR)), amp)

    # Gentle circular breathing LFO
    lfo_f = periodic_hz(lfo_cycles / duration, duration)
    for i in range(n):
        breath = 0.84 + 0.16 * math.sin(TWO_PI * lfo_f * (i / SR))
        out[i] *= breath

    return biquad_filter(out, "lp", lp_hz, q=0.70, circular=True)


def synth_circular_wind(duration: float, rng: random.Random, amp: float = 0.055, center_hz: float = 360.0) -> List[float]:
    """Soft seamless mountain / canyon wind ambience."""
    n = int(round(duration * SR))
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    bed1 = biquad_filter(raw, "bp", center_hz, q=1.8, circular=True)
    bed2 = biquad_filter(raw, "bp", center_hz * 1.75, q=2.6, circular=True)
    sw1 = periodic_hz(2.0 / duration, duration)
    sw2 = periodic_hz(3.0 / duration, duration)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        w1 = 0.55 + 0.45 * math.sin(TWO_PI * sw1 * t)
        w2 = 0.45 + 0.45 * math.sin(TWO_PI * sw2 * t + 1.3)
        out[i] = (bed1[i] * w1 * 0.72 + bed2[i] * w2 * 0.38) * amp
    return out


# ---------------------------------------------------------------------------
# 3 Seamless Looping Guofeng BGM Tracks
# ---------------------------------------------------------------------------


def gen_bgm_peace() -> List[float]:
    """bgm_peace.wav — Serene mountain sect / village / cave abode / title theme.

    20.0s exact seamless loop (8 bars @ 96 BPM, 4/4), D-E-G-A-B pentatonic
    (D徵 / G宫调式): flowing Guzheng arpeggios, lyrical breathy Dizi bamboo
    flute, subtle jade chimes, and warm mountain-mist drone.
    """
    rng = random.Random(1001)
    bpm = 96.0
    beat = 60.0 / bpm  # 0.625s
    bar = beat * 4.0   # 2.50s
    dur = bar * 8.0    # 20.00s
    n = int(round(dur * SR))
    mix = zeros(n)

    # 1. Warm harmonic pad (D5 -> E5 -> G5 -> A5 -> D5 modal flow)
    pad = synth_drone_pad(
        dur,
        [
            (0.0, bar * 2.0, "D2", "A2"),
            (bar * 2.0, bar * 4.0, "E2", "B2"),
            (bar * 4.0, bar * 6.0, "G2", "D3"),
            (bar * 6.0, bar * 7.2, "A2", "E3"),
            (bar * 7.2, bar * 8.0, "D2", "A2"),
        ],
        lfo_cycles=4,
        amp=0.17,
        lp_hz=360.0,
    )
    mix_circular(mix, pad, 0, 1.0)

    # Whisper of mountain breeze
    mix_circular(mix, synth_circular_wind(dur, rng, amp=0.032, center_hz=380.0), 0, 1.0)

    # 2. Flowing Guzheng arpeggio patterns across 8 bars (D-E-G-A-B strictly)
    bar_arps = [
        # Bar 0 (D): airy opening
        [("D3", 0.0, 0.75), ("A3", 0.5, 0.55), ("D4", 1.0, 0.65), ("E4", 1.5, 0.52),
         ("A4", 2.0, 0.68), ("G4", 2.5, 0.50), ("E4", 3.0, 0.58), ("D4", 3.5, 0.48)],
        # Bar 1 (D): gentle bloom
        [("D3", 0.0, 0.72), ("A3", 0.5, 0.52), ("E4", 1.0, 0.62), ("A4", 1.5, 0.55),
         ("B4", 2.0, 0.64), ("A4", 2.5, 0.50), ("G4", 3.0, 0.56), ("E4", 3.5, 0.46)],
        # Bar 2 (Em7 pentatonic): wistful lift
        [("E3", 0.0, 0.74), ("B3", 0.5, 0.54), ("E4", 1.0, 0.64), ("G4", 1.5, 0.52),
         ("B4", 2.0, 0.66), ("A4", 2.5, 0.52), ("G4", 3.0, 0.58), ("E4", 3.5, 0.48)],
        # Bar 3 (E -> D transition + delicate glissando flourish)
        [("E3", 0.0, 0.70), ("B3", 0.5, 0.52), ("G4", 1.0, 0.60), ("A4", 1.5, 0.54),
         ("B4", 2.0, 0.62), ("D5", 2.5, 0.56)],
        # Bar 4 (G): serene sunrise warmth
        [("G3", 0.0, 0.76), ("D4", 0.5, 0.56), ("G4", 1.0, 0.68), ("A4", 1.5, 0.54),
         ("B4", 2.0, 0.68), ("D5", 2.5, 0.58), ("B4", 3.0, 0.56), ("A4", 3.5, 0.48)],
        # Bar 5 (G -> E): flowing water
        [("G3", 0.0, 0.72), ("D4", 0.5, 0.52), ("A4", 1.0, 0.62), ("B4", 1.5, 0.56),
         ("D5", 2.0, 0.66), ("B4", 2.5, 0.52), ("A4", 3.0, 0.58), ("G4", 3.5, 0.48)],
        # Bar 6 (A sus): suspended horizon
        [("A3", 0.0, 0.75), ("E4", 0.5, 0.55), ("A4", 1.0, 0.65), ("B4", 1.5, 0.54),
         ("D5", 2.0, 0.66), ("B4", 2.5, 0.52), ("A4", 3.0, 0.58), ("E4", 3.5, 0.48)],
        # Bar 7 (A -> D home + ethereal upward glissando into Bar 0!)
        [("A3", 0.0, 0.70), ("E4", 0.5, 0.52), ("G4", 1.0, 0.60), ("E4", 1.5, 0.52),
         ("D4", 2.0, 0.68), ("A3", 2.5, 0.52)],
    ]

    for b_idx, notes in enumerate(bar_arps):
        for pitch, bt, vel in notes:
            t = b_idx * bar + bt * beat
            pl = synth_plucked_string(
                note_hz(pitch),
                duration=2.15,
                rng=rng,
                style="guzheng",
                velocity=vel,
                slide_cents=-35.0 if (bt == 2.0 and b_idx in (1, 4, 6)) else 0.0,
            )
            mix_circular(mix, pl, int(round(t * SR)), 0.30)

    # Guzheng pentatonic glissando (刮奏) flourishes at end of Bar 3 & Bar 7
    gliss_1 = ["D4", "E4", "G4", "A4", "B4", "D5"]
    for idx, p in enumerate(gliss_1):
        t = 3.0 * bar + 3.05 * beat + idx * 0.055
        mix_circular(mix, synth_plucked_string(note_hz(p), 1.6, rng, "guzheng", 0.46 + idx * 0.04), int(round(t * SR)), 0.24)

    gliss_2 = ["D4", "E4", "G4", "A4", "B4", "D5", "E5", "G5"]
    for idx, p in enumerate(gliss_2):
        t = 7.0 * bar + 3.02 * beat + idx * 0.048
        mix_circular(mix, synth_plucked_string(note_hz(p), 1.8, rng, "guzheng", 0.40 + idx * 0.045), int(round(t * SR)), 0.22)

    # 3. Lyrical Breathy Dizi Bamboo Flute melody (spacious, singing phrasing)
    # Tuples: (start_beat_global, dur_beats, note, slide_from_note_or_None, velocity)
    flute_melody = [
        # Phrase A (Bars 0-1)
        (1.0, 1.5, "A4", "G4", 0.72),
        (2.5, 0.75, "B4", None, 0.68),
        (3.25, 0.75, "D5", None, 0.74),
        (4.0, 2.2, "E5", "D5", 0.80),
        (6.25, 0.75, "D5", None, 0.68),
        (7.0, 1.0, "B4", None, 0.65),
        # Phrase B (Bars 2-3)
        (8.0, 1.5, "A4", "G4", 0.74),
        (9.5, 0.5, "G4", None, 0.64),
        (10.0, 1.8, "E4", None, 0.70),
        (12.25, 0.75, "G4", "E4", 0.66),
        (13.0, 1.0, "A4", None, 0.72),
        (14.0, 1.6, "B4", "A4", 0.75),
        # Phrase C (Bars 4-5) — soaring mountain peak
        (16.0, 1.5, "D5", "B4", 0.80),
        (17.5, 0.75, "E5", None, 0.78),
        (18.25, 1.75, "G5", "E5", 0.84),
        (20.0, 1.25, "E5", None, 0.76),
        (21.25, 0.75, "D5", None, 0.72),
        (22.0, 1.7, "B4", "A4", 0.74),
        # Phrase D (Bars 6-7) — gentle descent to calm home
        (24.0, 1.25, "A4", "G4", 0.74),
        (25.25, 0.75, "B4", None, 0.70),
        (26.0, 1.75, "A4", None, 0.72),
        (28.0, 1.0, "G4", None, 0.66),
        (29.0, 1.0, "E4", None, 0.64),
        (30.0, 1.7, "D4", "E4", 0.68),
    ]
    for st_b, d_b, p, sl, vel in flute_melody:
        sl_hz = note_hz(sl) if sl else None
        fl = synth_bamboo_flute(
            note_hz(p),
            duration=d_b * beat,
            rng=rng,
            style="dizi",
            velocity=vel,
            slide_from_hz=sl_hz,
            vibrato_rate=4.8,
            vibrato_cents=14.0,
        )
        mix_circular(mix, fl, int(round(st_b * beat * SR)), 0.34)

    # 4. Sparse delicate Jade Chimes at section peaks
    for st_bar, p, v in [(0.0, "D5", 0.14), (4.0, "A5", 0.13), (6.0, "E5", 0.11)]:
        ch = synth_bell_chime(note_hz(p), 2.4, velocity=v, kind="jade")
        mix_circular(mix, ch, int(round(st_bar * bar * SR)), 1.0)

    # Circular misty mountain reverb + warm master
    rev = apply_reverb(mix, wet=0.28, decay=0.60, damp=0.40, circular=True)
    return master_polish(rev, target_peak=0.82, drive=1.08, circular=True)


def gen_bgm_wild() -> List[float]:
    """bgm_wild.wav — Atmospheric canyon / Yao forest / Underworld / Demon realm.

    20.0s exact seamless loop (8 bars @ 96 BPM half-time feel), A-C-D-E-G
    (A羽 minor pentatonic): haunting low Xiao bamboo flute, hollow breathy
    fifth drone, sparse dark Guqin plucks, soft canyon wind, distant temple drum.
    """
    rng = random.Random(2002)
    bpm = 96.0
    beat = 60.0 / bpm  # 0.625s
    bar = beat * 4.0   # 2.50s
    dur = bar * 8.0    # 20.00s
    n = int(round(dur * SR))
    mix = zeros(n)

    # 1. Deep mysterious Xiao / Temple Drone (A1/A2 + E2 + haunting shifts)
    pad = synth_drone_pad(
        dur,
        [
            (0.0, bar * 2.5, "A2", "E3"),
            (bar * 2.5, bar * 4.5, "G2", "D3"),
            (bar * 4.5, bar * 6.5, "D2", "A2"),
            (bar * 6.5, bar * 8.0, "E2", "A2"),
        ],
        lfo_cycles=2,
        amp=0.22,
        lp_hz=310.0,
    )
    mix_circular(mix, pad, 0, 1.0)

    # Soft sweeping canyon / spirit wind
    mix_circular(mix, synth_circular_wind(dur, rng, amp=0.075, center_hz=310.0), 0, 1.0)

    # 2. Sparse contemplative Guqin & dark Guzheng plucks (留白 aesthetic, A-C-D-E-G)
    guqin_notes = [
        (0.0, "A2", 0.85, 0.0, "guqin"),
        (1.5, "E3", 0.62, 0.0, "guqin"),
        (3.0, "A3", 0.58, -45.0, "guqin"),
        (5.0, "C4", 0.60, 0.0, "guzheng"),
        (6.5, "A3", 0.52, 0.0, "guqin"),
        (8.0, "G2", 0.80, 0.0, "guqin"),
        (9.5, "D3", 0.60, 0.0, "guqin"),
        (11.0, "G3", 0.56, -40.0, "guqin"),
        (13.0, "A3", 0.54, 0.0, "guzheng"),
        (14.5, "E3", 0.55, 0.0, "guqin"),
        (16.0, "D3", 0.82, 0.0, "guqin"),
        (17.5, "A3", 0.62, 0.0, "guqin"),
        (19.0, "C4", 0.58, -50.0, "guzheng"),
        (21.0, "D4", 0.56, 0.0, "guzheng"),
        (22.5, "A3", 0.52, 0.0, "guqin"),
        (24.0, "E3", 0.80, 0.0, "guqin"),
        (25.5, "G3", 0.58, 0.0, "guqin"),
        (27.5, "A3", 0.64, -40.0, "guqin"),
        (29.5, "E3", 0.55, 0.0, "guqin"),
        (31.0, "G3", 0.48, 0.0, "guzheng"),
    ]
    for st_b, p, vel, sl, st in guqin_notes:
        pl = synth_plucked_string(
            note_hz(p),
            duration=2.8,
            rng=rng,
            style=st,
            velocity=vel,
            slide_cents=sl,
        )
        mix_circular(mix, pl, int(round(st_b * beat * SR)), 0.34)

    # 3. Haunting low Xiao (洞箫) melody — spacious & evocative
    xiao_notes = [
        (1.0, 2.6, "E4", "D4", 0.78),
        (3.8, 1.4, "G4", None, 0.70),
        (5.4, 2.2, "A4", "G4", 0.76),
        # Silent breathing mist in bar 2...
        (10.0, 2.0, "G4", "A4", 0.72),
        (12.2, 1.3, "E4", None, 0.66),
        (13.6, 2.1, "D4", "E4", 0.70),
        # Rising ancient theme in bars 4-5
        (17.0, 1.8, "A4", "G4", 0.78),
        (19.0, 1.5, "C5", "A4", 0.82),
        (20.6, 2.6, "A4", None, 0.75),
        # Fading eerie descent in bars 6-7
        (25.0, 1.6, "G4", "A4", 0.72),
        (26.8, 1.5, "E4", None, 0.68),
        (28.5, 2.8, "A3", "C4", 0.70),
    ]
    for st_b, d_b, p, sl, vel in xiao_notes:
        sl_hz = note_hz(sl) if sl else None
        fl = synth_bamboo_flute(
            note_hz(p),
            duration=d_b * beat,
            rng=rng,
            style="xiao",
            velocity=vel,
            slide_from_hz=sl_hz,
            slide_dur=0.09,
            vibrato_rate=4.3,
            vibrato_cents=16.0,
        )
        mix_circular(mix, fl, int(round(st_b * beat * SR)), 0.40)

    # 4. Distant muffled temple drum & muted bronze bell washes
    for st_bar, vel in [(0.0, 0.34), (2.0, 0.24), (4.0, 0.36), (6.0, 0.26), (7.5, 0.20)]:
        dm = synth_war_drum(rng, f_start=92.0, f_end=44.0, duration=0.65, velocity=vel)
        dm = biquad_filter(dm, "lp", 260.0, q=0.7)
        mix_circular(mix, dm, int(round(st_bar * bar * SR)), 0.70)

    for st_bar, p, vel in [(0.0, "A2", 0.16), (4.0, "D3", 0.14)]:
        g = synth_bell_chime(note_hz(p), 3.6, velocity=vel, kind="gong")
        g = biquad_filter(g, "lp", 1800.0, q=0.7)
        mix_circular(mix, g, int(round(st_bar * bar * SR)), 0.85)

    # Deep cavernous valley reverb
    rev = apply_reverb(mix, wet=0.34, decay=0.66, damp=0.45, circular=True)
    return master_polish(rev, target_peak=0.82, drive=1.10, circular=True)


def gen_bgm_battle() -> List[float]:
    """bgm_battle.wav — Energetic martial arts combat / Boss / Tribulation theme.

    16.0s exact seamless loop (8 bars @ 120 BPM, 4/4), E-G-A-B-D martial minor
    pentatonic (E羽调式): driving Chinese war drum pulse, rapid Pipa/Guzheng
    pentatonic riffs, fiery Dizi lead, brassy low tension drone, bronze gong.
    """
    rng = random.Random(3003)
    bpm = 120.0
    beat = 60.0 / bpm  # 0.50s
    bar = beat * 4.0   # 2.00s
    dur = bar * 8.0    # 16.00s
    n = int(round(dur * SR))
    mix = zeros(n)

    # 1. Tense low battle bass / drone pulse (E2 -> D2 -> G2/A2 -> B2 -> E2)
    pad = synth_drone_pad(
        dur,
        [
            (0.0, bar * 2.0, "E2", "B2"),
            (bar * 2.0, bar * 4.0, "D2", "A2"),
            (bar * 4.0, bar * 6.0, "E2", "B2"),
            (bar * 6.0, bar * 7.0, "A2", "E3"),
            (bar * 7.0, bar * 8.0, "B2", "E3"),
        ],
        lfo_cycles=8,
        amp=0.20,
        lp_hz=440.0,
    )
    mix_circular(mix, pad, 0, 1.0)

    # 2. Driving Chinese War Drums (大鼓) + Wooden Rim Strikes (梆子)
    # Base martial pattern per bar: booming pulse + syncopated drive
    for b_idx in range(8):
        b_t = b_idx * bar
        # War drum hits: (beat_offset, f_start, f_end, vel)
        if b_idx in (3, 7):
            # Exhilarating martial drum fill into section climax / loop point!
            drum_hits = [
                (0.0, 152.0, 56.0, 0.95),
                (0.75, 132.0, 62.0, 0.65),
                (1.5, 146.0, 56.0, 0.85),
                (2.0, 155.0, 58.0, 0.90),
                (2.5, 142.0, 60.0, 0.78),
                (3.0, 158.0, 58.0, 0.88),
                (3.25, 145.0, 62.0, 0.72),
                (3.5, 162.0, 58.0, 0.92),
                (3.75, 170.0, 60.0, 0.96),
            ]
        elif b_idx in (4, 5):
            # Heroic peak double-drive war drums
            drum_hits = [
                (0.0, 158.0, 54.0, 1.00),
                (0.5, 134.0, 62.0, 0.58),
                (1.0, 144.0, 58.0, 0.78),
                (1.5, 152.0, 56.0, 0.88),
                (2.0, 156.0, 55.0, 0.95),
                (2.75, 138.0, 60.0, 0.68),
                (3.0, 148.0, 56.0, 0.82),
                (3.5, 154.0, 58.0, 0.85),
            ]
        else:
            drum_hits = [
                (0.0, 152.0, 55.0, 0.95),
                (0.75, 130.0, 62.0, 0.56),
                (1.5, 148.0, 56.0, 0.84),
                (2.0, 152.0, 56.0, 0.90),
                (3.0, 142.0, 58.0, 0.76),
                (3.5, 148.0, 60.0, 0.72),
            ]
        for bt, fs, fe, vel in drum_hits:
            dm = synth_war_drum(rng, f_start=fs, f_end=fe, duration=0.38, velocity=vel)
            mix_circular(mix, dm, int(round((b_t + bt * beat) * SR)), 0.44)

        # Crisp wooden clapper / rim syncopation
        rim_beats = (0.5, 1.0, 2.25, 2.5, 3.25) if b_idx < 6 else (0.5, 1.0, 1.75, 2.5, 3.25)
        for rb in rim_beats:
            rm = synth_wood_rim(rng, freq=1360.0 if rb in (1.0, 2.5) else 1580.0, velocity=0.45)
            mix_circular(mix, rm, int(round((b_t + rb * beat) * SR)), 0.24)

    # 3. Rapid Pipa (琵琶) & Guzheng Pentatonic Riffs (E-G-A-B-D)
    pipa_bars = [
        # Bar 0 (Em): taut martial ostinato
        [("E4", 0.0), ("E4", 0.25), ("G4", 0.5), ("A4", 0.75), ("B4", 1.0), ("A4", 1.5),
         ("G4", 2.0), ("E4", 2.25), ("G4", 2.5), ("A4", 2.75), ("B4", 3.0), ("D5", 3.5)],
        # Bar 1 (Em): relentless answer
        [("E5", 0.0), ("D5", 0.5), ("B4", 0.75), ("A4", 1.0), ("G4", 1.5), ("A4", 1.75),
         ("B4", 2.0), ("A4", 2.5), ("G4", 2.75), ("E4", 3.0), ("D4", 3.25), ("E4", 3.5)],
        # Bar 2 (D): fierce counter-push
        [("D4", 0.0), ("D4", 0.25), ("E4", 0.5), ("G4", 0.75), ("A4", 1.0), ("B4", 1.5),
         ("A4", 2.0), ("G4", 2.25), ("A4", 2.5), ("B4", 2.75), ("D5", 3.0), ("B4", 3.5)],
        # Bar 3 (D -> E): rapid 16th-note Pipa flurry!
        [("A4", 0.0), ("G4", 0.5), ("E4", 1.0), ("G4", 1.5),
         ("A4", 2.0), ("B4", 2.25), ("D5", 2.5), ("B4", 2.75),
         ("A4", 3.0), ("B4", 3.25), ("D5", 3.5), ("E5", 3.75)],
        # Bar 4 (Em high): heroic soaring combat theme
        [("E5", 0.0), ("E5", 0.25), ("D5", 0.5), ("B4", 0.75), ("A4", 1.0), ("B4", 1.5),
         ("D5", 2.0), ("D5", 2.25), ("B4", 2.5), ("A4", 2.75), ("G4", 3.0), ("A4", 3.5)],
        # Bar 5 (Em high): sword-clash escalation
        [("B4", 0.0), ("D5", 0.5), ("E5", 0.75), ("G5", 1.0), ("E5", 1.5), ("D5", 1.75),
         ("B4", 2.0), ("D5", 2.5), ("B4", 2.75), ("A4", 3.0), ("G4", 3.5)],
        # Bar 6 (Am): dramatic tension turn
        [("A4", 0.0), ("A4", 0.25), ("B4", 0.5), ("D5", 0.75), ("E5", 1.0), ("D5", 1.5),
         ("B4", 2.0), ("A4", 2.25), ("G4", 2.5), ("A4", 2.75), ("B4", 3.0), ("A4", 3.5)],
        # Bar 7 (B -> E): blazing tremolo ramp back into Bar 0!
        [("B4", 0.0), ("B4", 0.25), ("A4", 0.5), ("G4", 0.75), ("E4", 1.0), ("G4", 1.5),
         ("A4", 2.0), ("B4", 2.25), ("D5", 2.5), ("E5", 2.75),
         ("D5", 3.0), ("B4", 3.25), ("A4", 3.5), ("G4", 3.75)],
    ]
    for b_idx, riff in enumerate(pipa_bars):
        b_t = b_idx * bar
        for idx, (p, bt) in enumerate(riff):
            vel = 0.88 if (bt in (0.0, 1.0, 2.0, 3.0)) else 0.68
            pl = synth_plucked_string(note_hz(p), duration=0.55, rng=rng, style="pipa", velocity=vel)
            mix_circular(mix, pl, int(round((b_t + bt * beat) * SR)), 0.26)

        # Low Guzheng bass-string power plucks on beats 1 and 3
        bass_p = ("E3", "B3") if b_idx in (0, 1, 4, 5) else (("D3", "A3") if b_idx in (2, 3) else ("A3", "B3"))
        for k, bp in enumerate(bass_p):
            pl_b = synth_plucked_string(note_hz(bp), duration=1.1, rng=rng, style="guzheng", velocity=0.82)
            mix_circular(mix, pl_b, int(round((b_t + k * 2.0 * beat) * SR)), 0.24)

    # 4. Fiery Dizi Bamboo Flute Heroic Lead
    dizi_lead = [
        # Bars 0-1
        (0.0, 1.0, "E5", "D5", 0.84),
        (1.0, 0.5, "G5", None, 0.78),
        (1.5, 1.25, "E5", None, 0.82),
        (2.75, 0.5, "D5", None, 0.74),
        (3.25, 0.75, "B4", None, 0.76),
        (4.0, 1.5, "A4", "G4", 0.80),
        (5.5, 0.5, "B4", None, 0.76),
        (6.0, 1.6, "E5", "D5", 0.84),
        # Bars 2-3
        (8.0, 1.0, "D5", "B4", 0.82),
        (9.0, 0.5, "E5", None, 0.78),
        (9.5, 1.0, "D5", None, 0.76),
        (10.5, 0.5, "B4", None, 0.74),
        (11.0, 1.0, "A4", None, 0.76),
        (12.0, 1.5, "G4", "A4", 0.78),
        (13.5, 0.5, "A4", None, 0.76),
        (14.0, 1.0, "B4", None, 0.82),
        (15.0, 0.9, "D5", None, 0.86),
        # Bars 4-5 (Climax!)
        (16.0, 1.25, "E5", "D5", 0.90),
        (17.25, 0.75, "G5", None, 0.88),
        (18.0, 1.5, "A5", "G5", 0.92),
        (19.5, 0.5, "G5", None, 0.84),
        (20.0, 1.25, "E5", None, 0.86),
        (21.25, 0.75, "D5", None, 0.82),
        (22.0, 1.75, "B4", "D5", 0.84),
        # Bars 6-7 (Climactic tension turnaround)
        (24.0, 1.0, "A4", "G4", 0.82),
        (25.0, 0.5, "B4", None, 0.80),
        (25.5, 1.0, "D5", None, 0.84),
        (26.5, 1.5, "E5", "D5", 0.88),
        (28.0, 1.0, "B4", None, 0.84),
        (29.0, 0.5, "D5", None, 0.82),
        (29.5, 0.5, "B4", None, 0.80),
        (30.0, 1.7, "A4", "B4", 0.82),
    ]
    for st_b, d_b, p, sl, vel in dizi_lead:
        sl_hz = note_hz(sl) if sl else None
        fl = synth_bamboo_flute(
            note_hz(p),
            duration=d_b * beat,
            rng=rng,
            style="dizi",
            velocity=vel,
            slide_from_hz=sl_hz,
            slide_dur=0.045,
            vibrato_rate=5.8,
            vibrato_cents=16.0,
        )
        mix_circular(mix, fl, int(round(st_b * beat * SR)), 0.31)

    # 5. Dramatic Bronze Gong crash at Bar 0 & Bar 4
    for st_bar, p, v in [(0.0, "E2", 0.24), (4.0, "B2", 0.20)]:
        gong = synth_bell_chime(note_hz(p), 2.8, velocity=v, kind="gong")
        mix_circular(mix, gong, int(round(st_bar * bar * SR)), 0.85)

    # Tight punchy martial hall reverb
    rev = apply_reverb(mix, wet=0.18, decay=0.44, damp=0.35, circular=True)
    return master_polish(rev, target_peak=0.86, drive=1.18, circular=True)


# ---------------------------------------------------------------------------
# 16 Punchy Combat / Cultivation / UI SFX
# ---------------------------------------------------------------------------


def _time_varying_bp_noise(
    n: int,
    rng: random.Random,
    f_start: float,
    f_end: float,
    q: float = 2.2,
    curve: str = "exp",
) -> List[float]:
    """Swept resonant state-variable bandpass noise for silky swooshes/whooshes."""
    out = [0.0] * n
    low = 0.0
    band = 0.0
    inv_q = 1.0 / max(0.5, q)
    for i in range(n):
        u = i / max(1, n - 1)
        if curve == "arch":
            # Rise then fall (for dodge wind / qi sweep)
            fc = f_start + (f_end - f_start) * math.sin(PI * u)
        elif curve == "exp":
            fc = f_start * ((f_end / max(20.0, f_start)) ** u)
        else:
            fc = f_start + (f_end - f_start) * u
        fc = max(40.0, min(fc, SR * 0.34))
        f_coeff = 2.0 * math.sin(PI * fc / SR)
        x = rng.uniform(-1.0, 1.0)
        low += f_coeff * band
        high = x - low - inv_q * band
        band += f_coeff * high
        out[i] = band
    return out


def gen_sfx_sword(combo_idx: int) -> List[float]:
    """sword_1 / sword_2 / sword_3 — Crisp swooshes with metallic sword shimmer."""
    rng = random.Random(4100 + combo_idx)
    if combo_idx == 1:
        dur = 0.24
        f0, f1 = 2100.0, 520.0
        shimmer = (2880.0, 4340.0)
        ring_amt = 0.24
    elif combo_idx == 2:
        dur = 0.26
        f0, f1 = 2550.0, 680.0
        shimmer = (3360.0, 5020.0)
        ring_amt = 0.28
    else:  # combo 3 heavy cleave
        dur = 0.36
        f0, f1 = 1680.0, 290.0
        shimmer = (1180.0, 2360.0, 3580.0)
        ring_amt = 0.34

    n = int(dur * SR)
    swoosh = _time_varying_bp_noise(n, rng, f0, f1, q=2.0, curve="exp")
    air_hi = _time_varying_bp_noise(n, rng, f0 * 1.45, f1 * 1.6, q=3.2, curve="exp")
    out = zeros(n)

    for i in range(n):
        t = i / SR
        u = i / n
        # Sharp aerodynamic swoosh envelope peaking ~22% into slash
        env = math.sin(PI * (u ** 0.62)) ** 1.3
        blade = 0.0
        for idx, sh_hz in enumerate(shimmer):
            sh_env = math.exp(-t / (0.085 + 0.03 * combo_idx)) * (1.0 - math.exp(-t / 0.008))
            blade += (0.65 ** idx) * sh_env * math.sin(TWO_PI * (sh_hz * (1.0 - 0.04 * u)) * t)
        punch = 0.0
        if combo_idx == 3:
            # Subtle low qi-cleave thump on 3rd combo hit
            f_lo = 170.0 * math.exp(-t / 0.05) + 65.0
            punch = 0.32 * math.sin(TWO_PI * f_lo * t) * math.exp(-t / 0.08)
        out[i] = (swoosh[i] * 0.85 + air_hi[i] * 0.40) * env + blade * ring_amt + punch

    return master_polish(out, target_peak=0.88, drive=1.18)


def gen_sfx_hit(heavy: bool) -> List[float]:
    """hit_light / hit_heavy — Punchy impact thump + crisp snap."""
    rng = random.Random(4202 if heavy else 4201)
    dur = 0.38 if heavy else 0.20
    n = int(dur * SR)

    snap_raw = [rng.uniform(-1.0, 1.0) * math.exp(-i / ((0.022 if heavy else 0.013) * SR)) for i in range(n)]
    snap = biquad_filter(snap_raw, "bp", 1650.0 if heavy else 2350.0, q=1.1)
    crunch = biquad_filter(snap_raw, "hp", 2800.0, q=0.9)

    out = zeros(n)
    ph = 0.0
    inv_sr = 1.0 / SR
    for i in range(n):
        t = i * inv_sr
        if heavy:
            f = 42.0 + 138.0 * math.exp(-t / 0.032)
            env_b = (1.0 - math.exp(-t / 0.002)) * math.exp(-t / 0.115)
            sub = math.sin(ph) * env_b + 0.32 * math.sin(ph * 1.85) * math.exp(-t / 0.045)
            out[i] = sub * 0.95 + snap[i] * 0.72 + crunch[i] * 0.35
        else:
            f = 68.0 + 142.0 * math.exp(-t / 0.020)
            env_b = (1.0 - math.exp(-t / 0.0015)) * math.exp(-t / 0.052)
            sub = math.sin(ph) * env_b
            out[i] = sub * 0.85 + snap[i] * 0.78 + crunch[i] * 0.32
        ph += TWO_PI * f * inv_sr

    if heavy:
        out = apply_reverb(out, wet=0.16, decay=0.38, damp=0.45)
    return master_polish(out, target_peak=0.90, drive=1.45 if heavy else 1.28)


def gen_sfx_parry_clang() -> List[float]:
    """parry_clang.wav — Bright resonant steel-on-steel ring + harmonic shimmer."""
    rng = random.Random(4301)
    dur = 0.56
    n = int(dur * SR)

    # Sharp steel impact transient
    imp_raw = [rng.uniform(-1.0, 1.0) * math.exp(-i / (0.008 * SR)) for i in range(n)]
    imp = biquad_filter(imp_raw, "hp", 2200.0, q=0.8)

    # Inharmonic sword-steel modes with shimmering twin detuning
    modes = [
        (1260.0, 0.85, 0.24),
        (1272.0, 0.45, 0.22),
        (2085.0, 0.72, 0.20),
        (2102.0, 0.38, 0.18),
        (3190.0, 0.56, 0.15),
        (4480.0, 0.40, 0.11),
        (5910.0, 0.24, 0.08),
    ]
    out = zeros(n)
    inv_sr = 1.0 / SR
    for hz, amp, tau in modes:
        w = TWO_PI * hz
        for i in range(n):
            t = i * inv_sr
            env = (1.0 - math.exp(-t / 0.0012)) * math.exp(-t / tau)
            out[i] += amp * env * math.sin(w * t)

    for i in range(n):
        out[i] = out[i] * 0.52 + imp[i] * 0.80

    out = apply_reverb(out, wet=0.22, decay=0.46, damp=0.28)
    return master_polish(out, target_peak=0.90, drive=1.22)


def gen_sfx_dodge_wind() -> List[float]:
    """dodge_wind.wav — Fast agile qinggong (轻功) air whoosh."""
    rng = random.Random(4401)
    dur = 0.28
    n = int(dur * SR)
    w1 = _time_varying_bp_noise(n, rng, 340.0, 1980.0, q=2.1, curve="arch")
    w2 = _time_varying_bp_noise(n, rng, 900.0, 3200.0, q=3.0, curve="arch")
    out = zeros(n)
    for i in range(n):
        u = i / n
        env = (math.sin(PI * (u ** 0.75)) ** 1.45)
        out[i] = (w1[i] * 0.82 + w2[i] * 0.42) * env
    return master_polish(out, target_peak=0.84, drive=1.08)


def gen_sfx_skill_sword() -> List[float]:
    """skill_sword.wav — Resonant sword-qi chime + sweeping wind surge."""
    rng = random.Random(4501)
    dur = 0.78
    n = int(dur * SR)
    out = zeros(n)

    # Sweeping qi wind surge
    wind = _time_varying_bp_noise(n, rng, 420.0, 2600.0, q=2.3, curve="arch")
    for i in range(n):
        u = i / n
        out[i] += wind[i] * 0.45 * (math.sin(PI * (u ** 0.65)) ** 1.2)

    # Singing crystalline sword-qi pentatonic chord (D5 - A5 - D6) + steel shimmer
    for delay_s, note, vel in [(0.0, "D5", 0.55), (0.045, "A5", 0.52), (0.095, "D6", 0.44)]:
        ch = synth_bell_chime(note_hz(note), dur - delay_s, velocity=vel, kind="jade")
        mix_linear(out, ch, int(delay_s * SR), 0.72)

    # Metallic sword-hum sweep
    ph = 0.0
    for i in range(n):
        t = i / SR
        f = 587.33 * (1.0 + 0.14 * math.exp(-t / 0.14))
        ph += TWO_PI * f * (1.0 / SR)
        env = (1.0 - math.exp(-t / 0.015)) * math.exp(-t / 0.28)
        out[i] += (0.28 * math.sin(ph) + 0.16 * math.sin(ph * 2.01) + 0.10 * math.sin(ph * 3.03)) * env

    out = apply_reverb(out, wet=0.26, decay=0.52, damp=0.30)
    return master_polish(out, target_peak=0.88, drive=1.15)


def gen_sfx_skill_thunder() -> List[float]:
    """skill_thunder.wav — Crackling electric snap + deep thunder crack."""
    rng = random.Random(4601)
    dur = 0.72
    n = int(dur * SR)
    out = zeros(n)

    # Clustered electric arc snaps in first 160ms
    crackle_raw = zeros(n)
    for t_ms, amp in [(0, 1.0), (18, 0.7), (42, 0.95), (68, 0.6), (95, 1.1), (130, 0.5)]:
        idx = int(t_ms * 0.001 * SR)
        burst = int(0.025 * SR)
        for k in range(burst):
            if idx + k < n:
                env = math.exp(-k / (0.005 * SR))
                crackle_raw[idx + k] += rng.uniform(-1.0, 1.0) * env * amp
    crackle = biquad_filter(crackle_raw, "hp", 1800.0, q=0.9)

    # Deep thunder crack + short rumble
    rumble_raw = [rng.uniform(-1.0, 1.0) * math.exp(-max(0.0, (i / SR) - 0.03) / 0.22) for i in range(n)]
    rumble_lo = biquad_filter(rumble_raw, "lp", 260.0, q=0.8)
    rumble_mid = biquad_filter(rumble_raw, "bp", 680.0, q=1.0)

    ph = 0.0
    for i in range(n):
        t = i / SR
        f = 46.0 + 180.0 * math.exp(-t / 0.035)
        ph += TWO_PI * f / SR
        boom = math.sin(ph) * math.exp(-t / 0.18) * (1.0 - math.exp(-t / 0.004))
        buzz = math.sin(TWO_PI * 195.0 * t) * math.exp(-t / 0.11) * (0.5 + 0.5 * math.sin(TWO_PI * 52.0 * t))
        out[i] = crackle[i] * 0.85 + rumble_lo[i] * 1.15 + rumble_mid[i] * 0.45 + boom * 0.65 + buzz * 0.25

    out = apply_reverb(out, wet=0.24, decay=0.52, damp=0.42)
    return master_polish(out, target_peak=0.90, drive=1.40)


def gen_sfx_skill_demon() -> List[float]:
    """skill_demon.wav — Dark resonant ghostly sweep + low rumble."""
    rng = random.Random(4701)
    dur = 0.86
    n = int(dur * SR)

    # Dark descending resonant formant sweep
    ghost_wind = _time_varying_bp_noise(n, rng, 920.0, 145.0, q=3.8, curve="exp")
    rumble_raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    rumble = biquad_filter(rumble_raw, "lp", 160.0, q=0.9)

    out = zeros(n)
    ph1 = 0.0
    ph2 = 0.0
    inv_sr = 1.0 / SR
    for i in range(n):
        t = i * inv_sr
        u = i / n
        env = (1.0 - math.exp(-t / 0.055)) * math.exp(-t / 0.34)
        # Ominous descending tritone / minor-second beating
        f1 = 220.0 * (0.48 ** u)
        f2 = f1 * 1.4142 * (1.0 + 0.025 * math.sin(TWO_PI * 7.5 * t))
        ph1 += TWO_PI * f1 * inv_sr
        ph2 += TWO_PI * f2 * inv_sr
        trem = 0.72 + 0.28 * math.sin(TWO_PI * 11.0 * t)
        voice = (math.sin(ph1) + 0.55 * math.sin(ph2) + 0.35 * math.sin(ph1 * 3.0)) * trem
        out[i] = (voice * 0.45 + ghost_wind[i] * 0.85 + rumble[i] * 0.95) * env

    out = apply_reverb(out, wet=0.30, decay=0.60, damp=0.50)
    return master_polish(out, target_peak=0.88, drive=1.30)


def gen_sfx_fly_start() -> List[float]:
    """fly_start.wav — Ascending crystalline sword-hum + exhilarating wind rush."""
    rng = random.Random(4801)
    dur = 0.90
    n = int(dur * SR)

    # Upward rushing cloud-sea wind
    wind = _time_varying_bp_noise(n, rng, 280.0, 2400.0, q=2.0, curve="exp")
    out = zeros(n)

    # Ascending sword-hum glide (D4 -> A4 -> D5)
    ph1 = 0.0
    ph2 = 0.0
    inv_sr = 1.0 / SR
    for i in range(n):
        t = i * inv_sr
        u = i / n
        env = math.sin(PI * (u ** 0.72)) ** 1.15
        f1 = note_hz("D4") * (2.0 ** (u * 1.0))  # Smooth octave climb D4 -> D5
        f2 = f1 * 1.5  # Open fifth crystalline shimmer
        ph1 += TWO_PI * f1 * inv_sr
        ph2 += TWO_PI * f2 * inv_sr
        hum = (0.55 * math.sin(ph1) + 0.38 * math.sin(ph2) + 0.16 * math.sin(ph1 * 3.0))
        out[i] = (wind[i] * 0.65 + hum * 0.58) * env

    # Sparkle ascending pentatonic jade pings (D5, E5, A5)
    for dt, p, vel in [(0.06, "D5", 0.35), (0.19, "E5", 0.38), (0.34, "A5", 0.42)]:
        mix_linear(out, synth_bell_chime(note_hz(p), dur - dt, velocity=vel, kind="jade"), int(dt * SR), 0.55)

    out = apply_reverb(out, wet=0.28, decay=0.55, damp=0.32)
    return master_polish(out, target_peak=0.86, drive=1.10)


def gen_sfx_tribulation_thunder() -> List[float]:
    """tribulation_thunder.wav — Dramatic heavenly thunderclap + rolling echo."""
    rng = random.Random(4901)
    dur = 1.75
    n = int(dur * SR)
    out = zeros(n)

    # 1. Brief ominous high-voltage sky charge (0..90ms)
    charge_n = int(0.11 * SR)
    charge = [rng.uniform(-1.0, 1.0) * (i / charge_n) for i in range(charge_n)]
    charge = biquad_filter(charge, "bp", 3400.0, q=2.5)
    mix_linear(out, charge, 0, 0.35)

    # 2. Colossal heavenly bolt crack at t = 0.085s
    strike_i = int(0.085 * SR)
    crack_n = n - strike_i
    crack_raw = zeros(crack_n)
    for dt_ms, amp in [(0, 1.2), (14, 0.85), (36, 0.95), (65, 0.55), (125, 0.40)]:
        k0 = int(dt_ms * 0.001 * SR)
        for k in range(int(0.035 * SR)):
            if k0 + k < crack_n:
                crack_raw[k0 + k] += rng.uniform(-1.0, 1.0) * math.exp(-k / (0.008 * SR)) * amp
    crack_hi = biquad_filter(crack_raw, "hp", 1200.0, q=0.8)
    mix_linear(out, crack_hi, strike_i, 0.90)

    # 3. Massive rolling mountain thunder + secondary echo booms
    rumble_raw = [rng.uniform(-1.0, 1.0) for _ in range(crack_n)]
    rum_lo = biquad_filter(rumble_raw, "lp", 210.0, q=0.75)
    rum_mid = biquad_filter(rumble_raw, "bp", 480.0, q=1.1)

    ph = 0.0
    inv_sr = 1.0 / SR
    for i in range(crack_n):
        t = i * inv_sr
        # Rolling secondary waves of heavenly thunder
        roll = (
            1.0 * math.exp(-t / 0.58)
            + 0.45 * math.exp(-((t - 0.36) ** 2) / 0.022)
            + 0.32 * math.exp(-((t - 0.78) ** 2) / 0.045)
        )
        # Smooth tail fade at very end
        tail = 1.0 if i < crack_n - int(0.18 * SR) else (crack_n - i) / (0.18 * SR)
        f = 34.0 + 135.0 * math.exp(-t / 0.065)
        ph += TWO_PI * f * inv_sr
        sub = math.sin(ph) * math.exp(-t / 0.32)
        out[strike_i + i] += (rum_lo[i] * 1.45 * roll + rum_mid[i] * 0.45 * roll + sub * 0.72) * tail

    out = apply_reverb(out, wet=0.34, decay=0.68, damp=0.48)
    return master_polish(out, target_peak=0.92, drive=1.45)


def gen_sfx_breakthrough() -> List[float]:
    """breakthrough.wav — Majestic Guofeng jade chime + ascending pentatonic chord."""
    rng = random.Random(5001)
    dur = 1.65
    n = int(dur * SR)
    out = zeros(n)

    # Majestic low temple bell foundation (D3)
    mix_linear(out, synth_bell_chime(note_hz("D3"), dur, velocity=0.68, kind="temple_bell"), 0, 0.72)

    # Radiant ascending D-pentatonic Guzheng + jade chime cascade
    arp = [
        (0.02, "D4", 0.65),
        (0.11, "E4", 0.66),
        (0.20, "G4", 0.70),
        (0.29, "A4", 0.74),
        (0.38, "B4", 0.76),
        (0.47, "D5", 0.84),
        (0.57, "E5", 0.82),
        (0.68, "A5", 0.90),
    ]
    for dt, p, vel in arp:
        rem = max(0.35, dur - dt)
        pl = synth_plucked_string(note_hz(p), rem, rng, style="guzheng", velocity=vel)
        mix_linear(out, pl, int(dt * SR), 0.32)
        if p in ("D4", "A4", "D5", "A5"):
            ch = synth_bell_chime(note_hz(p), rem, velocity=vel * 0.75, kind="jade")
            mix_linear(out, ch, int(dt * SR), 0.38)

    # Golden harmonic shimmer swell (D5 + A5 + D6)
    f_d5, f_a5, f_d6 = note_hz("D5"), note_hz("A5"), note_hz("D6")
    for i in range(n):
        t = i / SR
        u = i / n
        env = math.sin(PI * (u ** 0.85)) ** 1.35 * (1.0 - math.exp(-t / 0.25))
        chord = 0.50 * math.sin(TWO_PI * f_d5 * t) + 0.38 * math.sin(TWO_PI * f_a5 * t) + 0.22 * math.sin(TWO_PI * f_d6 * t)
        out[i] += chord * env * 0.26

    out = apply_reverb(out, wet=0.34, decay=0.66, damp=0.32)
    return master_polish(out, target_peak=0.88, drive=1.10)


def gen_sfx_alchemy() -> List[float]:
    """alchemy.wav — Warm cauldron bell chime + gentle effervescent qi sparkles."""
    rng = random.Random(5101)
    dur = 1.05
    n = int(dur * SR)
    out = zeros(n)

    # Warm bronze alchemy furnace chime (G4 + D5 + A5)
    mix_linear(out, synth_bell_chime(note_hz("G4"), dur, velocity=0.68, kind="temple_bell"), 0, 0.58)
    mix_linear(out, synth_bell_chime(note_hz("D5"), dur - 0.08, velocity=0.62, kind="jade"), int(0.08 * SR), 0.48)
    mix_linear(out, synth_bell_chime(note_hz("A5"), dur - 0.18, velocity=0.55, kind="jade"), int(0.18 * SR), 0.38)

    # Gentle effervescent spiritual-elixir bubbles & golden sparkles
    bubble_notes = ["G5", "A5", "B5", "D6", "E6", "G6", "A5", "D6", "B5", "E6"]
    for idx, p in enumerate(bubble_notes):
        t0 = 0.06 + idx * 0.072 + rng.uniform(-0.012, 0.012)
        b_dur = 0.085
        bn = int(b_dur * SR)
        f0 = note_hz(p) * 0.88
        f1 = note_hz(p) * 1.06
        bub = zeros(bn)
        ph = 0.0
        for k in range(bn):
            u = k / bn
            f = f0 + (f1 - f0) * (u ** 0.6)
            ph += TWO_PI * f / SR
            env = math.sin(PI * u) * math.exp(-u * 2.2)
            bub[k] = math.sin(ph) * env
        mix_linear(out, bub, int(t0 * SR), 0.18)

    # Soft silky steam hiss underneath
    steam_raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    steam = biquad_filter(steam_raw, "bp", 3600.0, q=1.8)
    for i in range(n):
        u = i / n
        out[i] += steam[i] * 0.09 * math.sin(PI * u) * math.exp(-u * 1.4)

    out = apply_reverb(out, wet=0.28, decay=0.56, damp=0.35)
    return master_polish(out, target_peak=0.86, drive=1.08)


def gen_sfx_soul_devour() -> List[float]:
    """soul_devour.wav — Eerie descending spirit vortex pull."""
    rng = random.Random(5201)
    dur = 0.95
    n = int(dur * SR)

    vortex = _time_varying_bp_noise(n, rng, 1380.0, 125.0, q=4.5, curve="exp")
    out = zeros(n)
    ph1 = 0.0
    ph2 = 0.0
    inv_sr = 1.0 / SR
    for i in range(n):
        t = i * inv_sr
        u = i / n
        # Swirling vacuum envelope: rises into a haunting pull, then vanishes inward
        env = (math.sin(PI * (u ** 0.78)) ** 1.15) * (1.0 - 0.18 * u)
        # Descending ethereal spirit pitch with eerie tremolo swirl
        f1 = 540.0 * ((115.0 / 540.0) ** (u ** 0.85))
        f2 = f1 * 1.498  # eerie hollow fifth
        ph1 += TWO_PI * f1 * inv_sr
        ph2 += TWO_PI * f2 * inv_sr
        swirl = 0.65 + 0.35 * math.sin(TWO_PI * (4.5 + 8.5 * u) * t)
        wail = (0.62 * math.sin(ph1) + 0.32 * math.sin(ph2) + 0.14 * math.sin(ph1 * 2.5)) * swirl
        out[i] = (vortex[i] * 0.78 * swirl + wail * 0.56) * env

    out = apply_reverb(out, wet=0.32, decay=0.62, damp=0.45)
    return master_polish(out, target_peak=0.86, drive=1.18)


def gen_sfx_ui_click() -> List[float]:
    """ui_click.wav — Crisp subtle wooden/jade UI tap (0.15s)."""
    rng = random.Random(5301)
    dur = 0.15
    n = int(dur * SR)

    # Soft bamboo/wood micro-knock
    imp = [rng.uniform(-1.0, 1.0) * math.exp(-i / (0.0035 * SR)) for i in range(n)]
    wood_tap = biquad_filter(imp, "bp", 1150.0, q=2.8)

    # Delicate crystalline jade ping
    out = zeros(n)
    inv_sr = 1.0 / SR
    for i in range(n):
        t = i * inv_sr
        wood_body = math.sin(TWO_PI * 860.0 * t) * math.exp(-t / 0.011)
        jade_ping = (
            math.sin(TWO_PI * 2349.3 * t) * 0.65 * math.exp(-t / 0.032)
            + math.sin(TWO_PI * 3520.0 * t) * 0.25 * math.exp(-t / 0.020)
        )
        att = 1.0 - math.exp(-t / 0.0012)
        rel = 1.0 if i < n - int(0.02 * SR) else (n - i) / (0.02 * SR)
        out[i] = (wood_tap[i] * 0.55 + wood_body * 0.45 + jade_ping * 0.52) * att * rel

    return master_polish(out, target_peak=0.76, drive=1.05)


# ---------------------------------------------------------------------------
# Main Build Entrypoint & Verification
# ---------------------------------------------------------------------------


def build_all(out_dir: Path = OUT_DIR) -> List[Tuple[str, Path, List[float]]]:
    tasks = [
        ("bgm_peace.wav", gen_bgm_peace),
        ("bgm_wild.wav", gen_bgm_wild),
        ("bgm_battle.wav", gen_bgm_battle),
        ("sword_1.wav", lambda: gen_sfx_sword(1)),
        ("sword_2.wav", lambda: gen_sfx_sword(2)),
        ("sword_3.wav", lambda: gen_sfx_sword(3)),
        ("hit_light.wav", lambda: gen_sfx_hit(False)),
        ("hit_heavy.wav", lambda: gen_sfx_hit(True)),
        ("parry_clang.wav", gen_sfx_parry_clang),
        ("dodge_wind.wav", gen_sfx_dodge_wind),
        ("skill_sword.wav", gen_sfx_skill_sword),
        ("skill_thunder.wav", gen_sfx_skill_thunder),
        ("skill_demon.wav", gen_sfx_skill_demon),
        ("fly_start.wav", gen_sfx_fly_start),
        ("tribulation_thunder.wav", gen_sfx_tribulation_thunder),
        ("breakthrough.wav", gen_sfx_breakthrough),
        ("alchemy.wav", gen_sfx_alchemy),
        ("soul_devour.wav", gen_sfx_soul_devour),
        ("ui_click.wav", gen_sfx_ui_click),
    ]

    out_dir.mkdir(parents=True, exist_ok=True)
    results: List[Tuple[str, Path, List[float]]] = []
    t_all = time.monotonic()

    print(f"Generating {len(tasks)} Guofeng audio assets into {out_dir} ({SR} Hz 16-bit mono)...")
    for filename, fn in tasks:
        t0 = time.monotonic()
        buf = fn()
        dest = out_dir / filename
        write_wav_mono16(dest, buf)
        dt = time.monotonic() - t0
        size_kb = dest.stat().st_size / 1024.0
        dur = len(buf) / SR
        pk = max((abs(v) for v in buf), default=0.0)
        rms = math.sqrt(sum(v * v for v in buf) / max(1, len(buf)))
        loop_info = ""
        if filename.startswith("bgm_"):
            jump = abs(buf[0] - buf[-1])
            loop_info = f" | loop_jump={jump:.5f}"
        print(f"  [OK] {filename:<24s} {dur:5.2f}s | {size_kb:6.1f} KB | peak={pk:.3f} rms={rms:.3f}{loop_info} ({dt:.2f}s)")
        results.append((filename, dest, buf))

    total_bytes = sum(p.stat().st_size for _, p, _ in results)
    elapsed = time.monotonic() - t_all
    print(f"Done: {len(results)} files, total {total_bytes / (1024 * 1024):.2f} MB ({total_bytes:,} bytes) in {elapsed:.2f}s")
    return results


if __name__ == "__main__":
    build_all()
