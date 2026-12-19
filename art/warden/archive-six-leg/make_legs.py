"""Draw the Warden's leg sprites: graphics/entity/arc-warden/legs/*.png in the mod.

A spider leg is drawn as two vertical strips the engine turns along each leg segment: the upper part
(hip to knee) and the lower part (knee to foot), each a top end, a stretchable middle and a bottom
end, plus a knee cap. Each file stacks rows as vanilla's do: the lit sprite, its shadow (a black
silhouette) and, where a part has armour, the player-colour mask (greyscale, drawn tinted on top).
Sizes and the joint points follow vanilla's spidertron leg sheets, so its leg lengths and offsets
still fit; the look is our own: a dark steel hip actuator, a broad armoured thigh plate in the
player colour, a round armoured knee, a hydraulic shin with a hose and bands, and a broad clawed
foot pad. Light comes from the upper left, as on the torso.

Everything is drawn 4x larger and scaled down, for clean edges.

    python make_legs.py [MOD_FOLDER]     # default: ../../factorio-arc
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SS = 4                                    # supersampling
STEEL = (78, 80, 82)
STEEL_DARK = (44, 45, 47)
CHROME = (176, 180, 184)
HOSE = (36, 34, 32)
BRASS = (150, 118, 64)
PLATE = (196, 196, 192)                   # armour under the mask: grey, mostly covered by the tint
LIGHT = (-0.55, -0.45, 0.7)               # towards the light: left, up, out of the screen
MASK_AMBIENT = 0.15                       # a flat plate's mask comes out near 180 of 255


def _norm(v):
    n = math.sqrt(sum(c * c for c in v))
    return tuple(c / n for c in v)


L = _norm(LIGHT)


def shade(color, normal, spec=0.25, ambient=0.38):
    """Lambert plus a small highlight for a surface normal (x right, y down, z out of the screen)."""
    n = _norm(normal)
    d = max(0.0, n[0] * L[0] + n[1] * L[1] + n[2] * L[2])
    h = _norm((L[0], L[1], L[2] + 1))
    s = max(0.0, n[0] * h[0] + n[1] * h[1] + n[2] * h[2]) ** 24 * spec
    return tuple(max(0, min(255, int(c * (ambient + 0.8 * d) + 255 * s))) for c in color)


class Canvas:
    """One sprite drawn at SS times its size: colour, mask (greyscale) and a coverage alpha."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.rgb = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
        self.mask = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.rgb)
        self.m = ImageDraw.Draw(self.mask)

    def s(self, *v):
        return [c * SS for c in v]

    # --- primitives in sprite pixels ---------------------------------------------------------
    def cylinder_v(self, cx, y0, y1, r, color, masked=False, bands=()):
        """A cylinder along the strip (vertical), shaded across its width."""
        for i in range(int(2 * r * SS)):
            u = (i + 0.5) / SS - r                     # -r..r across
            nx = u / r
            col = shade(color, (nx, 0, math.sqrt(max(0.0, 1 - nx * nx))))
            x = cx * SS - r * SS + i
            self.d.line([(x, y0 * SS), (x, y1 * SS)], fill=col + (255,))
            if masked:
                g = shade((255, 255, 255), (nx, 0, math.sqrt(max(0.0, 1 - nx * nx))), spec=0.05, ambient=MASK_AMBIENT)
                self.m.line([(x, y0 * SS), (x, y1 * SS)], fill=(g[0], g[0], g[0], 255))
        for by in bands:
            self.band(cx, by, r + 0.6, 2.2, STEEL_DARK)

    def band(self, cx, y, r, h, color):
        for i in range(int(2 * r * SS)):
            u = (i + 0.5) / SS - r
            nx = u / r
            col = shade(color, (nx, -0.2, math.sqrt(max(0.0, 1 - nx * nx))), spec=0.5)
            x = cx * SS - r * SS + i
            self.d.line([(x, (y - h / 2) * SS), (x, (y + h / 2) * SS)], fill=col + (255,))
            self.m.line([(x, (y - h / 2) * SS), (x, (y + h / 2) * SS)], fill=(0, 0, 0, 0))

    def plate(self, x0, y0, x1, y1, color, bevel=3.0, masked=False, groove=True):
        """A flat armour plate with bevelled edges; lit from the upper left."""
        b = bevel
        faces = [
            ([(x0, y0), (x1, y0), (x1 - b, y0 + b), (x0 + b, y0 + b)], (0, -0.7, 0.7)),     # top bevel
            ([(x0, y1), (x1, y1), (x1 - b, y1 - b), (x0 + b, y1 - b)], (0, 0.7, 0.7)),      # bottom bevel
            ([(x0, y0), (x0 + b, y0 + b), (x0 + b, y1 - b), (x0, y1)], (-0.7, 0, 0.7)),     # left bevel
            ([(x1, y0), (x1 - b, y0 + b), (x1 - b, y1 - b), (x1, y1)], (0.7, 0, 0.7)),      # right bevel
            ([(x0 + b, y0 + b), (x1 - b, y0 + b), (x1 - b, y1 - b), (x0 + b, y1 - b)], (0, 0, 1)),
        ]
        for poly, n in faces:
            pts = [(px * SS, py * SS) for px, py in poly]
            self.d.polygon(pts, fill=shade(color, n, spec=0.15) + (255,))
            if masked:
                g = shade((255, 255, 255), n, spec=0.05, ambient=MASK_AMBIENT)[0]
                self.m.polygon(pts, fill=(g, g, g, 255))
        if groove:
            cx = (x0 + x1) / 2
            self.d.line(self.s(cx, y0 + b, cx, y1 - b), fill=STEEL_DARK + (255,), width=SS)
            self.m.line(self.s(cx, y0 + b, cx, y1 - b), fill=(0, 0, 0, 0), width=SS)

    def disc(self, cx, cy, r, color, masked=False, rim=None):
        steps = int(2 * r * SS)
        for j in range(steps):
            for i in range(steps):
                u, v = (i + 0.5) / SS - r, (j + 0.5) / SS - r
                if u * u + v * v > r * r:
                    continue
                nx, ny = u / r * 0.8, v / r * 0.8
                n = (nx, ny, math.sqrt(max(0.0, 1 - nx * nx - ny * ny)))
                p = (int(cx * SS - r * SS + i), int(cy * SS - r * SS + j))
                if not (0 <= p[0] < self.rgb.width and 0 <= p[1] < self.rgb.height):
                    continue
                self.rgb.putpixel(p, shade(color, n, spec=0.35) + (255,))
                if masked:
                    g = shade((255, 255, 255), n, spec=0.05, ambient=MASK_AMBIENT)[0]
                    self.mask.putpixel(p, (g, g, g, 255))
        if rim:
            self.d.ellipse(self.s(cx - r, cy - r, cx + r, cy + r), outline=rim + (255,), width=int(1.2 * SS))

    def bolt(self, cx, cy, r=1.4):
        self.disc(cx, cy, r, CHROME)
        self.m.ellipse(self.s(cx - r, cy - r, cx + r, cy + r), fill=(0, 0, 0, 0))

    def poly(self, pts, color, normal=(0, 0, 1), masked=False):
        p = [(x * SS, y * SS) for x, y in pts]
        self.d.polygon(p, fill=shade(color, normal, spec=0.15) + (255,))
        if masked:
            g = shade((255, 255, 255), normal, spec=0.05, ambient=0.55)[0]
            self.m.polygon(p, fill=(g, g, g, 255))

    def hose(self, pts, r=1.6):
        self.d.line([(x * SS, y * SS) for x, y in pts], fill=HOSE + (255,), width=int(2 * r * SS))
        self.d.line([((x - r * 0.4) * SS, y * SS) for x, y in pts], fill=(70, 66, 60, 255), width=max(1, int(0.6 * SS)))

    # --- output --------------------------------------------------------------------------------
    def rows(self, with_mask):
        size = (self.w, self.h)
        main = weather(self.rgb.resize(size, Image.LANCZOS), seed=self.w * 1000 + self.h)
        alpha = main.getchannel("A")
        shadow = Image.new("RGBA", size, (0, 0, 0, 0))
        shadow.putalpha(alpha.filter(ImageFilter.GaussianBlur(0.4)))
        out = [main, shadow]
        if with_mask:
            m = weather(self.mask.resize(size, Image.LANCZOS), seed=self.w * 1000 + self.h + 1, edge=0.0)
            out.append(m)
        return out


def weather(im, seed, grain=0.08, edge=0.3):
    """Grime and wear: a soft multiplicative noise, and edges darkened where the silhouette ends."""
    rng = np.random.default_rng(seed)
    a = np.asarray(im).astype(np.float32)
    noise = Image.fromarray((rng.random(a.shape[:2]) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))
    n = np.asarray(noise).astype(np.float32) / 255.0
    f = 1.0 + grain * (n - 0.5) * 2.0
    if edge:
        inner = np.asarray(im.getchannel("A").filter(ImageFilter.MinFilter(3))).astype(np.float32) / 255.0
        f *= 1.0 - edge * (a[..., 3] / 255.0 - inner).clip(0, 1)
    a[..., :3] = (a[..., :3] * f[..., None]).clip(0, 255)
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def stack(rows):
    w, h = rows[0].size
    sheet = Image.new("RGBA", (w, h * len(rows)), (0, 0, 0, 0))
    for i, r in enumerate(rows):
        sheet.alpha_composite(r, (0, i * h))
    return sheet


# --- the pieces: (file, width, height, has mask, draw) -------------------------------------------
# Joint points follow vanilla: the upper top end's hip pivot sits 7 px below its top, the lower top
# end's knee pivot 10 px below its top, the foot point 4 px above the foot's bottom.

def upper_top(c):          # 48x86: hip actuator, then the top of the thigh plate
    c.plate(9, 22, 39, 86, PLATE, bevel=3, masked=True)
    c.cylinder_v(24, 2, 30, 15, STEEL, bands=(6, 26))
    c.disc(24, 10, 9, STEEL_DARK, rim=(28, 28, 30))
    c.disc(24, 10, 4, CHROME)
    for y in (40, 62, 82):
        c.bolt(13, y)
        c.bolt(35, y)


def upper_middle(c):       # 80x256 at half the scale: the armoured thigh
    c.cylinder_v(40, 0, 256, 26, STEEL_DARK)
    c.plate(12, -8, 68, 264, PLATE, bevel=6, masked=True)
    for y in range(24, 256, 64):
        c.bolt(19, y, 2.6)
        c.bolt(61, y, 2.6)


def upper_bottom(c):       # 44x58: knee clevis below the plate's end
    c.poly([(6, 0), (38, 0), (32, 34), (12, 34)], PLATE, (0, 0.3, 0.95), masked=True)
    c.poly([(6, 0), (38, 0), (38, 3), (6, 3)], STEEL_DARK)
    c.poly([(12, 30), (20, 30), (19, 52), (13, 50)], STEEL, (-0.6, 0, 0.8))
    c.poly([(24, 30), (32, 30), (31, 50), (25, 52)], STEEL, (0.6, 0, 0.8))
    c.disc(22, 47, 6, STEEL_DARK, rim=(28, 28, 30))
    c.bolt(22, 47, 2)


def joint(c):              # 30x32: the armoured knee cap
    c.disc(15, 16, 13, PLATE, masked=True, rim=STEEL_DARK)
    c.disc(15, 16, 5, STEEL_DARK)
    c.bolt(15, 16, 2.2)


def lower_top(c):          # 48x98: knee housing and the hydraulic cylinder's head
    c.cylinder_v(24, 16, 98, 12, STEEL, bands=(34, 60, 86))
    c.poly([(8, 2), (40, 2), (38, 26), (10, 26)], STEEL_DARK, (0, -0.2, 0.98))
    c.disc(24, 10, 8, STEEL, rim=(28, 28, 30))
    c.bolt(24, 10, 2.4)
    c.plate(11, 26, 37, 44, PLATE, bevel=2.5, masked=True, groove=False)
    c.hose([(36, 20), (37, 60), (35, 98)])


def lower_middle(c):       # 56x384 at half the scale: the shin, a banded hydraulic cylinder and a hose
    c.cylinder_v(28, 0, 384, 20, STEEL, bands=(48, 144, 240, 336))
    c.hose([(48, 0), (48, 384)], r=3.2)


def lower_bottom(c):       # 52x92: chrome rod into the ankle and the broad clawed foot pad
    c.cylinder_v(26, 0, 46, 7, CHROME)
    c.cylinder_v(26, 0, 6, 12, STEEL, bands=(3,))
    c.disc(26, 52, 9, STEEL_DARK, rim=(28, 28, 30))
    c.bolt(26, 52, 2.4)
    c.poly([(8, 66), (44, 66), (50, 82), (2, 82)], STEEL, (0, -0.5, 0.86))
    c.poly([(2, 82), (50, 82), (48, 88), (4, 88)], STEEL_DARK, (0, 0.8, 0.6))
    c.plate(14, 58, 38, 70, PLATE, bevel=2, masked=True, groove=False)
    for x in (6, 26, 46):
        c.poly([(x - 3, 86), (x + 3, 86), (x, 92)], CHROME, (0, 0.6, 0.8))


PIECES = [
    ("arc-warden-leg-upper-top", 48, 86, True, upper_top),
    ("arc-warden-leg-upper-middle", 80, 256, True, upper_middle),
    ("arc-warden-leg-upper-bottom", 44, 58, True, upper_bottom),
    ("arc-warden-leg-joint", 30, 32, True, joint),
    ("arc-warden-leg-lower-top", 48, 98, True, lower_top),
    ("arc-warden-leg-lower-middle", 56, 384, False, lower_middle),
    ("arc-warden-leg-lower-bottom", 52, 92, True, lower_bottom),
]


def main():
    mod = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / "factorio-arc"
    out = mod / "graphics" / "entity" / "arc-warden" / "legs"
    out.mkdir(parents=True, exist_ok=True)
    for name, w, h, masked, draw in PIECES:
        c = Canvas(w, h)
        draw(c)
        sheet = stack(c.rows(masked))
        sheet.save(out / f"{name}.png", optimize=True)
        print(f"{name}.png {sheet.size[0]}x{sheet.size[1]}")


if __name__ == "__main__":
    main()
