"""Concept art for the Bot assembler (the 3x3 sibling of the Bot foundry), made with Nano Banana
Pro on FAL, as art/foundry/concept.py makes the foundry's (its FAL and Gemini callers are reused).

References: the Bot foundry's preview (its big sibling: same finish, same family), the Skimmer's
preview (the drone it builds) and the vanilla assembling machine 3 (read from the installed game for
the camera and scale only, never saved into the repo). Writes art/assembler/concept/<variant>-<n>.png.

    ..\\factorio-art\\.venv\\Scripts\\python art/assembler/concept.py [--variants a,b,c,d] [--n 1]
"""
import argparse
import os
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
ART = HERE.parent
sys.path.insert(0, str(ART / "foundry"))
import concept as fc  # noqa: E402  (the foundry's concept script: call_fal, call, on_grey, preview_day)

BASE = """\
Concept art for a new building in the video game Factorio (2.0, Space Age expansion), painted to be
rebuilt as a 3D model and rendered as a game sprite.

CAMERA AND FRAMING (strict):
- Factorio's game camera: orthographic, looking down at 45 degrees from the south, no perspective.
  The top of the building and its south (front) face are both visible; the east and west faces
  are not seen. Like the attached Factorio reference sprites.
- One building alone, centred, filling about 60% of the frame, on a flat plain mid-grey background
  (#808080). No ground, no platform tiles, no other objects, no text, no labels, no UI.
- Its footprint is a square of 3 x 3 game tiles (each tile about 1 m), so the top outline is square.
  It is a small machine, the size of Factorio's assembling machine.
- Sun from the west (left), high up; soft shadow falls to the east (right). Strong ambient light.

WHAT IT IS:
The "Bot assembler": the small, simple sibling of the attached "Bot foundry" (image 1), built on a
space platform (a spaceship in orbit). It assembles the attached small flying drone (image 2, a
light gun drone with ducted fans) and ammunition crates. It is compact and workmanlike: fewer
parts than the foundry, bigger simpler shapes, but clearly the same family and the same factory.

FINISH (match the attached foundry exactly):
- Dark bronze gunmetal steel panels (#48433b), near-black steel recesses and pivots (#23201d),
  bare steel on pins, bolts and rods. Streaked, dusty, chipped edges, chamfered corners.
- A few panels in pale tan/cream paint (#c9a06a), the team colour. Burnt orange (#b0662c) only on
  the robot arm.
- Small amber, green or red status lamps. A cyan-white welding spark only where work happens.
- Factorio's look: realistic pre-rendered 3D, gritty, readable at small size, dark overall with
  warm tones. Not cartoony, not glossy, no neon.

DESIGN:
{design}
"""

DESIGNS = {
    "a": """A chamfered armoured block with a round open work bay in its roof. In the bay, a small
drone sits on a turntable while ONE articulated burnt-orange robot arm, rooted on the bay's rim,
welds it (a small cyan-white spark). A cream armour cowl over the north half of the roof, one
roof fan, a short radiator fin bank on the east side, a small hatch with a hazard-striped sill on
the south face.""",
    "b": """A compact armoured press: a square base with a cream hood on the north side that overhangs
a recessed work bed. Under the hood, two short burnt-orange robot arms work on a drone held in a
clamp. A coolant tank lies across the back. Simple big shapes, chamfered edges, a hazard-striped
loading lip on the south face.""",
    "c": """A squat octagonal module: a raised ring wall around an open circular assembly well, with a
small gantry across the well carrying one welding arm over a drone being assembled. A stubby
radiator panel on each side, a cream band round the ring wall, one antenna on a corner.""",
    "d": """Design it yourself: the clearest, simplest Factorio building you can imagine that is
obviously the little brother of the attached Bot foundry: the same finish and the same parts
language (open assembly bay, robot arm, radiator fins, cream armour, hazard sill), with half the
parts, building one small flying drone at a time.""",
}


def refs():
    out = [fc.preview_day(ART / "foundry" / "preview" / "arc-bot-foundry-preview.png"),
           fc.preview_day(ART / "skimmer" / "preview" / "arc-skimmer-preview.png")]
    am3 = Image.open(fc.GAME / "base" / "graphics" / "entity" / "assembling-machine-3" / "assembling-machine-3-base.png")
    out.append(fc.on_grey(am3.crop((0, 0, am3.width // 8, am3.height // 4))))   # its first frame
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--variants", default="a,b,c,d")
    ap.add_argument("--n", type=int, default=1, help="images per variant")
    ap.add_argument("--model", default="fal-ai/nano-banana-pro/edit")
    ap.add_argument("--size", default="2K")
    ap.add_argument("--extra", default="", help="text added to every prompt")
    ap.add_argument("--tag", default="", help="suffix for the file names")
    a = ap.parse_args()
    key = os.environ.get("FAL_KEY")
    if not key:
        sys.exit("FAL_KEY is not set")
    images = refs()
    out = HERE / "concept"
    out.mkdir(exist_ok=True)
    note = ("\nThe attached images are references only. Image 1: the Bot foundry, this machine's big "
            "sibling: match its finish and parts language. Image 2: the small flying drone this "
            "machine builds. Image 3: Factorio's assembling machine, for the size, camera angle and "
            "rendering style only: do not copy its shape.")
    jobs = [(v, i) for v in a.variants.split(",") for i in range(a.n)]

    def run(job):
        v, i = job
        t0 = time.time()
        try:
            im = fc.call_fal(a.model, BASE.format(design=DESIGNS[v]) + note + (("\n" + a.extra) if a.extra else ""),
                             images, key, a.size)
        except Exception as e:  # report and keep the other variants
            return f"FAILED: {e}"
        p = out / f"{v}{a.tag}-{i}.png"
        im.save(p)
        return f"{p.relative_to(ART.parent)}  {im.size[0]}x{im.size[1]}  {time.time() - t0:.0f}s"

    with ThreadPoolExecutor(max_workers=4) as ex:
        for job, res in zip(jobs, ex.map(run, jobs)):
            print(job, res, flush=True)


if __name__ == "__main__":
    main()
