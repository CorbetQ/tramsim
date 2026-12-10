"""Pair real-time PNGs with the original Blender exposures, preserving their aspect ratios."""
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
CAMERAS = ROOT / "tests/audit/angers_farcy_cameras.json"
FACE = ROOT / "data/ui/fonts/AtkinsonHyperlegible-Bold.ttf"
LABELS = {
    "jour": "À quai, de jour", "nuit": "À quai, de nuit", "salon": "Salon voyageurs",
    "pmr": "Espace fauteuil roulant", "cab": "Poste de conduite",
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("references", type=Path)
    parser.add_argument("captures", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    records = json.loads(CAMERAS.read_text())
    for model in ["302", "305", "405"]:
        shots = [key for key in records if key.startswith(model)]
        metrics = {entry["id"]: entry for entry in json.loads((args.captures / f"{model}.json").read_text())}
        if set(shots) != metrics.keys():
            raise ValueError(f"{model}: expected measured poses {shots}")
        row = 406
        board = Image.new("RGB", (1096, 105 + len(shots) * row), "#222b31")
        draw = ImageDraw.Draw(board)
        title = f"Citadis {model} à Farcy" + (" · étude fictive" if model == "405" else "")
        draw.text((24, 15), title, font=ImageFont.truetype(str(FACE), 32), fill="white")
        for col, header in enumerate(["Référence Blender Cycles", "TramSim Angers 2027 · Godot"]):
            draw.text((24 + col * 540, 63), header, font=ImageFont.truetype(str(FACE), 20), fill="#c6d6d9")
        for i, shot in enumerate(shots):
            y = 105 + i * row
            draw.text((24, y), LABELS[shot.split("_")[1]], font=ImageFont.truetype(str(FACE), 18), fill="white")
            for j, source in enumerate([args.references, args.captures]):
                path = source / f"{shot}.png"
                with Image.open(path) as im:
                    if list(im.size) != records[shot]["size"] or list(im.size) != metrics[shot]["size"]:
                        raise ValueError(f"Incorrect raster dimensions: {path} {im.size}")
                    im = im.convert("RGB")
                    im.thumbnail((525, row-39), Image.Resampling.LANCZOS)
                    board.paste(im, (22 + j*540 + (525-im.width)//2, y + 31))
                key = "cycles_sha256" if j == 0 else "godot_sha256"
                records[shot][key] = hashlib.sha256(path.read_bytes()).hexdigest()
        board.save(args.output / f"comparaison-{model}.webp", quality=91, method=6)
    (args.output / "comparaisons.json").write_text(json.dumps(records, indent=2) + "\n")


if __name__ == "__main__":
    main()
