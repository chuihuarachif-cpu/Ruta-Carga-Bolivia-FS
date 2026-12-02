"""Camas de ambiente originales para Ruta de Carga Bolivia (todo sintetizado, nada muestreado).

Cada bucle es periódico por construcción (ruido en el dominio de la frecuencia y eventos sumados
de forma circular), mono, 22,05 kHz, Ogg Vorbis q4. Los disparos (trueno, peaje) son clips únicos.
Ejecutar desde esta carpeta:  python3 synthesize_ambient.py  (necesita numpy, scipy y ffmpeg).
Con un nombre como argumento solo regenera esa pieza:  python3 synthesize_ambient.py river
"""
import sys

import numpy as np
from scipy.signal import lfilter

from synth_lib import Synth, TAU, loop_metrics, write_ogg

RATE = 22050


def resonate(x, freq, q, rate=RATE):
    """Resonador de dos polos aplicado de forma circular (periodo exacto)."""
    r = np.exp(-np.pi * freq / (q * rate))
    a = [1.0, -2 * r * np.cos(TAU * freq / rate), r * r]
    y = lfilter([1 - r], a, np.concatenate([x, x]))
    return y[len(x):]


def impulses(s, per_second, spread=1.0, seed=0):
    """Tren de impulsos aleatorios (Poisson) con amplitudes variables, periódico."""
    rng = np.random.default_rng(seed)
    count = rng.poisson(per_second * s.n / s.rate)
    out = np.zeros(s.n)
    np.add.at(out, rng.integers(0, s.n, count), rng.exponential(spread, count))
    return out


def smooth(x, ms, rate=RATE):
    k = max(1, int(ms * rate / 1000))
    ker = np.hanning(2 * k + 1)
    ker /= ker.sum()
    return np.real(np.fft.ifft(np.fft.fft(x) * np.fft.fft(np.roll(np.pad(ker, (0, len(x) - len(ker))), -k))))


# ------------------------------------------------------------------ viento
def wind(seconds, seed, strength):
    s = Synth(RATE, seconds, seed)
    low = s.noise(40, 500 + 500 * strength, slope=.9) * s.lfo(.35, .85, .12 if strength < .5 else .25) ** 1.6
    mid = s.noise(300, 1800, slope=.5) * s.lfo(.5, .9, .05) ** 2.0
    hiss = s.noise(1500, 5000, slope=.2) * s.lfo(.6, 1.0, .0) ** 3.0 * (.10 + .30 * strength)
    # Silbido de rendijas y alambres: banda estrecha cuyo tono sigue las ráfagas.
    gust = s.lfo(.4, 1.0, .0) ** 2
    whistle = resonate(s.noise(300, 3000), 560 + 520 * strength, 18) * gust * (.35 + 1.1 * strength)
    return (low * (.9 + .8 * strength) + mid * (.35 + .5 * strength) + hiss + whistle), s


def wind_light():
    x, _ = wind(12, 101, .0)
    return x


def wind_strong():
    x, s = wind(14, 102, 1.0)
    return x * (.8 + .5 * s.lfo(.25, 1, 0)) + s.noise(60, 220, slope=.6) * 1.3 * s.lfo(.3, 1, .2)


def desert():
    """Salar: viento muy escaso, casi silencio con ráfagas lejanas y un siseo de arena."""
    s = Synth(RATE, 14, 103)
    gust = s.lfo(.3, 1.0, 0.0) ** 4
    low = s.noise(60, 420, slope=.9) * gust * .9
    sand = s.noise(2200, 5200, slope=.3) * gust ** 1.5 * .18
    whisper = s.noise(400, 1400, slope=.7) * s.lfo(.2, 1, .1) * .05
    return low + sand + whisper


# ------------------------------------------------------------------ lluvia
def rain(seconds, seed, heavy):
    s = Synth(RATE, seconds, seed)
    if heavy:
        hush = s.noise(400, 8000, slope=.55) * 1.0 + s.noise(120, 600, slope=.5) * .55
        density = 700
    else:
        hush = s.noise(1200, 7000, slope=.7) * .8 + s.noise(200, 900, slope=.6) * .12
        density = 120
    hush = hush * s.lfo(.5, .35 if heavy else .5, .6)
    drops = np.zeros(s.n)
    for k, (f, q, w) in enumerate([(2300, 5, .5), (3400, 6, .8), (5200, 8, .6), (1500, 4, .4)]):
        drops += resonate(impulses(s, density / 4, 1.0, seed * 10 + k), f * s.rng.uniform(.9, 1.1), q) * w * 14
    # Gotas grandes sobre chapa/hojas: golpes graves aislados.
    plops = resonate(impulses(s, 9 if heavy else 3, 1.0, seed + 7), 420, 6) * 22
    return hush * (1.0 if heavy else .8) + drops * (.9 if heavy else .8) + plops * (.5 if heavy else .35)


def rain_light():
    return rain(12, 111, False)


def rain_heavy():
    return rain(12, 112, True)


# ------------------------------------------------------------------ trueno
def thunder(seed, seconds, distance):
    """Trueno de un disparo: chasquido seguido de un retumbo con varios rodamientos."""
    s = Synth(RATE, seconds, seed)
    t = s.t
    out = np.zeros(s.n)
    crack_len = int(.08 * RATE)
    crack = s.noise(800, 7000, slope=.3)[:crack_len] * np.exp(-np.arange(crack_len) / RATE / .02)
    out[:crack_len] += crack * (.9 - .6 * distance)
    # Retumbo: varias capas de ruido grave con envolventes que ruedan y se apagan.
    env_total = np.exp(-t / (1.6 + 1.8 * distance))
    rumble = np.zeros(s.n)
    for band, (lo, hi) in enumerate([(25, 110), (70, 260), (180, 700)]):
        layer = s.noise(lo, hi, slope=.3)
        env = np.zeros(s.n)
        rolls = s.rng.integers(5, 9)
        for r in range(rolls):
            at = .05 + s.rng.uniform(0, seconds * .65) * (.4 + .6 * distance)
            rise = s.rng.uniform(.08, .35) * (1 + distance)
            fall = s.rng.uniform(.5, 1.6) * (1 + .7 * distance)
            amp = s.rng.uniform(.4, 1.0)
            u = t - at
            env += amp * np.where(u < 0, 0, np.minimum(u / rise, 1) * np.exp(-np.maximum(u, 0) / fall))
        rumble += layer * env * [1.0, .75, .4 / (1 + 1.5 * distance)][band]
    out += rumble * env_total * (1.0 - .25 * distance)
    out *= np.clip((seconds - t) / .4, 0, 1)
    return out


# ------------------------------------------------------------------ agua
def river():
    s = Synth(RATE, 14, 121)
    body = s.noise(100, 5000, slope=.9) * s.lfo(1.2, .5, .5)
    roar = s.noise(40, 300, slope=.4) * .8 * s.lfo(.6, .5, .5)
    bubbles = np.zeros(s.n)
    for _ in range(int(14 * 38)):
        f0 = s.rng.uniform(350, 1400)
        c = s.fm_chirp(f0, f0 * s.rng.uniform(1.3, 2.1), s.rng.uniform(.015, .05), attack=.003)
        s.add(bubbles, c * s.rng.uniform(.1, .5), s.rng.uniform(0, 14))
    return body * .8 + roar * .5 + bubbles * 1.3


# ------------------------------------------------------------------ aves e insectos
def bird_voices(s, buf, kinds, count, seed, level):
    rng = np.random.default_rng(seed)
    for _ in range(count):
        kind = kinds[rng.integers(len(kinds))]
        at = rng.uniform(0, s.n / s.rate)
        pitch = rng.uniform(.85, 1.2)
        gain = level * rng.uniform(.35, 1.0)
        if kind == "tutu":
            for i in range(rng.integers(2, 5)):
                s.add(buf, s.fm_chirp(2100 * pitch, 3300 * pitch, .16, 18, 90, .15) * gain, at + i * .25)
        elif kind == "trill":
            s.add(buf, s.fm_chirp(4600 * pitch, 3200 * pitch, .35, 38, 420, .1) * gain, at)
        elif kind == "peeoh":
            s.add(buf, s.fm_chirp(3100 * pitch, 3150 * pitch, .16, 0, 0, .1) * gain, at)
            s.add(buf, s.fm_chirp(2500 * pitch, 1900 * pitch, .24, 6, 60) * gain, at + .22)
        elif kind == "warble":
            t0 = at
            for i in range(rng.integers(5, 10)):
                f = rng.uniform(2500, 5200) * pitch
                d = rng.uniform(.04, .09)
                s.add(buf, s.fm_chirp(f, f * rng.uniform(.7, 1.4), d, 0, 0, .1, .008) * gain * .8, t0)
                t0 += d + rng.uniform(.015, .04)
        elif kind == "dove":
            for i in range(3):
                s.add(buf, s.fm_chirp(430 * pitch, 400 * pitch, .38 if i == 2 else .22, 5, 12, .5, .05) * gain * 1.1,
                      at + i * (.3 if i < 2 else .0) + (.5 if i == 2 else 0))
        elif kind == "squawk":
            n = int(.28 * RATE)
            tt = np.arange(n) / RATE
            f = (1250 - 450 * tt / .28) * pitch
            ph = np.cumsum(f) / RATE
            saw = sum(np.sin(TAU * k * ph) / k for k in range(1, 8))
            env = np.sin(np.pi * tt / .28) ** .5
            s.add(buf, saw * env * gain * .5 * (1 + .3 * s.rng.normal(size=n) * .3), at)
        elif kind == "whistle_down":
            s.add(buf, s.fm_chirp(3800 * pitch, 2000 * pitch, .45, 0, 0, .05, .03, bend=.7) * gain, at)
    return buf


def forest_day():
    s = Synth(RATE, 16, 131)
    leaves = s.noise(900, 6500, slope=.4) * s.lfo(.5, .8, .1) * .16 + s.noise(100, 500, slope=.8) * s.lfo(.3, .8, .2) * .12
    birds = bird_voices(s, np.zeros(s.n), ["tutu", "trill", "peeoh", "warble", "whistle_down", "dove"], 22, 1311, .3)
    buzz = s.noise(2800, 4800) * s.lfo(.8, 1, 0) ** 2 * .02
    return leaves + birds + buzz


def jungle_day():
    s = Synth(RATE, 16, 132)
    hum = s.noise(200, 1200, slope=.8) * .12 * s.lfo(.4, .6, .5) + s.noise(60, 250, slope=1) * .15
    # Cigarras: ruido de banda alta modulado a ~90 Hz con crescendo lento.
    am = .5 + .5 * np.sin(TAU * 90 * s.t * 1.0)
    cicada = s.noise(3400, 6200) * am * s.lfo(.25, 1, .2) * .05 + s.noise(5200, 9000) * (.5 + .5 * np.sin(TAU * 44 * s.t)) * .018
    birds = bird_voices(s, np.zeros(s.n), ["squawk", "tutu", "dove", "warble", "trill", "whistle_down"], 26, 1321, .32)
    frogs = np.zeros(s.n)
    for _ in range(9):
        f = s.rng.uniform(1100, 1800)
        pulses = sum(np.sin(TAU * f * np.arange(int(.012 * RATE)) / RATE) * np.hanning(int(.012 * RATE)) * g
                     for g in [1.0])
        for k in range(s.rng.integers(3, 7)):
            s.add(frogs, pulses * .12, s.rng.uniform(0, 16) + k * .028)
    return hum + cicada + birds + frogs


def night_insects():
    s = Synth(RATE, 14, 141)
    out = s.noise(60, 400, slope=1) * .03 + s.noise(1000, 4500, slope=.4) * .015
    # Grillos: grupos de 3-5 pulsos de ~4,3 kHz, cada grillo con su tono y su cadencia.
    for cricket in range(7):
        f = s.rng.uniform(3600, 5200)
        gap = s.rng.uniform(.28, .55)
        pulse_len = int(.012 * RATE)
        pulse = np.sin(TAU * f * np.arange(pulse_len) / RATE) * np.hanning(pulse_len)
        t0 = s.rng.uniform(0, gap)
        active = s.lfo(.3, 1, 0)
        while t0 < 14:
            if active[int(t0 * RATE) % s.n] > .35:
                for k in range(s.rng.integers(3, 6)):
                    s.add(out, pulse * .12 * s.rng.uniform(.8, 1.0), t0 + k * .026)
            t0 += gap
    # Sapos: ronquido con pulsos a ~30 Hz y formante grave; a veces trino agudo de rana arbórea.
    for _ in range(11):
        dur = s.rng.uniform(.22, .5)
        n = int(dur * RATE)
        tt = np.arange(n) / RATE
        f0 = s.rng.uniform(260, 520)
        pulse = (.5 + .5 * np.sin(TAU * 32 * tt)) ** 2 * np.sin(np.pi * tt / dur) ** .6
        carrier = sum(np.sin(TAU * f0 * (1 + .1 * tt) * k * tt) / k for k in range(1, 6))
        s.add(out, carrier * pulse * .22, s.rng.uniform(0, 14))
    for _ in range(6):
        for k in range(s.rng.integers(5, 12)):
            s.add(out, s.fm_chirp(2300, 2700, .02, 0, 0, 0, .004) * .1, s.rng.uniform(0, 14) + k * .045)
    return out


# ------------------------------------------------------------------ ciudad y pueblo
def vowel_phrase(rng, seconds, f0_base, level):
    """Frase tipo voz lejana: fuente armónica con formantes por sílaba (sin texto reconocible)."""
    n = int(seconds * RATE)
    tt = np.arange(n) / RATE
    f0 = f0_base * (1 + .08 * np.sin(TAU * rng.uniform(.5, 1.2) * tt + rng.uniform(0, 6)) + .04 * np.sin(TAU * 5.5 * tt))
    ph = np.cumsum(f0) / RATE
    syl = rng.uniform(3.5, 5.5)
    syl_idx = np.floor(tt * syl).astype(int)
    count = syl_idx.max() + 1
    f1 = rng.uniform(350, 800, count)[syl_idx]
    f2 = rng.uniform(900, 2300, count)[syl_idx]
    # Suaviza el cambio de formantes entre sílabas.
    kernel = np.ones(int(.04 * RATE)) / int(.04 * RATE)
    f1 = np.convolve(f1, kernel, "same")
    f2 = np.convolve(f2, kernel, "same")
    sig = np.zeros(n)
    for h in range(1, 28):
        fh = h * f0
        w = np.exp(-((fh - f1) / (130 + .12 * f1)) ** 2) + .55 * np.exp(-((fh - f2) / (220 + .1 * f2)) ** 2)
        sig += w * np.sin(TAU * h * ph) / (h ** .5)
    env = (.5 + .5 * np.sin(TAU * syl * tt - 1.2)) ** 1.5 * np.minimum(tt / .08, 1) * np.minimum((seconds - tt) / .12, 1)
    breath = rng.normal(size=n) * .15
    return (sig * env + breath * env * .3) * level


def dog_bark(rng, level):
    dur = .16
    n = int(dur * RATE)
    tt = np.arange(n) / RATE
    f0 = 165 * (1.15 - .3 * tt / dur) * rng.uniform(.8, 1.3)
    ph = np.cumsum(f0) / RATE
    f1 = 750 - 250 * tt / dur
    f2 = 1500 - 500 * tt / dur
    sig = np.zeros(n)
    for h in range(1, 30):
        fh = h * f0
        sig += (np.exp(-((fh - f1) / 180) ** 2) + .6 * np.exp(-((fh - f2) / 300) ** 2)) * np.sin(TAU * h * ph) / h ** .4
    env = np.minimum(tt / .006, 1) * np.exp(-tt / .06)
    sig = sig * env + rng.normal(size=n) * env * .25
    return sig / np.max(np.abs(sig)) * level


def town():
    s = Synth(RATE, 16, 151)
    rng = np.random.default_rng(1511)
    out = s.noise(60, 350, slope=1) * .08 + s.noise(200, 2000, slope=.8) * .03 * s.lfo(.3, .6, .5)
    voices = np.zeros(s.n)
    for _ in range(26):
        d = rng.uniform(.8, 2.4)
        s.add(voices, vowel_phrase(rng, d, rng.uniform(95, 250), rng.uniform(.04, .16)), rng.uniform(0, 16))
    voices = s.filt(voices, 150, 3200)
    barks = np.zeros(s.n)
    for burst_at in (3.1, 10.6):
        t0 = burst_at
        for _ in range(rng.integers(2, 4)):
            s.add(barks, dog_bark(rng, .45), t0)
            t0 += rng.uniform(.26, .4)
    barks = s.filt(barks, 150, 2600)
    return out + voices * .6 + barks * .7


def city_traffic():
    s = Synth(RATE, 16, 161)
    rng = np.random.default_rng(1611)
    out = s.noise(40, 300, slope=1) * .45 * s.lfo(.4, .5, .5) + s.noise(300, 2500, slope=.9) * .12 * s.lfo(.7, .6, .4)
    idle = sum(np.sin(TAU * 31 * h * s.t + h) / h for h in range(1, 14)) * (.5 + .5 * np.sin(TAU * 7 * s.t / 7)) * .02
    out += idle
    for k in range(7):
        dur = rng.uniform(1.8, 3.4)
        v = Synth(RATE, dur, 1700 + k)
        car = v.noise(80, 600, slope=.5) * 1.0 + v.noise(600, 3500, slope=.8) * .45
        env = np.sin(np.pi * v.t / dur) ** (2.5 if k % 2 else 1.6)
        # Efecto Doppler tosco: el tono del neumático baja al pasar (mezcla de dos bandas que se cruzan).
        mix = np.clip(v.t / dur, 0, 1)
        car = car * (1 - .3 * mix)
        s.add(out, car * env * rng.uniform(.18, .38), rng.uniform(0, 16))
    for at in (4.2, 12.8):   # bocinazos lejanos
        n = int(.22 * RATE)
        tt = np.arange(n) / RATE
        horn = (np.sin(TAU * 420 * tt) + .8 * np.sin(TAU * 530 * tt) + .3 * np.sin(TAU * 840 * tt)) * np.minimum(tt / .01, 1) * np.minimum((.22 - tt) / .03, 1)
        s.add(out, horn * .04, at)
        s.add(out, horn * .035, at + .3)
    return out


# ------------------------------------------------------------------ puntos de servicio
def fuel_station():
    s = Synth(RATE, 10, 171)
    hum = sum(np.sin(TAU * 100 * h * s.t + h * .7) / h ** 1.1 for h in range(1, 12)) * .22
    hum *= (1 + .08 * np.sin(TAU * 0.5 * s.t))
    air = s.noise(150, 1200, slope=.7) * .1 + s.noise(1500, 4000, slope=.4) * .015
    # Contador de la bomba: tictac mecánico durante unos segundos y luego silencio.
    clicks = np.zeros(s.n)
    for start, stop in ((1.0, 4.2), (6.0, 8.0)):
        t0 = start
        while t0 < stop:
            tick = resonate(np.eye(1, int(.05 * RATE), 0)[0], 2400, 10)
            s.add(clicks, tick * 60, t0)
            t0 += .12
    thunk = np.zeros(s.n)
    for at in (.4, 4.5, 8.4):    # gatillo de la pistola
        thump = np.sin(TAU * 130 * np.arange(int(.12 * RATE)) / RATE) * np.exp(-np.arange(int(.12 * RATE)) / RATE / .03)
        s.add(thunk, thump * .35 + resonate(np.eye(1, int(.12 * RATE), 0)[0], 3000, 12) * 4, at)
    return hum * .4 + air + clicks * .12 + thunk


def toll_booth():
    """Disparo de ~4,6 s: pitido de la caseta, motor de la barrera subiendo y golpe final."""
    s = Synth(RATE, 4.6, 181)
    out = np.zeros(s.n)
    t = s.t
    for at in (.05, .28):
        n = int(.14 * RATE)
        tt = np.arange(n) / RATE
        beep = np.sign(np.sin(TAU * 1760 * tt)) * .3 + np.sin(TAU * 1760 * tt) * .5
        s.add(out, beep * np.minimum(tt / .004, 1) * np.minimum((.14 - tt) / .01, 1) * .5, at)
    # Motor: tono que sube al arrancar, engranajes ruidosos y vibración a 50 Hz.
    run = (t > .7) & (t < 3.3)
    prog = np.clip((t - .7) / 2.6, 0, 1)
    f = 70 + 40 * np.minimum(prog * 4, 1) - 12 * np.clip(prog - .85, 0, 1) * 6
    ph = np.cumsum(f) / RATE
    motor = sum(np.sin(TAU * k * ph) / k ** 1.2 for k in range(1, 9))
    motor += s.noise(500, 3000) * .25 * (1 + .6 * np.sin(TAU * 21 * t))
    env = np.minimum((t - .7) / .15, 1) * np.clip((3.3 - t) / .12, 0, 1) * run
    out += motor * env * .22
    # Golpe de tope al final (barrera arriba) y tintineo del metal.
    hit_at = 3.35
    n = int(.9 * RATE)
    tt = np.arange(n) / RATE
    hit = np.sin(TAU * 95 * tt) * np.exp(-tt / .09) + resonate(np.eye(1, n, 0)[0], 1250, 40) * 14 + resonate(np.eye(1, n, 0)[0], 2300, 60) * 8
    s.add(out, hit * .6, hit_at)
    out *= np.clip((4.6 - t) / .15, 0, 1)
    return out


PIECES = {
    # nombre: (función, RMS objetivo (None = por pico), calidad)
    "wind_light": (wind_light, .075), "wind_strong": (wind_strong, .13), "desert": (desert, .035),
    "rain_light": (rain_light, .075), "rain_heavy": (rain_heavy, .14),
    "river": (river, .11), "forest_day": (forest_day, .06), "jungle_day": (jungle_day, .07),
    "night_insects": (night_insects, .05), "city_traffic": (city_traffic, .09),
    "town": (town, .06), "fuel_station": (fuel_station, .06),
}
SHOTS = {
    "thunder_1": (lambda: thunder(191, 7.0, .0), None),
    "thunder_2": (lambda: thunder(192, 9.0, .8), None),
    "toll_booth": (toll_booth, None),
}


def main(only):
    for name, (fn, rms) in PIECES.items():
        if only and name != only:
            continue
        x = fn()
        print("%-14s %5.1fs  salto de bucle x%.2f" % (name, len(x) / RATE, loop_metrics(x)))
        write_ogg(x, name, RATE, rms=rms)
    for name, (fn, _) in SHOTS.items():
        if only and name != only:
            continue
        x = fn()
        print("%-14s %5.1fs  (disparo)" % (name, len(x) / RATE))
        write_ogg(x, name, RATE, peak=.85)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "")
