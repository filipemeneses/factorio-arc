"""Look at, or finish, one of the platform buildings (foundry, assembler, bay, uplink).

They are sunk into the deck (art/workcell.py, open_deck), which factorio-art's own `kit.py look` does
not know, so this script builds the model with the kit, renders it with workcell.py and shows it on a
mock platform beside a vanilla space machine, with factorio-art's measurements of both.

    python art/look.py foundry [--peer crusher]    # draft of frame 1, about a minute
    python art/look.py foundry --full              # every layer at full quality, packed into art/mods
    python art/look.py foundry --packed            # show what --full packed last

The picture, build/<name>-platform.png, holds vanilla sprites: build/ is never committed.
"""
import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

ART = Path(__file__).resolve().parent
KIT = Path(os.environ.get("FACTORIO_ART") or ART.parents[1] / "factorio-art")
PY = KIT / ".venv" / ("Scripts/python.exe" if os.name == "nt" else "bin/python")
QUIET = ("[factorio-rig]", "Saved:", "Fra:", " Time:")


def run(cmd, **kw):
    r = subprocess.run([str(c) for c in cmd], capture_output=True, text=True, errors="replace", **kw)
    lines = (r.stdout + r.stderr).splitlines()
    for line in lines if r.returncode else [l for l in lines if any(w in l for w in ("WARN", "ERROR", "rror:", "hits", "short of"))]:
        print("   ", line[:220])
    if r.returncode:
        sys.exit(f"failed ({r.returncode}): {' '.join(str(c) for c in cmd)[:200]}")


def show(folder, cfg, mod, peer, out):
    """Compose the building and its peer on a platform. mod None: the draft renders."""
    sys.path.insert(0, str(KIT / "tools"))
    import numpy as np
    from PIL import Image
    import gamedata
    import kit
    import space_platform as sp
    name = cfg["name"]
    _, data_dir = gamedata.find_game()
    data = gamedata.dump([str(mod)] if mod else [], sp.ENABLE)
    files = gamedata.Files(data_dir, [str(mod)] if mod else [])
    if mod:
        im = sp.preview(data, files, [name, peer])
        rows = [sp.measure(data, files, n) for n in (name, peer)]
    else:
        spec = kit.load_spec(folder / cfg["spec"])
        r = folder / "build" / "draft"
        W, D = spec["tiles"]

        def layer(n):
            fs = sorted((r / n / "0").glob("*.png"))
            return Image.open(fs[0]) if fs else None

        body = None
        for n in ("base", "anim", "spin"):
            p = layer(n)
            if p is not None:
                body = p.convert("RGBA") if body is None else Image.alpha_composite(body, p.convert("RGBA"))
        blank = {"name": name, sp.STILL: body, "type": "assembling-machine", "tile_width": W, "tile_height": D,
                 "collision_box": [[-W / 2 + .2, -D / 2 + .2], [W / 2 - .2, D / 2 - .2]]}
        other = sp.find(data, peer)
        (cols, rows_), spots = sp.arrange([blank, other])
        im, (ox, oy) = sp.platform(cols, rows_, files, (1, 2, 1))
        x, y = ox + spots[0][0] * sp.PPT, oy + spots[0][1] * sp.PPT

        def centre(p):
            return int(x - p.width / 2), int(y - p.height / 2)
        for n in ("patch", "shadow"):
            p = layer(n)
            if p is not None:
                p = p.convert("RGBA")
                if n == "shadow":
                    p = Image.merge("RGBA", [Image.new("L", p.size)] * 3 + [p.getchannel("A").point(lambda v: v // 2)])
                im.alpha_composite(p, centre(p))
        im.alpha_composite(body, centre(body))
        light = np.asarray(im.convert("RGB")).astype(float)
        for n in ("glow", "lasers"):
            p = layer(n)
            if p is not None:
                add = Image.new("RGB", im.size)
                add.paste(p.convert("RGB"), centre(p))
                light += np.asarray(add)
        im = Image.fromarray(light.clip(0, 255).astype("uint8")).convert("RGBA")
        sp.draw(im, other, (ox + spots[1][0] * sp.PPT, oy + spots[1][1] * sp.PPT), files)
        im = im.convert("RGB")
        find = sp.find
        sp.find = lambda d, n: blank if n == name else find(d, n)
        rows = [sp.measure(data, files, n) for n in (name, peer)]
    im = im.resize((im.width * 2, im.height * 2), Image.LANCZOS) if im.width < 900 else im
    im.save(out)
    print(sp.report(rows))
    print(f"look: {out}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folder")
    ap.add_argument("--peer", default="crusher")
    ap.add_argument("--full", action="store_true")
    ap.add_argument("--packed", action="store_true")
    a = ap.parse_args()
    if Path(sys.executable).resolve() != PY.resolve():         # the kit's environment has numpy and PIL
        sys.exit(subprocess.call([str(PY), __file__] + sys.argv[1:]))
    folder = ART / a.folder
    config = folder / "workcell.json"
    cfg = json.loads(config.read_text(encoding="utf-8"))
    spec, build = folder / cfg["spec"], folder / "build"
    mod = ART / "mods" / f"{cfg['name']}-preview"
    if not a.packed:
        run([PY, KIT / "tools" / "kit.py", "build", spec], cwd=KIT)
        cell = [PY, ART / "workcell.py", config]
        if a.full:
            run(cell)
            run([PY, KIT / "tools" / "kit.py", "mod", spec, "--mod", mod, "--force-mod"], cwd=KIT)
        else:
            run(cell + ["--quick", "--frames", "1", "1", "--out", build / "draft"])
    show(folder, cfg, mod if a.full or a.packed else None, a.peer, build / f"{cfg['name']}-platform.png")


if __name__ == "__main__":
    main()
