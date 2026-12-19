"""Write meshes/hull.obj: the Warden's faceted armour hull.

An octagonal plan, narrower at the nose, with upright walls to 0.3 and chamfered armour plates up to a
smaller top plate; the front plate is a long sloped glacis. Model units match the spec's tiles before
`fit: box`: x across (+east), y along (+north, the front), z up from the belly. Written Y-up, as
OBJ expects (as art/skimmer/make_shell.py): kit point (X, Y, Z) is written (X, Z, -Y).

    python make_hull.py
"""
from pathlib import Path

WALL = 0.3          # height of the upright walls
TOP = 0.58          # height of the top plate
BASE = [(-0.5, 1.0), (0.5, 1.0), (0.95, 0.45), (0.95, -0.6), (0.6, -1.0), (-0.6, -1.0), (-0.95, -0.6), (-0.95, 0.45)]
PLATE = [(-0.32, 0.55), (0.32, 0.55), (0.7, 0.25), (0.7, -0.45), (0.45, -0.75), (-0.45, -0.75), (-0.7, -0.45),
         (-0.7, 0.25)]


def main():
    n = len(BASE)
    rings = [[(x, y, 0.0) for x, y in BASE], [(x, y, WALL) for x, y in BASE], [(x, y, TOP) for x, y in PLATE]]
    verts = [v for ring in rings for v in ring]
    faces = []
    for r in range(2):
        for i in range(n):
            j = (i + 1) % n
            a, b = r * n + i, r * n + j
            c, d = (r + 1) * n + j, (r + 1) * n + i
            faces.append((a, b, c, d))   # wound inward as listed: flipped below
    faces.append(tuple(2 * n + i for i in range(n)))            # top plate
    faces.append(tuple(i for i in reversed(range(n))))          # belly
    # the plan runs clockwise seen from above (front-left, front-right, ...): flip every face so its
    # normal points out
    faces = [tuple(reversed(f)) for f in faces]
    lines = ["# Warden armour hull, written by make_hull.py"]
    lines += [f"v {x:.4f} {z:.4f} {-y:.4f}" for x, y, z in verts]   # OBJ is Y-up: (X, Z, -Y)
    lines += ["f " + " ".join(str(i + 1) for i in f) for f in faces]
    out = Path(__file__).with_name("meshes") / "hull.obj"
    out.parent.mkdir(exist_ok=True)
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(out, len(verts), "vertices", len(faces), "faces")


if __name__ == "__main__":
    main()
