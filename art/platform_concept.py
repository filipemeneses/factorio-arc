"""Concept art for the bot machines in the Space Age platform style, with Gemini's image model.

The first concepts (art/foundry/concept.py, art/assembler/concept.py) dressed the machines like the
bots: dark bronze and cream. Beside the vanilla platform buildings that reads too dark, too square
and too clean. This script asks for the same machines in the platform buildings' own look, with
those buildings as style references, read from the installed game (never saved into the repo):
the thruster, the crusher, a platform cargo bay, and the asteroid collector as the foundry test
photographed it (tests/run.py foundry, if its screenshots are there). Our current render goes along
for the layout and the function, and the bot the machine builds for what is on its work bed.

    ..\\factorio-art\\.venv\\Scripts\\python art/platform_concept.py foundry [--variants a,b,c,d]
    ..\\factorio-art\\.venv\\Scripts\\python art/platform_concept.py assembler [--variants a,b,c]

Gemini directly (GEMINI_API_KEY, a billed key: every image costs), or FAL with --via fal.
Writes art/<machine>/concept/platform-<variant>-<n>.png and platform-sheet.png.
"""
import argparse
import os
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

ART = Path(__file__).resolve().parent
ROOT = ART.parent
sys.path.insert(0, str(ART / "foundry"))
import concept as fc  # noqa: E402  (call, call_fal, on_grey, preview_day)

SA = fc.GAME / "space-age" / "graphics" / "entity"
SHOTS = ROOT / "tests" / ".work" / "write" / "script-output" / "arc-test"

CAMERA = """\
Concept art for a new building in the video game Factorio (2.0, Space Age expansion), painted to be
rebuilt as a 3D model and rendered as a game sprite.

CAMERA AND FRAMING (strict):
- Factorio's game camera: orthographic, looking down at 45 degrees from the south, no perspective.
  The top of the building and its south (front) face are both visible; the east and west faces
  are not seen. Exactly like the attached Factorio sprites.
- One building alone, centred, filling about {fill}% of the frame, on a flat plain mid-grey
  background (#808080). No floor tiles, no other objects, no text, no labels, no UI.
- Its footprint is a square of {tiles} x {tiles} game tiles (each tile about 1 m).
- Sun from the west (left), high up; soft shadow falls to the east (right).
"""

STYLE = """\
STYLE: it must look like it was made by the same artists as the attached Space Age space platform
buildings (the thruster, the crusher, the cargo bay, the asteroid collector) and sit among them on a
space platform without standing out:
- Hull: dirty bone-white / ivory armour plates (#c9c3b4 to #a8a294), with rounded, softly bulging
  edges, panel seams full of grime, scuffs and chipped paint, small rivets. No large flat surfaces:
  plates are broken up, layered and overlapping.
- Between and under the plates, dense dark charcoal machinery (#2a2826 to #45413c): pistons, coil
  springs, small cylinders, junction boxes, vents, gear housings. High contrast between the pale hull
  and the dark mechanical guts, as on the thruster.
- Ribbed, accordion-like flexible hoses in rusty copper-brown snake between parts; bundles of thin
  cables in blue, red, green and white run over the machinery, as on the thruster and crusher.
- Silhouette irregular and organic: asymmetric clusters of rounded volumes, domes, tanks and hoses
  spilling over the edges. Very few long straight edges; nothing looks like a simple box.
- Lights: small green status lamps; the only bright light is a cyan-white welding glow where work
  happens. Realistic pre-rendered 3D, gritty, readable at small size. Not cartoony, not glossy.
"""

MACHINES = {
    "foundry": {
        "tiles": 4, "fill": 70, "bot": ART / "warden" / "preview" / "arc-warden-preview.png",
        "ours": ART / "foundry" / "preview" / "arc-bot-foundry-preview.png",
        "what": """WHAT IT IS:
The "Bot foundry": a 4 x 4 space platform factory that assembles heavy combat robots: the attached
four-legged armoured walker (image 6) and a heavy flying jet drone. Its function and layout are
those of our current version (image 5), which must be redrawn in the platform style:
- an open assembly well in the middle of the roof, where a half-built walker (cream shell, dark
  straps, four legs) sits on a turning cradle;
- two articulated robot arms on the well's rim welding it with small cyan-white laser torches, and
  a laser emitter on a gantry above firing down on it;
- banks of heat-radiator fins on the east and west sides (it lives in space);
- a parts hopper or feeder at the back, a sealed exit door on the south face.
""",
        "designs": {
            "a": "Keep our current layout (image 5) closely: the same square plan, well, gantry, arms, fin banks and door, but rebuilt entirely in the platform style: pale rounded hull plates over dark machinery, hoses and cables everywhere.",
            "b": "A rounder, more organic machine: a bulging pale hull wrapped round a circular assembly well, like the thruster's body, with two arms rising from the well's rim, coolant tanks and coiled hoses clustered at the back corners, radiator fins tucked along the sides.",
            "c": "An open dry dock: two heavy pale hull wings east and west hold the dark machinery and radiator fins; between them a recessed cradle bay with the walker, bridged at the back by a gantry carrying the laser emitter and the two arms.",
            "d": "Design it yourself: the most striking Factorio Space Age platform building you can imagine for an orbital robot weapons factory, keeping the walker in a welding well with robot arms.",
        },
    },
    "assembler": {
        "tiles": 3, "fill": 60, "bot": ART / "skimmer" / "preview" / "arc-skimmer-preview.png",
        "ours": ART / "assembler" / "preview" / "arc-bot-assembler-preview.png",
        "what": """WHAT IT IS:
The "Bot assembler": a small 3 x 3 space platform factory, the little brother of the Bot foundry,
that assembles the attached light flying drone (image 6: four ducted fans round a capsule body) and
ammunition crates. Its function and layout are those of our current version (image 5), redrawn in
the platform style:
- an open work bay in the roof where a half-built drone turns on a turntable;
- ONE articulated robot arm on the bay's rim welding it with a small cyan-white laser torch;
- a cowl over the back with a roof fan, a short radiator fin bank on one side, a small hatch south.
Simpler than the foundry: fewer, bigger forms, but the same platform finish.
""",
        "designs": {
            "a": "Keep our current layout (image 5) closely: the same plan, bay, turntable, arm, cowl, fan and fins, rebuilt entirely in the platform style: pale rounded hull plates over dark machinery, hoses and cables.",
            "b": "A compact rounded pod like a small cousin of the asteroid collector: a pale bulging hull round a recessed work bay, the arm on one shoulder of the hull, hoses and a coolant cylinder at the back.",
            "c": "Design it yourself: the clearest small Factorio Space Age platform building you can imagine that builds one small drone at a time with a single robot arm.",
        },
    },
}


def refs(m):
    out = []
    th = Image.open(SA / "thruster" / "thruster-1.png").crop((0, 0, 264, 542))
    out.append(fc.on_grey(th, 640))
    cr = Image.open(SA / "crusher" / "crusher-vertical.png").crop((0, 0, 140, 194))
    out.append(fc.on_grey(cr, 640))
    out.append(fc.on_grey(Image.open(SA / "cargo-hubs" / "bays" / "platform-cargo-bay-3.png"), 640))
    row = SHOTS / "platform-row2.png"        # zoom 2 (64 px a tile), centred on (-2.5, 25)
    if row.exists():
        im = Image.open(row).convert("RGB")
        x0, y0 = int((-12 + 2.5) * 64 + im.width / 2), int((23 - 25) * 64 + im.height / 2)
        out.append(im.crop((x0, y0, x0 + 5 * 64, y0 + 7 * 64)))
    out.append(fc.preview_day(m["ours"]))
    out.append(fc.preview_day(m["bot"]))
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("machine", choices=sorted(MACHINES))
    ap.add_argument("--variants")
    ap.add_argument("--n", type=int, default=1)
    ap.add_argument("--via", choices=["gemini", "fal"], default="gemini")
    ap.add_argument("--model")
    ap.add_argument("--size", default="2K")
    ap.add_argument("--extra", default="")
    ap.add_argument("--tag", default="", help="suffix for the file names, to keep an earlier run")
    a = ap.parse_args()
    m = MACHINES[a.machine]
    env = "GEMINI_API_KEY" if a.via == "gemini" else "FAL_KEY"
    key = os.environ.get(env)
    if not key:
        sys.exit(f"{env} is not set")
    model = a.model or ("gemini-3-pro-image" if a.via == "gemini" else "fal-ai/nano-banana-pro/edit")
    caller = fc.call if a.via == "gemini" else fc.call_fal
    images = refs(m)
    named = ["the thruster", "the crusher", "a platform cargo bay"] + (["the asteroid collector, as it stands on a platform"] if len(images) == 6 else [])
    note = ("\nThe attached images, in order: " + "; ".join(f"image {i + 1}: {n}" for i, n in enumerate(named))
            + f" (Space Age platform buildings: match their style exactly, do not copy their shapes); image {len(named) + 1}: "
            "our current version of this machine (keep its function and layout, not its dark finish); "
            f"image {len(named) + 2}: the robot it builds.")
    what = m["what"].replace("image 5", f"image {len(named) + 1}").replace("image 6", f"image {len(named) + 2}")
    out = ART / a.machine / "concept"
    out.mkdir(parents=True, exist_ok=True)
    variants = (a.variants or ",".join(m["designs"])).split(",")
    jobs = [(v, i) for v in variants for i in range(a.n)]

    def run(job):
        v, i = job
        prompt = (CAMERA.format(tiles=m["tiles"], fill=m["fill"]) + "\n" + STYLE + "\n" + what
                  + "\nDESIGN:\n" + m["designs"][v].replace("image 5", f"image {len(named) + 1}") + note
                  + (("\n" + a.extra) if a.extra else ""))
        t0 = time.time()
        try:
            im = caller(model, prompt, images, key, a.size)
        except Exception as e:  # report and keep the other variants
            return f"FAILED: {e}"
        p = out / f"platform{a.tag}-{v}-{i}.png"
        im.save(p)
        return f"{p.relative_to(ROOT)}  {im.size[0]}x{im.size[1]}  {time.time() - t0:.0f}s"

    with ThreadPoolExecutor(max_workers=4) as ex:
        for job, res in zip(jobs, ex.map(run, jobs)):
            print(job, res, flush=True)
    done = [out / f"platform{a.tag}-{v}-0.png" for v in variants if (out / f"platform{a.tag}-{v}-0.png").exists()]
    if done:
        tiles = [Image.open(p).convert("RGB").resize((768, 768), Image.LANCZOS) for p in done]
        sheet = Image.new("RGB", (768 * len(tiles), 768), (128, 128, 128))
        for k, t in enumerate(tiles):
            sheet.paste(t, (768 * k, 0))
        sheet.save(out / f"platform{a.tag}-sheet.png")
        print("sheet:", (out / f"platform{a.tag}-sheet.png").relative_to(ROOT))


if __name__ == "__main__":
    main()
