"""Genera la textura original de follaje; requiere Pillow."""
from pathlib import Path
from random import Random
from PIL import Image, ImageDraw

rng = Random(245)
image = Image.new("RGBA", (256, 256))
draw = ImageDraw.Draw(image)
for _ in range(1550):
    x, y = rng.gauss(128, 50), rng.gauss(129, 48)
    if ((x - 128) / 112) ** 2 + ((y - 128) / 112) ** 2 > 1:
        continue
    radius, value = rng.uniform(3, 10), rng.randint(135, 245)
    draw.ellipse((x - radius, y - radius * .7, x + radius, y + radius * .7),
                 fill=(value, min(255, int(value * 1.03)), int(value * .76), 255))
image.save(Path(__file__).with_name("leaf_cluster.png"))
