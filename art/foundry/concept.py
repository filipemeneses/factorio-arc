"""Concept art for the Bot foundry, made with a Gemini image model (Nano Banana Pro on FAL by default).

Sends one prompt per variant, with style references: the Warden and Salvo previews (the bots it
builds) and two vanilla Space Age buildings read from the installed game (sent as references only,
never saved into the repo). Writes art/foundry/concept/<variant>-<n>.png.

    ..\\factorio-art\\.venv\\Scripts\\python art/foundry/concept.py [--variants a,b,c,d] [--model M] [--n 1]
"""
import argparse
import base64
import io
import json
import os
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
ART = HERE.parent
GAME = Path(os.environ.get("FACTORIO_DATA", r"D:\SteamLibrary\steamapps\common\Factorio\data"))
API = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"

BASE = """\
Concept art for a new building in the video game Factorio (2.0, Space Age expansion), painted to be
rebuilt as a 3D model and rendered as a game sprite.

CAMERA AND FRAMING (strict):
- Factorio's game camera: orthographic, looking down at 45 degrees from the south, no perspective.
  The top of the building and its south (front) face are both visible; the east and west faces
  are not seen. Like the attached Factorio reference sprites.
- One building alone, centred, filling about 70% of the frame, on a flat plain mid-grey background
  (#808080). No ground, no platform tiles, no other objects, no text, no labels, no UI.
- Its footprint is a square of 4 x 4 game tiles (each tile about 1 m), so the top outline is square.
- Sun from the west (left), high up; soft shadow falls to the east (right). Strong ambient light.

WHAT IT IS:
The "Bot foundry": an automated factory that only exists on a space platform (a spaceship in
orbit). It assembles hostile-looking combat drones (the attached robots: a four-legged armoured
walker and a flying drone with four jet pods). It takes in processed parts and outputs finished
robots to be dropped onto the planet below. It is a heavy, industrial, menacing machine, not a
clean sci-fi lab: a weapons factory welded onto a ship's deck.

FINISH (match the attached robots exactly):
- Dark bronze gunmetal steel panels (#48433b), near-black steel recesses and pivots (#23201d),
  bare steel on pins, bolts and rods. Streaked, dusty, chipped edges, sharp chamfers, hydraulic rods.
- A few panels in a pale tan/cream paint (#c9a06a), like the robots' cowls: this is the team colour.
- Small warm amber or white status lamps. Bright welding light only where work happens.
- Factorio's look: realistic pre-rendered 3D, gritty, dense mechanical detail that still reads at
  small size, dark overall with warm tones. Not cartoony, not glossy, no neon.

DESIGN:
{design}
"""

DESIGNS = {
    "a": """An open assembly bay: the centre of the roof is a deep square pit, and in it a half-built
four-legged walker robot sits in a clamping cradle. A heavy gantry spans the pit east to west
carrying two articulated robot arms, one welding (a small bright spark). Around the pit, thick
armoured walls; on the east and west sides, banks of heat-radiator fins for space. A parts hopper
at the north-west corner, an armoured exit door on the south face with a hazard-striped lip.
Tan team-colour panels on the four corner blocks.""",
    "b": """A squat armoured octagonal clamshell press: two huge curved armour doors on the roof, slightly
parted, show a glowing assembly chamber inside where robot arms work on a drone shell. A ring of
bolts and hydraulic rams holds the doors. Four corner pylons carry radiator fins and amber lamps.
A rectangular output hatch on the south face. Tan team-colour bands on the doors.""",
    "c": """A long armoured assembly tunnel running north to south, with a raised spine on top carrying
a travelling gantry crane with two arms. Through a large open slot in the roof you see three drones
in a row at different stages of assembly. Big radiator fin banks along both sides, cable trays and
hydraulic hoses. The finished robot leaves through a heavy shuttered door on the south face.
Tan team-colour plates on the spine.""",
    "d": """Design it yourself: the most striking, readable Factorio building you can imagine for an
orbital robot weapons foundry, using the finish above. It must show at a glance that it builds
combat robots (a visible robot in progress, arms or a cradle), that it is spaceborne (radiator
fins, docking clamps, thruster-style details, sealed hatches) and that it is heavy industry.""",
}


def crop_alpha(im, pad=6):
    im = im.convert("RGBA")
    box = im.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    if box:
        x0, y0, x1, y1 = box
        im = im.crop((max(0, x0 - pad), max(0, y0 - pad), x1 + pad, y1 + pad))
    return im


def on_grey(im, size=512):
    im = crop_alpha(im)
    im.thumbnail((size - 32, size - 32), Image.LANCZOS)
    bg = Image.new("RGBA", (size, size), (128, 128, 128, 255))
    bg.alpha_composite(im, ((size - im.width) // 2, (size - im.height) // 2))
    return bg.convert("RGB")


def preview_day(path):
    """The kit's preview: day on the left half, night on the right. Keep the day half's subject."""
    im = Image.open(path).convert("RGB")
    day = im.crop((0, 0, im.width // 2, im.height))
    return day


def refs():
    out = []
    out.append(preview_day(ART / "warden" / "preview" / "arc-warden-preview.png"))
    out.append(preview_day(ART / "salvo" / "preview" / "fa-salvo-preview.png"))
    sa = GAME / "space-age" / "graphics" / "entity"
    crusher = Image.open(sa / "crusher" / "crusher-vertical.png")
    out.append(on_grey(crusher.crop((0, 0, 140, 194))))       # the first frame of an 8-wide sheet
    found = Image.open(sa / "foundry" / "foundry-base.png")
    out.append(on_grey(found))
    return out


def call(model, prompt, images, key, size, timeout=300, retries=2):
    parts = [{"text": prompt}]
    for im in images:
        buf = io.BytesIO()
        im.save(buf, "PNG")
        parts.append({"inline_data": {"mime_type": "image/png", "data": base64.b64encode(buf.getvalue()).decode()}})
    body = {"contents": [{"role": "user", "parts": parts}],
            "generationConfig": {"responseModalities": ["IMAGE", "TEXT"],
                                 "imageConfig": {"aspectRatio": "1:1", "imageSize": size}}}
    req = urllib.request.Request(API.format(model=model), data=json.dumps(body).encode(),
                                 headers={"x-goog-api-key": key, "Content-Type": "application/json"})
    for attempt in range(retries + 1):
        try:
            with urllib.request.urlopen(req, timeout=timeout) as r:
                res = json.load(r)
            break
        except urllib.error.HTTPError as e:
            msg = e.read().decode(errors="replace")[:400]
            if e.code in (429, 500, 503) and attempt < retries:
                time.sleep(10 * (attempt + 1))
                continue
            raise RuntimeError(f"Gemini HTTP {e.code}: {msg}") from None
    for cand in res.get("candidates", []):
        for p in cand.get("content", {}).get("parts", []):
            data = p.get("inlineData") or p.get("inline_data")
            if data:
                return Image.open(io.BytesIO(base64.b64decode(data["data"]))).convert("RGB")
    text = " ".join(p.get("text", "") for c in res.get("candidates", []) for p in c.get("content", {}).get("parts", []))
    raise RuntimeError(f"no image: {text[:300] or json.dumps(res)[:300]}")


def call_fal(model, prompt, images, key, size, timeout=600):
    """Gemini's image model as FAL hosts it (Nano Banana Pro), through FAL's queue."""
    urls = []
    for im in images:
        buf = io.BytesIO()
        im.save(buf, "PNG")
        urls.append("data:image/png;base64," + base64.b64encode(buf.getvalue()).decode())
    body = {"prompt": prompt, "image_urls": urls, "num_images": 1, "aspect_ratio": "1:1",
            "resolution": size, "output_format": "png"}
    hdr = {"Authorization": f"Key {key}", "Content-Type": "application/json"}

    def req(url, data=None):
        r = urllib.request.Request(url, data=json.dumps(data).encode() if data is not None else None, headers=hdr)
        try:
            with urllib.request.urlopen(r, timeout=120) as res:
                return json.load(res)
        except urllib.error.HTTPError as e:
            raise RuntimeError(f"FAL HTTP {e.code}: {e.read().decode(errors='replace')[:400]}") from None

    job = req(f"https://queue.fal.run/{model}", body)
    t0 = time.time()
    while True:
        st = req(job["status_url"])
        if st.get("status") == "COMPLETED":
            break
        if time.time() - t0 > timeout:
            raise RuntimeError("FAL timed out")
        time.sleep(3)
    res = req(job["response_url"])
    imgs = res.get("images") or []
    if not imgs:
        raise RuntimeError(f"no image: {json.dumps(res)[:300]}")
    with urllib.request.urlopen(imgs[0]["url"], timeout=120) as r:
        return Image.open(io.BytesIO(r.read())).convert("RGB")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--variants", default="a,b,c,d")
    ap.add_argument("--n", type=int, default=1, help="images per variant")
    ap.add_argument("--via", choices=["fal", "gemini"], default="fal",
                    help="fal (FAL_KEY; default) or Google's API directly (GEMINI_API_KEY, needs a paid tier)")
    ap.add_argument("--model", help="default: fal-ai/nano-banana-pro/edit on FAL, gemini-3-pro-image on Google")
    ap.add_argument("--size", default="2K")
    ap.add_argument("--extra", default="", help="text added to every prompt")
    ap.add_argument("--tag", default="", help="suffix for the file names")
    a = ap.parse_args()
    env = "FAL_KEY" if a.via == "fal" else "GEMINI_API_KEY"
    key = os.environ.get(env)
    if not key:
        sys.exit(f"{env} is not set")
    a.model = a.model or ("fal-ai/nano-banana-pro/edit" if a.via == "fal" else "gemini-3-pro-image")
    caller = call_fal if a.via == "fal" else call
    images = refs()
    out = HERE / "concept"
    out.mkdir(exist_ok=True)
    note = ("\nThe attached images are references only. Image 1: the four-legged walker robot this "
            "foundry builds. Image 2: the flying jet drone it builds. Images 3 and 4: vanilla Factorio "
            "Space Age buildings, for the camera angle, scale of detail and rendering style only: "
            "do not copy their shapes.")
    jobs = [(v, i) for v in a.variants.split(",") for i in range(a.n)]

    def run(job):
        v, i = job
        prompt = BASE.format(design=DESIGNS[v]) + note + (("\n" + a.extra) if a.extra else "")
        t0 = time.time()
        im = caller(a.model, prompt, images, key, a.size)
        p = out / f"{v}{a.tag}-{i}.png"
        im.save(p)
        return f"{p.relative_to(ART.parent)}  {im.size[0]}x{im.size[1]}  {time.time() - t0:.0f}s"

    with ThreadPoolExecutor(max_workers=4) as ex:
        for job, res in zip(jobs, ex.map(lambda j: _safe(run, j), jobs)):
            print(job, res, flush=True)


def _safe(fn, job):
    try:
        return fn(job)
    except Exception as e:  # report and keep the other variants
        return f"FAILED: {e}"


if __name__ == "__main__":
    main()
