"""Render the Warden from the front, as the brief's checks ask: straight on (orthographic) and at an
angle from eye level, with a low sun from the side, the legs included; and from the two angles of
the reference photos (ref-above, ref-front).

The game draws the legs itself (prototypes/warden.lua, sprites from make_legs.py), so the torso model
has none. This script adds simple stand-in legs built from the same numbers the mod uses, so the
whole silhouette can be checked against the brief: total height about W, feet about 1.55 W apart,
knees level with the shell's bottom edge, daylight under the belly.

    blender -b build/arc-warden.blend -P front_views.py -- OUT_DIR
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

W = 2.4
GAP = 0.72                                 # ground to the bottom of the belly (0.3 W); model z = 0 there
KNEE_Z = 1.10                              # knee above the ground (0.46 W): the mod's knee_height / 0.707
KNEE_AT = 0.72                             # the knee's share of the way out from hip to foot (knee_distance_factor)
HIPS = [(0.72, 0.6), (0.72, -0.6), (-0.72, 0.6), (-0.72, -0.6)]
FEET = [(1.86, 1.56), (1.86, -1.56), (-1.86, 1.56), (-1.86, -1.56)]   # the mod's ground_position, y north
HIP_Z = 0.14

out = Path(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else ".").resolve()
out.mkdir(parents=True, exist_ok=True)
scene = bpy.context.scene


def material(name, rgb, metal=0.0, rough=0.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rough
    return m


def srgb(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


BRONZE = material("leg_bronze", srgb("#4a4238"), 0.9, 0.4)
BALL = material("leg_ball", srgb("#23201d"), 0.9, 0.3)


def along(name, a, b, size, mat, cone=False):
    """A box (or a cone to a point) from a to b; size = (width, height) at a."""
    a, b = Vector(a), Vector(b)
    d = b - a
    if cone:
        bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=size[0] / 2, radius2=0.01, depth=d.length)
    else:
        bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.object
    o.name = name
    if not cone:
        o.scale = (size[0], size[1], d.length)
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = d.to_track_quat("Z", "Y")
    o.location = (a + b) / 2
    o.data.materials.append(mat)
    return o


for i, ((hx, hy), (fx, fy)) in enumerate(zip(HIPS, FEET)):
    hip = Vector((hx, hy, HIP_Z))
    foot = Vector((fx, fy, -GAP))
    knee = hip.lerp(foot, KNEE_AT)
    knee.z = KNEE_Z - GAP
    along(f"thigh{i}", hip, knee, (0.24, 0.28), BRONZE)
    along(f"shin{i}", knee, foot, (0.24, 0.24), BRONZE, cone=True)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.2, location=knee)   # the black ball joint
    bpy.ops.object.shade_smooth()
    bpy.context.object.data.materials.append(BALL)

# ground: a thin strip under the feet, so the gap under the belly reads against the sky
bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 0, -GAP))
g = bpy.context.object
g.scale = (12, 12, 1)
g.data.materials.append(material("ground", srgb("#b59c77"), 0.0, 0.9))

# light: a low sun from the left (west), and a pale sky
for o in list(scene.objects):
    if o.type == "LIGHT":
        o.hide_render = True
sun = bpy.data.lights.new("low_sun", "SUN")
sun.energy = 4.0
sun.angle = math.radians(2)
so = bpy.data.objects.new("low_sun", sun)
scene.collection.objects.link(so)
so.rotation_euler = (math.radians(75), 0, math.radians(-60))      # 15 degrees up, from the west-south-west
world = scene.world or bpy.data.worlds.new("world")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (*srgb("#c9d4dc"), 1)
bg.inputs["Strength"].default_value = 0.6

for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "CYCLES"):
    try:
        scene.render.engine = engine
        break
    except TypeError:
        continue
if scene.render.engine == "CYCLES":
    scene.cycles.samples = 24
scene.render.resolution_x, scene.render.resolution_y = 1000, 720
scene.render.resolution_percentage = 100
scene.render.film_transparent = False
scene.view_settings.view_transform = "Standard"
if scene.view_settings.look != "None":
    scene.view_settings.look = "None"


def shoot(name, location, target, ortho=None, lens=50):
    cam = bpy.data.cameras.new(name)
    if ortho:
        cam.type = "ORTHO"
        cam.ortho_scale = ortho
    else:
        cam.lens = lens
    co = bpy.data.objects.new(name, cam)
    scene.collection.objects.link(co)
    co.location = location
    co.rotation_mode = "QUATERNION"
    co.rotation_quaternion = (Vector(target) - Vector(location)).to_track_quat("-Z", "Y")
    scene.camera = co
    scene.render.filepath = str(out / f"{name}.png")
    bpy.ops.render.render(write_still=True)
    print("wrote", scene.render.filepath)


eye = 1.0 - GAP                                                   # 1 m above the ground
shoot("front", (0, 12, eye), (0, 0, eye), ortho=5.2)
shoot("front-angle", (5.2, 7.4, eye), (0, 0, 0.35), lens=45)
# the two reference photos: from the front and well above, and from the front just over the top
shoot("ref-above", (0.0, 5.6, 4.4), (0, 0, 0.9), lens=50)
shoot("ref-front", (0.45, 6.6, 1.95), (0, 0, 0.55), lens=50)
