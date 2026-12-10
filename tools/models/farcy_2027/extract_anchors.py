"""Extract pivots/interaction bounds from the editable Farcy Blender masters.
blender -b -P extract_anchors.py -- /path/to/masters /tmp/anchors.json
"""
import bpy
import json
import re
import sys
from pathlib import Path

source, output = map(Path, sys.argv[sys.argv.index("--") + 1:])
actions = ["doors", "horn", "pantograph", "reverser", "sand", "headlights", "wiper", "mirrors", "autopilot"]
result = {}
for code in ("302", "305", "405"):
    bpy.ops.wm.open_mainfile(filepath=str(source / f"Citadis_{code}_Irigo_V3.blend"))
    vehicle = next(c for c in bpy.data.collections if c.name.startswith(f"Citadis {code}"))
    graph = bpy.context.evaluated_depsgraph_get()
    rows, seats, buttons = [], [], []
    for obj in sorted(vehicle.all_objects, key=lambda o: o.name):
        name = obj.name.lower()
        if obj.type not in ("CURVE", "MESH"):
            continue
        if re.search("essuie.glace|balai|lame souple", name):
            kind = "wiper"
        elif re.search("manipulateur|manette d.arrêt d.urgence|bouton rouge|levier d.urgence", name) and not re.search("boîtier|cabochon", name):
            kind = "ctl_emergency" if "urgence" in name else "ctl_notch"
        elif re.search("commande poussoir de pupitre|touche cabine affleurante|bouton éclairé du pupitre", name):
            kind = "button"
        elif "assise" in name and not re.search("conducteur|embase|support|fixation|dossier|sangle", name):
            kind = "seat"
        else:
            continue
        ev = obj.evaluated_get(graph)
        mesh = ev.to_mesh()
        if mesh is None:
            continue
        points = [ev.matrix_world @ v.co for v in mesh.vertices]
        ev.to_mesh_clear()
        if not points:
            continue
        # Blender +X is the A cab. Godot +X is the driver's right and -Z forward.
        points = [(-p.y, p.z, -p.x) for p in points]
        low = [round(min(p[i] for p in points), 4) for i in range(3)]
        high = [round(max(p[i] for p in points), 4) for i in range(3)]
        center = [round((a+b)/2, 4) for a,b in zip(low, high)]
        if kind == "seat":
            if 0.3 < high[1] < 1.15 and high[0]-low[0] > .24:
                seats.append([center[0], round(high[1]+.65, 3), center[2]])
            continue
        if kind != "wiper" and center[2] > 0:
            continue
        if kind == "wiper":
            kind = "wiper_A_0" if center[2] < 0 else "wiper_B_0"
        materials = [s.material.name for s in obj.material_slots if s.material]
        row = dict(kind=kind, low=low, high=high, center=center, materials=materials, name=obj.name)
        if kind == "button":
            buttons.append(row)
        else:
            rows.append(row)
    for action, row in zip(actions, buttons):
        row["kind"] = "ctl_" + action
        rows.append(row)
    result[code] = {"parts":rows, "seats":seats}

output.write_text(json.dumps(result, ensure_ascii=False))
