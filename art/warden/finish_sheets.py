"""Copy the Warden's torso sheets from the kit's preview mod into factorio-arc, finished for the
player colour.

The kit draws a tinted part light grey in the main layer and renders its tint mask as an 80% white
surface. Factorio blends a player colour, which is half transparent, over whatever is drawn under
it. So the shell's lobes came out pale and glaring in game: their mask was more than twice as bright
as vanilla's spidertron (median 237 of 255 against 105), over a light grey base. Two changes fix
that:

- In the main layer, the pixels under the mask are darkened toward the dark bronze-gunmetal of the
  brief (#4A4238), in proportion to the mask's coverage. Main and mask frames are cut from the same
  render canvas, so each mask pixel maps to one main pixel (from the sheets' sizes and shifts).
- The mask's brightness is scaled by MASK_GAIN, close to vanilla's spidertron.

Every other file (glow, shadow, icon and the sheets' .lua) is copied as it is.

    python finish_sheets.py [PREVIEW_DIR [MOD_DIR]]
    # defaults: ../mods/arc-warden-preview/graphics/entity/arc-warden
    #           ../../factorio-arc/graphics/entity/arc-warden
"""
import re
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image

NAME = "arc-warden"
MASK_GAIN = 0.5                                   # mask median 237 -> about 118 (vanilla spidertron: 105)
UNDER = np.array([0x4a, 0x42, 0x38], np.float32) / 0xa8   # main under the mask: light grey (#a8a8a8 paint) -> #4A4238
HERE = Path(__file__).resolve().parent


def sheet_info(lua):
    t = lua.read_text(encoding="utf-8")
    num = lambda key: float(re.search(rf"{key}\s*=\s*(-?[\d.]+)", t).group(1))
    sx, sy = map(float, re.search(r"by_pixel\(\s*(-?[\d.]+),\s*(-?[\d.]+)\)", t).groups())
    files = re.findall(r'"(-\d+\.png)"', t) or [".png"]
    per = int(num("lines_per_file")) if "lines_per_file" in t else None
    return {"w": int(num("width")), "h": int(num("height")), "shift": (sx, sy), "files": files, "per": per}


def frames(folder, layer, info):
    """All frames of a layer, in direction order, as float arrays (RGBA or LA)."""
    out = []
    for suffix in info["files"]:
        im = Image.open(folder / f"{NAME}-{layer}{suffix}")
        a = np.asarray(im).astype(np.float32)
        for k in range(a.shape[0] // info["h"]):
            out.append(a[k * info["h"]:(k + 1) * info["h"]])
    return out


def write(folder, layer, info, fr, mode):
    per = info["per"] or len(fr)
    for n, suffix in enumerate(info["files"]):
        chunk = fr[n * per:(n + 1) * per]
        sheet = np.concatenate(chunk, axis=0).clip(0, 255).astype(np.uint8)
        Image.fromarray(sheet, mode).save(folder / f"{NAME}-{layer}{suffix}", optimize=True)


def main():
    src = Path(sys.argv[1]) if len(sys.argv) > 1 else HERE.parent / "mods" / f"{NAME}-preview" / "graphics" / "entity" / NAME
    dst = Path(sys.argv[2]) if len(sys.argv) > 2 else HERE.parents[1] / "factorio-arc" / "graphics" / "entity" / NAME
    dst.mkdir(parents=True, exist_ok=True)
    for f in src.iterdir():
        if f.is_file() and f.name != f"{NAME}-graphics.lua":
            shutil.copy2(f, dst / f.name)

    mi, ki = sheet_info(src / f"{NAME}-main.lua"), sheet_info(src / f"{NAME}-mask.lua")
    main, mask = frames(src, "main", mi), frames(src, "mask", ki)
    assert len(main) == len(mask), (len(main), len(mask))
    # where a mask frame's top-left falls in its main frame, in sheet pixels (scale 0.5: 2 per screen px)
    dx = (mi["w"] - ki["w"]) / 2 + 2 * (ki["shift"][0] - mi["shift"][0])
    dy = (mi["h"] - ki["h"]) / 2 + 2 * (ki["shift"][1] - mi["shift"][1])
    assert dx == int(dx) and dy == int(dy) and dx >= 0 and dy >= 0, (dx, dy)
    dx, dy = int(dx), int(dy)
    before = np.median(np.concatenate([k[..., 0][k[..., 1] > 200] for k in mask]))
    for m, k in zip(main, mask):
        cover = k[..., 1:2] / 255.0
        region = m[dy:dy + ki["h"], dx:dx + ki["w"], :3]
        region *= 1 - cover + cover * UNDER
        k[..., 0] *= MASK_GAIN
    after = np.median(np.concatenate([k[..., 0][k[..., 1] > 200] for k in mask]))
    write(dst, "main", mi, main, "RGBA")
    write(dst, "mask", ki, mask, "LA")
    print(f"{len(main)} frames; mask offset in main ({dx}, {dy}); mask median {before:.0f} -> {after:.0f}; -> {dst}")


if __name__ == "__main__":
    main()
