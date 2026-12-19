"""Write meshes/hull.obj: the Salvo's faceted armour hull.

A long angular hull, pointed at the nose and cut square at the tail, faceted above and below: a
narrow belly plate, chamfers out to upright side walls, then sloped armour up to a smaller top
plate. Each ring is (plan, z): a plan lists (x, y) clockwise seen from above, starting front-left;
x across (+east), y along (+north, the front), z up. Written Y-up, as OBJ expects (as
art/skimmer/make_shell.py): kit point (X, Y, Z) is written (X, Z, -Y). The kit's `mesh` part
rescales it with `fit: box`, so only the proportions matter.

    python make_hull.py
"""
from pathlib import Path

WALL = [(-0.12, 1.0), (0.12, 1.0), (0.46, 0.42), (0.5, -0.5), (0.34, -0.9), (-0.34, -0.9), (-0.5, -0.5),
        (-0.46, 0.42)]
BELLY = [(-0.06, 0.78), (0.06, 0.78), (0.3, 0.32), (0.32, -0.42), (0.22, -0.74), (-0.22, -0.74), (-0.32, -0.42),
         (-0.3, 0.32)]
TOP = [(-0.05, 0.62), (0.05, 0.62), (0.26, 0.28), (0.3, -0.44), (0.2, -0.74), (-0.2, -0.74), (-0.3, -0.44),
       (-0.26, 0.28)]
RINGS = [(BELLY, 0.0), (WALL, 0.1), (WALL, 0.22), (TOP, 0.44)]


def main():
    n = len(WALL)
    verts = [(x, y, z) for plan, z in RINGS for x, y in plan]
    faces = []
    for r in range(len(RINGS) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
    top = (len(RINGS) - 1) * n
    faces.append(tuple(top + i for i in range(n)))
    faces.append(tuple(reversed(range(n))))
    # the plans run clockwise seen from above: flip every face so its normal points out
    faces = [tuple(reversed(f)) for f in faces]
    lines = ["# Salvo armour hull, written by make_hull.py"]
    lines += [f"v {x:.4f} {z:.4f} {-y:.4f}" for x, y, z in verts]   # OBJ is Y-up: (X, Z, -Y)
    lines += ["f " + " ".join(str(i + 1) for i in f) for f in faces]
    out = Path(__file__).with_name("meshes") / "hull.obj"
    out.parent.mkdir(exist_ok=True)
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(out, len(verts), "vertices", len(faces), "faces")


if __name__ == "__main__":
    main()
