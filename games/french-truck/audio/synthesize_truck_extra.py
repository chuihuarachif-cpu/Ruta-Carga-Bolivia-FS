"""Sonidos nuevos del camión y de accidente, originales (todo sintetizado, nada muestreado).

Complementa a synthesize_diesel.py (que sigue siendo la fuente de los bucles del motor):
capa de aceleración (growl), bocinas, siseo del cambio, crujido y golpe de suspensión, rodadura
sobre asfalto y grava, clunk del acople, arranque y parada del motor, choque, cristal y sirenas.
Ejecutar desde esta carpeta:  python3 synthesize_truck_extra.py [nombre]  (numpy, scipy, ffmpeg).
"""
import sys

import numpy as np
from scipy.signal import lfilter

import synthesize_diesel as diesel
from synth_lib import Synth, TAU, loop_metrics, write_ogg

RATE = 24000      # camión: bucles y disparos cortos
HI = 32000        # choque y cristal: más brillo


def res(x, freq, q, rate):
    """Resonador de dos polos (no circular: para disparos)."""
    r = np.exp(-np.pi * freq / (q * rate))
    a = [1.0, -2 * r * np.cos(TAU * freq / rate), r * r]
    return lfilter([1 - r], a, x)


def ring(n, freq, q, rate, amp=1.0):
    """Respuesta a un impulso de un resonador: campana metálica amortiguada."""
    imp = np.zeros(n)
    imp[0] = 1.0
    return res(imp, freq, q, rate) * amp / (1 - np.exp(-np.pi * freq / (q * rate)))


def env_exp(n, rate, tau, attack=.002):
    tt = np.arange(n) / rate
    return np.minimum(tt / attack, 1.0) * np.exp(-tt / tau)


# ---------------------------------------------------------------- motor
def growl():
    """Capa de aceleración: graves-medios con dientes de cada explosión, saturados (1 s, periódica).

    Frecuencia de encendido de 42 Hz (882 rpm); el patrón de seis cilindros se repite a 7 Hz.
    """
    s = Synth(diesel.RATE, 1.0, 301)
    speed = 42
    crank = s.t * speed
    cyc = crank % 1.0
    bank = np.floor(crank).astype(int) % 6
    irregular = np.array([1.00, .78, 1.12, .90, 1.20, .84])[bank]
    pulse = np.exp(-cyc * 7.5) * np.minimum(cyc * 70, 1)
    body = sum(h ** -.55 * np.sin(TAU * h * speed * s.t + h * .8) for h in range(1, 14)) * (.35 + .65 * pulse)
    sub = np.sin(TAU * speed / 2 * s.t) * .25 + np.sin(TAU * speed / 6 * s.t + .4) * .35
    grit = s.noise(90, 480, slope=.2) * pulse * 1.1
    x = (body * irregular + sub + grit) * 1.0
    return np.tanh(x * 1.7)


# ---------------------------------------------------------------- bocinas
def _horn(freqs, weights, dur, detune_beat, harmonics=9, drive=1.8):
    n = int(RATE * dur)
    t = np.arange(n) / RATE
    x = np.zeros(n)
    for f, w in zip(freqs, weights):
        for i, ff in enumerate((f, f + detune_beat)):
            for h in range(1, harmonics + 1):
                if f * h < 5200:
                    x += w * .5 * np.sin(TAU * ff * h * t + h * .37 + i) / h ** .85
    x = np.tanh(drive * x / max(1e-6, np.max(np.abs(x))))
    # Resonancia del cuerno y un poco de soplido.
    x = x + res(x, 900, 3, RATE) * .5 + np.random.default_rng(5).normal(size=n) * .015
    env = np.minimum(t / .035, 1.0) * np.clip((dur - t) / .09, 0, 1) * (1 - .06 * np.sin(TAU * 7 * t))
    return x * env


def horn_american():
    """Bocina de aire americana: acorde grave de tres trompetas (mayor, tipo cuerno de tren) ~1,2 s."""
    return _horn([196.0, 247.0, 294.0, 392.0], [1.0, .85, .8, .55], 1.2, 1.7)


def horn_european():
    """Bocina europea de dos tonos (cuarta justa, 4:5 aprox.) más aguda y seca, ~0.9 s."""
    return _horn([418.0, 524.0], [1.0, .9], .9, 2.4, harmonics=7, drive=1.3)


# ---------------------------------------------------------------- cambio de marcha y suspensión
def shift_psst():
    """Válvula de aire del cambio: clic seco y soplido corto que cae de agudo a medio (0,32 s)."""
    s = Synth(RATE, .32, 311)
    t = s.t
    hi = s.noise(3500, 10500, slope=.1)
    mid = s.noise(1500, 5000, slope=.3)
    mix = np.exp(-t / .07)
    body = (hi * mix + mid * (1 - mix) * .8) * (1 - np.exp(-t / .004)) * np.exp(-t / .09)
    click = ring(len(t), 2600, 9, RATE, 1.0) * np.exp(-t / .006) * 1.6
    thump = np.sin(TAU * 110 * t) * np.exp(-t / .03) * .25
    return (body * 1.0 + click + thump) * np.clip((.32 - t) / .05, 0, 1)


def suspension_creak():
    """Crujido de ballestas/silentblocks: raspado con pulsos de rozamiento (0,8 s)."""
    n = int(RATE * .8)
    t = np.arange(n) / RATE
    rng = np.random.default_rng(321)
    rate_hz = 38 + 30 * np.sin(np.pi * t / .8) ** 1.2 + 6 * np.sin(TAU * 4.3 * t)
    phase = np.cumsum(rate_hz) / RATE
    fire = np.floor(phase)
    trig = np.diff(fire, prepend=fire[0]) > 0
    jitter = rng.uniform(.5, 1.0, n)
    pulses = trig * jitter
    shaped = res(pulses, 520, 14, RATE) * 1.2 + res(pulses, 1130, 18, RATE) * .8 + res(pulses, 2100, 12, RATE) * .3
    env = np.sin(np.pi * t / .8) ** 1.4 * (1 + .4 * np.sin(TAU * 7 * t))
    rub = np.random.default_rng(322).normal(size=n) * .02
    return (shaped * 10 + rub) * env


def suspension_thump():
    """Golpe de la suspensión al pasar un bache: tope grave + cascabeleo metálico (0,55 s)."""
    n = int(RATE * .55)
    t = np.arange(n) / RATE
    rng = np.random.default_rng(331)
    f = 48 + 40 * np.exp(-t / .05)
    body = np.sin(TAU * np.cumsum(f) / RATE) * np.exp(-t / .12)
    noise = res(rng.normal(size=n), 260, 1.2, RATE) * np.exp(-t / .025) * 3
    rattle = (ring(n, 640, 30, RATE, .8) + ring(n, 1380, 40, RATE, .5) + ring(n, 2250, 50, RATE, .3)) * np.exp(-t / .22) * .6
    second = np.roll(body * .35 + rattle * .5, int(.11 * RATE))
    second[:int(.11 * RATE)] = 0
    return (body * 1.0 + noise * .8 + rattle + second) * np.clip((.55 - t) / .04, 0, 1)


# ---------------------------------------------------------------- rodadura (bucles de 4 s)
def tyre_asphalt():
    s = Synth(RATE, 4.0, 341)
    hum = s.noise(180, 1100, slope=.6) * .9
    hiss = s.noise(1000, 5500, slope=.8) * .55
    tread = (.75 + .25 * np.sin(TAU * 22 * s.t)) * (.85 + .15 * np.sin(TAU * 3 * s.t + 1))   # bloques de la banda de rodadura
    tones = sum(np.sin(TAU * f * s.t + i) * a for i, (f, a) in enumerate([(96, .10), (148, .08), (212, .05)]))
    return (hum + hiss) * tread + tones


def tyre_gravel():
    s = Synth(RATE, 4.0, 351)
    rng = np.random.default_rng(352)
    stones = np.zeros(s.n)
    np.add.at(stones, rng.integers(0, s.n, 11000), rng.exponential(1.0, 11000))
    crunch = lfilter([1], [1, -1.6, .72], np.concatenate([stones, stones]))[s.n:] * .6   # crujido granular
    crunch += lfilter([1], [1, -1.2, .52], np.concatenate([stones, stones]))[s.n:] * .3
    big = np.zeros(s.n)
    np.add.at(big, rng.integers(0, s.n, 70), rng.uniform(1.5, 4.0, 70))
    big = lfilter([1], [1, -1.84, .93], np.concatenate([big, big]))[s.n:] * .5            # piedras gordas
    rumble = s.noise(60, 400, slope=.5) * .55
    return crunch * 1.2 + big + rumble + s.noise(2500, 7000, slope=.4) * .2


def hitch_clunk():
    """Acople del semirremolque: clunk pesado de la quinta rueda y cierre del pestillo (0,55 s)."""
    n = int(RATE * .55)
    t = np.arange(n) / RATE
    rng = np.random.default_rng(361)
    thud = np.sin(TAU * np.cumsum(70 + 50 * np.exp(-t / .03)) / RATE) * np.exp(-t / .1)
    clang = (ring(n, 760, 40, RATE, .8) + ring(n, 1710, 50, RATE, .5) + ring(n, 2960, 60, RATE, .4)) * np.exp(-t / .12)
    crack = res(rng.normal(size=n), 1800, 1.5, RATE) * np.exp(-t / .012) * 4
    latch = np.zeros(n)
    at = int(.17 * RATE)
    latch[at:] = (ring(n - at, 3200, 35, RATE, 1.0) + ring(n - at, 1450, 30, RATE, .7))[:n - at] * np.exp(-t[:n - at] / .03)
    return (thud + clang * 1.2 + crack + latch * 1.5) * np.clip((.55 - t) / .05, 0, 1)


# ---------------------------------------------------------------- arranque y parada del motor
def _fire_train(rate_hz, rng, n, strength, pitch=1.0):
    """Explosiones de motor en instantes dados por una frecuencia variable (Hz)."""
    phase = np.cumsum(rate_hz) / RATE
    fire = np.floor(phase)
    trig = np.where(np.diff(fire, prepend=fire[0]) > 0)[0]
    out = np.zeros(n)
    m = int(.09 * RATE)
    tt = np.arange(m) / RATE
    for k, i in enumerate(trig):
        amp = strength[i] * rng.uniform(.6, 1.0)
        f0 = (68 + rng.uniform(-8, 8)) * pitch
        boom = np.sin(TAU * f0 * tt) * np.exp(-tt / .035) + .5 * np.sin(TAU * f0 * 2.1 * tt + 1) * np.exp(-tt / .02)
        burst = res(rng.normal(size=m), 520, 1.5, RATE) * np.exp(-tt / .012) * 4
        piece = (boom + burst) * amp
        end = min(n, i + m)
        out[i:end] += piece[:end - i]
    return out


def engine_start():
    """Arranque: motor de arranque con compresiones, encendido irregular y ralentí (3,6 s)."""
    total = 3.6
    n = int(RATE * total)
    t = np.arange(n) / RATE
    rng = np.random.default_rng(371)
    crank_hz = 4.2 + 2.0 * np.clip(t / 1.2, 0, 1)
    starter_env = np.clip((1.45 - t) / .25, 0, 1) * np.minimum(t / .05, 1)
    # Cada compresión del cilindro frena al motor de arranque: modulación de la tonalidad y golpes sordos.
    comp = .55 + .45 * np.cos(TAU * np.cumsum(crank_hz) / RATE * 6)
    f = (110 + 70 * np.clip(t / 1.4, 0, 1)) * (.9 + .1 * comp)
    whine = sum(np.sin(TAU * np.cumsum(f * h) / RATE) / h ** 1.3 for h in range(1, 6))
    whine += res(rng.normal(size=n), 2200, 3, RATE) * .35
    starter = whine * starter_env * (.25 + .12 * comp)
    # Compresiones: golpe sordo por cada pistón.
    comp_train = np.zeros(n)
    tc = .05
    while tc < 1.45:
        i = int(tc * RATE)
        m = int(.06 * RATE)
        tt = np.arange(m) / RATE
        comp_train[i:i + m] += np.sin(TAU * 55 * tt) * np.exp(-tt / .02) * .5 * starter_env[i]
        tc += 1.0 / (crank_hz[i] * 3)
    # Encendido: la frecuencia de explosiones sube de golpe hasta el ralentí (31 Hz).
    catch = 1.15
    rate_f = np.where(t < catch, 0.0, 31 * (1 - np.exp(-(t - catch) / .22)) + 6)
    rate_f = np.where(t < catch, 0.0, rate_f)
    strength = np.clip((t - catch) / .12, 0, 1) * (1.0 + .5 * np.exp(-(t - catch) / .25))
    fire = _fire_train(rate_f, rng, n, strength)
    # Ralentí estable: bucle del motor americano al mínimo, que entra con el fundido.
    idle = np.tile(diesel.engine("american", 30, 0.0), 6)[:n]   # misma frecuencia de muestreo (24 kHz)
    idle_env = np.clip((t - 1.55) / .8, 0, 1) ** 1.5
    puff = s_noise(rng, n) * np.exp(-np.maximum(t - catch, 0) / .12) * (t > catch) * (1 - np.exp(-np.maximum(t - catch, 0) / .03)) * .35
    out = starter * 1.0 + comp_train + fire * 1.3 + idle / np.max(np.abs(idle)) * idle_env * .5 + puff
    return out * np.clip((total - t) / .1, 0, 1)


def s_noise(rng, n):
    return lfilter([1], [1, -.6], rng.normal(size=n)) * .25


def engine_stop():
    """Parada: las explosiones se espacian y se apagan, un último bandazo y un soplido de aire (2,4 s)."""
    total = 2.4
    n = int(RATE * total)
    t = np.arange(n) / RATE
    rng = np.random.default_rng(381)
    rate_f = 30 * np.exp(-t / .55) + 2.0 * (t < 1.6)
    strength = np.exp(-t / .9) * (t < 1.8) * (1 + .2 * rng.normal(size=n))
    fire = _fire_train(rate_f, rng, n, strength, pitch=.95)
    idle = np.tile(diesel.engine("american", 30, 0.0), 3)
    idle = idle[:n] / np.max(np.abs(idle)) * np.exp(-t / .45) * .35
    shudder = np.sin(TAU * 5 * t) * np.exp(-t / .5) * res(rng.normal(size=n), 90, 3, RATE) * 3
    hiss = res(rng.normal(size=n), 4200, 1.2, RATE) * np.exp(-np.maximum(t - .2, 0) / .5) * (1 - np.exp(-t / .03)) * 2.2
    tick = np.zeros(n)   # enfriamiento del escape: golpecitos al final
    for at in (1.65, 1.82, 2.04):
        i = int(at * RATE)
        m = int(.03 * RATE)
        tt = np.arange(m) / RATE
        tick[i:i + m] += res(rng.normal(size=m), 1900, 6, RATE) * np.exp(-tt / .006) * 5
    return (fire * 1.2 + idle + shudder * .4 + hiss * .3 + tick * .25) * np.clip((total - t) / .12, 0, 1)


# ---------------------------------------------------------------- accidentes
def crash():
    """Choque de chapa: impacto grave, campana metálica y arrugado de la carrocería (1,25 s)."""
    rate = HI
    total = 1.25
    n = int(rate * total)
    t = np.arange(n) / rate
    rng = np.random.default_rng(401)
    thud = np.sin(TAU * np.cumsum(38 + 45 * np.exp(-t / .05)) / rate) * np.exp(-t / .16) * 1.0
    burst = lfilter([1], [1, -.3], rng.normal(size=n)) * np.exp(-t / .045) * np.minimum(t / .0008, 1) * 1.4
    bells = np.zeros(n)
    for f, a, tau in [(310, 1.0, .28), (523, .9, .32), (871, .8, .24), (1290, .7, .2), (1930, .55, .16), (2790, .4, .12), (3650, .3, .1)]:
        f *= rng.uniform(.95, 1.06)
        bells += ring(n, f, f * tau * np.pi / 3.0 / 4, rate, a * 1.6) * 1.0
    crumple = np.zeros(n)
    count = 130
    # Arrugado: golpecitos de chapa cuya densidad cae con el tiempo.
    times = np.sort(rng.exponential(.28, count))
    for tm in times[times < total - .1]:
        i = int(tm * rate)
        m = int(rng.uniform(.004, .02) * rate)
        fc = rng.uniform(900, 5200)
        grain = res(rng.normal(size=m), fc, rng.uniform(2, 9), rate) * np.exp(-np.arange(m) / rate / rng.uniform(.002, .008))
        crumple[i:i + m] += grain * rng.uniform(.3, 1.6) * 9
    scrape = res(rng.normal(size=n), 1500, 2.5, rate) * np.exp(-t / .5) * (.4 + .6 * np.abs(np.sin(TAU * 31 * t))) * .8
    out = thud * 1.1 + burst + bells * .7 + crumple + scrape * .8
    return np.tanh(out * .9) * np.clip((total - t) / .1, 0, 1)


def glass():
    """Cristal que estalla: chasquido, lluvia de fragmentos agudos y tintineos sueltos (1,7 s)."""
    rate = HI
    total = 1.7
    n = int(rate * total)
    t = np.arange(n) / rate
    rng = np.random.default_rng(411)
    crack = lfilter([1, -.9], [1, -.1], rng.normal(size=n)) * np.exp(-t / .012) * np.minimum(t / .0004, 1) * 1.6
    pane = np.sin(TAU * 235 * t) * np.exp(-t / .07) * .5 + ring(n, 1500, 25, rate, .5) * np.exp(-t / .1)
    shards = np.zeros(n)
    # Fragmentos: tonos agudos amortiguados; mucha densidad al principio y tintineos que se espacian.
    times = np.concatenate([rng.exponential(.28, 420), .55 + rng.exponential(.35, 60)])
    for tm in times[times < total - .15]:
        i = int(tm * rate)
        f = np.exp(rng.uniform(np.log(2400), np.log(11000)))
        tau = rng.uniform(.004, .03) * (1.6 if f < 5000 else 1.0)
        m = int(min(.2, tau * 8) * rate)
        tt = np.arange(m) / rate
        a = rng.uniform(.1, 1.0) * (1.4 if tm > .5 else 1.0)
        shards[i:i + m] += np.sin(TAU * f * tt + rng.uniform(0, 6)) * np.exp(-tt / tau) * np.minimum(tt / .0006, 1) * a
    large = np.zeros(n)
    for tm in (.04, .08, .13, .2, .31):   # trozos grandes que caen
        i = int(tm * rate)
        f = rng.uniform(1200, 2400)
        large += np.concatenate([np.zeros(i), ring(n - i, f, 45, rate, 1.0)]) * .6
    out = crack + pane + shards * .8 + large * .7
    return out * np.clip((total - t) / .12, 0, 1)


def _siren_voice(freq, rate):
    """Timbre de sirena eléctrica: armónicos impares y compresión suave, con la fase continua."""
    ph = np.cumsum(freq) / rate
    x = sum(np.sin(TAU * h * ph) * w for h, w in ((1, 1.0), (2, .18), (3, .38), (5, .1), (7, .03)))
    return np.tanh(1.1 * x), ph[-1]


def siren():
    """Sirena de policía tipo «wail»: barrido suave 650-1450 Hz que sube y baja; bucle exacto de 4 s."""
    n = int(RATE * 4.0)
    t = np.arange(n) / RATE
    shape = .5 - .5 * np.cos(TAU * t / 4.0)
    shape = shape ** 1.15
    lo, hi = 650.0, 1450.0
    freq = lo + (hi - lo) * shape
    total_cycles = np.sum(freq) / RATE
    freq = freq * (round(total_cycles) / total_cycles)   # número entero de ciclos: sin salto de fase en el bucle
    x, _ = _siren_voice(freq, RATE)
    return x * (.92 + .08 * np.cos(TAU * t / 4.0)) * (.9 + .1 * shape)


def siren_ambulance():
    """Ambulancia de dos tonos alternos (alto/bajo cada 0,55 s); bucle exacto de 4,4 s."""
    total = 4.4
    n = int(RATE * total)
    t = np.arange(n) / RATE
    step = (np.floor(t / .55).astype(int) % 2).astype(float)
    # Transición suave de 25 ms entre tonos (circular).
    ker = np.hanning(int(.025 * RATE))
    ker /= ker.sum()
    sm = np.real(np.fft.ifft(np.fft.fft(step) * np.fft.fft(np.roll(np.pad(ker, (0, n - len(ker))), -len(ker) // 2))))
    freq = 960.0 - (960.0 - 765.0) * sm
    total_cycles = np.sum(freq) / RATE
    freq = freq * (round(total_cycles) / total_cycles)
    x, _ = _siren_voice(freq, RATE)
    return x * (1 - .12 * sm)


# nombre: (función, frecuencia de muestreo, RMS objetivo o None para pico, calidad)
LOOPS = {
    "growl": (growl, diesel.RATE, .22),
    "tyre_asphalt": (tyre_asphalt, RATE, .16),
    "tyre_gravel": (tyre_gravel, RATE, .18),
    "siren": (siren, RATE, .28),
    "siren_ambulance": (siren_ambulance, RATE, .28),
}
SHOTS = {
    "horn_american": (horn_american, RATE), "horn_european": (horn_european, RATE),
    "shift_psst": (shift_psst, RATE), "suspension_creak": (suspension_creak, RATE),
    "suspension_thump": (suspension_thump, RATE), "hitch_clunk": (hitch_clunk, RATE),
    "engine_start": (engine_start, RATE), "engine_stop": (engine_stop, RATE),
    "crash": (crash, HI), "glass": (glass, HI),
}


def main(only):
    for name, (fn, rate, rms) in LOOPS.items():
        if only and name != only:
            continue
        x = fn()
        print("%-18s %5.2fs  salto de bucle x%.2f" % (name, len(x) / rate, loop_metrics(x)))
        write_ogg(x, name, rate, rms=rms)
    for name, (fn, rate) in SHOTS.items():
        if only and name != only:
            continue
        x = fn()
        print("%-18s %5.2fs  (disparo)" % (name, len(x) / rate))
        write_ogg(x, name, rate, peak=.8)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "")
