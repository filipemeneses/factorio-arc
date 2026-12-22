"""Copy a machine's packed art into the mod: the preview mod's sprite sheets (png and lua), its icon,
and the timeline art/workcell.py wrote, into factorio-arc/graphics/entity/<name>/. The preview mod's
own graphics.lua (the kit's wiring) is left out: the mod's prototype builds its graphics_set.

    python art/install.py arc-bot-foundry
    python art/install.py arc-bot-assembler
    python art/install.py arc-drop-bay
    python art/install.py arc-command-uplink
"""
import shutil
import sys
from pathlib import Path

ART = Path(__file__).resolve().parent
ROOT = ART.parent


def install(name):
    src = ART / "mods" / f"{name}-preview" / "graphics" / "entity" / name
    dst = ROOT / "factorio-arc" / "graphics" / "entity" / name
    if not src.is_dir():
        sys.exit(f"{src} is missing: pack the machine first (kit.py pack, or art/workcell.py)")
    dst.mkdir(parents=True, exist_ok=True)
    copied = []
    for f in sorted(src.iterdir()):
        if f.stem == "arc-drop-bay-anim":      # the bay has no working parts: a stray sliver, never drawn
            continue
        if f.suffix in (".png", ".lua") and not f.name.endswith("-graphics.lua"):
            shutil.copy2(f, dst / f.name)
            copied.append(f.name)
    timelines = [p for p in ART.glob(f"*/build/{name}-timeline.lua")]
    if timelines and '{frame' in timelines[0].read_text(encoding="utf-8"):      # a machine with robots
        shutil.copy2(timelines[0], dst / timelines[0].name)
        copied.append(timelines[0].name)
    print(f"{dst.relative_to(ROOT)}: " + ", ".join(copied))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    install(sys.argv[1])
