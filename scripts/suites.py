#!/usr/bin/env python3 -I
"""Runs the suites scripts/test.sh lists, as many at once as it's given jobs.

  scripts/suites.py <list> <jobs> [--library]

<list> holds one suite a line: its name and command, fields split by \\x1f (scripts/test.sh's `suite`).

- A free job takes the next suite as soon as any running one ends, not when the oldest does.
- The longest go first, by their time on this Mac's last run (build/test-times.tsv), so none of them is what is left
  running at the end. A suite with no time yet goes before those with one, then FIRST (the longest on a slow Mac).
- With --library, PestoCore's library for the harnesses (scripts/harness-pestocore.sh) builds as a suite of its own, first,
  and only the harnesses that link it wait for it; everything else, PestoCore's `swift test` included, runs meanwhile.
- SERIAL (on screen, sheets) run one at a time, never two at once, beside the others.
- Harnesses compile through scripts/harness-cache/xcrun, which gives back a binary compiled from the same inputs before.

A suite's output is printed when it ends, and only if it failed. Exits 1 if any suite failed.
"""
import os
import signal
import subprocess
import sys
import tempfile
import threading
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TIMES = os.environ.get("PESTO_TEST_TIMES") or os.path.join(ROOT, "build", "test-times.tsv")
LIBRARY = "PestoCore library for the harnesses"
# Harnesses that show windows or sheets: one at a time.
SERIAL = ["Tests/harnesses/test-dialogs.sh", "Tests/harnesses/test-pager-mask.sh", "Tests/harnesses/test-pip-overlay.sh",
          "Tests/harnesses/test-chromium-window-corners.sh"]
FIRST = ["PestoCore", LIBRARY, "Tests/harnesses/test-store.sh", "Tests/harnesses/test-browser-manager.sh"]
PRINT = threading.Lock()
RUNNING = set()  # Popen objects, so Ctrl-C ends their whole process groups


def read_times():
    times = {}
    try:
        with open(TIMES) as f:
            for line in f:
                name, _, seconds = line.rstrip("\n").rpartition("\t")
                try:
                    times[name] = float(seconds)
                except ValueError:
                    pass
    except OSError:
        pass
    return times


def write_times(times):
    os.makedirs(os.path.dirname(TIMES), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(TIMES), prefix=".test-times.")
    with os.fdopen(fd, "w") as f:
        for name in sorted(times):
            f.write(f"{name}\t{times[name]:.1f}\n")
    os.replace(tmp, TIMES)


def links_pestocore(cmd):
    path = os.path.join(ROOT, cmd[0]) if cmd else ""
    if not (cmd and cmd[0].endswith(".sh") and os.path.isfile(path)):
        return False
    with open(path) as f:
        return "harness-pestocore.sh" in f.read()


def command(name, cmd, jobs):
    """The argv and environment a suite runs with: harnesses compile through scripts/harness-cache/xcrun."""
    env = dict(os.environ, PATH=os.path.join(ROOT, "scripts", "harness-cache") + os.pathsep + os.environ.get("PATH", ""))
    if cmd[:2] == ["swift", "test"]:
        return ["swift", "test", "-j", str(jobs), "--disable-index-store"] + cmd[2:], env
    if name == LIBRARY:
        env["PESTO_PESTOCORE_BUILD_JOBS"] = str(jobs)
    else:
        # N suites at once each compile on one core, or N*N swift-frontends thrash the CPU and memory.
        env["PESTO_SWIFTC_JOBS"] = "1"
    return cmd, env


def run_captured(name, cmd, jobs, failures, times):
    argv, env = command(name, cmd, jobs)
    start = time.monotonic()
    with tempfile.TemporaryFile(mode="w+") as log:
        try:
            p = subprocess.Popen(argv, cwd=ROOT, env=env, stdout=log, stderr=subprocess.STDOUT,
                                 stdin=subprocess.DEVNULL, start_new_session=True)
        except OSError as e:
            log.write(f"{e}\n")
            code = 127
        else:
            RUNNING.add(p)
            code = p.wait()
            RUNNING.discard(p)
        elapsed = time.monotonic() - start
        with PRINT:
            print(f"==> {name} ({elapsed:.0f} s)", flush=True)
            if code != 0:
                log.seek(0)
                sys.stdout.write(log.read())
                sys.stdout.flush()
                failures.append(name)
    if code == 0:
        times[name] = elapsed


def run_streamed(name, cmd, jobs, failures, times, swiftc_jobs):
    argv, env = command(name, cmd, jobs)
    if name != LIBRARY:
        env["PESTO_SWIFTC_JOBS"] = str(swiftc_jobs)
    print(f"==> {name}", flush=True)
    start = time.monotonic()
    p = subprocess.Popen(argv, cwd=ROOT, env=env, start_new_session=True)
    RUNNING.add(p)
    code = p.wait()
    RUNNING.discard(p)
    if code != 0:
        failures.append(name)
    else:
        times[name] = time.monotonic() - start


def prune_harness_bin(days=14):
    """Drops the compiles, and incremental builds, no run has used for `days` (scripts/harness-cache/xcrun touches each on use)."""
    root = os.path.join(ROOT, "build", "harness-bin")
    cutoff = time.time() - days * 86400
    for shard in (os.scandir(root) if os.path.isdir(root) else []):
        for entry in (os.scandir(shard.path) if shard.is_dir() else []):
            try:
                if entry.stat().st_mtime < cutoff:
                    subprocess.run(["rm", "-rf", entry.path], check=False)
            except OSError:
                pass
    # And the incremental builds of the compiles that missed (build/harness-inc, touched on each use).
    inc = os.path.join(ROOT, "build", "harness-inc")
    for entry in (os.scandir(inc) if os.path.isdir(inc) else []):
        try:
            if not entry.name.endswith(".lock") and entry.stat().st_mtime < cutoff:
                subprocess.run(["rm", "-rf", entry.path], check=False)
        except OSError:
            pass


def order(tasks, times):
    """Longest first; a suite with no time yet first of all (it may be long), then FIRST."""
    def key(task):
        name = task[0]
        if name == LIBRARY:
            return (0, 0, 0)
        if name not in times:
            first = FIRST.index(name) if name in FIRST else len(FIRST)
            return (1, first, 0)
        return (2, 0, -times[name])
    return sorted(tasks, key=key)


def run_parallel(tasks, jobs, failures, times):
    """tasks: (name, cmd, needs). A free worker takes the first task whose `needs` has finished."""
    pending, done = list(tasks), set()
    cond = threading.Condition()

    def worker():
        while True:
            with cond:
                while True:
                    if not pending:
                        return
                    task = next((t for t in pending if t[2] is None or t[2] in done), None)
                    if task:
                        pending.remove(task)
                        break
                    cond.wait()
            try:
                run_captured(task[0], task[1], jobs, failures, times)
            finally:
                with cond:
                    done.add(task[0])
                    cond.notify_all()

    threads = [threading.Thread(target=worker, daemon=True) for _ in range(max(1, jobs))]
    for t in threads:
        t.start()
    for t in threads:
        t.join()


def run_serial(serial, jobs, failures, times):
    """SERIAL, one after another, beside the rest: they waited for every other suite to end first, about
    30 of a 100 s run, though the others already show windows of their own at the same time (7 Dec 2026)."""
    for name, cmd in serial:
        run_captured(name, cmd, jobs, failures, times)


def serial_lane(suites, library):
    """SERIAL among suites, in order, those that link PestoCore's library last when it is built first: the
    lane starts beside that build, which they wait for (scripts/harness-pestocore.sh), so the others run meanwhile."""
    return sorted((s for s in suites if s[1][0] in SERIAL), key=lambda s: library and links_pestocore(s[1]))


def main(argv):
    if len(argv) < 3:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    list_file, jobs, library = argv[1], max(1, int(argv[2])), "--library" in argv[3:]
    suites = []
    with open(list_file) as f:
        for line in f:
            fields = line.rstrip("\n").split("\x1f")
            if len(fields) >= 2:
                suites.append((fields[0], fields[1:]))
    times = read_times()
    failures = []

    def stop(signum, _frame):
        for p in list(RUNNING):
            try:
                os.killpg(p.pid, signal.SIGTERM)
            except OSError:
                pass
        sys.exit(128 + signum)
    signal.signal(signal.SIGINT, stop)
    signal.signal(signal.SIGTERM, stop)

    serial = serial_lane(suites, library)
    rest = [s for s in suites if s[1][0] not in SERIAL]
    tasks = [(LIBRARY, ["bash", "-c", "source scripts/harness-pestocore.sh"], None)] if library else []
    tasks += [(name, cmd, LIBRARY if library and links_pestocore(cmd) else None) for name, cmd in rest]
    if jobs == 1:
        for name, cmd, _ in tasks:
            run_streamed(name, cmd, jobs, failures, times, 1)
        for name, cmd in serial:
            run_streamed(name, cmd, jobs, failures, times, jobs)
    else:
        lane = threading.Thread(target=run_serial, args=(serial, jobs, failures, times), daemon=True)
        lane.start()
        run_parallel(order(tasks, times), jobs, failures, times)
        lane.join()
    write_times(times)
    prune_harness_bin()

    if failures:
        for name in failures:
            print(f"Failed: {name}")
        return 1
    print("All tests passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
