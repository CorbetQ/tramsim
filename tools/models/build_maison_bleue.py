"""Rebuild the mapped Maison Bleue corner from its IGN outline and CC0 mosaic samples.

Uses the same triangulator, coordinate axes and metre scale as the city landmark
builders. The three meshes share one padded photographic/procedural atlas.
See tools/models/references/maison_bleue/crops.json for source pixel coordinates.
"""

import json
import math
import struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageOps

from meshkit import Kit, UP, v3, norm

ROOT = Path(__file__).resolve().parents[2]
SAMPLES = Path(__file__).parent / "references/maison_bleue"
OUT = ROOT / "data/station_models/angers_foch"
STEM = "angers_maison_bleue"
SIZE = 256
COLS, ROWS = 4, 8
PALETTE = {
    "sandstone": "#c8bfaa",
    "bronze": "#6d614b",
    "iron": "#404347",
    "frame": "#e6e1d3",
    "roof": "#747571",
    "shadow": "#514c45",
    "gilt": "#b29352",
    "coping": "#9e9989",
    "party": "#b5b0a7",
    "shopframe": "#55768a",
    "tan": "#988564",
}
CELLS = [
    *(f"wall{i}" for i in range(8)),
    "spiral",
    "frieze",
    "cobalt",
    "entry",
    "fan",
    *(f"window{i}" for i in range(4)),
    *(f"shop{i}" for i in range(3)),
    *PALETTE,
]


def atlas(path):
    def sample(name):
        return Image.open(SAMPLES / (name + ".jpg")).convert("RGB")

    buff, blue = sample("buff"), sample("blue")

    # Repeat over a realistic number of tesserae per architectural bay.
    def tile(im, repeat):
        tile = im.resize((SIZE // repeat, SIZE // repeat), Image.Resampling.LANCZOS)
        out = Image.new("RGB", (SIZE, SIZE))
        for y in range(repeat + 1):
            for x in range(repeat + 1):
                q = ImageOps.mirror(tile) if x % 2 else tile
                out.paste(ImageOps.flip(q) if y % 2 else q, (x * tile.width, y * tile.height))
        return out

    buff = tile(buff, 3)
    # The upper crown receives less sky light in the documentary views. Mix a small
    # amount of the actual cobalt tesserae with its paler grey-blue stone.
    blue = Image.blend(tile(blue, 3), tile(sample("cobalt"), 3), 0.21)
    cells = {
        f"wall{i}": Image.blend(buff, blue, t)
        for i, t in enumerate([0, 0.02, 0.07, 0.16, 0.40, 0.72, 0.87, 0.92])
    }
    for key in ("spiral", "frieze", "cobalt", "entry", "fan"):
        cells[key] = sample(key)
    for i in range(4):
        # Opaque but reflective glass. Vary interior curtains, pale sky and partially lowered blinds.
        pane = Image.new("RGB", (SIZE, SIZE))
        d = ImageDraw.Draw(pane)
        for y in range(SIZE):
            t = y / SIZE
            d.line(
                (0, y, SIZE, y),
                fill=(int(100 - 57 * t + i * 3), int(122 - 64 * t + i * 2), int(132 - 67 * t)),
            )
        if i in (0, 2):
            for x in range(35 + i * 10):
                value = 130 + round(21 * math.cos(x * 0.34))
                d.line((x, 0, x, SIZE), fill=(value, value - 1, value - 9))
        if i in (2, 3):
            blind = 38 if i == 2 else 115
            d.rectangle((0, 0, SIZE, blind), fill="#c6bdab")
            for y in range(3, blind, 6):
                d.line((0, y, SIZE, y), fill="#a49e90")
        # Narrow secondary mullions divide the French doors facing the street.
        for x in (51, 205):
            d.line((x, 50, x, SIZE), fill="#a5a9a7", width=3)
        # White frames painted into the distant LOD as well as extruded at close range.
        for x in (0, SIZE // 2, SIZE - 1):
            d.line((x, 0, x, SIZE), fill="#dedbd1", width=6)
        d.line((0, 50, SIZE, 50), fill="#dedbd1", width=5)
        cells[f"window{i}"] = pane
    for i in range(3):
        q = Image.new("RGB", (SIZE, SIZE))
        d = ImageDraw.Draw(q)
        for y in range(SIZE):
            c = 62 + int(43 * (1 - y / SIZE))
            d.line((0, y, SIZE, y), fill=(c - 16, c, c + 2))
        d.rectangle((0, 154, SIZE, 201), fill=("#7e8974", "#8e765a", "#616a70")[i])
        for x in range(6, SIZE, 38):
            d.rectangle(
                (x, 112 + (x % 3) * 8, x + 19, 148), fill=("#aea180", "#b3b0a1", "#818f83")[x % 3]
            )
        if i in (0, 2):
            # Muted shop displays observed in the corner windows.
            color = "#48655b" if i == 0 else "#95623e"
            d.rectangle((15, 139, 75, 235), fill=color)
            d.rectangle((25, 150, 65, 155), fill="#d2c7af")
            d.rectangle((29, 162, 59, 165), fill="#b5ac9a")
        d.line((0, 207, SIZE, 207), fill="#a5a295", width=3)
        cells[f"shop{i}"] = q
    for key, color in PALETTE.items():
        cells[key] = Image.new("RGB", (SIZE, SIZE), color)
    result = Image.new("RGB", (SIZE * COLS, SIZE * ROWS))
    for k, key in enumerate(CELLS):
        result.paste(
            cells[key].resize((SIZE, SIZE), Image.Resampling.LANCZOS),
            (k % COLS * SIZE, k // COLS * SIZE),
        )
    result.save(path, quality=93, subsampling=0, optimize=True)


class Corner(Kit):
    def tri(self, a, b, c, mat, hint=None, uvs=None, normals=None):
        k = CELLS.index(mat)

        def uv(p):
            return (
                (k % COLS + (0.02 + 0.96 * p[0])) / COLS,
                (k // COLS + 0.02 + 0.96 * p[1]) / ROWS,
            )

        coords = tuple(map(uv, uvs or ((0.5, 0.5),) * 3))
        surface = (
            "Vitrines"
            if mat.startswith(("window", "shop")) and mat != "shopframe"
            else "Ferronnerie" if mat in ("iron", "bronze", "gilt", "frieze") else "Mosaique"
        )
        super().tri(a, b, c, surface, hint, coords, normals)


class Wall:
    def __init__(self, k, a, b):
        self.k = k
        self.a = v3(a[0], 0, a[1])
        edge = v3(b[0] - a[0], 0, b[1] - a[1])
        self.width = float(np.linalg.norm(edge))
        self.t = norm(edge)
        self.n = norm(np.cross(UP, self.t))
        if np.dot(self.a + edge * 0.5, self.n) < 0:
            self.n *= -1

    def p(self, x, y, z=0):
        return self.a + self.t * x + UP * y + self.n * z

    def panel(self, x0, x1, y0, y1, z, mat):
        self.k.quad(
            self.p(x0, y0, z),
            self.p(x1, y0, z),
            self.p(x1, y1, z),
            self.p(x0, y1, z),
            mat,
            self.n,
            ((0, 1), (1, 1), (1, 0), (0, 0)),
        )

    def bar(self, x0, x1, y0, y1, z0, z1, mat):
        self.k.box(
            self.p((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5),
            (x1 - x0, y1 - y0, z1 - z0),
            mat,
            basis=(self.t, UP, self.n),
        )

    def ledge(self, x0, x1, y, depth, thick, pointed, mat, lod):
        """Polygonal shelf with clipped corners, soffit and edge; upper gilt bands use real tesserae."""
        solid_parapet = mat == "frieze"
        cut = min(0.70, (x1 - x0) * 0.18)
        front = (
            [
                (x0, depth * 0.47),
                (x0 + cut, depth * 0.89),
                ((x0 + x1) / 2, depth),
                (x1 - cut, depth * 0.89),
                (x1, depth * 0.47),
            ]
            if pointed
            else [(x0, depth), (x1, depth)]
        )
        points = [(x0, 0), *front, (x1, 0)]
        self.k.poly([self.p(x, y, z) for x, z in points], "sandstone", UP)
        self.k.poly([self.p(x, y - thick, z) for x, z in points], "tan", -UP)
        for (u, z), (v, w) in zip(points, points[1:]):
            # Repeat frieze at a fixed width on balcony fronts, not stretched over the entire street.
            n = max(1, round(math.hypot(u - v, z - w) / 1.45)) if mat == "frieze" else 1
            for j in range(n):
                t0, t1 = j / n, (j + 1) / n
                a, b = u + (v - u) * t0, u + (v - u) * t1
                d, e = z + (w - z) * t0, z + (w - z) * t1
                hint = norm(np.cross(self.p(b, y, e) - self.p(a, y, d), UP))
                if (
                    np.dot(
                        hint,
                        self.p((a + b) * 0.5, y, (d + e) * 0.5) - self.p((x0 + x1) * 0.5, y, 0),
                    )
                    < 0
                ):
                    hint *= -1
                self.k.quad(
                    self.p(a, y - thick, d),
                    self.p(b, y - thick, e),
                    self.p(b, y + (0.50 if solid_parapet else 0), e),
                    self.p(a, y + (0.50 if solid_parapet else 0), d),
                    mat,
                    hint,
                    ((0, 1), (1, 1), (1, 0), (0, 0)),
                )
        if lod < 2:
            for (u, z), (v, w) in zip(front, front[1:]):
                rails = (0.33, 0.78) if lod == 0 and not solid_parapet else (0.75,)
                for h in rails:
                    self.k.seg_box(
                        self.p(u, y + h, z - 0.025),
                        self.p(v, y + h, w - 0.025),
                        0.043,
                        0.044,
                        "iron",
                    )
                posts = max(1, round(abs(v - u) / (0.48 if lod == 0 else 1.0)))
                for j in range(posts):
                    t = j / posts
                    self.k.box(
                        self.p(u + (v - u) * t, y + 0.39, z + (w - z) * t - 0.025),
                        (0.032, 0.78, 0.032),
                        "iron",
                    )


def building(poly, height, lod):
    k = Corner()
    # Seven residential storeys over street-level retail. Setbacks start at the gilt crown.
    levels = np.linspace(3.55, height - 0.33, 8).tolist()
    levels = [-0.55] + levels
    widths = {5: 4, 6: 1, 7: 9}
    for floor, (y0, y1) in enumerate(zip(levels, levels[1:])):
        scale = 1 - [0, 0, 0, 0, 0, 0.012, 0.030, 0.055][floor]
        ring = poly * scale
        for edge, a in enumerate(ring):
            face = Wall(k, a, ring[(edge + 1) % len(ring)])
            w = face.width
            if edge not in widths:
                face.panel(0, w, y0, y1, 0, "party")
                if edge in (4, 8) and w > 6:
                    count = round(w / 4.7)
                    for j in range(count):
                        x = (j + 0.5) * w / count
                        face.panel(
                            x - 0.56, x + 0.56, y0 + 0.72, y1 - 0.42, 0.015, f"window{(floor+j)%4}"
                        )
                continue
            count = widths[edge]
            step = w / count
            for j in range(count):
                x0, x1 = j * step, (j + 1) * step
                mid = (x0 + x1) * 0.5
                pointed = (
                    edge == 6 or (edge == 7 and j in [0, 3, 6, 8]) or (edge == 5 and j in [0, 3])
                )
                depth = 0.24 if floor > 0 and pointed else 0
                face.panel(x0, x1, y0, y1, 0, f"wall{floor}")
                if depth:
                    face.bar(x0 + 0.05, x1 - 0.05, y0, y1, 0.002, depth, "sandstone")
                    face.panel(x0 + 0.05, x1 - 0.05, y0, y1, depth + 0.005, f"wall{floor}")
                if floor == 0:
                    if edge == 7 and j == 4:
                        face.panel(x0 + 0.06, x1 - 0.06, y0, y1 - 0.12, 0.04, "entry")
                    else:
                        face.panel(
                            x0 + 0.11, x1 - 0.11, 0.14, y1 - 0.59, 0.025, f"shop{(j+edge)%3}"
                        )
                        face.bar(mid - 0.032, mid + 0.032, 0.1, y1 - 0.5, 0.03, 0.095, "frame")
                        # The cobalt portal is midway along rue d'Alsace. On Foch, the
                        # gilt dentil band sits above the corner and the cream pilasters.
                        fascia = "frieze" if pointed else ("shopframe" if j % 3 == 0 else "bronze")
                        face.panel(x0, x1, y1 - 0.54, y1 - 0.11, 0.045, fascia)
                        face.bar(x0 + 0.013, x0 + 0.10, y0, y1 - 0.1, 0.03, 0.105, "shopframe")
                    face.bar(x0, x1, y1 - 0.10, y1, 0, 0.20, "coping")
                    continue
                wide = step * (0.71 if edge == 6 else 0.55 if pointed else 0.46)
                left, right = mid - wide * 0.5, mid + wide * 0.5
                lo, hi = y0 + 0.36, y1 - 0.52
                if floor >= 5:
                    face.panel(x0 + 0.07, x1 - 0.07, hi + 0.06, y1 - 0.015, depth + 0.012, "fan")
                if pointed and floor in (4, 5, 6, 7):
                    # Isolated shell-and-ray ornament sampled from an original mosaic pier.
                    for u, v in [(x0 + 0.055, left - 0.09), (right + 0.09, x1 - 0.055)]:
                        if v > u:
                            face.panel(u, v, lo + 0.21, hi + 0.09, depth + 0.012, "spiral")
                face.panel(
                    left - 0.085, right + 0.085, lo - 0.07, hi + 0.08, depth + 0.022, "shadow"
                )
                face.panel(left, right, lo, hi, depth + 0.03, f"window{(floor+2*j+edge)%4}")
                if lod == 0:
                    for side in [left, right]:
                        face.bar(
                            side - 0.045,
                            side + 0.045,
                            lo - 0.04,
                            hi + 0.05,
                            depth + 0.03,
                            depth + 0.12,
                            "frame",
                        )
                    face.bar(left, right, hi, hi + 0.08, depth + 0.025, depth + 0.17, "sandstone")
                crown = floor >= 5 and pointed
                walk = floor in (2, 4, 5, 6, 7)
                if crown or (walk and lod < 2):
                    face.ledge(
                        x0 - 0.025,
                        x1 + 0.025,
                        y0 + 0.18,
                        0.97 + depth if crown else 0.60 + depth,
                        0.23 if crown else (0.23 if floor >= 5 else 0.13),
                        pointed,
                        "frieze" if crown else ("gilt" if floor >= 5 else "sandstone"),
                        lod,
                    )
                elif lod < 2:
                    face.ledge(
                        left - 0.13,
                        right + 0.13,
                        y0 + 0.24,
                        0.40 + depth,
                        0.10,
                        True,
                        "sandstone",
                        lod,
                    )
                if floor == 7 and (pointed or lod < 2):
                    face.ledge(
                        x0 - 0.035,
                        x1 + 0.035,
                        y1 + 0.18,
                        1.12 if pointed else 0.57,
                        0.17,
                        pointed,
                        "gilt",
                        2,
                    )
        if floor >= 5:
            k.poly([v3(x, y0, z) for x, z in (poly * (scale + 0.027))], "roof", UP)
    k.poly([v3(x, height - 0.32, z) for x, z in (poly * 0.945)], "roof", UP)
    # Low parapet and an offset service core visible from above.
    for i, p in enumerate(poly * 0.945):
        w = Wall(k, p, (poly * 0.945)[(i + 1) % len(poly)])
        w.bar(0, w.width, height - 0.32, height, -0.085, 0.085, "coping")
    k.box(v3(0, height + 0.5, -1), (3.8, 1.55, 3.0), "party")
    k.box(v3(0, height + 1.29, -1), (4.0, 0.13, 3.2), "roof")
    return k


def finish_glb(path):
    raw = path.read_bytes()
    js_length = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20 : 20 + js_length])
    binary = raw[20 + js_length :]
    doc["images"] = [{"uri": STEM + "_atlas.jpg"}]
    doc["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}]
    doc["textures"] = [{"source": 0, "sampler": 0}]
    for mat in doc["materials"]:
        metal, rough = {
            "Ferronnerie": (0.47, 0.38),
            "Vitrines": (0.16, 0.24),
            "Mosaique": (0.04, 0.57),
        }[mat["name"]]
        mat["pbrMetallicRoughness"] = {
            "baseColorTexture": {"index": 0},
            "metallicFactor": metal,
            "roughnessFactor": rough,
        }
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    path.write_bytes(
        struct.pack("<III", 0x46546C67, 2, 20 + len(js) + len(binary))
        + struct.pack("<II", len(js), 0x4E4F534A)
        + js
        + binary
    )


def main():
    source = json.loads((ROOT / "data/station_models/angers_landmarks.source.json").read_text())
    model = next(m for m in source["stations"]["Foch-Maison Bleue"] if m["kind"] == "maison_bleue")
    footprint = np.array(model["footprint"])
    origin = np.mean(footprint, axis=0)
    # The stop renderer projects into the network frame, whose latitude sets the X scale.
    city_origin = json.loads((ROOT / "data/free/angers.json").read_text())["origin"]
    delta = np.radians(footprint - origin) * 6371008.8
    poly = np.column_stack((delta[:, 1] * math.cos(math.radians(city_origin[0])), -delta[:, 0]))
    OUT.mkdir(exist_ok=True, parents=True)
    atlas(OUT / (STEM + "_atlas.jpg"))
    for lod in range(3):
        shape = building(poly, model["height_m"], lod)
        path = OUT / (STEM + f"_lod{lod}.glb")
        triangles = shape.export(path, 0)
        finish_glb(path)
        print(path.name, triangles, "triangles", path.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
