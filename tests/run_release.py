#!/usr/bin/env python3
"""run_release.py [--quick] - the release gate (make test).

Runs every automated test against the disk image that ships and writes
build/logs/RESULTS.md. Any failure fails the gate (exit 1): a failing test
blocks the release (docs/test-plan.md G9).

  G0 build      two clean builds byte-identical; the PRG on both disk images
                equals the PRG the tests load; SHA-256 recorded
  G1 model      C reference sweep (physics grid, mapping, solvable rounds,
                table = flat flight)
  G2 bit-exact  shipped 6502 integrator vs model (test_physics_vice)
  G3/G4         generator vs model (test_world_vice), real shots incl. seam
                crossings, edge hits/misses, off-top, off-screen
                (test_flight_vice)
  G5            every mode start to finish (test_game_vice 0-3), turns,
                scores, input, idle, cease fire, draws (test_turns_vice)
  G6 soak       attract mode for 6 emulated hours (test_soak_vice)
  G7 docent     docent chords (test_turns_vice session C)
  G5 players    choosing 1 or 2 players the way people do it, at real speed,
                with the words on both screens read back; late join
                (test_join_vice)

--quick: smaller counts (for a fast check while developing; not a release).
VICE runs go 3 at a time.
"""
import concurrent.futures
import hashlib
import os
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
B = os.path.join(ROOT, "build")
LOGS = os.path.join(B, "logs")
QUICK = "--quick" in sys.argv
ENV = dict(os.environ, PATH="/opt/homebrew/bin:" + os.environ["PATH"])


def sh(cmd, log=None):
    out = subprocess.run(cmd, cwd=ROOT, env=ENV, capture_output=True, text=True)
    if log:
        os.makedirs(LOGS, exist_ok=True)       # make clean removes build/
        with open(os.path.join(LOGS, log), "w") as f:
            f.write(out.stdout + out.stderr)
    return out.returncode, out.stdout + out.stderr


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def gate_build():
    notes = []
    sh(["make", "clean"])
    rc, out = sh(["make", "disk"])
    if rc:
        return False, ["build failed:\n" + out[-2000:]]
    first = {n: sha(os.path.join(B, n)) for n in ("firing-table.prg", "firing-table.d64", "firing-table.d71")}
    sh(["make", "clean"])
    rc, out = sh(["make", "disk", "build/model", "build/sweep"])
    if rc:
        return False, ["second build failed:\n" + out[-2000:]]
    second = {n: sha(os.path.join(B, n)) for n in first}
    ok = first == second
    notes.append("two clean builds identical: %s" % ("yes" if ok else "NO"))
    for img in ("firing-table.d64", "firing-table.d71"):
        tmp = os.path.join(B, "readback-%s.prg" % img[-3:])
        sh(["c1541", "-attach", os.path.join(B, img), "-read", "firing table", tmp])
        same = os.path.exists(tmp) and sha(tmp) == second["firing-table.prg"]
        notes.append("PRG on %s equals the tested PRG: %s" % (img, "yes" if same else "NO"))
        ok = ok and same
    for n, h in second.items():
        notes.append("sha256 %s %s" % (n, h))
    return ok, notes


def run_test(name, cmd, log):
    t0 = time.time()
    rc, out = sh(["python3"] + cmd if cmd[0].endswith(".py") else cmd, log)
    last = [l for l in out.strip().split("\n") if l.strip()][-3:]
    return name, rc == 0 and "PASS" in out, time.time() - t0, last


def main():
    os.makedirs(LOGS, exist_ok=True)
    t0 = time.time()
    rows = []
    ok, notes = gate_build()
    rows.append(("G0 build", ok, 0, notes))
    if not ok:
        return report(rows, t0)
    rows.append(run_test("G1 model sweep", [os.path.join(B, "sweep"), "500" if QUICK else "5000"], "model-sweep.log"))
    vice = [
        ("G2 6502 physics vs model", ["tests/test_physics_vice.py"] + (["--quick"] if QUICK else []), "phys.log"),
        ("G4 generator vs model", ["tests/test_world_vice.py", "40" if QUICK else "400"], "world.log"),
        ("G3 shots and screen seam", ["tests/test_flight_vice.py", "40" if QUICK else "160"], "flight.log"),
        ("G5/G7 turns, scores, docent", ["tests/test_turns_vice.py"], "turns.log"),
        ("G5 1 or 2 players, late join", ["tests/test_join_vice.py"], "join.log"),
        ("G6 attract soak", ["tests/test_soak_vice.py", "0.5" if QUICK else "6"], "soak.log"),
    ] + [("G5 mode %d playthrough" % m, ["tests/test_game_vice.py", str(m), "1" if QUICK else "2"], "game-%d.log" % m)
         for m in range(4)]
    with concurrent.futures.ThreadPoolExecutor(3) as ex:
        futs = [ex.submit(run_test, *t) for t in vice]
        for f in futs:
            r = f.result()
            print("%-32s %s (%.0f s)" % (r[0], "PASS" if r[1] else "FAIL", r[2]))
            sys.stdout.flush()
            rows.append(r)
    return report(rows, t0)


def report(rows, t0):
    os.makedirs(LOGS, exist_ok=True)
    allok = all(r[1] for r in rows)
    lines = ["# FIRING TABLE release gate", "",
             "Run %s, %s, %.0f min. **%s**" % (time.strftime("%Y-%m-%d %H:%M"), "QUICK (not a release)" if QUICK else "full",
                                              (time.time() - t0) / 60, "PASS" if allok else "FAIL"), "",
             "| Gate | Result | Time | Last lines |", "|---|---|---|---|"]
    for name, ok, secs, last in rows:
        lines.append("| %s | %s | %.0f s | %s |" % (name, "PASS" if ok else "**FAIL**", secs,
                                                  "<br>".join(l.replace("|", "/") for l in last)))
    lines += ["", "Logs: build/logs/. Screenshots: build/shot/. The real-machine checklist "
              "(docs/test-plan.md section 6) is still required before the show (G8)."]
    with open(os.path.join(LOGS, "RESULTS.md"), "w") as f:
        f.write("\n".join(lines) + "\n")
    print("\n".join(lines))
    return 0 if allok else 1


if __name__ == "__main__":
    sys.exit(main())
