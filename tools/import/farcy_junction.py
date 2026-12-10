"""Bake the surveyed Farcy intersection into its existing elevation triangles.

Digitising grid: 900 × 600, north up, 180 × 120 m, centered at Farcy.
Reference: IGN Géoplateforme ORTHOIMAGERY.ORTHOPHOTOS, Licence Ouverte 2.0;
same map frame as angers_ortho_blocks.py. Coordinates below are image pixels.
Run this when updating the paint or the source TIN, before baking the city tile.
"""
import json
import struct
import sys
from pathlib import Path

import brotli
import numpy as np
from shapely import LineString, Polygon, box, constrained_delaunay_triangles, get_parts, union_all
from shapely.ops import substring
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/qa"))
from audit_ground import decode

SCENES = ROOT / "data/scenes"
TILE = (-5, -9)
CENTER = np.array([-1756.430542, -3273.471924])
HALF = np.array([450., 300.])
TILE_ORIGIN = np.array(TILE) * 400
ASPHALT, PAINT = 1, 11

CROSSINGS = [((426,407),(401,458),3.7), ((449,521),(479,535),3.6),
             ((642,513),(633,553),3.4), ((703,471),(756,479),3.1)]


def local(pixels):
    return CENTER - TILE_ORIGIN + (np.array(pixels)-HALF)*.2


def shape(points):
    return Polygon(local(points))


def line(points):
    return LineString(local(points))


def dashes(path, length, gap, width):
    starts = np.arange(0., path.length, length + gap)
    return [substring(path, s, min(s+length, path.length)).buffer(width/2, cap_style="flat")
            for s in starts if path.length-s > .05]


def stripes(a, b, length):
    path = line([a,b])
    across = (np.array(b)-a) / np.linalg.norm(np.array(b)-a)
    half = np.array([-across[1],across[0]])*length/2
    count = round(path.length)
    result = []
    for i in range(count):
        c = np.array(path.interpolate((i+.5)/count, normalized=True).coords[0])
        result.append(LineString([c-half,c+half]).buffer(.25,cap_style="flat"))
    return result


def survey():
    # Kerb returns at the southern access and the road junction east of the tracks.
    main = shape([(351,367),(430,406),(581,478),(622,494),(646,501),(661,498),
                  (676,485),(686,465),(697,384),(759,390),(749,479),(745,535),
                  (750,565),(775,596),(716,596),(682,579),(640,559),(609,552),
                  (562,539),(502,516),(486,516),(476,522),(465,539),(435,526),
                  (443,501),(442,486),(430,476),(374,449),(326,425)])
    # Keep grass/paving and the paved tram platform on both sides of the actual junction.
    mask = main
    paint = []
    for a,b,length in CROSSINGS:
        paint.extend(stripes(a,b,length))
    for points in [[(351,387),(419,418),(510,461),(578,493)],
                   [(341,405),(416,440),(496,477),(568,512)],
                   [(704,391),(700,430),(695,458)],
                   [(754,421),(751,449),(749,461)]]:
        paint.extend(dashes(line(points),2.6,2.1,.13))
    # Lane separation and stop lines, traced from the same nadir image.
    for points,width in [([(376,418),(433,444),(515,482),(587,516)],.13),
                         ([(386,452),(395,434)],.27), ([(490,520),(479,541)],.24),
                         ([(700,437),(696,460)],.14)]:
        paint.append(line(points).buffer(width/2,cap_style="flat"))
    return mask, union_all(paint).intersection(mask)


def crossing_finish(road, paint):
    # A track slab lies above the terrain. Use the same survey on both surfaces.
    origin = local([320, 350])
    image = Image.new("RGB", (1920, 1024))
    draw = ImageDraw.Draw(image)
    for region, color in [(road, (255,0,0)), (paint, (255,255,0))]:
        for poly in get_parts(region):
            if poly.geom_type == "Polygon":
                points = (np.array(poly.exterior.coords) - origin) / .05
                draw.polygon([tuple(p) for p in points], fill=color)
    image.save(ROOT / "assets/textures/angers_2027/farcy_traversee.png")


def build():
    road, paint = survey()
    crossing_finish(road, paint)
    data = (SCENES/'angers_ground.bin').read_bytes()
    for i in range(struct.unpack_from('<I',data,12)[0]):
        x,z,off,size,_,_ = struct.unpack_from('<iiIIIf',data,40+i*24)
        if (x,z)==TILE: break
    else: raise ValueError('Missing Farcy terrain tile')
    raw=brotli.decompress(data[off:off+size])
    verts,faces=decode(raw,True)
    material=np.frombuffer(raw,np.uint8,len(faces),12+len(verts)*8+len(faces)*6)&31
    records={}
    for i,indices in enumerate(faces):
        v=verts[indices];xz=v[:,[0,2]]
        face=Polygon(xz)
        inside=face.intersection(road)
        if inside.area<1e-7: continue
        # The tramway's embedded crossing surface is its own material.
        surface=int(material[i]); kind=surface if surface in (8,9,10,16) else ASPHALT
        markings=inside.intersection(paint)
        pieces=[(-1,face.difference(road)),(kind,inside.difference(markings)),(PAINT,markings)]
        basis=np.linalg.inv(np.stack((xz[1]-xz[0],xz[2]-xz[0])))
        parts=[]
        total=0.
        for code,region in pieces:
            for poly in get_parts(region):
                if poly.geom_type!='Polygon': continue
                for tri in get_parts(constrained_delaunay_triangles(poly)):
                    total+=tri.area
                    if tri.area<1e-8:continue
                    weights=(np.array(tri.exterior.coords[:3])-xz[0])@basis
                    parts.append([code,*weights.round(8).ravel().tolist()])
        assert abs(total-face.area)<1e-5
        records[str(i)]=[indices.tolist(),parts]
    assert records and paint.area>20
    # Cut old kerbs and procedural lane decals only within the surveyed carriageway.
    triangles=[np.array(t.exterior.coords[:3]).round(5).tolist()
               for t in get_parts(constrained_delaunay_triangles(road))]
    clearances = [np.array(line([a,b]).buffer(length/2 + 2.8, cap_style="square").exterior.coords[:-1]).round(4).tolist()
                  for a,b,length in CROSSINGS]
    result={'cuts':triangles,'faces':records,'no_parking':clearances}
    (SCENES/'angers_farcy_junction.json').write_text(json.dumps(result,separators=(',',':'))+'\n')
    print(f'{len(records)} terrain faces; {road.area:.1f} m² of carriageway; {paint.area:.1f} m² of paint')


if __name__=='__main__':
    build()
