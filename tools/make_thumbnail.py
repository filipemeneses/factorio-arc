# Build the mod portal thumbnail (144x144) from the Skimmer's own sprite sheets: a wing of three,
# two rogue-red ones behind a player-coloured one, on a dark sky.
import sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter
src, out = sys.argv[1], sys.argv[2]

def cell(name, w, h, row, col=0):
    sheet = name
    return sheet.crop((col * w, row * h, col * w + w, row * h + h))

main1 = Image.open(f"{src}/arc-skimmer-main-1.png").convert("RGBA")
mask = Image.open(f"{src}/arc-skimmer-mask.png").convert("LA")
glow = Image.open(f"{src}/arc-skimmer-glow.png").convert("RGB")
shadow = Image.open(f"{src}/arc-skimmer-shadow.png").convert("LA")

def drone(direction, tint):
    W = 360
    canvas = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    cx, cy = W // 2, W // 2
    def paste(img, shift):
        x = cx + shift[0] - img.width // 2
        y = cy + shift[1] - img.height // 2
        layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
        layer.paste(img, (x, y), img)
        return layer
    # mask: luminance x tint, its own alpha
    m = cell(mask, 152, 118, direction)
    l, a = m.split()
    r = l.point(lambda v: int(v * tint[0])); g = l.point(lambda v: int(v * tint[1])); b = l.point(lambda v: int(v * tint[2]))
    tinted = Image.merge("RGBA", (r, g, b, a))
    body = cell(main1, 154, 144, direction, 0)
    gl = cell(glow, 148, 116, direction)
    out = Image.alpha_composite(canvas, paste(body, (0, -17)))
    # the mask colours the body: multiply by the tint where the mask is, scaled by its alpha
    ml = paste(tinted, (0, -30))
    tint_rgb = Image.new("RGB", (W, W), tuple(int(255 * c) for c in tint))
    mult = ImageChops.multiply(out.convert("RGB"), tint_rgb)
    strength = ImageChops.multiply(ml.split()[3], ml.convert("L").point(lambda v: min(255, v * 2)))
    rgb = Image.composite(mult, out.convert("RGB"), strength)
    out = Image.merge("RGBA", (*rgb.split(), out.split()[3]))
    glow_layer = Image.new("RGB", (W, W), (0, 0, 0))
    glow_layer.paste(gl, (cx - gl.width // 2, cy - 27 - gl.height // 2))
    rgb = ImageChops.add(out.convert("RGB"), ImageChops.multiply(glow_layer, Image.merge("RGB", [out.split()[3]] * 3)))
    out = Image.merge("RGBA", (*rgb.split(), out.split()[3]))
    return out.crop(out.getbbox())

# sky: dark blue-grey radial gradient
S = 576
bg = Image.new("RGB", (S, S))
d = ImageDraw.Draw(bg)
for i in range(S // 2, 0, -2):
    t = i / (S / 2)
    c = (int(18 + 30 * (1 - t)), int(22 + 34 * (1 - t)), int(30 + 46 * (1 - t)))
    d.ellipse((S // 2 - i * 1.3, S // 2 - i * 1.3 + 40, S // 2 + i * 1.3, S // 2 + i * 1.3 + 40), fill=c)
bg = bg.filter(ImageFilter.GaussianBlur(6)).convert("RGBA")

tint = (0.87, 0.50, 0.13)          # Factorio's default player colour
# direction 8 of 64 = heading north-east
rogue = (0.85, 0.12, 0.1)          # the rogue force's colour
for scale, pos, colour in [(1.3, (140, 150), rogue), (1.3, (440, 130), rogue), (2.0, (295, 360), tint)]:
    dr = drone(8, colour)
    dr = dr.resize((int(dr.width * scale), int(dr.height * scale)), Image.LANCZOS)
    bg.alpha_composite(dr, (int(pos[0] - dr.width / 2), int(pos[1] - dr.height / 2)))

bg.convert("RGB").resize((144, 144), Image.LANCZOS).save(out)
bg.convert("RGB").save(out.replace(".png", "-big.png"))
print("written", out)
