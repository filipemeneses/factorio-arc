"""Run a milestone test scenario in Factorio and print the results.

    python tests/run.py m1 [--wait-click SECONDS] [--timeout SECONDS]
    python tests/run.py m2 [--wait-click SECONDS]

Builds a throwaway profile (its own config, write-data and mods folder) under tests/.work, so
your own Factorio settings, saves and mods are not touched. Copies factorio-arc and a small
harness mod whose scenario (tests/<milestone>/control.lua) runs the checks, launches the game
window on that scenario, and closes it when the scenario writes done.txt.

--mod-zip PATH loads a zip made by tools/package.py instead of the factorio-arc folder.

    python tests/run.py waves                  # a rogue Salvo's waves and the Salvo's flight poses,
                                # pictures in script-output/arc-test/waves-*.png
    python tests/run.py look [--kind salvo]    # pictures of a bot in game (the Warden unless
                                # --kind says), standing, walking and at night, in
                                # script-output/arc-test/look-*.png
    python tests/run.py portrait               # each bot on a white and a dark floor, for the logo
    python tests/run.py foundry                # the Bot foundry on a space platform beside its vanilla
                                # peers: placement, working, pictures in script-output/arc-test/foundry-*.png

--wait-click N keeps the game open up to N seconds for a step only real input can do, and the
runner prints READY when that moment comes:
  m1: right-click the ground with the spidertron remote, from the platform's remote view
  m2: drag the drop designator over a spot in the remote view of Nauvis
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MOD = ROOT / "factorio-arc"
TESTS = Path(__file__).resolve().parent
HARNESS = "arc-test-harness"
BUILTIN = ("space-age", "quality", "elevated-rails")
ERROR_RE = re.compile(r"^\s*\d+\.\d+ (Error|Failed)\b|Failed to load mods", re.I)
# not the mod's: the Steam build runs without the Steam client, saying so in the log
IGNORED_RE = re.compile(r"Steam API could not be initialized")
DEFAULT_EXE = r"D:\SteamLibrary\steamapps\common\Factorio\bin\x64\factorio.exe"


def build_profile(work, data_dir, scenario, wait_click, mod_zip=None, kind="warden"):
    if work.exists():
        shutil.rmtree(work)
    write, mods = work / "write", work / "mods"
    write.mkdir(parents=True)
    mods.mkdir()
    (work / "config.ini").write_text(
        f"[path]\nread-data={data_dir.as_posix()}\nwrite-data={write.as_posix()}\n", encoding="utf-8")

    info = json.loads((MOD / "info.json").read_text(encoding="utf-8"))
    if mod_zip:
        shutil.copy(mod_zip, mods / mod_zip.name)      # the packaged release, as the portal serves it
    else:
        shutil.copytree(MOD, mods / f"{info['name']}_{info['version']}")

    harness = mods / f"{HARNESS}_0.1.0"
    scen = harness / "scenarios" / scenario
    scen.mkdir(parents=True)
    (harness / "info.json").write_text(json.dumps({
        "name": HARNESS, "version": "0.1.0", "title": "factorio-arc test harness", "author": "factorio-arc",
        "factorio_version": info["factorio_version"], "dependencies": ["base", info["name"]]}, indent=2))
    shutil.copy(TESTS / scenario / "control.lua", scen / "control.lua")
    (scen / "config.lua").write_text(f"return {{wait_click = {int(wait_click)}, kind = {json.dumps(kind)}}}\n",
                                      encoding="utf-8")
    (scen / "description.json").write_text('{ "order": "a", "multiplayer-compatible": false }')

    entries = [{"name": "base", "enabled": True}]
    entries += [{"name": m, "enabled": True} for m in BUILTIN]
    entries += [{"name": info["name"], "enabled": True}, {"name": HARNESS, "enabled": True}]
    (mods / "mod-list.json").write_text(json.dumps({"mods": entries}, indent=2))
    return write, mods


def game_pids(marker):
    """PIDs of Factorio processes whose command line mentions our throwaway profile."""
    ps = ("Get-CimInstance Win32_Process -Filter \"Name='factorio.exe'\" | "
          "ForEach-Object { '{0}|{1}' -f $_.ProcessId, $_.CommandLine }")
    out = subprocess.run(["powershell", "-NoProfile", "-NonInteractive", "-Command", ps],
                         capture_output=True, text=True, timeout=60).stdout
    pids = []
    for line in out.splitlines():
        pid, _, cmd = line.partition("|")
        if pid.strip().isdigit() and marker in cmd.replace("\\", "/").lower():
            pids.append(int(pid))
    return pids


def log_errors(write):
    log = write / "factorio-current.log"
    if not log.is_file():
        return []
    return [l.rstrip() for l in log.read_text(errors="ignore").splitlines()
            if ERROR_RE.search(l) and not IGNORED_RE.search(l)]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("scenario", nargs="?", default="m1", help="m1, m2, m3, m4, m5, balance, vfx, look, waves, portrait or foundry")
    ap.add_argument("--wait-click", type=int, default=0)
    ap.add_argument("--kind", default="warden", help="look: which bot to picture (skimmer, salvo or warden)")
    ap.add_argument("--timeout", type=int, default=240)
    ap.add_argument("--work", type=Path, default=ROOT / "tests" / ".work")
    ap.add_argument("--mod-zip", type=Path, help="load this packaged zip instead of the mod folder")
    args = ap.parse_args()

    exe = Path(os.environ.get("FACTORIO_EXE", DEFAULT_EXE))
    data_dir = exe.parents[2] / "data"
    work = args.work.resolve()
    write, mods = build_profile(work, data_dir, args.scenario, args.wait_click, args.mod_zip, args.kind)
    out = write / "script-output" / "arc-test"

    cmd = [str(exe), "--config", (work / "config.ini").as_posix(), "--mod-directory", mods.as_posix(),
           "--load-scenario", f"{HARNESS}/{args.scenario}", "--disable-audio", "--window-size", "1280x720",
           "--disable-migration-window"]
    env = os.environ.copy()
    if "steamapps" in str(exe).lower():
        env.setdefault("SteamAppId", "427520")     # else the Steam build asks Steam to relaunch it
        env.setdefault("SteamGameId", "427520")
    launch_log = open(work / "launch.log", "w")
    proc = subprocess.Popen(cmd, stdout=launch_log, stderr=subprocess.STDOUT, env=env)
    start, failure, said_ready = time.time(), None, False
    try:
        while True:
            time.sleep(1)
            if (out / "done.txt").is_file():
                break
            if not said_ready and (out / "ready.txt").is_file():
                print(f"READY: {(out / 'ready.txt').read_text().strip()}",
                      flush=True)
                said_ready = True
            errs = log_errors(write)
            if errs:
                failure = "game log errors:\n  " + "\n  ".join(errs[:12])
                break
            if proc.poll() is not None and not game_pids(work.as_posix().lower()):
                failure = f"the game exited (code {proc.returncode}) before the scenario finished"
                break
            if time.time() - start > args.timeout:
                failure = f"timed out after {args.timeout} s"
                break
    finally:
        time.sleep(1)
        for pid in set(game_pids(work.as_posix().lower())) | ({proc.pid} if proc.poll() is None else set()):
            try:
                os.kill(pid, 9)
            except OSError:
                pass
        launch_log.close()

    print(f"log: {write / 'factorio-current.log'}")
    if failure:
        print("FAILED:", failure)
    results_file = out / "results.json"
    if not results_file.is_file():
        return 1
    results = json.loads(results_file.read_text(encoding="utf-8"))
    width = max(len(r["name"]) for r in results)
    for r in results:
        mark = "ok  " if r["ok"] else "FAIL"
        detail = f"  ({r['detail']})" if r.get("detail") else ""
        print(f"{mark} {r['name']:<{width}}{detail}")
    bad = [r for r in results if not r["ok"]]
    notes = out / "notes.txt"
    if notes.is_file():
        print("\n" + notes.read_text(encoding="utf-8", errors="replace").strip())
    print(f"\n{len(results) - len(bad)}/{len(results)} checks passed")
    return 1 if bad or failure else 0


if __name__ == "__main__":
    sys.exit(main())
