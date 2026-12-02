"""Produce original diesel, engine-brake, air-brake and park effects for Ruta de Carga Bolivia.

All sounds are synthesized here, none sampled. Loops are exactly one second long and built
from integer-Hz partials and integer-rate pulse trains, so they repeat without a seam.
Run from this folder: python3 synthesize_diesel.py  (needs numpy and ffmpeg).
"""
from pathlib import Path
import math
import random
import subprocess
import tempfile
import wave

import numpy as np

RATE = 24000
TAU = math.tau
OUT = Path(__file__).resolve().parent
T = np.arange(RATE) / RATE
PEAK = 27500 / 32768


def write_ogg(samples, name):
    """Normalize to a fixed peak and write mono 24 kHz Ogg Vorbis (-q:a 4, small files)."""
    samples = np.asarray(samples, dtype=np.float64)
    samples = samples / max(1e-6, float(np.max(np.abs(samples)))) * PEAK
    pcm = np.clip(samples * 32767, -32768, 32767).astype("<i2")
    with tempfile.TemporaryDirectory() as temp:
        wav = Path(temp) / "clip.wav"
        with wave.open(str(wav), "wb") as audio:
            audio.setparams((1, 2, RATE, len(pcm), "NONE", "not compressed"))
            audio.writeframes(pcm.tobytes())
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(wav), "-c:a",
                        "libvorbis", "-q:a", "4", str(OUT / (name + ".ogg"))], check=True)


def band_noise(lo, hi, seed, slope=0.0):
    """One-second periodic noise between lo and hi Hz, tilted by `slope`."""
    rng = np.random.default_rng(seed)
    spec = np.zeros(RATE // 2 + 1, dtype=complex)
    freqs = np.arange(lo, hi)
    amps = (freqs / freqs.mean()) ** (-slope)
    spec[lo:hi] = (rng.normal(size=freqs.size) + 1j * rng.normal(size=freqs.size)) * amps
    noise = np.fft.irfft(spec, RATE)
    return noise / np.max(np.abs(noise))


def pulse_env(rate, decay, seed, jitter=0.0):
    """One pulse every 1/rate s with exponential decay and per-pulse amplitude jitter (periodic)."""
    rng = np.random.default_rng(seed)
    phase = (T * rate) % 1.0
    index = np.floor(T * rate).astype(int)
    amp = 1.0 + jitter * rng.uniform(-1, 1, size=rate)
    return np.exp(-phase * decay) * np.clip(phase * 90.0, 0, 1) * amp[index]


def engine(family, speed, speed_band):
    """Engine loop: combustion body, valve train, injector tick at idle, intake air as load rises.

    `speed` is the firing rate in Hz (six cylinders), so 30/54/84 Hz match 630/1120/1750 rpm.
    """
    high, growl, fade = {
        "american": (9.0, 1.26, .78),
        "european": (6.0, .88, .69),
        "rigid": (12.0, .72, .82),
    }[family]
    crank = T * speed
    cycle = crank % 1.0
    bank = np.floor(crank).astype(int) % 6
    irregular = np.array([1.00, .82, 1.10, .92, 1.18, .83])[bank]
    envelope = np.sin(np.pi * cycle) * np.exp(-cycle * high)
    # Graves reducidos: el seno de la frecuencia de encendido ya no domina la mezcla.
    boom = (.20 * np.sin(TAU * speed * T) + .07 * np.sin(TAU * speed * 2 * T - .66)) * growl
    block = np.sin(TAU * speed / 3 * T + .73) * .05 + np.sin(TAU * speed / 6 * T) * .05
    valves = sum((fade ** h) * np.sin(TAU * speed * (h + 2) * T + h * .54) for h in range(1, 16))
    # Armónicas de la frecuencia de encendido (2x-12x) en 150-1200 Hz, marcadas por cada combustión.
    fire = sum(h ** -.6 * np.sin(TAU * h * speed * T + h * .9) for h in range(2, 13)
               if 150 <= h * speed <= 1200)
    fire = fire * (.45 + .55 * envelope)
    air = band_noise(120, 3000, 68 + speed + len(family), slope=0.8)
    regulator = .11 + speed_band * .15
    # Tableteo de inyectores: un golpe agudo por cada encendido.
    tick = band_noise(1800, 4200, 91 + speed, slope=0.2) * np.exp(-cycle * 60)
    intake = band_noise(700, 2200, 17 + speed, slope=0.6)
    return (block + boom + irregular * envelope * (valves * .5 + air * .72) * 2.8
            + fire * .34 + air * regulator + np.sin(TAU * (4 * speed + 96) * T) * .045 * speed_band
            + tick * (0.9 - 0.45 * speed_band) + intake * (0.05 + 0.20 * speed_band))


def turbo():
    """Turbo whine: integer tones with light amplitude wobble. Its volume follows throttle load."""
    # Poco tono puro: el 2.º armónico va desafinado y el resto es ruido filtrado.
    whine = (.16 * np.sin(TAU * 1420 * T) + .08 * np.sin(TAU * 2861 * T + .4))
    wobble = 1.0 + .25 * np.sin(TAU * 9 * T)
    return whine * wobble + band_noise(1500, 2600, 33, slope=0.4) * .9


def jake(pulses, decay_ms, jitter, noise_weight, level, seed):
    """Engine-brake bark: identical pulses at the pulse rate `pulses` (Hz) for one second.

    Each pulse is a broadband burst (400-3500 Hz, ~1 ms attack, decay `decay_ms`) plus a tonal part
    at whole multiples of the pulse rate. Tails overlap the next pulse, as the decay is longer than
    the period. Level II gets more noise and per-pulse amplitude jitter (rougher, louder).
    """
    rng = np.random.default_rng(seed)
    amps = 1.0 + jitter * rng.uniform(-1, 1, size=pulses)
    burst_f = np.arange(400, 3500, 53)
    burst_p = rng.uniform(0, TAU, burst_f.size)
    tone_k = np.arange(2, 13)
    tone_p = rng.uniform(0, TAU, tone_k.size)
    tau = decay_ms / 1000.0
    out = np.zeros(RATE)
    for k in range(pulses):
        t_rel = (T - k / pulses) % 1.0
        mask = t_rel < 6.0 * tau
        tt = t_rel[mask]
        env = np.minimum(tt / 0.001, 1.0) * np.exp(-tt / tau)
        burst = sum(np.sin(TAU * f * tt + p) for f, p in zip(burst_f, burst_p)) / math.sqrt(burst_f.size)
        tone = sum((0.5 / h) * np.sin(TAU * h * pulses * tt + p) for h, p in zip(tone_k, tone_p))
        out[mask] += amps[k] * env * (burst * noise_weight + tone * .6)
    return out


def click(kind):
    """Engine-brake switch: short mechanical click."""
    tick = band_noise(2000, 5000, 5, slope=0.2) * np.exp(-T * 120)
    thunk = np.sin(TAU * (180 if kind == "on" else 150) * T) * np.exp(-T * 45)
    return (tick * .9 + thunk * .6) * (1.0 if kind == "on" else .8) * (1 - np.exp(-T * 6000))


def hiss():
    """Service-brake air hiss, looped; its volume follows the pedal."""
    return band_noise(2500, 6500, 19, slope=0.4) * (1.0 + .10 * np.sin(TAU * 4 * T))


def squeal():
    """Pad squeal near standstill: periodic tones with light vibrato, looped."""
    vibrato = 1.0 + .03 * np.sin(TAU * 7 * T)
    # Sin seno puro de 2900 Hz: el chirrido es sobre todo banda de ruido con un armónico desafinado.
    detuned = np.sin(TAU * 5813 * T * vibrato) * .10
    return (detuned + band_noise(2600, 3400, 44, slope=0.6) * .9) * (1.0 + .25 * np.sin(TAU * 3 * T))


def air_release():
    """Brake release PSSSHT after a hard stop."""
    body = band_noise(1800, 7000, 12, slope=0.1) * np.exp(-T * 5.5) * (1 - np.exp(-T * 120))
    thud = np.sin(TAU * 95 * T) * np.exp(-T * 25) * .25
    return body + thud


def park_on():
    """Parking brake set: mechanical clunk and a strong air discharge."""
    clunk = np.sin(TAU * 70 * T) * np.exp(-T * 18) * .9 + band_noise(300, 1200, 3, slope=0.2) * np.exp(-T * 30)
    discharge = band_noise(1500, 7500, 21, slope=0.1) * np.exp(-T * 3.5) * (1 - np.exp(-T * 150)) * .8
    return clunk + discharge


def park_off():
    """Parking brake released: air filling, then a latch click."""
    fill = band_noise(2000, 5000, 9, slope=0.2) * np.clip(T / .6, 0, 1) ** 2 * (T < .6) * .45
    latch = np.sin(TAU * 1600 * T) * np.exp(-np.maximum(T - .62, 0) * 80) * (T >= .62) * .8
    return fill + latch


def blowoff():
    """Turbo blow-off valve: short hiss when the throttle is lifted."""
    return band_noise(900, 3000, 55, slope=0.5) * np.exp(-T * 3.5) * (1 - np.exp(-T * 60))


def hitch_click():
    """Clic de enganche: quinta rueda cerrándose, metal corto."""
    clang = (np.sin(TAU * 1900 * T) * .5 + np.sin(TAU * 3100 * T) * .3) * np.exp(-T * 55)
    return (clang + band_noise(2000, 5000, 77, slope=0.2) * np.exp(-T * 110) * .8) * (1 - np.exp(-T * 6000))


def _filtered_random(seed):
    rng = random.Random(seed)
    result, prev = [], 0.0
    for _ in range(RATE):
        prev = prev * .59 + rng.uniform(-1, 1) * .41
        result.append(prev)
    return result


def shift():
    """Gear change thump (original effect, kept as before)."""
    prev = _filtered_random(3)
    return np.array([(prev[i] * .9 + math.sin(i / RATE * TAU * 129) * .24)
                     * math.sin(min(i / RATE * 3, 1) * math.pi) * math.exp(-i / RATE * 7)
                     for i in range(RATE)])


def puncture():
    """Punctured tyre hiss (original effect, kept as before)."""
    prev = _filtered_random(3)
    return np.array([(prev[i] * .74 + math.sin(i / RATE * TAU * 72) * .45)
                     * (1 - math.exp(-i / RATE * 1500)) * math.exp(-i / RATE * 15)
                     for i in range(RATE)])


def horn():
    """Short two-tone truck horn (about 0.9 s): two detuned fundamentals with a fifth, soft attack and release."""
    n = int(RATE * 0.9)
    t = np.arange(n) / RATE
    tone = (np.sin(TAU * 392 * t) + .8 * np.sin(TAU * 494 * t + .4) + .35 * np.sin(TAU * 784 * t)
            + .25 * np.sin(TAU * 1176 * t))
    env = np.minimum(1.0, t / .02) * np.exp(-np.maximum(0.0, t - .7) * 14)
    return tone * env

if __name__ == "__main__":
    for family in ("american", "european", "rigid"):
        for band, speed in zip(("low", "mid", "high"), (30, 54, 84)):
            write_ogg(engine(family, speed, (speed - 30) / 54), f"{family}_{band}")
    write_ogg(turbo(), "turbo")
    # Engine brake: level I (compression) and level II (jake_high, harsher and louder).
    write_ogg(jake(45, 22, 0.0, .25, 1, 11), "compression")
    write_ogg(jake(60, 18, .15, .45, 2, 23), "jake_high")
    write_ogg(click("on"), "jake_on")
    write_ogg(click("off"), "jake_off")
    write_ogg(hiss(), "brake_hiss")
    write_ogg(squeal(), "squeal")
    write_ogg(air_release(), "air")
    write_ogg(park_on(), "park_on")
    write_ogg(park_off(), "park_off")
    write_ogg(blowoff(), "blowoff")
    write_ogg(hitch_click(), "hitch_click")
    write_ogg(shift(), "shift")
    write_ogg(puncture(), "puncture")
    write_ogg(horn(), "horn")
