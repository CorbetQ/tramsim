"""Generate the château's original mineral materials and hand-traced courtyard layout.

Run independently of the GLB builder. The plan coordinates are registered on the
same IGN orthophoto as angers_fortress. No photograph is sampled or redistributed.
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter

OUT = Path(__file__).resolve().parents[2] / "assets/models/angers/textures"
rng = np.random.default_rng(1408)
SIZE = 768


def noise(shape, sigma):
    grain = gaussian_filter(rng.normal(size=shape), sigma, mode="wrap")
    return grain / max(grain.std(), 1e-4)


def tinted(rgb, variation):
    return Image.fromarray(np.uint8(np.clip(rgb + variation[...,None], 0, 255)))


def wall(slate):
    # Tile the last stone across the horizontal seam and the first course across the vertical seam.
    texture = Image.new("RGB",(SIZE,SIZE), (123,119,108) if slate else (152,142,123))
    draw = ImageDraw.Draw(texture)
    rows = 30 if slate else 12
    height = SIZE / rows
    base = np.array([103,103,92] if slate else [179,170,148])
    for row in range(rows):
        offset = int(rng.integers(10,48))
        widths = rng.uniform(.65,1.4, int(rng.integers(8,15)) if slate else int(rng.integers(5,9)))
        widths *= SIZE / np.sum(widths)
        x = -offset
        y = row*height
        for width in widths:
            bevel = rng.uniform(2,7) if slate else rng.uniform(.8,2.1)
            margin = rng.uniform(.8,1.8)
            corners = np.array([(x+margin+bevel,y+margin),(x+.48*width,y+margin+rng.uniform(-2,2)),
                (x+width-margin-bevel,y+margin),(x+width-margin,y+bevel),
                (x+width-margin-1,y+height-margin-bevel),(x+width-margin-bevel*2,y+height-margin),
                (x+.28*width,y+height-margin+rng.uniform(-1.8,1.8)),(x+margin+bevel,y+height-margin),
                (x+margin,y+height-bevel-1),(x+margin,y+bevel+2)])
            shift = rng.normal(0,14 if slate else 6)
            shade = tuple(np.uint8(np.clip(base + shift + rng.uniform(-3,3,3),0,255)))
            for wrap in (0,SIZE):
                draw.polygon([tuple(pt) for pt in corners+[wrap,0]], fill=shade)
            x += width
    shape=(SIZE,SIZE)
    grain=(noise(shape,.7)*3 + noise(shape,(1.6,8))*3.8 + noise(shape,15)*3 +
           noise(shape,68)*(6 if slate else 9))
    return tinted(np.asarray(texture),grain)


def court_plan():
    shape=(1080,1200)
    plan=Image.new("RGB",(1200,1080),(180,158,121))
    pen=ImageDraw.Draw(plan)
    def bed(points,color,edging,width):
        pen.polygon(points,fill=color)
        pen.line(points+points[:1],fill=edging,width=width,joint="curve")
    # Sunny gravel around the chapel and the rectangular northern lawn.
    bed([(430,420),(627,201),(752,262),(800,376),(619,518)],(181,153,112),(185,161,124),5)
    bed([(602,250),(640,222),(691,279),(654,313)],(92,105,66),(169,156,111),5)
    pen.line([(611,262),(656,233)],fill=(175,155,113),width=5)
    pen.line([(634,288),(677,261)],fill=(175,155,113),width=5)
    # Salvaged pale stone and gravel in the archaeological court of the great hall.
    patio=[(358,419),(507,267),(589,381),(555,487),(508,520)]
    bed(patio,(188,182,163),(139,136,122),5)
    for line in [[(391,393),(510,511)],[(418,369),(523,471)],[(478,309),(577,398)]]:
        pen.line(line,fill=(164,158,143),width=3)
    # Four gravel walks border the southwest parterres and connect to the galleries.
    bed([(291,509),(428,397),(530,512),(439,599),(370,578)],(158,148,119),(182,169,137),7)
    bed([(342,511),(406,464),(487,540),(436,584)],(125,132,88),(180,164,119),4)
    for line in [[(309,523),(443,418)],[(321,547),(463,443)],[(374,572),(492,473)]]:
        pen.line(line,fill=(176,160,119),width=5)
    # Gravel strips beneath the clipped lime allée, gardens and the shaded south court.
    pen.line([(569,522),(787,356)],fill=(153,144,106),width=8)
    pen.line([(548,590),(803,371)],fill=(157,147,116),width=11)
    bed([(439,609),(521,534),(628,640),(562,692)],(113,121,73),(152,147,98),5)
    bed([(918,619),(1021,566),(1062,610),(1008,675),(948,687)],(102,110,66),(158,145,105),6)
    result = np.asarray(plan.filter(ImageFilter.GaussianBlur(1.0))).copy()
    drift = noise(shape,32)*4.7 + noise(shape,7)*2.1 + noise(shape,1.4)*1.5
    return tinted(result,drift)


def main():
    for name,tex in [('schiste',wall(True)),('tuffeau',wall(False)),('plan',court_plan())]:
        tex.save(OUT/f'chateau_{name}.webp',quality=90,method=6)
    shape=(SIZE,SIZE)
    aggregate = (noise(shape,.65)*12 + noise(shape,1.8)*10 + noise(shape,7)*4 +
                 noise(shape,42)*8 + np.maximum(0,noise(shape,1)-1.5)*20)
    tinted(np.array([153,145,126]),aggregate).save(OUT/'chateau_graviers.webp',quality=88,method=6)


if __name__ == '__main__':
    main()
