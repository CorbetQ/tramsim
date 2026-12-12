"""Bake the metric displacement to the nearest IGN carriageway axis in Angers.

Each component is a fraction of the surveyed half-width. Interpolating the
two components crosses zero on the centreline even between 4 m raster samples.
The shader uses the field only on surfaces already classified as asphalt.
"""
import json

import numpy as np
from PIL import Image

from angers_corridor_surfaces import OUTPUT, ROOT, TILE, road_lines
from ign_scene import L_PATH, read_tiles

METRES_PER_TEXEL = 4
RANGE = 3.0  # +/- three times the local half-width


def paint_segment(start, end, half_width, origin, distance, field):
    direction = end - start
    length_sq = np.dot(direction, direction)
    if length_sq < 0.01:
        return
    # Leave an extra texel around the narrowest streets for bilinear sampling.
    margin = max(half_width * 2.8, METRES_PER_TEXEL * 2)
    lo = np.floor((np.minimum(start, end) - margin - origin) / METRES_PER_TEXEL).astype(int)
    hi = np.ceil((np.maximum(start, end) + margin - origin) / METRES_PER_TEXEL).astype(int)
    x0, z0 = np.maximum(0, lo)
    x1, z1 = np.minimum(distance.shape[::-1], hi)
    if x0 >= x1 or z0 >= z1:
        return
    dx = (np.arange(x0, x1) + 0.5) * METRES_PER_TEXEL + origin[0] - start[0]
    dz = (np.arange(z0, z1)[:, None] + 0.5) * METRES_PER_TEXEL + origin[1] - start[1]
    along = np.clip((dx * direction[0] + dz * direction[1]) / length_sq, 0, 1)
    dx = dx - along * direction[0]
    dz = dz - along * direction[1]
    square = dx * dx + dz * dz
    best = distance[z0:z1, x0:x1]
    nearer = (square < best) & (square < margin * margin)
    if np.any(nearer):
        best[nearer] = square[nearer]
        target = field[z0:z1, x0:x1]
        for channel, component in enumerate([dx, dz]):
            value = np.clip(component[nearer] / (half_width * RANGE), -1.0, 1.0)
            target[:, :, channel][nearer] = np.rint(127.5 + 127.5 * value).astype(np.uint8)


def main():
    scenes, _ = read_tiles((ROOT / "data/scenes/angers.bin").read_bytes())
    all_keys = np.array(list(scenes))
    origin = np.min(all_keys, axis=0) * TILE
    size = ((np.max(all_keys, axis=0) + 1) * TILE - origin) // METRES_PER_TEXEL
    distance = np.full((size[1], size[0]), np.inf, np.float32)
    field = np.full((*distance.shape, 2), 255, np.uint8)
    source_roads = 0
    for key, raw in sorted(scenes.items()):
        for kind, width, road in road_lines(raw, key):
            if kind >= L_PATH:
                continue
            points = np.asarray(road.coords)
            for start, end in zip(points[:-1], points[1:]):
                paint_segment(start, end, max(1.25, width * .5), origin, distance, field)
            source_roads += 1
    # PNG LA8 retains two linear, lossless components (Godot samples R and A).
    Image.fromarray(field, "LA").save(OUTPUT / "axes_chaussees.png", compress_level=9)
    setting = {"origin_m": origin.tolist(), "metres_per_texel": METRES_PER_TEXEL,
               "half_width_range": RANGE, "source": "BD TOPO IGN, tronçons de route",
               "road_fragments": source_roads}
    (OUTPUT / "axes_chaussees.json").write_text(json.dumps(setting, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()
