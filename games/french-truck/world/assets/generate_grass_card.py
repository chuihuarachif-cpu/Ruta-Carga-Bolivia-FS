"""Genera las texturas originales de cesped del proyecto (procedencia: generadas aqui, sin recursos externos).
Requiere Pillow y numpy. Salidas (1024x256 RGBA, cada mitad de 512 px es una tarjeta distinta):
  grass_card.png  hojas de cesped en grises (el shader las tine y degrada de raiz a punta)
  flower_card.png macolla baja con cabezuelas grandes de petalos rosas (y pocas cremas); el shader
                  reconoce petalos por (R - B) > 0 y hojas por gris
  ichu_card.png   mata de paja brava (ichu): fuente de hojas finas y arqueadas, en grises
El RGB de los pixeles transparentes se rellena (dilatacion) para que los mipmaps no oscurezcan los bordes."""
from math import sin, cos, pi
from pathlib import Path
from random import Random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H, S = 1024, 256, 2
HERE = Path(__file__).parent

def new():
    img = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)

def blade(d, x0, h, lean, width, val, base_y=None, curve=3.0):
    base_y = H * S - 1 if base_y is None else base_y
    pts_l, pts_r = [], []
    n = 16
    for i in range(n + 1):
        t = i / n
        x = x0 + lean * t ** 1.6 + sin(t * curve + x0) * width * 0.35 * t
        y = base_y - h * t
        w = width * (1.0 - t) ** 0.8 * (1.0 - 0.25 * t) + 0.5
        pts_l.append((x - w, y))
        pts_r.append((x + w, y))
    tone = int(val)
    d.polygon(pts_l + pts_r[::-1], fill=(tone, tone, tone, 255))

def finish(img, name, fill_rgb=None):
    img = img.resize((W, H), Image.LANCZOS)
    arr = np.asarray(img).astype(np.float32)
    a = arr[..., 3:] / 255.0
    rgb = arr[..., :3] * a
    # Dilatacion: el color de los pixeles transparentes viene de los vecinos opacos.
    acc, wgt = rgb.copy(), a.copy()
    for r in (2, 4, 8, 16):
        blur_c = np.asarray(Image.fromarray(np.uint8(np.clip(rgb, 0, 255))).filter(ImageFilter.BoxBlur(r))).astype(np.float32)
        blur_a = np.asarray(Image.fromarray(np.uint8(np.clip(a[..., 0] * 255.0, 0, 255))).filter(ImageFilter.BoxBlur(r))).astype(np.float32)[..., None] / 255.0
        mask = (wgt < 0.02) & (blur_a > 0.004)
        acc = np.where(mask, blur_c / np.maximum(blur_a, 1e-4), acc)
        wgt = np.where(mask, 1.0, wgt)
    out = np.where(a > 0.02, rgb / np.maximum(a, 0.02), acc)
    if fill_rgb is not None:
        out = np.where(wgt < 0.02, np.array(fill_rgb, dtype=np.float32), out)
    res = np.concatenate([np.clip(out, 0, 255), arr[..., 3:]], axis=2).astype(np.uint8)
    Image.fromarray(res, "RGBA").save(HERE / name)

# --- Cesped: tres capas de hojas finas curvas, mas oscuras al fondo.
rng = Random(7311)
img, d = new()
for count, hmin, hmax, vmin, vmax in [(190, 0.30, 0.70, 100, 165), (170, 0.35, 0.88, 140, 210), (140, 0.30, 0.98, 175, 255)]:
    for _ in range(count):
        x = rng.uniform(-10, W * S + 10)
        h = rng.uniform(hmin, hmax) * H * S
        blade(d, x, h, rng.uniform(-0.14, 0.14) * H * S, rng.uniform(4.5, 8.5) * S / 2, rng.uniform(vmin, vmax))
finish(img, "grass_card.png", (150, 150, 150))

# --- Flores: macolla baja de hojas y cabezuelas grandes (para que sobrevivan al mipmap).
rng = Random(4242)
img, d = new()
PINKS = [(236, 112, 158), (246, 140, 178), (252, 172, 204), (226, 96, 142), (250, 190, 214)]
def head(cx, cy, r, col):
    petals = 5
    rot = rng.uniform(0, 2 * pi)
    for k in range(petals):
        a = rot + 2 * pi * k / petals
        px, py = cx + cos(a) * r * 0.62, cy + sin(a) * r * 0.62
        pr = r * 0.62
        d.ellipse((px - pr, py - pr, px + pr, py + pr), fill=col + (255,))
    inner = tuple(min(255, int(c * 1.12) + 8) for c in col)
    d.ellipse((cx - r * 0.55, cy - r * 0.55, cx + r * 0.55, cy + r * 0.55), fill=inner + (255,))
    d.ellipse((cx - r * 0.22, cy - r * 0.22, cx + r * 0.22, cy + r * 0.22), fill=(255, 222, 150, 255))
for half in range(2):
    x_off = half * (W * S // 2)
    # hojas de la macolla
    for count, hmin, hmax, vmin, vmax in [(60, 0.22, 0.42, 110, 170), (55, 0.25, 0.55, 150, 225)]:
        for _ in range(count):
            blade(d, x_off + rng.uniform(0, W * S // 2), rng.uniform(hmin, hmax) * H * S,
                  rng.uniform(-0.12, 0.12) * H * S, rng.uniform(5, 9) * S / 2, rng.uniform(vmin, vmax))
    heads = []
    for _ in range(15):
        cx = x_off + rng.uniform(30, W * S // 2 - 30)
        cy = rng.uniform(0.18, 0.62) * H * S
        heads.append((cy, cx))
    for cy, cx in sorted(heads):
        d.line((cx, H * S - 1, cx, cy), fill=(120, 120, 120, 255), width=int(2.5 * S))
        cream = rng.random() < 0.12
        col = (255, 248, 226) if cream else PINKS[rng.randrange(len(PINKS))]
        head(cx, cy, rng.uniform(15, 22) * S, col)
finish(img, "flower_card.png", (200, 110, 150))

# --- Ichu: matas en fuente de hojas finas que arquean hacia fuera.
rng = Random(9090)
img, d = new()
for half in range(2):
    cx0 = half * (W * S // 2) + W * S // 4
    for layer, (count, hmin, hmax, vmin, vmax) in enumerate([(46, 0.35, 0.75, 110, 170), (60, 0.40, 0.95, 160, 255)]):
        for _ in range(count):
            spread = rng.uniform(-1.0, 1.0)
            x = cx0 + spread * 26 * S
            h = rng.uniform(hmin, hmax) * H * S * (1.0 - 0.28 * abs(spread))
            blade(d, x, h, spread * rng.uniform(0.18, 0.55) * H * S, rng.uniform(2.4, 4.2) * S / 2, rng.uniform(vmin, vmax), curve=rng.uniform(1.5, 4.0))
finish(img, "ichu_card.png", (170, 170, 170))
print("ok")
