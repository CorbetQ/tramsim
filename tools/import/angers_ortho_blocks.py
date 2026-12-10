"""Fetch the offline north-up IGN colour mosaic in blocks of 4 × 4 city tiles."""
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
import json
import math
from pathlib import Path
import tempfile
import time
from urllib.parse import urlencode
from urllib.request import urlopen
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT / "assets/textures/angers_2027/ortho"
LAT, LON = json.loads((ROOT / "data/scenes/angers.json").read_text())["origin"]
METRES = math.pi * 6371008.8 / 180
SIDE = 1600
# Two metres of imagery outside every edge allow anisotropic filtering across seams.
PAD = 2
PIXELS = 3208


def fetch(block):
    x, z = block
    target = DEST / f"ortho_{x}_{z}.jpg"
    if target.exists():
        return
    west, north = SIDE*x-PAD, SIDE*z-PAD
    east, south = west+SIDE+2*PAD, north+SIDE+2*PAD
    lon_scale = METRES*math.cos(math.radians(LAT))
    bbox = (LAT-south/METRES, LON+west/lon_scale, LAT-north/METRES, LON+east/lon_scale)
    params = dict(SERVICE="WMS", VERSION="1.3.0", REQUEST="GetMap", LAYERS="ORTHOIMAGERY.ORTHOPHOTOS",
                  STYLES="", CRS="EPSG:4326", BBOX=",".join(map(str,bbox)), WIDTH=PIXELS, HEIGHT=PIXELS, FORMAT="image/jpeg")
    url = "https://data.geopf.fr/wms-r/wms?" + urlencode(params)
    for attempt in range(4):
        try:
            with urlopen(url, timeout=100) as response:
                data = response.read()
            with Image.open(BytesIO(data)) as image:
                if image.format != "JPEG" or image.size != (PIXELS, PIXELS):
                    raise ValueError(f"Unexpected tile {target}")
                image.verify()
            with tempfile.NamedTemporaryFile(dir=DEST, delete=False) as tmp:
                tmp.write(data)
            Path(tmp.name).replace(target)
            print(target.name, len(data), flush=True)
            return
        except OSError:
            if attempt == 3:
                raise
            time.sleep(2**attempt)


if __name__ == "__main__":
    DEST.mkdir(parents=True, exist_ok=True)
    keys = [map(int,p.stem.split("_")) for p in (ROOT / "data/angers_map_3d/city").glob("*.scn")]
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(fetch, sorted({(x//4,z//4) for x,z in keys})))
