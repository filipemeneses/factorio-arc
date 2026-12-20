"""Render the Salvo pitched forward and back, for flight: graphics/entity/arc-salvo/arc-salvo-forward-*
and arc-salvo-back-* in the mod.

A drone dips its nose to fly forward and lifts it to back away. The game draws a flyer from its
facing alone, so each pose is a sheet of its own, 64 directions like the level one, and the mod's
script shows the pose that fits how the Salvo moves (scripts/flight.lua).

The level Salvo is built by the factorio-art kit (`kit.py all salvo.yaml`), which leaves its model in
build/fa-salvo.blend: every part hangs from the empty FA_Pivot, which the kit turns about the vertical
for each direction. This script puts a tilt empty between the pivot and the parts, at the body's middle,
and pitches it, so the drone leans in its own frame whichever way it faces. Then the kit renders that
model with the level Salvo's render config (build/fa-salvo.render.json) and packs it with the spec's
packer options, so all three poses share their lighting, materials, sizes and mask.
Only the main, mask and glow sheets are kept: the engine draws the Salvo's shadow, the level one.

    python make_tilt.py [forward] [back]     # both by default; Blender from BLENDER_EXE, the kit
                                             # from FACTORIO_ART or beside this repo; ~35 min a pose
Work files go to build/tilt/ (not kept).
"""
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
KIT = Path(os.environ.get("FACTORIO_ART") or HERE.parents[2] / "factorio-art")
sys.path.insert(0, str(KIT / "tools"))
import kit                                                # noqa: E402  (load_spec, pack_options, RIG_PY, PACKER)

MOD = HERE.parents[1] / "factorio-arc"
GFX = MOD / "graphics" / "entity" / "arc-salvo"
TILTS = {"forward": -16.0, "back": 12.0}   # degrees of pitch, nose up positive: plain at game size
CENTRE_Z = 1.75                            # pitch about the wing's middle, 1.75 tiles up (lift included)

TILT_MODEL = """
import bpy, math, sys
args = sys.argv[sys.argv.index("--") + 1:]
out, angle, z = args[0], float(args[1]), float(args[2])
pivot = bpy.data.objects["FA_Pivot"]
tilt = bpy.data.objects.new("FA_Tilt", None)
for c in pivot.users_collection:
    c.objects.link(tilt)
tilt.parent = pivot
tilt.location = (0.0, 0.0, z)
bpy.context.view_layer.update()
for child in [c for c in pivot.children if c is not tilt]:
    world = child.matrix_world.copy()
    child.parent = tilt
    child.matrix_world = world
bpy.context.view_layer.update()
tilt.rotation_euler.x = math.radians(angle)      # about the drone's own right axis: + lifts the nose
bpy.ops.wm.save_as_mainfile(filepath=out)
"""


def run(cmd):
    print(" ".join(str(c) for c in cmd[:6]), "...", flush=True)
    done = subprocess.run([str(c) for c in cmd], capture_output=True, text=True)
    if done.returncode != 0:
        sys.exit(f"failed ({done.returncode}):\n{done.stdout[-3000:]}\n{done.stderr[-3000:]}")
    return done.stdout


def main():
    poses = sys.argv[1:] or list(TILTS)
    blender = os.environ.get("BLENDER_EXE", "blender")
    spec = kit.load_spec(str(HERE / "salvo.yaml"))
    build = HERE / "build"
    level, config = build / f"{spec['name']}.blend", build / f"{spec['name']}.render.json"
    if not (level.exists() and config.exists()):
        sys.exit(f"{level} or {config} is missing: build the level Salvo first (kit.py all salvo.yaml)")
    work = build / "tilt"
    work.mkdir(parents=True, exist_ok=True)
    script = work / "tilt_model.py"
    script.write_text(TILT_MODEL, encoding="utf-8")
    for pose in poses:
        blend, renders = work / f"salvo-{pose}.blend", work / f"renders-{pose}"
        run([blender, "-b", "--factory-startup", level, "--python", script, "--", blend, TILTS[pose], CENTRE_Z])
        run([blender, blend, "-b", "--python", kit.RIG_PY, "--", "render", "--config", config, "--out", renders])
        cmd = [sys.executable, kit.PACKER, renders, "--out", GFX, "--name", f"arc-salvo-{pose}",
               "--mod-path", "__factorio-arc__/graphics/entity/arc-salvo", "--preview-dir", work / "preview"]
        for key, val in kit.pack_options(spec, renders).items():
            cmd += [f"--{key.replace('_', '-')}", val]
        print(run(cmd)[-600:])
        # the packer's sample prototype and icon, and the shadow: the engine draws the level one
        for pattern in ("graphics.lua", "icon.png", "shadow*"):
            for extra in GFX.glob(f"arc-salvo-{pose}-{pattern}"):
                extra.unlink()


if __name__ == "__main__":
    main()
