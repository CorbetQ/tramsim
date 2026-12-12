"""Store the source rectangles of road markings facing the tramway in compact metric form."""
import json
import math
import struct
from collections import defaultdict

import brotli
import numpy as np
from PIL import Image

from angers_corridor_surfaces import OUTPUT, ROOT, TILE, marking_groups

# One 24 m cell can overlap several junction approaches. Make overflow an
# authoring error so future data changes cannot silently hide markings.
RECORDS = 12


def main():
    lookup = np.asarray(Image.open(OUTPUT / "raccords_index.png"))
    config = json.loads((OUTPUT / "raccords_voirie.json").read_text())
    first = np.array(config["first_cell"])
    cell_m = config["cell_m"]
    slots = defaultdict(set)
    data = (ROOT / "data/scenes/angers_ground.bin").read_bytes()
    stride = 8 if data.startswith(b"TGR2") else 6
    for i in range(struct.unpack_from("<I", data, 12)[0]):
        x, z, offset, size, _, _ = struct.unpack_from("<iiIIIf", data, 40 + i * 24)
        raw = brotli.decompress(data[offset:offset+size])
        vertices, faces = struct.unpack_from("<II", raw, 4)
        records_at = 12 + vertices*stride + faces*7
        for kind, centre, angle, width, length in marking_groups(raw, records_at, np.array([x, z])*TILE):
            theta = angle * math.tau / 65535
            normal = np.abs([math.sin(theta), math.cos(theta)])
            along = normal[::-1]
            margin = normal*width*.05 + along*length*.05 + .8
            start = np.floor((centre-margin)/cell_m).astype(int)
            end = np.floor((centre+margin)/cell_m).astype(int)
            for cz in range(start[1], end[1]+1):
                for cx in range(start[0], end[0]+1):
                    col, row = np.array([cx,cz])-first
                    if not (0 <= col < lookup.shape[1] and 0 <= row < lookup.shape[0]):
                        continue
                    u,v,active = map(int, lookup[row,col,:3])
                    if not active:
                        continue
                    local = np.rint((centre-np.array([cx,cz])*cell_m+64)*100).astype(int)
                    if local.min() < 0 or local.max() > 32767:
                        raise ValueError(f"Marking outside local encoding range: {centre}")
                    slots[u,v].add((local[0],local[1],int(kind != 0),angle,width,length))
    if max(map(len,slots.values())) > RECORDS:
        raise ValueError(f"Marking table needs {max(map(len,slots.values()))} records")
    # Match the complete index, including whichever cells have no markings.
    image = np.zeros((int(lookup[:,:,1].max())+1,(int(lookup[:,:,0].max())+1)*RECORDS*2,4),np.uint8)
    for (u,v), group in slots.items():
        for i,(x,z,stop,angle,width,length) in enumerate(sorted(group)):
            col = (u*RECORDS+i)*2
            image[v,col] = (x//256+stop*128,x%256,z//256,z%256)
            image[v,col+1] = (angle//256,angle%256,width,length)
    Image.fromarray(image,"RGBA").save(OUTPUT/"traversee_axes.png",compress_level=9)
    print(f"{len(slots)} indexed cells, at most {max(map(len,slots.values()))} source groups per cell")


if __name__ == "__main__":
    main()
