"""Print north-up neighbourhood maps for the street side of Angers tram shelters."""
import json
import math
from PIL import Image, ImageDraw
from build_angers_network_poster import ROOT, TEXTURES, font


def build():
    stations = json.loads((ROOT / "data/station_models/angers.json").read_text())["stations"]
    latitude, longitude = json.loads((ROOT / "data/scenes/angers.json").read_text())["origin"]
    metres = math.pi * 6371008.8 / 180
    points = {row["name"]: ((row["lon"] - longitude) * metres * math.cos(math.radians(latitude)),
                            (latitude - row["lat"]) * metres) for row in stations}
    ortho = Image.open(TEXTURES / "angers_ortho.jpg")
    output = TEXTURES / "quartiers"
    output.mkdir(exist_ok=True)
    for station in stations:
        name = station["name"]
        x, z = points[name]
        # An 800 by 400 metre window shown at one metre per output pixel.
        box = ((5600+x-400)/9200*ortho.width, (8800+z-200)/10000*ortho.height,
               (5600+x+400)/9200*ortho.width, (8800+z+200)/10000*ortho.height)
        chart = Image.new("RGB", (800, 480), "#173139")
        chart.paste(ortho.transform((800,400), Image.Transform.EXTENT, box, Image.Resampling.BICUBIC), (0,50))
        draw = ImageDraw.Draw(chart)
        draw.text((16,8), name, font=font(29,True), fill="white")
        draw.text((784,12),"Plan de quartier",font=font(22),fill="white",anchor="ra")
        for other,(ox,oz) in points.items():
            px,py=400+ox-x,250+oz-z
            if other!=name and 15<px<750 and 80<py<430:
                draw.ellipse((px-4,py-4,px+4,py+4),fill="white",outline="black")
                draw.text((px+6,py),other,font=font(14),fill="white",stroke_width=2,stroke_fill="#173139")
        draw.ellipse((391,241,409,259), fill="#cf302e", outline="white",width=3)
        draw.text((418,240),"Vous êtes ici",font=font(19,True),fill="white",stroke_width=2,stroke_fill="#173139")
        draw.text((14,455),"↑ Nord     •     Orthophotographie IGN",font=font(16),fill="white")
        draw.line((660,464,760,464),fill="white",width=3)
        draw.text((650,454),"100 m",anchor="ra",font=font(16),fill="white")
        chart.save(output / (station["id"]+".webp"),quality=89)


if __name__ == "__main__":
    build()
