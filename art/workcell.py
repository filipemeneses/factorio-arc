"""Welding robots and lasers for the bot-building machines (Bot foundry, Bot assembler).

The factorio-art kit animates spins, pistons and belts, but not jointed arms. This script takes the
kit's finished model (build/<name>.blend from `kit.py look` or `kit.py all`) and:

1. Rigs each arm. Its parts are ordinary kit parts, modelled standing straight up (the rest pose),
   named `<arm>-<joint>...`. Parts named turret turn about the vertical; shoulder, elbow and wrist
   are hinges on the arm's own horizontal axis, at the heights in `pivots` (metres). `<arm>-base`
   stays put. The rigged parts move from the Static collection to Moving, so the kit's layers
   treat them as moving parts: the base layer leaves them out, the anim layer draws them with the
   machine held out, the cradle's layer is held out where they pass in front of it.
2. Poses the arms every frame by inverse kinematics: each arm welds two spots a loop (one per
   `cycle` frames), on this schedule within its cycle: travel from the last spot, plunge to the
   new one, weld along a short seam, retract and wait. `offset` shifts an arm's cycle, so the arms
   take turns. The torch points down at the walker `dip` degrees off vertical, in the arm's plane.
3. Adds the laser welding as one more glow layer, `lasers`: a beam from each torch while it welds
   and from each piston-driven laser ram (`rams`) while it is near full stroke, to wherever the
   beam meets the turning walker (a ray cast against the `targets` collections); a white-hot weld
   glow that cools to orange after the beam stops; sparks flying straight off the surface (no
   gravity in orbit), white to orange as they cool. The loop closes: events near the end wrap to
   its start.
4. Writes build/<name>-timeline.json: the frames where each arm starts to move, stops, starts and
   ends a weld, and each ram fires. The machine's sound accents are keyed to those frames.
5. Renders every layer (or `--only`) with the kit's rig into build/renders, then `kit.py pack`.

    python art/workcell.py art/foundry/workcell.json            # rig, render all layers, pack
    python art/workcell.py art/foundry/workcell.json --dry      # rig and print the timeline only
    python art/workcell.py art/foundry/workcell.json --quick --frames 1 64 --only anim,lasers --out DIR

Configuration (workcell.json, beside the spec): name, spec, loop, cycle, targets, rams, schedule
(frame ranges within a cycle for travel, plunge, weld, retract), and arms: id, offset, pivots,
dip, standoff (torch tip to the surface, metres) and spots: `at` [x tiles, n tiles, z metres] in
the spec's coordinates and `seam`, the weld's run in metres [x, y, z]. A machine without robots
leaves out cycle, schedule and arms.

`well: {hole: [x0, n0, x1, n1], depth}` (tiles, metres) sinks the machine into the platform: see
open_deck. The kit's own `look` knows nothing of it, so judge these machines by art/look.py.
"""
import json
import math
import os
import random
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
KIT = Path(os.environ.get("FACTORIO_ART") or HERE.parents[1] / "factorio-art")
FIRE = 0.72            # a ram fires while extended past this share of its stroke
SPARKS = 5             # sparks a firing frame, per beam
SEED = 7
CORE = (0.8, 0.96, 1.0)
HALO = (0.12, 0.62, 1.0)
JOINTS = ("turret", "shoulder", "elbow", "wrist")


def open_deck(fr, hole, depth):
    """Sink the machine into the platform: cut `hole` (x0, y0, x1, y1 in metres) through the rig's ground,
    `depth` metres down to a black floor, so the sun reaches into the shaft; and let the deck that is
    left hide what lies under it, as the platform's floor would. The kit cuts its ground only for a
    machine that hangs over the platform's edge, and never lets the ground hide anything."""
    import bpy
    x0, y0, x1, y1 = hole

    def ground(gmesh, platform, rig, s=100.0):
        quads = [(-s, y1, s, s), (-s, -s, s, y0), (-s, y0, x0, y1), (x1, y0, s, y1)]
        verts = [v for ax, ay, bx, by in quads for v in ((ax, ay, 0), (bx, ay, 0), (bx, by, 0), (ax, by, 0))]
        gmesh.clear_geometry()
        gmesh.from_pydata(verts, [], [tuple(range(4 * i, 4 * i + 4)) for i in range(4)])
        gmesh.update()
        me = bpy.data.meshes.new("FA_Well")
        me.from_pydata([(-s, -s, -depth), (s, -s, -depth), (s, s, -depth), (-s, s, -depth)], [], [(0, 1, 2, 3)])
        mat = bpy.data.materials.new("FA_Well")
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (0.004, 0.004, 0.004, 1)
        bsdf.inputs["Specular IOR Level"].default_value = 0.0
        me.materials.append(mat)
        fr.ensure_object("FA_Well", me, rig).visible_camera = False

    configure = fr.configure_pass

    def configure_pass(scene, rig, cfg, layer, emission, p=None):
        configure(scene, rig, cfg, layer, emission, p)
        now = p or layer["pass"]
        solid = now in ("main", "mask", "glow")
        rig["ground"].is_holdout = solid
        if solid:
            rig["ground"].hide_render = False
            rig["ground"].visible_camera = True

    fr.platform_ground, fr.configure_pass = ground, configure_pass


def driver(argv):
    if not argv or argv[0].startswith("-"):
        sys.exit(__doc__)
    config = Path(argv[0]).resolve()
    cfg = json.loads(config.read_text(encoding="utf-8"))
    build = config.parent / "build"
    blend = build / f"{cfg['name']}.blend"
    if not blend.exists():
        sys.exit(f"{blend} is missing: run kit.py look (or all) first")
    blender = os.environ.get("BLENDER_EXE", "blender")
    code = subprocess.call([blender, str(blend), "-b", "--python", str(Path(__file__)), "--", str(config)] + argv[1:])
    if code:
        sys.exit(f"Blender failed (exit {code})")
    if any(a in argv for a in ("--dry", "--no-pack", "--out")):
        return
    py = KIT / ".venv" / ("Scripts/python.exe" if os.name == "nt" else "bin/python")
    mod = config.parent.parent / "mods" / f"{cfg['name']}-preview"
    sys.exit(subprocess.call([str(py), str(KIT / "tools" / "kit.py"), "pack", str(config.parent / cfg["spec"]),
                              "--mod", str(mod)], cwd=KIT))


def smooth(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


# --- inside Blender ------------------------------------------------------------------------------

def blender_main(argv):
    import bpy
    from mathutils import Matrix, Vector
    sys.path.insert(0, str(KIT / "blender"))
    import factorio_rig as fr

    config = Path(argv[0])
    opts = argv[1:]
    cfg = json.loads(config.read_text(encoding="utf-8"))
    build = config.parent / "build"
    rcfg = json.loads((build / f"{cfg['name']}.render.json").read_text(encoding="utf-8"))
    scene = bpy.context.scene
    n = int(cfg["loop"])
    frames = list(range(1, n + 1))
    C = int(cfg.get("cycle", n))
    sched = cfg.get("schedule")
    rng = random.Random(SEED)
    UP = Vector((0, 0, 1))
    tiles_n = float(rcfg["tiles"][1])

    def world(at):
        """Spec coordinates [x tiles, n tiles, z m] to Blender's (the kit's layout: tiles)."""
        return Vector((at[0], math.sqrt(2) * at[1] + (math.sqrt(2) - 1) / 2 * tiles_n, at[2]))

    if cfg.get("well"):
        w = cfg["well"]
        a, b = world((*w["hole"][:2], 0)), world((*w["hole"][2:], 0))
        open_deck(fr, (a.x, a.y, b.x, b.y), float(w["depth"]))
        rcfg["platform"] = {"hole": True}

    static, moving = bpy.data.collections["Static"], bpy.data.collections.get("Moving")
    if moving is None:
        moving = bpy.data.collections.new("Moving")
        scene.collection.children.link(moving)
    pivot_obj = bpy.data.objects.get("FA_Pivot")

    def to_moving(o):
        for c in list(o.users_collection):
            c.objects.unlink(o)
        moving.objects.link(o)

    # -- 1. rig the arms ---------------------------------------------------------------------------------
    arms = []
    for spec in cfg.get("arms", []):
        aid, pv = spec["id"], spec["pivots"]
        roots = [o for o in bpy.data.objects if o.name.startswith(aid + "-") and "/" not in o.name
                 and o.parent is not None and o.parent.name == "FA_Pivot"]
        by_joint = {j: [o for o in roots if o.name[len(aid) + 1:].split("-")[0] == j] for j in JOINTS}
        if not by_joint["turret"]:
            raise SystemExit(f"{aid}: no {aid}-turret part")
        base_xy = by_joint["turret"][0].matrix_world.translation.copy()
        joints, parent = {}, pivot_obj
        for j in JOINTS:
            e = bpy.data.objects.new(f"FA_Joint_{aid}_{j}", None)
            moving.objects.link(e)
            e.location = (base_xy.x, base_xy.y, pv[j])
            bpy.context.view_layer.update()
            if parent is not None:
                mw = e.matrix_world.copy()
                e.parent = parent
                e.matrix_world = mw
            parent = e
            joints[j] = e
        bpy.context.view_layer.update()
        for j in JOINTS:
            for root in by_joint[j]:
                mw = root.matrix_world.copy()
                root.parent = joints[j]
                root.matrix_world = mw
                for o in [root] + list(root.children_recursive):
                    to_moving(o)
        bpy.context.view_layer.update()
        L1, L2, L3 = pv["elbow"] - pv["shoulder"], pv["wrist"] - pv["elbow"], pv["tip"] - pv["wrist"]
        arms.append({"id": aid, "spec": spec, "joints": joints, "base": base_xy, "L": (L1, L2, L3),
                     "parts": sum(len(v) for v in by_joint.values())})
        print(f"[workcell] {aid}: {arms[-1]['parts']} parts on 4 joints, base ({base_xy.x:.2f}, {base_xy.y:.2f})")

    # -- 2. pose them -------------------------------------------------------------------------------------
    def pose_for(arm, spot, phase_t, lift):
        """Tip position and torch direction for a spot: at the seam point phase_t in [0, 1],
        backed off along the torch by `lift` metres (0 at the weld)."""
        sp = arm["spec"]
        a = world(spot["at"]) + Vector(spot["seam"]) * (phase_t - 0.5)
        out = Vector((a.x - arm["base"].x, a.y - arm["base"].y, 0)).normalized()
        dip = math.radians(sp["dip"])
        v = (out * math.sin(dip) + Vector((0, 0, -1)) * math.cos(dip)).normalized()
        tip = a - v * (sp["standoff"] + lift) + Vector((0, 0, 0.6 * lift))
        return tip, v

    def ik(arm, tip, v):
        L1, L2, L3 = arm["L"]
        sh = Vector((arm["base"].x, arm["base"].y, arm["spec"]["pivots"]["shoulder"]))
        wrist = tip - v * L3
        d = Vector((wrist.x - sh.x, wrist.y - sh.y, 0))
        yaw = math.atan2(d.y, d.x)
        r, h = d.length, wrist.z - sh.z
        D = min(max(math.hypot(r, h), abs(L1 - L2) + 1e-3), L1 + L2 - 1e-3)
        alpha = math.atan2(r, h)
        beta = math.acos(max(-1, min(1, (L1 * L1 + D * D - L2 * L2) / (2 * L1 * D))))
        p1 = alpha - beta                                  # elbow up
        er, eh = L1 * math.sin(p1), L1 * math.cos(p1)
        p2 = math.atan2(r - er, h - eh)
        dr = v.x * math.cos(yaw) + v.y * math.sin(yaw)
        p3 = math.atan2(dr, v.z)
        return yaw, p1, p2 - p1, p3 - p2, math.hypot(r, h) - D

    timeline = []
    worst = 0.0
    for arm in arms:
        sp = arm["spec"]
        spots = sp["spots"]
        on = [False] * n
        for i, f in enumerate(frames):
            t = (i - sp["offset"]) % n
            k, c = divmod(t, C)                           # cycle k of the loop, frame c in it
            spot, prev = spots[k % len(spots)], spots[(k - 1) % len(spots)]
            a0, a1 = sched["travel"]; b0, b1 = sched["plunge"]; w0, w1 = sched["weld"]; r0, r1 = sched["retract"]
            up = 0.16
            if c < a1:
                p_from = pose_for(arm, prev, 1.0, up)
                p_to = pose_for(arm, spot, 0.0, up)
                s = smooth((c - a0) / (a1 - a0))
                tip, v = p_from[0].lerp(p_to[0], s), p_from[1].lerp(p_to[1], s).normalized()
            elif c < b1:
                tip, v = pose_for(arm, spot, 0.0, up * (1 - smooth((c - b0) / (b1 - b0))))
            elif c < w1:
                tip, v = pose_for(arm, spot, (c - w0) / max(w1 - w0 - 1, 1), 0.0)
                on[i] = True
            elif c < r1:
                tip, v = pose_for(arm, spot, 1.0, up * smooth((c - r0) / (r1 - r0)))
            else:
                tip, v = pose_for(arm, spot, 1.0, up)
            yaw, t1, t2, t3, miss = ik(arm, tip, v)
            worst = max(worst, miss)
            J = arm["joints"]
            J["turret"].rotation_euler = (0, 0, yaw)
            J["shoulder"].rotation_euler = (0, t1, 0)
            J["elbow"].rotation_euler = (0, t2, 0)
            J["wrist"].rotation_euler = (0, t3, 0)
            for j in JOINTS:
                J[j].keyframe_insert("rotation_euler", frame=f)
            for name, c0 in (("move", a0), ("stop", w0 - 1), ("weld", w0), ("retract", r0)):
                if c == c0:
                    timeline.append({"frame": f, "emitter": arm["id"], "event": name})
        arm["on"] = on
    if worst > 0.005:
        print(f"[workcell] WARNING: an arm falls {worst:.3f} m short of its spot: move it in or lengthen it")

    # -- 3. where every emitter is, frame by frame -----------------------------------------------------
    emitters = {}
    for arm in arms:
        rows = []
        for f in frames:
            scene.frame_set(f)
            w = arm["joints"]["wrist"].matrix_world
            u = (w.to_3x3() @ UP).normalized()
            rows.append((w.translation + u * arm["L"][2], u))
        emitters[arm["id"]] = {"rows": rows, "on": arm["on"], "core": 0.006, "halo": 0.024}
    for ram in cfg.get("rams", []):
        root, eye = bpy.data.objects[ram], bpy.data.objects[ram + "/eye"]
        rows, ext = [], []
        for f in frames:
            scene.frame_set(f)
            foot = root.matrix_world.translation.copy()
            u = (root.matrix_world.to_3x3() @ UP).normalized()
            tip = max(((eye.matrix_world @ Vector(c)) for c in eye.bound_box), key=lambda p: (p - foot).dot(u))
            rows.append((tip, u))
            ext.append((tip - foot).dot(u))
        lo, hi = min(ext), max(ext)
        on = [(e - lo) / max(hi - lo, 1e-6) >= FIRE for e in ext]
        emitters[ram] = {"rows": rows, "on": on, "core": 0.008, "halo": 0.032}
        for i, f in enumerate(frames):
            if on[i] and not on[i - 1]:
                timeline.append({"frame": f, "emitter": ram, "event": "fire"})

    target_names = set()
    for cname in cfg.get("targets", ["Spin"] if emitters else []):
        target_names |= {o.name for o in bpy.data.collections[cname].all_objects}

    def hit_point(f, start, u):
        scene.frame_set(f)
        dg = bpy.context.evaluated_depsgraph_get()
        p = start + u * 0.01
        for _ in range(6):
            ok, loc, normal, _, obj, _ = scene.ray_cast(dg, p, u, distance=2.0)
            if not ok:
                break
            if obj.name in target_names or (obj.original and obj.original.name in target_names):
                return loc, normal.normalized(), obj.name
            p = loc + u * 0.002
        return start + u * 0.3, -u, None

    shots, hits = {}, {}
    for key, em in emitters.items():
        shots[key] = [hit_point(f, em["rows"][i][0], em["rows"][i][1]) if em["on"][i] else None
                      for i, f in enumerate(frames)]
        hits[key] = sorted({s[2] or "-" for s in shots[key] if s})

    # -- 4. the glow objects ---------------------------------------------------------------------------------
    coll = bpy.data.collections.new("Lasers")
    scene.collection.children.link(coll)

    def glow_material(name, colour, strength, additive=False, soft=False, ramp=None):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        nt = mat.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        emit = nt.nodes.new("ShaderNodeEmission")
        heat = nt.nodes.new("ShaderNodeAttribute")
        heat.attribute_type = "OBJECT"
        heat.attribute_name = "heat"
        mul = nt.nodes.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        mul.inputs[1].default_value = strength
        nt.links.new(heat.outputs["Fac"], mul.inputs[0])
        level = mul.outputs[0]
        if soft:                                   # fade toward the silhouette: a soft-edged glow
            lw = nt.nodes.new("ShaderNodeLayerWeight")
            lw.inputs["Blend"].default_value = 0.5
            inv = nt.nodes.new("ShaderNodeMath")
            inv.operation = "SUBTRACT"
            inv.inputs[0].default_value = 1.0
            nt.links.new(lw.outputs["Facing"], inv.inputs[1])
            sq = nt.nodes.new("ShaderNodeMath")
            sq.operation = "POWER"
            sq.inputs[1].default_value = 2.0
            nt.links.new(inv.outputs[0], sq.inputs[0])
            m2 = nt.nodes.new("ShaderNodeMath")
            m2.operation = "MULTIPLY"
            nt.links.new(level, m2.inputs[0])
            nt.links.new(sq.outputs[0], m2.inputs[1])
            level = m2.outputs[0]
        nt.links.new(level, emit.inputs["Strength"])
        if ramp:                                   # colour by heat: hot white to cooling red
            cr = nt.nodes.new("ShaderNodeValToRGB")
            els = cr.color_ramp.elements
            els[0].position, els[0].color = ramp[0][0], (*ramp[0][1], 1)
            els[1].position, els[1].color = ramp[-1][0], (*ramp[-1][1], 1)
            for pos, col in ramp[1:-1]:
                e = els.new(pos)
                e.color = (*col, 1)
            nt.links.new(heat.outputs["Fac"], cr.inputs["Fac"])
            nt.links.new(cr.outputs["Color"], emit.inputs["Color"])
        else:
            emit.inputs["Color"].default_value = (*colour, 1)
        if additive:                               # light only adds: what is behind shows through
            tr = nt.nodes.new("ShaderNodeBsdfTransparent")
            add = nt.nodes.new("ShaderNodeAddShader")
            nt.links.new(tr.outputs[0], add.inputs[0])
            nt.links.new(emit.outputs[0], add.inputs[1])
            nt.links.new(add.outputs[0], out.inputs["Surface"])
        else:
            nt.links.new(emit.outputs[0], out.inputs["Surface"])
        mat["fa_glow"] = True
        return mat

    spark_ramp = [(0.0, (0.5, 0.06, 0.0)), (0.35, (1.0, 0.35, 0.05)), (0.7, (1.0, 0.75, 0.35)), (1.0, (1.0, 0.97, 0.85))]
    m_core = glow_material("FA_Laser_Core", CORE, 9.0)
    m_halo = glow_material("FA_Laser_Halo", HALO, 2.2, additive=True, soft=True)
    m_spot = glow_material("FA_Weld_Spot", None, 9.0, ramp=spark_ramp)
    m_bloom = glow_material("FA_Weld_Bloom", None, 2.0, additive=True, soft=True, ramp=spark_ramp)
    m_spark = glow_material("FA_Spark", None, 7.0, ramp=spark_ramp)

    def unit_cylinder(name, verts=10):
        me = bpy.data.meshes.new(name)
        vs, fs = [], []
        for i in range(verts):
            a = 2 * math.pi * i / verts
            vs += [(math.cos(a), math.sin(a), 0.0), (math.cos(a), math.sin(a), 1.0)]
            j = (i + 1) % verts
            fs.append((2 * i, 2 * j, 2 * j + 1, 2 * i + 1))
        vs += [(0, 0, 0), (0, 0, 1)]
        for i in range(verts):
            j = (i + 1) % verts
            fs += [(2 * j, 2 * i, 2 * verts), (2 * i + 1, 2 * j + 1, 2 * verts + 1)]
        me.from_pydata(vs, [], fs)
        return me

    def unit_sphere(name, seg=12, rings=8):
        me = bpy.data.meshes.new(name)
        vs, fs = [(0, 0, 1)], []
        for r in range(1, rings):
            phi = math.pi * r / rings
            for s in range(seg):
                th = 2 * math.pi * s / seg
                vs.append((math.sin(phi) * math.cos(th), math.sin(phi) * math.sin(th), math.cos(phi)))
        vs.append((0, 0, -1))
        last = len(vs) - 1
        for s in range(seg):
            fs.append((0, 1 + s, 1 + (s + 1) % seg))
        for r in range(rings - 2):
            a, b = 1 + r * seg, 1 + (r + 1) * seg
            for s in range(seg):
                t = (s + 1) % seg
                fs.append((a + s, b + s, b + t, a + t))
        base = 1 + (rings - 2) * seg
        for s in range(seg):
            fs.append((base + (s + 1) % seg, base + s, last))
        me.from_pydata(vs, [], fs)
        return me

    cyl, sph = unit_cylinder("FA_UnitCylinder"), unit_sphere("FA_UnitSphere")

    def make(name, mesh, mat):
        o = bpy.data.objects.new(name, mesh.copy())
        o.data.materials.append(mat)
        o.rotation_mode = "QUATERNION"
        o["heat"] = 0.0
        coll.objects.link(o)
        o.visible_shadow = False
        return o

    def aim(direction):
        return UP.rotation_difference(direction.normalized())

    states = {}

    def put(o, i, loc, quat, scale, heat):
        states.setdefault(o.name, [None] * n)[i % n] = (tuple(loc), tuple(quat), tuple(scale), heat)

    busy = []                                  # per spark object: the frames (mod n) it is drawn in

    def spark(span):
        for k, used in enumerate(busy):
            if not used & span:
                used |= span
                return bpy.data.objects[f"FA_Spark.{k:03d}"]
        busy.append(set(span))
        return make(f"FA_Spark.{len(busy) - 1:03d}", cyl, m_spark)

    for key, em in emitters.items():
        core = make(f"FA_Beam_{key}", cyl, m_core)
        halo = make(f"FA_BeamHalo_{key}", cyl, m_halo)
        muzzle = make(f"FA_Muzzle_{key}", sph, m_halo)
        spot = make(f"FA_Spot_{key}", sph, m_spot)
        bloom = make(f"FA_Bloom_{key}", sph, m_bloom)
        rows, shot, on = em["rows"], shots[key], em["on"]
        for i in range(n):
            tip, u = rows[i]
            if on[i]:
                hit, normal, _ = shot[i]
                length = max((hit - tip).length, 0.005)
                q = aim(hit - tip)
                heat = 1.25 if not on[i - 1] else rng.uniform(0.75, 1.05)
                put(core, i, tip, q, (em["core"], em["core"], length), heat)
                put(halo, i, tip, q, (em["halo"], em["halo"], length), heat)
                put(muzzle, i, tip, (1, 0, 0, 0), (em["halo"] * 1.1,) * 3, heat)
                put(spot, i, hit, (1, 0, 0, 0), (0.028,) * 3, 1.0)
                put(bloom, i, hit, (1, 0, 0, 0), (0.1,) * 3, 0.9 * heat)
                for _ in range(SPARKS):
                    while True:
                        d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
                        d = (normal * 1.1 + d).normalized()
                        if d.dot(normal) > 0.15:
                            break
                    speed = rng.uniform(0.035, 0.11)
                    life = rng.randint(2, 5)
                    s = spark({(i + age) % n for age in range(life)})
                    for age in range(life):
                        p = hit + d * speed * (age + 0.3)
                        put(s, i + age, p, aim(d), (0.006, 0.006, speed * 1.4), 1.0 - age / life * 0.85)
            else:
                for k in range(1, 5):                # the weld cools after the beam stops
                    j = (i - k) % n
                    if on[j]:
                        cool = 0.93 - 0.18 * k
                        put(spot, i, shot[j][0], (1, 0, 0, 0), (0.026,) * 3, cool)
                        put(bloom, i, shot[j][0], (1, 0, 0, 0), (0.07,) * 3, cool * 0.6)
                        break

    # glow objects are keyed only where they change: hold each key until the next
    bpy.context.preferences.edit.keyframe_new_interpolation_type = "CONSTANT"
    hidden = ((0, 0, -100), (1, 0, 0, 0), (0, 0, 0), 0.0)
    for name, rows in states.items():
        o = bpy.data.objects[name]
        prev = object()
        for i, f in enumerate(frames):
            st = rows[i] or hidden
            if st == prev:
                continue
            o.location, o.rotation_quaternion, o.scale, o["heat"] = st
            for path in ("location", "rotation_quaternion", "scale", '["heat"]'):
                o.keyframe_insert(path, frame=f)
            prev = st
    for o in coll.objects:
        if o.name not in states:
            o.scale = (0, 0, 0)

    timeline.sort(key=lambda e: (e["frame"], e["emitter"]))
    (build / f"{cfg['name']}-timeline.json").write_text(json.dumps(
        {"loop": n, "events": timeline, "hits": hits}, indent=1), encoding="utf-8")
    # the same, for the prototype: copied beside the sprite sheets, required by the machine's
    # prototype to key its sound accents to these frames
    lua = [f"-- Generated by art/workcell.py from {config.name}: when the arms and lasers of {cfg['name']}",
           f"-- move, stop, weld and fire, in frames of its {n}-frame loop. Re-run it instead of editing.",
           "return", "{", f"  loop = {n},", "  events =", "  {"]
    lua += [f'    {{frame = {e["frame"]}, emitter = "{e["emitter"]}", event = "{e["event"]}"}},' for e in timeline]
    lua += ["  },", "}", ""]
    (build / f"{cfg['name']}-timeline.lua").write_text("\n".join(lua), encoding="utf-8")
    print(f"[workcell] {len(coll.objects)} glow objects, {len(busy)} sparks; firing frames "
          + ", ".join(f"{k} {sum(e['on'])}" for k, e in emitters.items()))
    for k, v in hits.items():
        print(f"[workcell] {k} hits {v}")
    print("[workcell] timeline " + " ".join(f"{e['frame']}:{e['emitter']}:{e['event']}" for e in timeline))
    if "--dry" in opts:
        return

    # -- 5. render ---------------------------------------------------------------------------------------------
    rcfg["layers"] = [l for l in rcfg["layers"] if l["name"] != "lasers"]
    if emitters:
        rcfg["layers"].append({
            "name": "lasers", "pass": "glow", "collections": ["Lasers"],
            "holdout": [c for c in ("Static", "Moving", "Spin") if bpy.data.collections.get(c)],
            "frames": [1, n], "flags": {"working_visualisation": True, "fadeout": True},
        })
    only = None
    out = build / "renders"
    for i, a in enumerate(opts):
        if a == "--only":
            only = opts[i + 1].split(",")
        elif a == "--out":
            out = Path(opts[i + 1])
        elif a == "--frames":
            rcfg["frames"] = [int(opts[i + 1]), int(opts[i + 2])]
            for l in rcfg["layers"]:
                if l.get("frames") not in (None, "still"):
                    l["frames"] = rcfg["frames"]
    if "--quick" in opts:
        rcfg["samples"], rcfg["supersample"] = 16, 1
    fr.render_entity(rcfg, str(out), only=only)


if __name__ == "__main__":
    try:
        import bpy  # noqa: F401
    except ImportError:
        driver(sys.argv[1:])
    else:
        blender_main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
