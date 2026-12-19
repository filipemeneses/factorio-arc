"""Write the Warden's shell meshes for warden.yaml, from the domed-walker brief and two reference
photos of the printed model:

- meshes/shell.obj: the armour shell's lobes, in the player colour (paint: mask).
- meshes/grooves.obj: the floor of its grooves and recesses, near-black, so they read as deep shadow
  even in flat light.
- meshes/spine.obj: the raised spine along the middle, with its squared rear end standing up at the
  back, the collar in front of the disc, and the stepped chevron brow over the face.

The shell is one heavy, faceted mass:

- From above, an octagon with rounded corners, slightly wider than long: flat front, back and sides,
  and chamfered corners (cut more at the front).
- In section, a top that falls gently from the middle, a bevel down to a short upright belt (the
  widest part, about a quarter of the way down, with a seam groove along it), then a long straight
  taper in to the belly, so the shell overhangs the legs like a cap.
- A channel runs along the middle, from a rounded end at the back over the top and down the front.
  A round well in it, a little ahead of the middle, holds the disc and its boss (kit cylinders). The
  spine sits in the channel behind the disc and the brow in front of it. Lower down, the channel is
  the recess that holds the face (a kit box).
- A horseshoe-shaped cut line circles the disc on the lobes. Two small upright vent windows are let
  into the front of the belt, and a grille recess into the back.

Grooves and recesses are pushed into the surface along its normal, with soft edges, so they shade
as grooves and need no boolean cuts.

Units are metres in the spec's frame: x across (+east), y along (+north, the front), z up from the
bottom of the belly (z = 0). W, the shell's width, is 2.4. The files are written Y-up, as OBJ expects
(as art/skimmer/make_shell.py): kit point (X, Y, Z) is written (X, Z, -Y). The kit re-centres a mesh
on its box, so the script writes into warden.yaml the `at`, `z` and `size` that put each one back
where it was built.

    python make_hull.py
"""
import math
import re
from pathlib import Path

import numpy as np

W = 2.4
A, B = W / 2, 0.9 * W / 2            # half width, half length
CF, CB = 1.25, 1.40                  # corner chamfers, front and back: (|x| + |y|) / sqrt(2) <= c
M_PLAN = 24                          # rounding of the plan's corners (lower is rounder)

# where the taper meets the belly, and the top: the shell is 0.52 W tall, between the brief's 0.55 W
# and the photos' flatter 0.46 W
Z_BOT, Z_TOP = 0.27, 1.52
R0 = 1.15                            # the section is drawn at this radius, then scaled to the plan
S_TOP, Z_TOP_EDGE = 0.86, 1.48       # the top ends here (at R0), 4 cm lower than in the middle
Z_BELT_HI, Z_BELT_LO = 1.36, 1.15    # the upright belt, the widest part
S_BOT = 0.66                         # the taper meets the belly at this fraction of the plan
M_SECT = 40                          # rounding of the section's edges
Z_SEAM = (Z_BELT_HI + Z_BELT_LO) / 2
C_SECT = np.array([0.0, 0.9])        # the section is traced around this point

N_COLS, N_ROWS = 900, 240

# the channel along the middle: half width on the top and at the front, and its rounded rear end;
# the round well for the disc
CH_HW, CH_HW_FRONT, CH_REAR = 0.28, 0.37, -0.98
Y_DISC, R_WELL, R_DISC = 0.10, 0.54, 0.44

# the spine strap: rear end, top height (rising toward the back), widths, the brow and its chevron
Y_SPINE_END = -0.84
Z_SPINE, Z_SPINE_REAR = 1.59, 1.65
W_SPINE, W_BROW = 0.18, 0.34         # half widths
Y_BROW = 0.80                        # the brow starts here on the top
H_BROW, H_BROW2, Z_BROW_STEP = 0.14, 0.10, 1.26   # its height over the shell, stepping down at Z_BROW_STEP
Z_V_TOP, Z_V_TIP = 1.34, 1.08        # the brow narrows to a V point
D_BURY = 0.16                        # how far the strap reaches into the shell

# vent windows on the front of the belt, the grille recess on the back
X_VENT, Z_VENT = 0.55, Z_SEAM


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def outward_plane(p1, p2, centre):
    """The line through p1 and p2 as (unit normal, offset), the normal pointing away from centre."""
    p1, p2 = np.asarray(p1, float), np.asarray(p2, float)
    d = p2 - p1
    n = np.array([d[1], -d[0]]) / np.linalg.norm(d)
    if n @ (p1 - centre) < 0:
        n = -n
    return n, float(n @ p1)


def boundary(dirs, planes, centre, m):
    """Distance from centre along each unit direction to a convex polygon {p: n.p <= e} whose
    corners are rounded by a p-norm of exponent m."""
    N = np.array([n for n, e in planes])
    d = np.array([e - n @ centre for n, e in planes])
    proj = np.maximum(0.0, dirs @ N.T) / d
    return 1.0 / (proj ** m).sum(axis=1) ** (1.0 / m)


def plan_radius(theta):
    s2 = 1 / math.sqrt(2)
    planes = [((1, 0), A), ((-1, 0), A), ((0, 1), B), ((0, -1), B),
              ((s2, s2), CF), ((-s2, s2), CF), ((s2, -s2), CB), ((-s2, -s2), CB)]
    planes = [(np.array(n, float), e) for n, e in planes]
    theta = np.asarray(theta, float)
    dirs = np.stack([np.cos(theta), np.sin(theta)], -1).reshape(-1, 2)
    return boundary(dirs, planes, np.zeros(2), M_PLAN).reshape(theta.shape)


def section(n_rows):
    """(s, z) of n_rows points down the section, from just off the middle of the top to the bottom
    edge: s is the fraction of the plan. They are spaced evenly along the outline, closer where it
    turns, so the rounded edges keep their shape."""
    planes = [outward_plane((0, Z_TOP), (S_TOP, Z_TOP_EDGE), C_SECT),
              outward_plane((S_TOP, Z_TOP_EDGE), (R0, Z_BELT_HI), C_SECT),
              (np.array([1.0, 0.0]), R0),
              outward_plane((R0, Z_BELT_LO), (S_BOT * R0, Z_BOT), C_SECT)]
    a_end = math.atan2(Z_BOT - C_SECT[1], S_BOT * R0)
    a = np.linspace(math.pi / 2, a_end, 40000)
    dirs = np.stack([np.cos(a), np.sin(a)], -1)
    Q = C_SECT + dirs * boundary(dirs, planes, C_SECT, M_SECT)[:, None]
    step = np.diff(Q, axis=0)
    seg = np.linalg.norm(step, axis=1)
    tang = step / seg[:, None]
    turn = np.zeros(len(seg))
    turn[1:] = np.abs(np.arctan2(tang[:-1, 0] * tang[1:, 1] - tang[:-1, 1] * tang[1:, 0],
                                 (tang[:-1] * tang[1:]).sum(axis=1)))
    cum = np.concatenate([[0.0], np.cumsum(seg + 0.4 * turn)])
    t = np.linspace(0.0, cum[-1], n_rows + 1)[1:]
    S = np.interp(t, cum, Q[:, 0])
    z = np.interp(t, cum, Q[:, 1])
    return S / S.max(), z                                      # the belt reaches the plan exactly


def rounded_box_sdf(px, py, cx, cy, hx, hy, r):
    qx = np.abs(px - cx) - (hx - r)
    qy = np.abs(py - cy) - (hy - r)
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r


def channel_sdf(x, y):
    hw = CH_HW + (CH_HW_FRONT - CH_HW) * smoothstep(0.62, 0.86, y)
    yc = CH_REAR + CH_HW
    strip = np.where(y < yc, np.hypot(x, y - yc) - CH_HW, np.abs(x) - hw)
    well = np.hypot(x, y - Y_DISC) - R_WELL
    return np.minimum(strip, well)


def surface():
    """Grid of shell points (rows top to bottom, columns around), displaced; the groove weight of
    each point; the displacement."""
    theta = np.linspace(0, 2 * math.pi, N_COLS, endpoint=False)
    s, z = section(N_ROWS)
    r = plan_radius(theta)
    S, T = np.meshgrid(s, theta, indexing="ij")
    Z = np.repeat(z[:, None], N_COLS, axis=1)
    R = r[None, :] * S
    P = np.stack([R * np.cos(T), R * np.sin(T), Z], axis=-1)

    # normals from the grid (columns wrap around; rows clamp)
    dt = np.roll(P, -1, axis=1) - np.roll(P, 1, axis=1)
    du = np.empty_like(P)
    du[1:-1] = P[2:] - P[:-2]
    du[0], du[-1] = P[1] - P[0], P[-1] - P[-2]
    N = np.cross(dt, du)
    N /= np.linalg.norm(N, axis=-1, keepdims=True) + 1e-12
    if N[0, 0, 2] < 0:                                            # the top ring's normals point up
        N = -N

    x, y, zz = P[..., 0], P[..., 1], P[..., 2]
    ny, nz = N[..., 1], N[..., 2]
    depth = np.zeros_like(x)

    # the channel and the disc's well. Below the top's edge the channel is the top's outline there
    # carried straight down the grid's columns, so its edges follow them and the split between the
    # lobes and the groove floors comes out clean, not as a staircase. At the back it stops at the belt.
    j_edge = int(np.argmax(z <= Z_TOP_EDGE))
    s_c = np.where(np.arange(len(s)) < j_edge, s[j_edge], s)[:, None]
    k = s[j_edge] / s_c
    ch = smoothstep(0.0, 1.0, -channel_sdf(x * k, y * k) / 0.03)
    ch *= np.where(y < 0, smoothstep(Z_BELT_HI - 0.05, Z_BELT_HI - 0.01, zz), 1.0)
    depth += ch * (0.10 + 0.05 * np.clip(ny, 0, 1))
    lobe = 1 - ch

    # vent windows on the front of the belt, the grille recess on the back
    facing, behind = smoothstep(0.6, 0.8, ny), smoothstep(0.6, 0.8, -ny)
    vent = facing * smoothstep(0.0, 1.0, -rounded_box_sdf(np.abs(x), zz, X_VENT, Z_VENT, 0.075, 0.10, 0.03) / 0.012)
    grille = behind * smoothstep(0.0, 1.0, -rounded_box_sdf(x, zz, 0.0, Z_SEAM, 0.28, 0.095, 0.035) / 0.012)
    depth += lobe * (vent * 0.06 + grille * 0.05)

    # the seam along the belt
    depth += lobe * (1 - vent) * (1 - grille) * 0.026 * np.exp(-((zz - Z_SEAM) / 0.011) ** 2)

    # a horseshoe cut line around the disc, on the top of the lobes, open at the front
    top = smoothstep(0.85, 0.95, nz)
    rd = np.hypot(x, y - Y_DISC)
    depth += lobe * top * (1 - smoothstep(Y_DISC + 0.25, Y_DISC + 0.45, y)) * 0.02 * np.exp(-((rd - 0.84) / 0.010) ** 2)

    return P - N * depth[..., None], ch, depth


def shell_meshes(P, ch):
    """The closed shell, wound outward, split into the lobes and the groove floors (the faces
    mostly in the channel)."""
    rows, cols = P.shape[:2]
    verts = [(0.0, 0.0, Z_TOP - 0.10)]                           # top pole, in the disc's well
    verts += [tuple(v) for v in P.reshape(-1, 3)]
    verts.append((0.0, 0.0, Z_BOT))                              # bottom centre
    w = np.concatenate([[1.0], ch.reshape(-1), [0.0]])
    idx = lambda j, i: 1 + j * cols + (i % cols)
    faces = [(0, idx(0, i + 1), idx(0, i)) for i in range(cols)]
    for j in range(rows - 1):
        for i in range(cols):
            faces.append((idx(j, i), idx(j, i + 1), idx(j + 1, i + 1), idx(j + 1, i)))
    bottom = len(verts) - 1
    faces += [(bottom, idx(rows - 1, i), idx(rows - 1, i + 1)) for i in range(cols)]
    if signed_volume(verts, faces) < 0:
        faces = [tuple(reversed(f)) for f in faces]
    in_groove = [np.mean(w[list(f)]) > 0.5 and bottom not in f for f in faces]
    lobes = [f for f, g in zip(faces, in_groove) if not g]
    grooves = [f for f, g in zip(faces, in_groove) if g]
    return verts, lobes, grooves


def centre_line(side):
    """(y, z) down the undisplaced shell's middle from the top, side +1 at the front, -1 at the back."""
    s, z = section(6000)
    return side * float(plan_radius(side * math.pi / 2)) * s, z


def spine_mesh():
    """The strap along the middle: a rounded bar laid along the shell's centre line, set into the
    channel. Its height over the shell and its width change along it: the spine, buried under the
    disc, the collar, then the brow, which steps down and narrows to a V over the face."""
    yb, zb = centre_line(-1)
    keep = np.argmax(yb < Y_SPINE_END)                           # the first point past the rear end
    yb, zb = yb[:keep][::-1], zb[:keep][::-1]
    yf, zf = centre_line(1)
    keep = np.argmax(zf < Z_V_TIP)
    yf, zf = yf[:keep], zf[:keep]
    path = np.concatenate([np.stack([yb, zb], -1), [[0.0, Z_TOP]], np.stack([yf, zf], -1)])
    seg = np.linalg.norm(np.diff(path, axis=0), axis=1)
    cum = np.concatenate([[0.0], np.cumsum(seg)])
    t = np.arange(0.0, cum[-1], 0.006)
    t[-1] = cum[-1]
    y, z = np.interp(t, cum, path[:, 0]), np.interp(t, cum, path[:, 1])
    ty, tz = np.gradient(y), np.gradient(z)
    tl = np.hypot(ty, tz)
    ny, nz = -tz / tl, ty / tl                                    # outward: up on the top, ahead at the front

    zt = Z_SPINE + (Z_SPINE_REAR - Z_SPINE) * np.clip((-0.35 - y) / (-0.35 - Y_SPINE_END), 0, 1)
    h = (zt - z) / np.maximum(nz, 0.5)
    inner = 1 - smoothstep(R_DISC - 0.10, R_DISC - 0.04, np.abs(y - Y_DISC))
    h = h * (1 - inner) - 0.03 * inner
    brow = smoothstep(Y_BROW - 0.008, Y_BROW + 0.008, y)
    h_brow = H_BROW2 + (H_BROW - H_BROW2) * smoothstep(Z_BROW_STEP - 0.008, Z_BROW_STEP + 0.008, z)
    h = h * (1 - brow) + h_brow * brow
    taper = np.clip((z - Z_V_TIP) / (Z_V_TOP - Z_V_TIP), 0.02, 1.0)
    w = W_SPINE * (1 - brow) + W_BROW * brow * taper

    K, m = 40, 8.0
    phi = np.linspace(0, 2 * math.pi, K, endpoint=False)
    cx = np.sign(np.cos(phi)) * np.abs(np.cos(phi)) ** (2 / m)
    cn = np.sign(np.sin(phi)) * np.abs(np.sin(phi)) ** (2 / m)
    verts = []
    for k in range(len(t)):
        c0, hh = (h[k] - D_BURY) / 2, (h[k] + D_BURY) / 2
        n = c0 + hh * cn
        for a, b in zip(w[k] * cx, n):
            verts.append((a, y[k] + b * ny[k], z[k] + b * nz[k]))
    faces = []
    L = len(t)
    for k in range(L - 1):
        for i in range(K):
            j = (i + 1) % K
            faces.append((k * K + i, k * K + j, (k + 1) * K + j, (k + 1) * K + i))
    for k, rev in ((0, True), (L - 1, False)):                   # flat end caps
        c = len(verts)
        ring = np.array(verts[k * K:(k + 1) * K])
        verts.append(tuple(ring.mean(axis=0)))
        for i in range(K):
            f = (c, k * K + i, k * K + (i + 1) % K)
            faces.append(f[::-1] if rev else f)
    if signed_volume(verts, faces) < 0:
        faces = [tuple(reversed(f)) for f in faces]
    info = {"brow_front": max(v[1] for v in verts), "top": max(v[2] for v in verts)}
    return verts, faces, info


def signed_volume(verts, faces):
    v = np.asarray(verts)
    vol = 0.0
    for f in faces:
        for k in range(1, len(f) - 1):
            vol += np.dot(v[f[0]], np.cross(v[f[k]], v[f[k + 1]])) / 6
    return vol


def write_obj(name, verts, faces):
    """Write meshes/NAME.obj with only the vertices its faces use; print its box and placement."""
    used = sorted({i for f in faces for i in f})
    remap = {old: new for new, old in enumerate(used)}
    v = np.asarray(verts)[used]
    lines = [f"# Warden {name}, written by make_hull.py", f"o {name}"]
    lines += [f"v {x:.4f} {z:.4f} {-y:.4f}" for x, y, z in v]   # OBJ is Y-up: (X, Z, -Y)
    lines += ["f " + " ".join(str(remap[i] + 1) for i in f) for f in faces]
    out = Path(__file__).with_name("meshes") / f"{name}.obj"
    out.parent.mkdir(exist_ok=True)
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    lo, hi = v.min(axis=0), v.max(axis=0)
    c = (lo + hi) / 2
    print(f"{out.name}: {len(v)} vertices, {len(faces)} faces; box x {lo[0]:.3f}..{hi[0]:.3f} "
          f"y {lo[1]:.3f}..{hi[1]:.3f} z {lo[2]:.3f}..{hi[2]:.3f}")
    place = f"at: [{c[0]:.3f}, {c[1]:.3f}], z: {lo[2]:.3f}, fit: height, size: {hi[2] - lo[2]:.3f},"
    print(f"  spec: {place}")
    return place


def update_spec(places):
    """Put each mesh's placement into warden.yaml, so the spec always matches the meshes."""
    spec = Path(__file__).with_name("warden.yaml")
    text = spec.read_text(encoding="utf-8")
    for name, place in places.items():
        text, n = re.subn(rf"(file: meshes/{name}\.obj, )at: \[[^]]*\], z: [-\d.]+, fit: height, size: [\d.]+,",
                          lambda m: m.group(1) + place, text)
        if n != 1:
            raise SystemExit(f"warden.yaml: no single mesh line for meshes/{name}.obj")
    spec.write_text(text, encoding="utf-8")
    print(f"updated {spec.name}")


def main():
    P, ch, depth = surface()
    verts, lobes, grooves = shell_meshes(P, ch)
    places = {"shell": write_obj("shell", verts, lobes), "grooves": write_obj("grooves", verts, grooves)}
    sv, sf, info = spine_mesh()
    places["spine"] = write_obj("spine", sv, sf)
    update_spec(places)
    print(f"groove depth up to {depth.max():.3f} m; brow front at y {info['brow_front']:.3f}; "
          f"spine top {info['top']:.3f}; seam {Z_SEAM:.3f}")


if __name__ == "__main__":
    main()
