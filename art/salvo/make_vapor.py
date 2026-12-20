"""Make the Salvo's jet vapor sheet: graphics/entity/arc-salvo/arc-salvo-vapor.png in the mod.

jet_vapor.py renders one puff of vapor in Blender with the factorio-art kit's rig, in a few
variants; this script runs it, scales each frame to sprite size (64 px to a tile, drawn at scale
0.5) and lays the sheet out one variant to a row, its frames left to right. The game throws the
puffs as particles from the four nozzles (prototypes/flyers.lua, scripts/vapor.lua).

    python make_vapor.py [MOD_FOLDER]     # default: ../../factorio-arc; Blender from BLENDER_EXE
"""
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
SUPERSAMPLE = 4


def shrink(path, size):
    """Scale an RGBA render down with premultiplied alpha, so thin vapor keeps its colour at the edge."""
    a = np.asarray(Image.open(path).convert("RGBA")).astype(np.float32) / 255.0
    a[..., :3] *= a[..., 3:]
    layers = [Image.fromarray(a[..., i]).resize((size, size), Image.LANCZOS) for i in range(4)]
    b = np.clip(np.stack([np.asarray(l) for l in layers], axis=-1), 0.0, 1.0)
    alpha = b[..., 3:]
    b[..., :3] = np.where(alpha > 1e-4, b[..., :3] / np.maximum(alpha, 1e-4), 0.0)
    return Image.fromarray((np.clip(b, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8), "RGBA")


def main():
    mod = Path(sys.argv[1]) if len(sys.argv) > 1 else HERE.parents[1] / "factorio-arc"
    out = mod / "graphics" / "entity" / "arc-salvo" / "arc-salvo-vapor.png"
    blender = os.environ.get("BLENDER_EXE", "blender")
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        run = subprocess.run([blender, "-b", "--factory-startup", "-P", str(HERE / "jet_vapor.py"), "--",
                              str(work), str(SUPERSAMPLE)], capture_output=True, text=True)
        if run.returncode != 0 or not (work / "vapor.json").exists():
            sys.exit(f"Blender failed ({run.returncode}):\n{run.stdout[-3000:]}\n{run.stderr[-3000:]}")
        info = json.loads((work / "vapor.json").read_text())
        size, frames = info["size"], info["frames"]
        sheet = Image.new("RGBA", (size * frames, size * info["variants"]), (0, 0, 0, 0))
        for v, row in enumerate(info["files"]):
            for k, name in enumerate(row):
                sheet.paste(shrink(work / name, size), (k * size, v * size))
    sheet.save(out, optimize=True)
    print(f"wrote {out}: {info['variants']} variants of {frames} frames, {size} x {size} px")


if __name__ == "__main__":
    main()
