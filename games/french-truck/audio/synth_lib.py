"""Utilidades comunes de síntesis (numpy + ffmpeg) para los sonidos nuevos de Ruta de Carga Bolivia.

Todo se genera con ruido y osciladores propios: no hay muestras ni bibliotecas externas.
Los bucles son periódicos por construcción: el ruido se forma en el dominio de la frecuencia
(FFT sobre exactamente N muestras) y los eventos se suman de forma circular, así que el final
enlaza con el principio sin salto.
"""
from pathlib import Path
import subprocess
import tempfile
import wave

import numpy as np

OUT = Path(__file__).resolve().parent
TAU = 2 * np.pi
PEAK = 0.84   # pico normalizado (~ -1.5 dBFS)


def write_ogg(samples, name, rate, quality=4, peak=PEAK, rms=None):
    """Normaliza (por pico o por RMS con tope de pico) y codifica Ogg Vorbis mono."""
    x = np.asarray(samples, dtype=np.float64)
    if rms is not None:
        x = x - np.mean(x)
        x = x / max(1e-9, float(np.sqrt(np.mean(x * x)))) * rms
        x = x / max(1.0, float(np.max(np.abs(x))) / peak)
    else:
        x = x / max(1e-9, float(np.max(np.abs(x)))) * peak
    pcm = np.clip(x * 32767, -32768, 32767).astype("<i2")
    with tempfile.TemporaryDirectory() as temp:
        wav = Path(temp) / "clip.wav"
        with wave.open(str(wav), "wb") as audio:
            audio.setparams((1, 2, rate, len(pcm), "NONE", "not compressed"))
            audio.writeframes(pcm.tobytes())
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(wav), "-ac", "1", "-c:a",
                        "libvorbis", "-q:a", str(quality), str(OUT / (name + ".ogg"))], check=True)


class Synth:
    """Un generador por frecuencia de muestreo y duración (n muestras, periodo exacto)."""

    def __init__(self, rate, seconds, seed=1):
        self.rate = rate
        self.n = int(round(rate * seconds))
        self.t = np.arange(self.n) / rate
        self.rng = np.random.default_rng(seed)

    # --- ruido y filtros periódicos ---
    def noise(self, lo, hi, slope=0.0, order=4):
        """Ruido periódico entre lo y hi Hz con pendiente espectral 1/f^slope y bordes suaves."""
        f = np.fft.rfftfreq(self.n, 1 / self.rate)
        spec = self.rng.normal(size=f.size) + 1j * self.rng.normal(size=f.size)
        gain = np.maximum(f, 1.0) ** (-slope)
        gain = gain / np.sqrt(1.0 + (lo / np.maximum(f, 1e-3)) ** (2 * order))
        gain = gain / np.sqrt(1.0 + (f / hi) ** (2 * order))
        gain[0] = 0.0
        x = np.fft.irfft(spec * gain, self.n)
        return x / (np.std(x) + 1e-12)

    def filt(self, x, lo, hi, order=4):
        """Filtra circularmente una señal ya periódica (paso banda en FFT)."""
        f = np.fft.rfftfreq(len(x), 1 / self.rate)
        g = 1.0 / np.sqrt(1.0 + (lo / np.maximum(f, 1e-3)) ** (2 * order))
        g = g / np.sqrt(1.0 + (f / hi) ** (2 * order))
        g[0] = 0.0
        return np.fft.irfft(np.fft.rfft(x) * g, len(x))

    def lfo(self, rate_hz, depth=1.0, low=0.0):
        """Modulación lenta aleatoria periódica en [low, 1]. rate_hz ~ velocidad de variación."""
        base = 1.5 / (self.n / self.rate)
        x = self.noise(base, max(rate_hz, base * 2), slope=0.0, order=2)
        x = (x - x.min()) / (x.max() - x.min() + 1e-12)
        return low + (1 - low) * (1 - depth + depth * x)

    # --- eventos circulares ---
    def add(self, buf, event, at):
        """Suma `event` en la posición `at` (s) de forma circular (la cola da la vuelta)."""
        start = int(at * self.rate) % self.n
        m = len(event)
        if m >= self.n:
            event = event[:self.n]
            m = self.n
        end = start + m
        if end <= self.n:
            buf[start:end] += event
        else:
            k = self.n - start
            buf[start:] += event[:k]
            buf[:m - k] += event[k:]

    def fm_chirp(self, f0, f1, dur, mod_hz=0.0, mod_depth=0.0, harm=0.0, attack=.01, bend=1.0):
        """Gorjeo: portadora con barrido f0->f1, modulación FM y envolvente suave."""
        n = int(dur * self.rate)
        tt = np.arange(n) / self.rate
        u = tt / dur
        freq = f0 + (f1 - f0) * (u ** bend) + mod_depth * np.sin(TAU * mod_hz * tt)
        ph = TAU * np.cumsum(freq) / self.rate
        env = np.sin(np.pi * np.clip(u, 0, 1)) ** 0.6 * np.minimum(tt / attack, 1)
        return (np.sin(ph) + harm * np.sin(2 * ph + 0.5)) * env


def loop_metrics(x):
    """Salto en la unión del bucle frente al percentil 99 de la diferencia entre muestras vecinas."""
    d = np.abs(np.diff(x))
    return float(abs(x[0] - x[-1]) / (np.percentile(d, 99) + 1e-12))
