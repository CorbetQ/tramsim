"""Assemble metre-scale sprays from the existing CC0 scanned twig atlas.

The corresponding cards are 0.95–2.25 m wide in the game. Keep individual
deciduous leaves at the scale of a hand, and retain finer branching behind them.
"""
import argparse
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageOps
from scipy import ndimage

TEXTURES = Path(__file__).resolve().parents[3] / "assets/textures/vegetation"
CELL = 512


def colour_branch(image, shade, warmth):
    rgba = np.asarray(image).copy()
    rgb = rgba[:, :, :3].astype(float)
    grey = rgb @ np.array([.30, .57, .13])
    rgb = .81 * rgb + .19 * grey[:, :, None]
    rgba[:, :, :3] = np.clip(rgb * shade * [1 + warmth, 1, 1 - warmth], 0, 255)
    return Image.fromarray(rgba)


def spray(twig, species):
    rng = random.Random(4340 + species)
    padding = CELL // 3
    plate = Image.new("RGBA", (CELL + 2*padding, CELL + 2*padding))
    draw = ImageDraw.Draw(plate)
    root = np.array([CELL * .47, CELL * .965]) + padding
    crown = np.array([CELL * .54, CELL * .13]) + padding
    midpoint = (root + crown) / 2 + np.array([-12, 0])
    draw.line([tuple(root), tuple(midpoint), tuple(crown)], fill=(108, 94, 72, 255), width=5)
    shoots = []
    for index in range(10):
        fraction = .12 + .073 * index
        side = 1 if index % 2 else -1
        stem = root * (1-fraction) + crown * fraction
        stem[0] -= 10 * math.sin(math.pi * fraction)
        length = rng.uniform(.40, .52) * (1 - .34 * fraction)
        angle = side * rng.uniform(27, 73)
        shoots.append((stem, length, angle))
    shoots.extend([(root * .38 + crown * .62, .60, -8), (root * .33 + crown * .67, .46, 20)])
    for index, (stem, scale, angle) in enumerate(shoots):
        sprig = ImageOps.mirror(twig) if index % 3 == 0 else twig
        source = colour_branch(sprig, .79 + .22 * index / len(shoots) + rng.uniform(-.05, .06), rng.uniform(-.035, .06))
        small = source.resize((round(CELL * scale), round(CELL * scale)), Image.Resampling.LANCZOS)
        # Preserve the physical attachment at the foot of the photographed sprig.
        radians = math.radians(angle)
        centre = stem + np.array([-math.sin(radians), -math.cos(radians)]) * small.height * .46
        sprite = small.rotate(angle, resample=Image.Resampling.BICUBIC, expand=True)
        plate.alpha_composite(sprite, (round(centre[0] - sprite.width/2), round(centre[1] - sprite.height/2)))
    # Fit the whole crown. An alpha border prevents a square cut at the tip
    # and preserves the silhouette when the GPU samples a lower mip level.
    box = plate.getchannel("A").getbbox()
    sprig = plate.crop(box)
    scale = min((CELL-18)/sprig.width, (CELL-18)/sprig.height)
    sprig = sprig.resize((round(sprig.width*scale), round(sprig.height*scale)), Image.Resampling.LANCZOS)
    card = Image.new("RGBA", (CELL, CELL))
    card.alpha_composite(sprig, ((CELL-sprig.width)//2, CELL-9-sprig.height))
    return card


def bleed(image):
    rgba = np.asarray(image).copy()
    visible = rgba[:, :, 3] > 6
    nearest = ndimage.distance_transform_edt(~visible, return_distances=False, return_indices=True)
    rgba[:, :, :3] = rgba[nearest[0], nearest[1], :3]
    return Image.fromarray(rgba)


def distant_canopies(directory):
    # Two orthographic aspects per species on one texture. The distant mesh
    # remains a single camera-facing quad with one sampler.
    atlas = Image.new("RGBA", (1024, 1024))
    for angle in range(2):
        for species in range(8):
            picture = Image.open(directory / f"{species}_{angle}.png").convert("RGBA")
            if picture.getchannel("A").getextrema() != (0, 255):
                raise ValueError(f"Missing alpha cutout in species {species}")
            small = picture.resize((256,256), Image.Resampling.LANCZOS)
            atlas.paste(bleed(small), ((species % 4) * 256, (angle * 2 + species // 4) * 256))
    atlas.save(TEXTURES / "impostors_1k.png", optimize=True)
    bleed(atlas.resize((512,512), Image.Resampling.LANCZOS)).save(TEXTURES / "impostors_512.png", optimize=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--impostors", type=Path, help="directory rendered by bake_angers_impostors.gd")
    args = parser.parse_args()
    if args.impostors:
        distant_canopies(args.impostors)
        return
    atlas = Image.open(TEXTURES / "france_foliage_2k.png").convert("RGBA")
    for species in range(4):
        box = (CELL*species, 0, CELL*(species+1), CELL)
        atlas.paste(bleed(spray(atlas.crop(box), species)), box)
    atlas.save(TEXTURES / "foliage_2k.png", optimize=True)
    half = atlas.resize((1024, 512), Image.Resampling.LANCZOS)
    bleed(half).save(TEXTURES / "foliage_1k.png", optimize=True)


if __name__ == "__main__":
    main()
