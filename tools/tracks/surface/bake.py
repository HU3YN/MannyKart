"""Bake linear pavement data with periodic boundaries. Run with NumPy and Pillow."""
from pathlib import Path
import numpy as np
from PIL import Image

size = 256
rng = np.random.default_rng(2026)
f = np.fft.fftfreq(size)
d2 = f[:, None] ** 2 + f[None, :] ** 2


def field(scale):
    white = rng.normal(size=(size, size))
    z = np.fft.ifft2(np.fft.fft2(white) * np.exp(-d2 * scale**2)).real
    return (z - z.mean()) / z.std()


# Rounded aggregate above a rougher, porous binder. Derivatives wrap at tile seams.
stone = np.tanh(field(7) * 1.35)
binder = (1 - stone) / 2
h = stone + field(2) * (.09 + .21 * binder) + field(17) * .18
dx, dz = [(np.roll(h, 1, axis) - np.roll(h, -1, axis)) * .28 for axis in (1, 0)]
inv = 1 / np.sqrt(1 + dx * dx + dz * dz)
roughness = .63 + .24 * binder + .05 * field(24)
ao = 1 - .22 * binder**3
data = np.stack([.5 + .5 * dx * inv, .5 + .5 * dz * inv, roughness, ao], axis=-1)
out = Path(__file__).resolve().parents[3] / "assets/tracks/surface/asphalt.png"
Image.fromarray(np.rint(data.clip(0, 1) * 255).astype(np.uint8)).save(out)
