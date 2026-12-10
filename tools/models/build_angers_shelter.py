"""Rebuild the modular Irigo shelter. Run with blender -b -P tools/models/build_angers_shelter.py."""
from pathlib import Path
import math
import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parents[2] / "data/station_models/angers_2027"
# x = along the platform; y = forward (toward the rails); z = vertical.
LENGTH = 8.3
WIDTH = 2.7
HEIGHT = 2.65


def material(name, tint, metal=0, rough=.55, alpha=1):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    rgb = tuple(((int(tint[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4))
    p.inputs["Base Color"].default_value = (*rgb,alpha)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    p.inputs["Alpha"].default_value = alpha
    return m


def build(near):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    steel = material("Montants laqués", "455259", .56, .34)
    alloy = material("Aluminium brossé", "a7acaa", .71, .31)
    oak = material("Bois huilé", "976e4d", .01, .54)
    glass = material("Verre feuilleté", "93b8b9", .1, .17, .24)
    paper = material("Sérigraphie", "e2ded1", .04, .56)
    light = material("Diffuseur de quai", "fff0cf", .03, .37)
    shader = light.node_tree.nodes.get("Principled BSDF")
    shader.inputs['Emission Color'].default_value = (.91,.79,.55,1)
    shader.inputs['Emission Strength'].default_value = .85
    parts=[]
    def box(location, dims, mat, radius=0, angle=0):
        bpy.ops.mesh.primitive_cube_add(size=1,location=location)
        o=bpy.context.object
        for v in o.data.vertices:
            for i in range(3): v.co[i]*=dims[i]
        o.rotation_euler.x=angle
        if radius and near:
            mod=o.modifiers.new("Rayon du profil","BEVEL")
            mod.width=radius
            mod.segments=2
            bpy.ops.object.modifier_apply(modifier=mod.name)
            mod=o.modifiers.new("Normales pondérées","WEIGHTED_NORMAL")
            bpy.ops.object.modifier_apply(modifier=mod.name)
        o.data.materials.append(mat)
        parts.append(o)
        return o

    box((0,0,HEIGHT-.07),(LENGTH,WIDTH,.14),steel,.026)
    if near:
        box((0,0,HEIGHT+.016),(LENGTH-.15,WIDTH-.15,.032),alloy,.013)
        for y in (-WIDTH*.42,0,WIDTH*.42):
            box((0,y,HEIGHT-.158),(LENGTH-.18,.032,.036),alloy,.006)
        box((0,WIDTH*.32,HEIGHT-.16),(LENGTH-.8,.052,.025),light,.006)
    y_back=-WIDTH*.36
    uprights=[-3.82,-1.34,1.14,3.82]
    for x in uprights:
        box((x,y_back,1.25),(.077,.085,2.50),steel,.009)
        if near:
            box((x,y_back,.048),(.16,.18,.096),alloy,.012)
            box((x,-.21,2.41),(.052,1.58,.075),alloy,.008,.102)
    for i,(l,r) in enumerate(zip(uprights,uprights[1:])):
        center=(l+r)/2
        span=r-l-.085
        if i==0:
            box((center,y_back,1.37),(span,.105,2.2),steel,.018)
            box((center,y_back+.059,1.57),(1.60,.013,.93),paper)
        else:
            box((center,y_back,1.34),(span,.014,2.23),glass)
            if near:
                for h in (1.24,1.43):
                    for band in range(8):
                        box((l+(band+.5)*(r-l)/8,y_back+.01,h),(.18,.005,.021),paper)
    for x in (-3.82,3.82):
        box((x,.01,1.30),(.067,.067,2.6),steel,.009)
        box((x,(.01+y_back)/2,1.35),(.014,.93,2.23),glass)
    for x in (-.43,2.19):
        box((x,-.49,.241),(.085,.35,.482),steel,.014)
    if near:
        for i in range(5): box((.88,-.73+.095*i,.505),(3.4,.079,.065),oak,.009)
        for i in range(3): box((.88,-.77-i*.012,.70+i*.09),(3.4,.048,.067),oak,.009)
        for x in (-.74,.94,2.51):
            box((x,-.51,.63),(.039,.42,.045),alloy,.01)
    else:
        box((.88,-.54,.50),(3.4,.46,.075),oak)
        box((.88,-.79,.78),(3.4,.048,.27),oak)
    meshes=[]
    for name,group in [('Structure',[o for o in parts if o.data.materials[0]!=glass]),
                       ('Vitrage',[o for o in parts if o.data.materials[0]==glass])]:
        bpy.ops.object.select_all(action='DESELECT')
        for o in group:o.select_set(True)
        bpy.context.view_layer.objects.active=group[0]
        bpy.ops.object.join()
        o=bpy.context.object
        bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
        o.name=name
        meshes.append(o)
    bpy.ops.export_scene.gltf(filepath=str(OUT/('angers_abri_lod%d.glb' % (0 if near else 1))),
                              export_format='GLB',export_yup=True,export_animations=False)


if __name__ == '__main__':
    OUT.mkdir(exist_ok=True,parents=True)
    build(True)
    build(False)
