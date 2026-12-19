"""Build the mod portal zip: dist/<name>_<version>.zip, holding the folder <name>_<version>/.

    python tools/package.py

Reads factorio-arc/info.json for the name and version. Leaves out editor and OS junk. Prints the
files it packed, so the release can be checked before upload.
"""
import json
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MOD = ROOT / "factorio-arc"
SKIP_NAMES = {"Thumbs.db", ".DS_Store", "desktop.ini"}
SKIP_PARTS = {"__pycache__", ".git", ".vscode"}


def main():
    info = json.loads((MOD / "info.json").read_text(encoding="utf-8"))
    top = f"{info['name']}_{info['version']}"
    for required in ("info.json", "changelog.txt", "thumbnail.png", "data.lua", "control.lua"):
        if not (MOD / required).is_file():
            print(f"missing {required}")
            return 1
    dist = ROOT / "dist"
    dist.mkdir(exist_ok=True)
    out = dist / f"{top}.zip"
    files = sorted(p for p in MOD.rglob("*") if p.is_file()
                   and p.name not in SKIP_NAMES and not SKIP_PARTS & set(p.parts))
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for p in files:
            z.write(p, f"{top}/{p.relative_to(MOD).as_posix()}")
    for p in files:
        print("  " + p.relative_to(MOD).as_posix())
    print(f"{out} ({out.stat().st_size / 1024:.0f} KiB, {len(files)} files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
