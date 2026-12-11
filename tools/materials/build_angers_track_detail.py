"""Pack eight ImageGen swatches into the Angers rail detail texture.

Usage: python tools/materials/build_angers_track_detail.py Planche-ImageGen.png Metaux-ImageGen.png
Requires NumPy, Pillow and SciPy.
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

TEXELS = 512
GUTTER = 32
OUTPUT = Path(__file__).resolve().parents[2] / "assets/textures/angers_2027/voie_detail.webp"
# Concrete, asphalt, mastic, turf, polished steel, iron oxide, grease, cast steel.
ROUGHNESS = (.87, .83, .78, .93, .26, .55, .66, .72)
RELIEF = (.37, .27, .16, .43, .14, .23, .12, .29)


def periodic(image):
    """Remove the smooth component of the discontinuities at opposing edges."""
    edge = np.zeros_like(image)
    edge[0, :] = image[-1, :] - image[0, :]
    edge[-1, :] = -edge[0, :]
    edge[:, 0] += image[:, -1] - image[:, 0]
    edge[:, -1] += image[:, 0] - image[:, -1]
    axis = 2 * np.cos(np.fft.fftfreq(TEXELS) * 2 * np.pi)
    eigenvalue = axis[:, None] + axis - 4
    eigenvalue[0, 0] = 1.0
    return image - np.fft.ifft2(np.fft.fft2(edge) / eigenvalue).real


def channels(swatch, dry_roughness, relief):
    rgb = np.asarray(swatch.resize((TEXELS, TEXELS), Image.Resampling.LANCZOS), dtype=float) / 255.0
    luminance = periodic(rgb @ np.array([.2126, .7152, .0722]))
    local_tone = gaussian_filter(luminance, 15, mode="wrap")
    detail = luminance - local_tone
    contrast = max(float(np.quantile(np.abs(detail), .96)), .04)
    grain = np.clip(detail / contrast, -2, 2)
    height = gaussian_filter(grain, 1.0, mode="wrap")
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * -.5
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * .5
    normal = np.stack((dx, dy), axis=-1) * relief
    normal /= np.sqrt(1 + (normal * normal).sum(axis=-1, keepdims=True))
    luminance_ratio = .5 + grain * .094
    roughness = dry_roughness - grain * .034
    values = np.dstack((normal * .5 + .5, luminance_ratio, roughness))
    return np.uint8(np.rint(values.clip(0, 1) * 255))


def swatches(path):
    with Image.open(path) as image:
        source = image.convert("RGB")
    half_x, half_y = source.width // 2, source.height // 2
    # Inset crops away from the contact sheet's boundary between materials.
    margin = max(4, round(min(half_x, half_y) * .055))
    for row in range(2):
        for col in range(2):
            x, y = col * half_x, row * half_y
            yield source.crop((x + margin, y + margin, x + half_x - margin, y + half_y - margin))


def bake(ground, metals):
    slot = TEXELS + 2 * GUTTER
    atlas = Image.new("RGBA", (2 * slot, 4 * slot))
    inputs = [*swatches(ground), *swatches(metals)]
    for index, (swatch, roughness, relief) in enumerate(zip(inputs, ROUGHNESS, RELIEF, strict=True)):
        col, row = index % 2, index // 2
        material = channels(swatch, roughness, relief)
        padded = np.pad(material, ((GUTTER, GUTTER), (GUTTER, GUTTER), (0, 0)), mode="wrap")
        atlas.paste(Image.fromarray(padded), (col * slot, row * slot))
    atlas.save(OUTPUT, lossless=True, method=6)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ground", type=Path)
    parser.add_argument("metals", type=Path)
    args = parser.parse_args()
    bake(args.ground, args.metals)
