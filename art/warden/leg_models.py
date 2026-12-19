"""Model the Warden's leg pieces in Blender and render them with the factorio-art kit's rig.

Run by make_legs.py, which cuts and packs the renders into the mod's leg sheets:

    blender -b --factory-startup -P leg_models.py -- OUT_DIR [SUPERSAMPLE]

A spider leg is drawn as two strips the engine turns along each leg segment (the thigh, hip to knee;
the shin, knee to toe) and a knee sprite it never turns. Each strip piece has FRAMES frames, as
Space Age's stomper legs do: the engine picks the frame for the leg's heading on the ground (hip to
toe, clockwise from north, frame k at k / FRAMES of a turn; found by testing) and turns it so the
picture's top end meets the segment's top joint on screen.

So each frame is the segment modelled in 3D and posed as it stands in a leg with that heading: the
thigh rising a little from the hip (0.51 tiles up, as drawn) to the knee (0.78), the shin dropping
steeply to the toe. It is seen with the game's camera and sun, the view rolled so the segment runs
down the picture. The picture is then stretched along the segment to undo its foreshortening, as the
engine sets the segment's length on screen itself. Front legs show the camera the inside of their
shins, side legs show their sides, and the light falls as it does on the torso. A segment is
modelled as one continuous piece, so its top end, stretchable middle and bottom end, cut from the
same render by make_legs.py, meet without a seam.

The knee is a black ball joint, seen at the game's angle. A ball looks the same from every side,
which suits the knee sprite: the engine never turns it.

Materials, sun, sky and colour settings are the kit's, as the torso uses them: warden.yaml's
palette and weathering on the kit's reflective metals. Lengths are in sprite px (64 px to a tile,
1 tile = 1 m) from each render's top left, x to the right and y down the strip; z is out of the
strip, towards the viewer.

Writes OUT_DIR/thigh-KK.png and shin-KK.png (one a frame), knee.png, all SUPERSAMPLE times the
sprite size, and legs.json: each render's sprite size, frames and the pieces make_legs.py cuts.
"""
import json
import math
import os
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

KIT = Path(os.environ.get("FACTORIO_ART") or Path(__file__).resolve().parents[3] / "factorio-art")
sys.path.insert(0, str(KIT / "blender"))
import factorio_rig as fr                                # noqa: E402
from fakit import geo                                   # noqa: E402

PX = 1 / 64                                    # metres per sprite px
TILT = math.radians(fr.CAM_TILT_DEG)           # the game camera's tilt from straight down
FORWARD = Vector((0.0, math.sin(TILT), -math.cos(TILT)))   # the way the game camera looks
FRAMES = 32                                    # LEG_DIRECTIONS in prototypes/warden.lua

# The resting leg, from prototypes/warden.lua, in game tiles: the knee 72% of the way from hip to toe
# (1.6 tiles apart on the ground), the hip at the torso's height and the knee at knee_height, both
# as drawn (0.707 of the true height). The game's ground is the screen's, so a world (Blender) y is
# sqrt 2 game tiles, as is a world height.
THIGH_RUN, SHIN_RUN = 0.72 * 1.6, 0.28 * 1.6
HIP_HEIGHT, KNEE_HEIGHT = 0.51, 0.78

# warden.yaml's palette and weathering
PAINT = "steel#48433b"                         # bronze-gunmetal armour
FRAME = "steel#23201d"                         # near-black recesses and pivots
METAL = "steel"
CHROME = "bare_steel"
DUST = (0xB5 / 255, 0x9C / 255, 0x77 / 255)
WEATHERING = {"chips": 0.3, "rust_tones": 0.1, "streaks": 0.2, "stains": 0.15, "dust": 0.3}
SAMPLES = 64


# --- meshes ------------------------------------------------------------------------------------

def finish(name, me, mats, parent, bevel, sharp=30.0):
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m if isinstance(m, bpy.types.Material) else geo.resolve_material(m))
    geo.set_smooth(me, sharp)
    obj = bpy.data.objects.new(name, me)
    parent.users_collection[0].objects.link(obj)
    obj.parent = parent
    geo.add_bevel(obj, bevel * PX, 2)
    return obj


def loft(name, sections, mats, parent, w, h, bevel=0.5, band=lambda y: 0):
    """A closed mesh through cross-sections down the strip: sections are (y, [(x, z), ...]) with the
    same number of points, a closed outline; band(y) picks the material of the faces below y."""
    n = len(sections[0][1])
    verts, faces, idx = [], [], []
    for y, prof in sections:
        for x, z in prof:
            verts.append(((x - w / 2) * PX, -(y - h / 2) * PX, z * PX))
    for s in range(len(sections) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((s * n + i, s * n + j, (s + 1) * n + j, (s + 1) * n + i))
            idx.append(band((sections[s][0] + sections[s + 1][0]) / 2))
    last = (len(sections) - 1) * n
    faces += [tuple(range(n)), tuple(range(last, last + n))]
    idx += [band(sections[0][0]), band(sections[-1][0])]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    for p, k in zip(me.polygons, idx):
        p.material_index = k
    return finish(name, me, mats, parent, bevel)


def drum(name, cx, cy, r, z0, z1, mat, parent, w, h, bevel=0.6, verts=64):
    """A cylinder whose axis points out of the strip (z), or up in an upright model."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=r * PX, radius2=r * PX,
                          depth=(z1 - z0) * PX)
    for v in bm.verts:
        v.co += Vector(((cx - w / 2) * PX, -(cy - h / 2) * PX, (z0 + z1) / 2 * PX))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return finish(name, me, [mat], parent, bevel, sharp=40.0)


def pin(name, x0, x1, cy, cz, r, mat, parent, w, h, bevel=0.6, verts=48):
    """A cylinder across the strip (along x), as a hinge pin."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=r * PX, radius2=r * PX,
                          depth=(x1 - x0) * PX)
    for v in bm.verts:
        x, y, z = v.co
        v.co = Vector((z + ((x0 + x1) / 2 - w / 2) * PX, y - (cy - h / 2) * PX, -x + cz * PX))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return finish(name, me, [mat], parent, bevel, sharp=40.0)


def ball(name, r, mat, parent, w, h):
    """A ball at the sprite's centre."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=64, v_segments=32, radius=r * PX)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return finish(name, me, [mat], parent, 0.0, sharp=180.0)


def block(name, x0, x1, y0, y1, z0, z1, mat, parent, w, h, bevel=0.6):
    sec = [(x0, z0), (x0, z1), (x1, z1), (x1, z0)]
    return loft(name, [(y0, sec), (y1, sec)], [mat], parent, w, h, bevel)


def stations(points, extra=(), step=4.0):
    """Every breakpoint of a piecewise-linear profile, the extras, and a station every `step` px."""
    ys = {p[0] for p in points} | set(extra)
    y = points[0][0]
    while y < points[-1][0]:
        ys.add(y)
        y += step
    return sorted(ys)


def interp(points, y):
    for (y0, a), (y1, b) in zip(points, points[1:]):
        if y0 <= y <= y1:
            t = (y - y0) / (y1 - y0) if y1 > y0 else 0.0
            return tuple(p + (q - p) * t for p, q in zip(a, b)) if isinstance(a, tuple) else a + (b - a) * t
    return points[-1][1] if y > points[-1][0] else points[0][1]


def dusted(mat, y_from, y_to, amount, w, h):
    """A copy of a kit material with sand dust collecting down the strip, from none at y_from to
    `amount` at y_to, in blotches."""
    m = mat.copy()
    m.name = mat.name + "_Dust"
    nt = m.node_tree
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL" and n.is_active_output)
    link = out.inputs["Surface"].links[0]
    src = link.from_socket
    nt.links.remove(link)
    N, L = nt.nodes, nt.links
    tc = N.new("ShaderNodeTexCoord")
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Object"], sep.inputs[0])
    ramp = N.new("ShaderNodeMapRange")
    ramp.clamp = True
    ramp.inputs["From Min"].default_value = -(y_from - h / 2) * PX
    ramp.inputs["From Max"].default_value = -(y_to - h / 2) * PX
    ramp.inputs["To Max"].default_value = amount
    L.new(sep.outputs["Y"], ramp.inputs["Value"])
    noise = N.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 9.0
    noise.inputs["Detail"].default_value = 4.0
    L.new(tc.outputs["Object"], noise.inputs["Vector"])
    blot = N.new("ShaderNodeMapRange")
    blot.inputs["From Min"].default_value, blot.inputs["From Max"].default_value = 0.35, 0.65
    blot.inputs["To Min"].default_value, blot.inputs["To Max"].default_value = 0.4, 1.4
    L.new(noise.outputs["Fac"], blot.inputs["Value"])
    fac = N.new("ShaderNodeMath")
    fac.operation = "MULTIPLY"
    fac.use_clamp = True
    L.new(ramp.outputs["Result"], fac.inputs[0])
    L.new(blot.outputs["Result"], fac.inputs[1])
    dust = N.new("ShaderNodeBsdfPrincipled")
    dust.inputs["Base Color"].default_value = (*[c ** 2.2 for c in DUST], 1.0)
    dust.inputs["Roughness"].default_value = 0.95
    mix = N.new("ShaderNodeMixShader")
    L.new(fac.outputs["Value"], mix.inputs["Fac"])
    L.new(src, mix.inputs[1])
    L.new(dust.outputs["BSDF"], mix.inputs[2])
    L.new(mix.outputs["Shader"], out.inputs["Surface"])
    return m


# --- the pieces ----------------------------------------------------------------------------------

def thigh(root):
    """60x136: the hip swivel at y 14, a plain faceted bar, chamfered into the knee clevis, whose
    hinge pin is at y 124."""
    w, h, cx = 60, 136, 30
    # y: (half width, side top z, top face z, chamfer width); the bar ends sloping into the knee
    shape = [(8, (15.0, 0.0, 6.5, 6.5)), (100, (16.0, 0.0, 6.5, 6.5)), (108, (16.0, 0.0, 6.5, 6.5)),
             (117, (11.5, -3.0, 1.5, 4.5))]
    seams = (30.0, 106.0)                      # cross seams on the top face, in the end pieces only
    secs = []
    for y in stations(shape, [s + d for s in seams for d in (-0.8, 0.0, 0.8)]):
        hw, zs, zt, c = interp(shape, y)
        dip = 1.3 if any(abs(y - s) < 0.01 for s in seams) else 0.0
        secs.append((y, [(cx - hw + 3, -8.0), (cx - hw, -5.0), (cx - hw, zs - dip), (cx - hw + c, zt - dip),
                         (cx + hw - c, zt - dip), (cx + hw, zs - dip), (cx + hw, -5.0), (cx + hw - 3, -8.0)]))
    loft("thigh", secs, [PAINT], root, w, h, bevel=0.6)
    drum("hip", cx, 14, 13.5, -5, 10, METAL, root, w, h, bevel=0.8)          # swivel housing
    drum("hip-cap", cx, 14, 8.5, 9, 12.5, FRAME, root, w, h, bevel=0.6)
    drum("hip-bolt", cx, 14, 3, 12, 13.5, CHROME, root, w, h, bevel=0.4)
    pin("knuckle", cx - 11.5, cx + 11.5, 124, -1, 11, METAL, root, w, h, bevel=0.8)   # the shin's hinge boss
    block("cheek-l", cx - 19, cx - 12, 110, 134, -7, 5, FRAME, root, w, h)          # knee clevis
    block("cheek-r", cx + 12, cx + 19, 110, 134, -7, 5, FRAME, root, w, h)
    pin("knee-pin", cx - 21.5, cx + 21.5, 124, -1, 5.5, CHROME, root, w, h, bevel=0.5)
    return w, h, [("upper-top", 0, 36, 56, "top", 14), ("upper-middle", 36, 100, 56, "middle", None),
                  ("upper-bottom", 100, 136, 60, "bottom", 24)]


def shin(root):
    """60x136: the hinge boss at y 14 behind the plate's chamfered top; the broad plate, widest just
    under the knee, with a crease down the middle and an inset panel, tapering to its point at y 133.
    Its inside, which front legs show the camera, is a shallower ridge."""
    w, h, cx = 60, 136, 30
    ridge, inset = 0.4, 5.0
    # y: (half width, how far the front stands out of the chamfered top: 0 flat, 1 full)
    shape = [(5, (13.0, 0.0)), (15, (19.5, 1.0)), (40, (20.0, 1.0)), (104, (14.0, 1.0)),
             (121, (6.5, 1.0)), (133.5, (0.6, 1.0))]
    secs = []
    for y in stations(shape, [18.0, 24.0], step=2.0):
        hw, f = interp(shape, y)
        front = lambda x: -3.0 + f * (ridge * (hw - abs(x)) + 3.0)
        fade = min(1.0, max(0.0, (y - 18) / 6)) * min(1.0, max(0.0, (hw - inset - 2) / 3))
        xg, lw = max(hw - inset, 0.45 * hw), min(0.9, 0.1 * hw)
        depth, recess = 1.5 * fade, 0.5 * fade
        right = [(xg - lw, front(xg - lw) - recess), (xg, front(xg) - depth), (xg + lw, front(xg + lw)),
                 (hw, front(hw))]
        prof = [(-x, z) for x, z in reversed(right)] + [(0.0, front(0.0) - recess)] + right
        inside = [(hw, -3.0), (0.0, -3.0 - 0.25 * hw)]                       # side, then the inner ridge
        secs.append((y, [(cx + x, z) for x, z in [(-hw, -3.0)] + prof + inside]))
    plate = dusted(geo.resolve_material(PAINT), 60, 133, 0.3, w, h)
    tip = dusted(geo.resolve_material(FRAME), 60, 133, 0.3, w, h)
    loft("shin", secs, [plate, tip], root, w, h, bevel=0.45, band=lambda y: 1 if y > 125 else 0)
    pin("knuckle", cx - 11.5, cx + 11.5, 14, -2, 10, METAL, root, w, h, bevel=0.8)
    return w, h, [("lower-top", 0, 40, 60, "top", 14), ("lower-middle", 40, 104, 60, "middle", None),
                  ("lower-bottom", 104, 136, 60, "bottom", 29)]


def knee(root):
    """56x52: a black ball joint centred on the knee's pivot, at the sprite's centre."""
    w, h = 56, 52
    ball("ball", 13.0, FRAME, root, w, h)
    return w, h, [("joint", 0, 52, 56, "joint", 26)]


# --- rendering -----------------------------------------------------------------------------------

def segment_axis(name, k):
    """The world direction from a segment's top joint to its bottom one, in a leg with heading k."""
    psi = 2 * math.pi * k / FRAMES
    run, rise = (THIGH_RUN, KNEE_HEIGHT - HIP_HEIGHT) if name == "thigh" else (SHIN_RUN, -KNEE_HEIGHT)
    return Vector((run * math.sin(psi), math.sqrt(2) * run * math.cos(psi), math.sqrt(2) * rise)).normalized()


def pose(root, cam, scene, a, w, h, ss):
    """Stand a strip along a (top joint to bottom) with its front face (z) as near up as it can be,
    and roll the camera so the strip runs down the picture, stretched to its full length."""
    up = (Vector((0, 0, 1)) - a * a.z).normalized()
    across = (-a).cross(up)
    root.matrix_world = Matrix((across, -a, up)).transposed().to_4x4()
    flat = a - FORWARD * a.dot(FORWARD)                  # the segment as the camera sees it
    f = flat.length
    v = -flat / f
    cam.matrix_world = Matrix.Translation(-FORWARD * 40.0) @ Matrix((v.cross(-FORWARD), v, -FORWARD)).transposed().to_4x4()
    scene.render.resolution_x, scene.render.resolution_y = w * ss, h * ss
    scene.render.pixel_aspect_x, scene.render.pixel_aspect_y = 1.0 / f, 1.0
    return f


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = Path(argv[0]) if argv else Path(__file__).resolve().parent / "build-legs"
    ss = int(argv[1]) if len(argv) > 1 else 4
    frames = int(argv[2]) if len(argv) > 2 else FRAMES
    out.mkdir(parents=True, exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    fr.create_material_library(None, WEATHERING, "reflective")
    rig = fr.setup_rig(scene, {"metals": "reflective", "samples": SAMPLES, "tiles": [1, 1],
                               "anchor": "center", "supersample": ss})
    cam, ground = rig["camera"], rig["ground"]
    ground.visible_camera = False                          # as in a main pass: it bounces and blocks
    ground.is_shadow_catcher = False
    cam.data.sensor_fit = "HORIZONTAL"

    manifest = []
    for name, model in (("thigh", thigh), ("shin", shin), ("knee", knee)):
        coll = bpy.data.collections.new(name)
        scene.collection.children.link(coll)
        root = bpy.data.objects.new(name + "-root", None)
        coll.objects.link(root)
        w, h, pieces = model(root)
        for other in scene.collection.children:
            other.hide_render = other is not coll and other.name != fr.RIG_COLLECTION
        cam.data.ortho_scale = w * PX
        entry = {"w": w, "h": h, "pieces": [dict(zip(("name", "y0", "y1", "width", "kind", "joint"), p))
                                            for p in pieces]}
        if name == "knee":                                 # upright, on its pivot; one frame
            ground.location.z = -0.8
            root.matrix_world = Matrix.Identity(4)
            cam.matrix_world = Matrix.Translation(-FORWARD * 40.0) @ Euler((TILT, 0.0, 0.0), "XYZ").to_matrix().to_4x4()
            scene.render.resolution_x, scene.render.resolution_y = w * ss, h * ss
            scene.render.pixel_aspect_x = scene.render.pixel_aspect_y = 1.0
            scene.render.filepath = str(out / "knee.png")
            bpy.ops.render.render(write_still=True)
            entry.update(files=["knee.png"])
        else:
            ground.location.z = -1.4
            files = []
            for k in range(frames):
                f = pose(root, cam, scene, segment_axis(name, k * FRAMES // frames), w, h, ss)
                files.append(f"{name}-{k:02d}.png")
                scene.render.filepath = str(out / files[-1])
                bpy.ops.render.render(write_still=True)
                print(f"{name} frame {k}: seen at {f:.2f} of its length")
            entry.update(files=files)
        manifest.append(entry)
    (out / "legs.json").write_text(json.dumps({"supersample": ss, "renders": manifest}, indent=1))
    print(f"leg renders in {out}")


main()
