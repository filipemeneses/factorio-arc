"""Draw the mod's logo: art/logo/logo.svg and logo.png (the mod page's header) and thumbnail.png
(the mod portal's 144x144 icon, also written to factorio-arc/thumbnail.png).

Three stripes run along an orbit, bend and drop to the planet, and each lands one of the three bots.
The letters are our own: single heavy strokes on a 100-unit grid, with arches for the A and the N.
The bots are cut out of in-game pictures, so they come whole: legs, body and player colour.

    ../factorio-art/.venv/Scripts/python art/logo/make_logo.py      # needs Pillow and Microsoft Edge
    python tests/run.py portrait                                    # after changing a bot's art, then:
    ... make_logo.py tests/.work/write/script-output/arc-test       # cut the bots out again, and draw
"""
import base64
import io
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ART, ROOT = HERE.parent, HERE.parents[1]
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
INK, BONE = "#07080b", "#efe6d2"
STRIPES = ("#e4572e", "#f2a72e", "#7fc8b8")      # outermost first
BOTS = ("warden", "salvo", "skimmer")

# letter: (width, centre-line path); strokes are 26 wide, clipped to the 100-unit cap height
W = 26
GLYPHS = {
    "O": (92, "M13 38a25 25 0 0 1 25-25h16a25 25 0 0 1 25 25v24a25 25 0 0 1-25 25h-16a25 25 0 0 1-25-25z"),
    "R": (86, "M13 110V13H50a21.5 21.5 0 0 1 0 43H13M44 50L74 112"),
    "B": (86, "M13 13H50a18.5 18.5 0 0 1 0 37H13M50 50h4a18.5 18.5 0 0 1 0 37H13V0"),
    "I": (26, "M13-10V110"),
    "T": (80, "M-5 13H85M40 13V110"),
    "A": (90, "M13 110V45a32 32 0 0 1 64 0V110M13 66H77"),
    "L": (70, "M13-10V87H75"),
    "F": (72, "M13 110V13H77M13 55H64"),
    "U": (90, "M13-10V55a32 32 0 0 0 64 0V-10"),
    "N": (90, "M13 110V45a32 32 0 0 1 64 0V110"),
    "D": (90, "M13 13H40a37 37 0 0 1 0 74H13z"),
    "Y": (90, "M13-10V24a32 32 0 0 0 64 0V-10M45 56V110"),
    " ": (34, ""),
}


def word(text, x, y, size, gap=9):
    k, out, u = size / 100, [], 0
    for c in text:
        w, d = GLYPHS[c]
        if d:
            out.append(f'<svg x="{x + u * k:.2f}" y="{y}" width="{w * k:.2f}" height="{size}" viewBox="0 0 {w} 100">'
                       f'<path d="{d}" fill="none" stroke="{BONE}" stroke-width="{W}" stroke-linejoin="miter"/></svg>')
        u += w + gap
    return "".join(out), (u - gap) * k


def cut(shots):
    """Cut the bots out of the pictures tests/run.py portrait took, into art/logo/bots/: how much of the
    white-to-dark difference of the empty floors is left tells how much a pixel covers. Shadows and
    vapor cover little and are dropped."""
    (HERE / "bots").mkdir(exist_ok=True)
    for name in BOTS:
        load = lambda f: np.asarray(Image.open(Path(shots) / f"{f}.png").convert("RGB")).astype(np.float32) / 255
        white, dark = load(f"{name}-white"), load(f"{name}-dark")
        span = load(f"plate-{name}-white") - load(f"plate-{name}-dark")
        alpha = np.clip(((1 - ((white - dark) / np.maximum(span, 0.05)).mean(-1)) - 0.62) / 0.33, 0, 1)
        rgb = np.clip(np.minimum(white, dark) * 1.2, 0, 1)
        im = Image.fromarray((np.dstack([rgb, alpha]) * 255).astype(np.uint8), "RGBA")
        im.crop(im.getchannel("A").point(lambda v: 255 * (v > 128)).getbbox()).save(HERE / "bots" / f"{name}.png")


def image(im, cx, bottom, width):
    h = width * im.height / im.width
    b = io.BytesIO()
    im.resize((round(width * 2), round(h * 2)), Image.LANCZOS).save(b, "PNG")
    return (f'<image x="{cx - width / 2:.1f}" y="{bottom - h:.1f}" width="{width}" height="{h:.1f}" '
            f'href="data:image/png;base64,{base64.b64encode(b.getvalue()).decode()}"/>')


def stripe(points, colour, width):
    return f'<path d="{points}" fill="none" stroke="{colour}" stroke-width="{width}"/>'


def svg(w, h, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
            f'<rect width="{w}" height="{h}" fill="{INK}"/>{body}</svg>')


def planet(cx, cy, r):
    return (f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="#12171c"/>'
            f'<circle cx="{cx}" cy="{cy}" r="{r - 3}" fill="none" stroke="#33424a" stroke-width="6"/>')


def header(bots):
    a, _ = word("ORBITAL", 90, 84, 132)
    b, _ = word("BOT FOUNDRY", 90, 240, 132)
    out = planet(1180, 2590, 1960)
    size, pitch, y0 = 24, 38, 432
    for i, (x, r) in enumerate(((1432, 126), (1180, 88), (950, 50))):
        y = y0 + i * pitch
        out += stripe(f"M0 {y}H{x - r}a{r} {r} 0 0 1 {r} {r}V{(600, 600, 600)[i]}", STRIPES[i], size)
    out += image(bots["warden"], 1432, 742, 270) + image(bots["salvo"], 1180, 690, 232) + image(bots["skimmer"], 950, 668, 128)
    return svg(1600, 760, out + a + b)


def icon(bots):
    out = planet(330, 1060, 640)
    for i, colour in enumerate(STRIPES):
        r, y, x = 190 - i * 50, 70 + i * 62, 325 - i * 40
        out += stripe(f"M-10 {y}H{x - r}a{r} {r} 0 0 1 {r} {r}V{y + r + 4}", colour, 40)
    return svg(576, 576, out + image(bots["warden"], 300, 560, 500))


def raster(text, w, h, out):
    with tempfile.TemporaryDirectory() as t:
        p = Path(t) / "l.html"
        p.write_text(f'<body style="margin:0;background:{INK}">{text}', encoding="utf-8")
        subprocess.run([EDGE, "--headless", "--disable-gpu", "--hide-scrollbars", f"--user-data-dir={t}/p",
                        f"--window-size={w},{h + 100}", f"--screenshot={out}", p.as_uri()], check=True, capture_output=True, timeout=60)
    Image.open(out).convert("RGB").crop((0, 0, w, h)).save(out, optimize=True)


if __name__ == "__main__":
    if len(sys.argv) > 1:
        cut(sys.argv[1])
    bots = {b: Image.open(HERE / "bots" / f"{b}.png") for b in BOTS}
    h, i = header(bots), icon(bots)
    (HERE / "logo.svg").write_text(h, encoding="utf-8")
    raster(h, 1600, 760, HERE / "logo.png")
    raster(i, 576, 576, HERE / "thumbnail.png")
    Image.open(HERE / "thumbnail.png").convert("RGB").resize((144, 144), Image.LANCZOS).save(
        ROOT / "factorio-arc" / "thumbnail.png", optimize=True)
    for f in ("logo.png", "thumbnail.png"):
        print(f, Image.open(HERE / f).size, (HERE / f).stat().st_size)
