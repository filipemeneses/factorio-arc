"""Seat the Warden's armour details on its shell: measures meshes/shell.obj and writes the parts between
the `# details` markers of warden.yaml, each at the height and angle of the surface under it.

    python make_hull.py && python seat_details.py
"""
import math
import re
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
P = np.array([[float(v) for v in l.split()[1:4]] for l in (HERE / "meshes/shell.obj").read_text().splitlines()
              if l.startswith("v ")])
P = np.stack([P[:, 0], -P[:, 2], P[:, 1]], 1)           # written Y-up: back to x east, y north, z up
P[:, 2] += 0.27 - P[:, 2].min()                         # the spec's `z`, `fit: height`
TOP = P[P[:, 2] > 1.2]


def top(x, y):
    """Height and slopes of the shell's top round (x, y), past its grooves."""
    q = TOP[np.hypot(TOP[:, 0] - x, TOP[:, 1] - y) < 0.13]
    for _ in range(4):
        a = np.c_[q[:, 0] - x, q[:, 1] - y, np.ones(len(q))]
        c = np.linalg.lstsq(a, q[:, 2], rcond=None)[0]
        keep = q[:, 2] - a @ c > -0.008
        if keep.all():
            break
        q = q[keep]
    return c[2], c[0], c[1]


def on_top(pid, x, y, kind, body, sink=0.012):
    z, sx, sy = top(x, y)
    tilt = [round(math.degrees(math.atan(sy)), 1), round(-math.degrees(math.atan(sx)), 1)]
    return f"  - {{id: {pid}, type: {kind}, at: [{x}, {y}], z: {z - sink:.3f}, tilt: {tilt}, {body}}}"


def side(axis, sign, along, z):
    """The outermost point of the shell on one side, at a height and a distance along it."""
    o = 1 - axis
    q = P[(abs(P[:, o] - along) < 0.03) & (abs(P[:, 2] - z) < 0.03)]
    v = (q[:, axis] * sign).max() * sign
    return [round(float(v), 3), along, z] if axis == 0 else [along, round(float(v), 3), z]


out = []
for s, w in ((-1, "l"), (1, "r")):
    xs = [s * x for x in (0.34, 0.6, 0.85, 1.06)]
    pts = [[x, -0.36, round(float(top(x, -0.36)[0]) + 0.002, 3)] for x in xs]
    for i, (a, b) in enumerate(zip(pts, pts[1:]), 1):
        out.append(f'  - {{id: seam-{w}{i}, type: beam, from: {a}, to: {b}, size: 0.03, paint: "@frame"}}')
    out.append(on_top(f"strap-{w}", s * 0.72, -0.36, "box",
                      'size: [0.2, 0.26, 0.05], paint: "@paint", corner: 0.03, bevel: 0.012'))
    out.append(on_top(f"eye-{w}", s * 0.66, -0.74, "cylinder", 'radius: 0.05, height: 0.07, paint: "@frame"'))
    for i, y in enumerate((-0.42, 0.36), 1):            # ribs down the taper
        a, b = side(0, s, y, 1.1), side(0, s, y, 0.5)
        out.append(f'  - {{id: rib-{w}{i}, type: beam, from: {a}, to: {b}, size: 0.1, paint: "@paint"}}')
    a, b = side(1, -1, s * 0.5, 1.1), side(1, -1, s * 0.5, 0.5)
    out.append(f'  - {{id: rib-b{w}, type: beam, from: {a}, to: {b}, size: 0.1, paint: "@paint"}}')
out.append(on_top("filler", -0.74, 0.3, "cylinder", 'radius: 0.11, height: 0.07, paint: "@metal", bolts: 6'))
out.append(on_top("hatch", 0.72, 0.28, "box", 'size: [0.34, 0.38, 0.05], paint: "@paint", corner: 0.05, bevel: 0.012'))
out.append(on_top("hatch-grip", 0.72, 0.36, "box", 'size: [0.14, 0.03, 0.035], paint: bare_steel', sink=-0.035))

y = HERE / "warden.yaml"
raw = y.read_bytes().decode("utf-8")
s = raw.replace("\r\n", "\n")
s, n = re.subn(r"(  # details .*?\n).*?(  # details end\n)", lambda m: m[1] + "\n".join(out) + "\n" + m[2], s, flags=re.S)
assert n == 1, "no `# details` markers in warden.yaml"
y.write_bytes((s.replace("\n", "\r\n") if "\r\n" in raw else s).encode("utf-8"))
print("\n".join(out))
