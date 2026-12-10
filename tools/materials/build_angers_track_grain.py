"""Generate periodic, linear data for the Angers grooved rail and embedded track."""
import argparse
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

root = Path(__file__).resolve().parents[2]
rng = np.random.default_rng(6001)
shape = (1024, 512)


def grain(at):
    value = gaussian_filter(rng.normal(size=shape), at, mode="wrap")
    return value / value.std()


# Red: grinding striations parallel to the travel direction, pits, polish breakup.
steel = 126 + 13*grain((20,.7)) + 11*grain((90,.65)) + 8*grain((3,1.3))
steel -= 26*np.maximum(grain((2.3,.7))-1.3, 0)
# Green: exposed mixed aggregate, including fine sand and angular pale/dark chips.
chips = grain(2.1)
aggregate = 130 + 10*grain(.55) + 10*grain(1.0) + 12*grain(5)
aggregate += 32*np.tanh(2.4*(chips-0.8)) + 10*(chips > 1.15)
aggregate -= 18*np.maximum(-chips-1., 0)
# Blue: mastic grit and the porous residues at the edges of the groove.
seal = 115 + 18*grain(1.4) + 8*grain(4) + 8*grain((18,3))
seal += 33*np.maximum(grain(1.5)-1.15,0)
pixels = np.stack((steel,aggregate,seal), axis=2)
out = root/'assets/textures/angers_2027/voie_grains.png'
Image.fromarray(np.uint8(np.clip(pixels, 0, 255))).save(out,optimize=True)


# The Blender scene packs both original 1K CC0 JPEGs. Use their containing
# directory to regenerate the photographed RGB surface and its roughness in A.
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--concrete-source", type=Path, help="directory with the original Poly Haven Gravel Concrete 04 1K JPEGs")
source = parser.parse_args().concrete_source
if source is not None:
    color = Image.open(source/"gravel_concrete_04_diff_1k.jpg").convert("RGB")
    roughness = Image.open(source/"gravel_concrete_04_rough_1k.jpg").convert("L")
    color.putalpha(roughness)
    color.save(out.with_name("voie_beton.webp"), quality=92, method=6)
