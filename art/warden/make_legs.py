"""Make the Warden's leg sprites: graphics/entity/arc-warden/legs/*.png in the mod.

The Warden walks on four short, thick, crab-like legs. A spider leg is drawn as two strips the
engine turns along each leg segment: the upper part (hip to knee, the thigh) and the lower part (knee
to toe, the shin). Each strip is a top end, a middle the engine stretches, and a bottom end, each in
32 frames: the segment as it looks in a leg pointing each way (leg_models.py says how the engine
picks them). A joint sprite is drawn at the knee. Each file has two rows: the lit frames and their
shadows (black silhouettes). The legs have no tint mask: the player colour is on the shell's lobes.

The pieces are modelled in 3D and rendered in Blender by leg_models.py with the factorio-art kit's
materials and rig, as the torso is, after the photos of the printed model:

- Hip: a chunky dark swivel housing.
- Thigh: a plain faceted bronze-gunmetal bar, chamfered into the knee clevis.
- Knee: a black ball joint. It looks the same from every side, which suits the joint sprite: the
  engine never turns it.
- Shin: the biggest piece, a broad angular plate widest just under the knee, with a crease down the
  middle and an inset panel, tapering in one long line to a point, with no foot pad. Sand-coloured
  dust collects toward the tip.

This script runs Blender, then scales each render to sprite size (64 px to a tile, drawn at scale
0.5), cuts it into its pieces, lays each piece's frames in a row and their shadows in the row below.
GEOMETRY (printed) is what prototypes/warden.lua needs for each piece: its size, frames, where its
joint sits, and how far it reaches along the leg.

    python make_legs.py [MOD_FOLDER]     # default: ../../factorio-arc; Blender from BLENDER_EXE
"""
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
SUPERSAMPLE = 4


def render(work):
    blender = os.environ.get("BLENDER_EXE", "blender")
    cmd = [blender, "-b", "--factory-startup", "-P", str(HERE / "leg_models.py"), "--", str(work), str(SUPERSAMPLE)]
    run = subprocess.run(cmd, capture_output=True, text=True)
    if run.returncode != 0 or not (work / "legs.json").exists():
        sys.exit(f"Blender failed ({run.returncode}):\n{run.stdout[-3000:]}\n{run.stderr[-3000:]}")
    return json.loads((work / "legs.json").read_text())


def piece_sheet(frames, p):
    """The piece's frames in a row and their shadows below: rows y0..y1 of each frame's render,
    `width` px about its centre."""
    w, h = p["width"], p["y1"] - p["y0"]
    sheet = Image.new("RGBA", (w * len(frames), h * 2), (0, 0, 0, 0))
    for k, im in enumerate(frames):
        x0 = (im.width - w) // 2
        main = im.crop((x0, p["y0"], x0 + w, p["y1"]))
        shadow = Image.new("RGBA", main.size, (0, 0, 0, 0))
        shadow.putalpha(main.getchannel("A"))
        sheet.alpha_composite(main, (k * w, 0))
        sheet.alpha_composite(shadow, (k * w, h))
    return sheet


def main():
    mod = Path(sys.argv[1]) if len(sys.argv) > 1 else HERE.parents[1] / "factorio-arc"
    out = mod / "graphics" / "entity" / "arc-warden" / "legs"
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        manifest = render(work)
        out.mkdir(parents=True, exist_ok=True)
        for old in out.glob("arc-warden-leg-*.png"):
            old.unlink()
        print("GEOMETRY (scale 0.5: 64 px to a tile; shift in screen px, reach in tiles)")
        for r in manifest["renders"]:
            frames = [Image.open(work / f).convert("RGBA").resize((r["w"], r["h"]), Image.LANCZOS)
                      for f in r["files"]]
            for p in r["pieces"]:
                piece_sheet(frames, p).save(out / f"arc-warden-leg-{p['name']}.png", optimize=True)
                h, joint = p["y1"] - p["y0"], p["joint"]
                if p["kind"] == "top":          # sprite centre below the joint; reach = how far it hangs down
                    shift, reach = (h / 2 - joint) / 2, (h - joint) / 64
                elif p["kind"] == "bottom":     # sprite centre above the joint; reach = how far it rises
                    shift, reach = -(joint - h / 2) / 2, joint / 64
                else:
                    shift, reach = 0.0, 0.0
                print(f"  {p['name']:13s} {p['width']}x{h} frames {len(frames):2d} rows 2  joint y {joint}  "
                      f"shift {shift:+.1f}  reach {reach:.3f}")


if __name__ == "__main__":
    main()
