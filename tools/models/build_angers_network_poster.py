"""Draw the printed platform diagram from the three operational line files."""
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
FONTS = ROOT / "data/ui/fonts"
TEXTURES = ROOT / "assets/textures/angers_2027"


def font(size, bold=False):
    style = "Bold" if bold else "Regular"
    return ImageFont.truetype(str(FONTS / f"AtkinsonHyperlegible-{style}.ttf"), size)


def build():
    image = Image.new("RGB", (1200, 700), "#f2f0e9")
    draw = ImageDraw.Draw(image)
    ink = "#263b44"
    draw.rectangle((0, 0, 1200, 90), fill=ink)
    draw.text((34, 20), "Tramway d’Angers", font=font(43, True), fill="white")
    draw.text((1170, 46), "Lignes et stations", anchor="rm", font=font(26), fill="#e1e6e2")
    for idx, code in enumerate("ABC"):
        data = json.loads((ROOT / f"data/networks/angers_{code.lower()}.json").read_text())
        names = list(dict.fromkeys(station["name"] for station in data["stations"]))
        x = idx * 391 + 34
        color = data["color"]
        draw.rounded_rectangle((x, 111, x + 47, 150), radius=9, fill=color)
        draw.text((x + 24, 130), code, anchor="mm", font=font(27, True), fill="white")
        draw.text((x + 59, 120), f"Ligne {code}", fill=ink, font=font(22, True))
        ypos = [178 + (650 - 178) * i / (len(names) - 1) for i in range(len(names))]
        draw.line((x + 15, ypos[0], x + 15, ypos[-1]), fill=color, width=6)
        for i, (name, y) in enumerate(zip(names, ypos)):
            draw.ellipse((x + 10, y - 5, x + 20, y + 5), fill="white", outline=color, width=2)
            draw.text((x + 33, y), name, anchor="lm", fill=ink, font=font(16, i in [0, len(names)-1]))
    TEXTURES.mkdir(parents=True, exist_ok=True)
    image.save(TEXTURES / "plan_reseau.webp", quality=94, method=6)


if __name__ == "__main__":
    build()
