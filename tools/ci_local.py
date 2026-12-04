#!/usr/bin/env python3
"""CI on this machine, before the push: what .github/workflows/tests.yml would say.

  python tools/ci_local.py [--mode checks|suite|auto] [--events] [--base REF] [-j N]
  python tools/ci_local.py --list         the checks steps it read, and nothing run
  python tools/ci_local.py --selftest

WHY. Most CI reds of V5.3 were a check nobody ran before the push: the local gate
(`run_tests.sh`) runs the suite but none of the `checks` job (ui_map, uids, size,
i18n tables, shards...), and a delegated child runs targeted tests only.

MODES (the switch; tools/guard_push.py reads the same names from NATION_PREPUSH):
  checks  every `run:` step of the workflow's `checks` job. No Godot, a minute or less.
  suite   checks, then the whole suite: `suite_runner.py --ci` (isolated, its own -j).
  auto    checks, plus the suite unless every path changed since the merge-base with
          --base is one no test reads (NOT_READ_PREFIXES, a root .md) -- and only when
          no other Godot is running.
--events adds tools/events_probe.gd's CI shards (an isolated pool, ~10 min a shard on a
CI runner); auto adds them when data/events/ or the probe changed.

ONE GODOT AT A TIME (AGENTS.md). The suite and the events pool start only when no
Godot process is running -- the editor included, which the rule keeps alone -- unless
--allow-concurrent says this checkout is a separate one and every other run is
isolated. auto never overrides it: it falls back to checks and says why.

THE STEPS ARE READ, NOT COPIED: the `checks` job's `run:` blocks come out of tests.yml
itself, so a step CI gains is run here the day it lands. Where this differs from CI,
it says so in its report, never silently:
  - a `pip install` line is not run: a step whose package is missing is SKIPPED
    (with the line to run), never counted as a pass;
  - the pull-request-only step (`--check-pr HEAD^1`) diffs against the merge-base of
    --base and HEAD, which is what HEAD^1 is on GitHub's merge commit;
  - every step runs, in parallel (-j, default every core: the steps only read the
    tree), where CI stops the job at its first failure.
CI checks out a clean commit; this runs on the working tree, uncommitted edits included.

Exit 0 green (SKIPPED steps listed: green here is not all of CI), 1 red, 2 a setup
error (no bash, no tests.yml). Dev-only, never ships.
"""
from __future__ import annotations

import argparse
import importlib.metadata
import os
import re
import signal
import subprocess
import sys
import sysconfig
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from guard_commit_shards import find_bash

REPO = Path(__file__).resolve().parent.parent
WORKFLOW = REPO / ".github" / "workflows" / "tests.yml"
GODOT = os.environ.get("GODOT_BIN", "godot")
MODES = ("checks", "suite", "auto")
TAIL = 40  # lines of a failed step's output in the report
STEP_TIMEOUT_S = 600  # tests.yml gives the whole checks job 10 minutes
EVENTS_TIMEOUT_S = 3600.0

PIP = re.compile(r"^\s*pip install(?:\s+--quiet)?\s+(\S+?)(?:==\S+)?\s*$")
# What no test reads (grepped over tests/ and src/, 2026-12-04): a change ONLY here cannot move
# the suite. Everything else can -- tests read docs/, tools/ and .github/ as well as src/ and
# data/ -- so the list is of what is safe to skip, never of what to run.
NOT_READ_PREFIXES = (".claude/", "changelog.d/", ".obsidian/", "board/", "sources/", "LICENSES/")
EVENTS_PREFIXES = ("data/events/",)
EVENTS_FILES = ("tools/events_probe.gd",)


# ---------------------------------------------------------------- the workflow

def load_workflow(text: str) -> dict:
    import yaml  # PyYAML: a dev dependency, like Pillow for element_catalogue.py
    return yaml.safe_load(text)


def checks_steps(wf: dict) -> list[dict]:
    """The `checks` job's run steps: {name, run, pip: [dist], pr_only, skip_reason}."""
    steps = []
    for i, step in enumerate(wf["jobs"]["checks"]["steps"]):
        if "run" not in step:
            continue  # checkout, setup-python: the machine already has both
        pip, lines = [], []
        for line in str(step["run"]).splitlines():
            m = PIP.match(line)
            if m:
                pip.append(m.group(1))
            else:
                lines.append(line)
        cond = str(step.get("if", "")).strip()
        pr_only = "pull_request" in cond
        skip = "" if (not cond or pr_only) else "if: %s (not evaluated locally)" % cond
        steps.append({
            "name": str(step.get("name") or "step %d" % (i + 1)),
            "run": "\n".join(lines),
            "pip": pip,
            "pr_only": pr_only,
            "skip_reason": skip,
        })
    return steps


def events_shards(wf: dict) -> list[int]:
    return [int(k) for k in wf["jobs"]["events"]["strategy"]["matrix"]["events_shard"]]


def pr_command(run: str, base_sha: str) -> str:
    """GitHub's HEAD^1 is the PR's base on its merge commit; here, the merge-base."""
    return run.replace("HEAD^1", base_sha)


def missing_dists(dists: list[str]) -> list[str]:
    out = []
    for name in dists:
        try:
            importlib.metadata.distribution(name)
        except importlib.metadata.PackageNotFoundError:
            out.append(name)
    return out


# ---------------------------------------------------------------- the decision

def touches_godot(paths: list[str]) -> bool:
    """True unless every path is one no test reads (a root .md such as AGENTS.md included)."""
    def unread(p: str) -> bool:
        return p.startswith(NOT_READ_PREFIXES) or ("/" not in p and p.endswith(".md"))
    return not all(unread(p) for p in paths)


def touches_events(paths: list[str]) -> bool:
    return any(p.startswith(EVENTS_PREFIXES) or p in EVENTS_FILES for p in paths)


def decide(mode: str, events: bool, paths: list[str] | None, running: list[str] | None,
           allow_concurrent: bool) -> tuple[bool, bool, str]:
    """(run the suite, run the events pool, why) for a mode and what changed.

    paths None: the change could not be read. running None: the process list could
    not be read, which counts as a Godot running (the rule is the safe side).
    """
    want_suite = mode == "suite"
    want_events = events
    why = []
    if mode == "auto":
        if paths is None:
            why.append("auto: the change since the base could not be read, so checks only")
        else:
            want_suite = touches_godot(paths)
            want_events = want_events or touches_events(paths)
            why.append("auto: %s" % ("the change can move the suite" if want_suite
                                     else "only paths no test reads changed, so no suite"))
    if (want_suite or want_events) and not allow_concurrent:
        if running is None:
            why.append("the process list could not be read; one Godot at a time, so no Godot run")
            return False, False, "; ".join(why)
        if running:
            why.append("another Godot is running (%s); one Godot at a time -- "
                       "--allow-concurrent only from a separate checkout with every run isolated"
                       % ", ".join(sorted(set(running))))
            return False, False, "; ".join(why)
    return want_suite, want_events, "; ".join(why)


# ---------------------------------------------------------------- the machine

def git(*args: str) -> tuple[int, str]:
    done = subprocess.run(["git", *args], cwd=str(REPO), capture_output=True, text=True,
                          encoding="utf-8", errors="replace")
    return done.returncode, done.stdout.strip()


def merge_base(base: str) -> str | None:
    rc, out = git("merge-base", base, "HEAD")
    return out if rc == 0 and out else None


def changed_paths(base_sha: str | None) -> list[str] | None:
    """Committed and uncommitted changes since the merge-base, and untracked files."""
    if base_sha is None:
        return None
    # quotePath off: a non-ASCII path would otherwise come back quoted and escaped.
    rc, diff = git("-c", "core.quotePath=false", "diff", "--name-only", base_sha)
    rc2, new = git("-c", "core.quotePath=false", "ls-files", "--others", "--exclude-standard")
    if rc or rc2:
        return None
    return sorted({p for p in (diff + "\n" + new).splitlines() if p.strip()})


def godot_processes() -> list[str] | None:
    """Names of running Godot processes, [] for none, None when they cannot be listed."""
    try:
        cmd = ["tasklist", "/FO", "CSV", "/NH"] if os.name == "nt" else ["ps", "-eo", "comm="]
        done = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=30)
    except (OSError, subprocess.SubprocessError):
        return None
    if done.returncode != 0:  # a list that failed is not an empty one
        return None
    if os.name == "nt":
        names = [line.split('","')[0].strip('"') for line in done.stdout.splitlines() if line.strip()]
    else:
        names = [line.strip() for line in done.stdout.splitlines()]
    return [n for n in names if n.lower().startswith("godot")]


def utf8_env(base: dict | None = None) -> dict:
    """A child Python writes UTF-8 even to a file or pipe (Windows' default there is cp1252,
    which cannot encode U+202F or an arrow)."""
    return {**(base if base is not None else os.environ), "PYTHONUTF8": "1", "PYTHONIOENCODING": "utf-8"}


def step_env() -> dict:
    """PATH plus Python's script folders: a `pip install --user` puts `reuse` there, off PATH,
    where CI's pip puts it on PATH."""
    extra = [sysconfig.get_path("scripts"), sysconfig.get_path("scripts", sysconfig.get_preferred_scheme("user"))]
    return utf8_env({**os.environ, "PATH": os.pathsep.join([p for p in extra if p] + [os.environ.get("PATH", "")])})


def kill_tree(proc: subprocess.Popen) -> None:
    """The process and everything it started (a Godot pool, a bash step's children)."""
    if os.name == "nt":
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True)
    else:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except OSError:
            pass
    try:
        proc.wait(timeout=30)
    except subprocess.TimeoutExpired:
        pass


def run_tree(cmd: list[str], cwd, timeout: float, env: dict | None = None,
             stdin_text: str | None = None) -> tuple[int | None, str]:
    """(exit code, output) of cmd; (None, output so far) after a timeout, the whole tree killed.

    The output goes to a temp file, not a pipe: on Windows a grandchild that inherited the
    pipe keeps it open, and subprocess.run's timeout then waits for that grandchild.
    """
    flags = {"creationflags": subprocess.CREATE_NEW_PROCESS_GROUP} if os.name == "nt" else {"start_new_session": True}
    with tempfile.TemporaryFile() as out:
        proc = subprocess.Popen(cmd, cwd=str(cwd), env=env, stdout=out, stderr=subprocess.STDOUT,
                                stdin=subprocess.PIPE if stdin_text is not None else subprocess.DEVNULL, **flags)
        rc = None
        try:
            if stdin_text is not None:
                try:
                    proc.stdin.write(stdin_text.encode("utf-8"))
                    proc.stdin.close()
                except OSError:  # the child exited before reading: its exit code says why
                    pass
            rc = proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            kill_tree(proc)
        except BaseException:  # Ctrl-C: leave no Godot behind
            kill_tree(proc)
            raise
        out.seek(0)
        return rc, out.read().decode("utf-8", errors="replace")


def run_step(bash: str, step: dict, base_sha: str | None) -> dict:
    if step["skip_reason"]:
        return {**step, "status": "SKIPPED", "why": step["skip_reason"], "secs": 0.0, "out": ""}
    missing = missing_dists(step["pip"])
    if missing:
        return {**step, "status": "SKIPPED", "secs": 0.0, "out": "",
                "why": "needs `pip install %s` (CI installs it; nothing ran)" % " ".join(missing)}
    run = step["run"]
    if step["pr_only"]:
        if base_sha is None:
            return {**step, "status": "SKIPPED", "secs": 0.0, "out": "",
                    "why": "pull-request step, and no merge-base with the base ref"}
        run = pr_command(run, base_sha)
    t0 = time.monotonic()
    # GitHub's own default for a `run:` on Linux: bash --noprofile --norc -eo pipefail.
    rc, out = run_tree([bash, "--noprofile", "--norc", "-eo", "pipefail", "-c", run], REPO, STEP_TIMEOUT_S,
                       env=step_env())
    if rc is None:
        return {**step, "status": "FAIL", "why": "timed out after %d s" % STEP_TIMEOUT_S,
                "secs": time.monotonic() - t0, "out": out.strip()}
    return {**step, "status": "PASS" if rc == 0 else "FAIL", "why": "", "secs": time.monotonic() - t0,
            "out": out.strip()}


def run_suite(jobs: int | None) -> int:
    cmd = [sys.executable, str(REPO / "tools" / "suite_runner.py"), "--ci"]
    if jobs:
        cmd += ["-j", str(jobs)]
    print("ci_local: suite -- %s" % " ".join(cmd[1:]), flush=True)
    return subprocess.run(cmd, cwd=str(REPO)).returncode


def run_events(shards: list[int], jobs: int) -> list[tuple[int, int, str]]:
    """[(shard, exit code, output tail)], one isolated Godot per shard, after a cold import."""
    with tempfile.TemporaryDirectory(prefix="ci_local_events_") as tmp:
        def godot(args: list[str], appdata: str) -> tuple[int, str]:
            env = {**os.environ, "APPDATA": appdata, "XDG_DATA_HOME": appdata}
            rc, out = run_tree([GODOT, "--headless", "--path", str(REPO)] + args, REPO, EVENTS_TIMEOUT_S, env=env)
            if rc is None:
                return -1, out.strip() + "\ntimed out after %.0f s" % EVENTS_TIMEOUT_S
            return rc, out.strip()

        if not (REPO / ".godot").is_dir():  # a fresh worktree: the cold-clone import, once
            rc, out = godot(["--import"], os.path.join(tmp, "import"))
            if rc != 0:
                return [(0, rc, "cold --import failed\n" + out)]

        def one(k: int) -> tuple[int, int, str]:
            rc, out = godot(["--script", "res://tools/events_probe.gd", "--", "--ci-shard=%d" % k,
                             "--json=%s" % os.path.join(tmp, "events_%d.json" % k)],
                            os.path.join(tmp, "appdata_%d" % k))
            return k, rc, "\n".join(out.splitlines()[-TAIL:])

        print("ci_local: events probe, %d shards, -j %d" % (len(shards), min(jobs, len(shards))), flush=True)
        with ThreadPoolExecutor(max_workers=max(1, min(jobs, len(shards)))) as pool:
            return list(pool.map(one, shards))


# ---------------------------------------------------------------- main

def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--mode", choices=MODES, default="checks")
    ap.add_argument("--events", action="store_true", help="also the events probe's CI shards")
    ap.add_argument("--base", default="origin/main", help="the PR's base ref (default origin/main)")
    ap.add_argument("-j", "--jobs", type=int, default=os.cpu_count() or 1,
                    help="parallel checks steps (default: every core)")
    ap.add_argument("--suite-jobs", type=int, default=None, help="suite_runner's -j (default: its own)")
    ap.add_argument("--allow-concurrent", action="store_true",
                    help="start Godot even beside another one (a separate checkout, every run isolated)")
    ap.add_argument("--root", default=None,
                    help="check another checkout (its own tests.yml), e.g. a PR worktree older than this tool")
    ap.add_argument("--list", action="store_true", help="print the checks steps read from tests.yml")
    ap.add_argument("--selftest", action="store_true")
    args = ap.parse_args(argv)
    for stream in (sys.stdout, sys.stderr):  # a cp1252 pipe must not crash on a step's U+202F
        stream.reconfigure(errors="replace")
    if args.selftest:
        return selftest()
    if args.root:
        global REPO, WORKFLOW
        REPO = Path(args.root).resolve()
        WORKFLOW = REPO / ".github" / "workflows" / "tests.yml"

    try:
        wf = load_workflow(WORKFLOW.read_text(encoding="utf-8"))
        steps = checks_steps(wf)
    except Exception as e:  # unreadable, not YAML, not the shape expected: a setup error, never a red
        print("ci_local: cannot read %s: %s: %s" % (WORKFLOW, type(e).__name__, e), file=sys.stderr)
        return 2
    if args.list:
        for s in steps:
            flags = [f for f, on in (("pr-only", s["pr_only"]), ("pip " + " ".join(s["pip"]), s["pip"]),
                                      (s["skip_reason"], s["skip_reason"])) if on]
            print("%s%s" % (s["name"], ("   [" + "; ".join(flags) + "]") if flags else ""))
        return 0
    bash = find_bash()
    if not bash:
        print("ci_local: no bash on PATH (Git Bash on Windows; System32's WSL launcher is refused)",
              file=sys.stderr)
        return 2

    base_sha = merge_base(args.base)
    paths = changed_paths(base_sha)
    suite, events, why = decide(args.mode, args.events, paths, godot_processes(), args.allow_concurrent)
    print("ci_local: mode=%s base=%s (merge-base %s), %d checks steps, -j %d"
          % (args.mode, args.base, base_sha[:9] if base_sha else "none", len(steps), args.jobs), flush=True)
    if why:
        print("ci_local: " + why, flush=True)
    rc, dirty = git("status", "--porcelain")
    if rc == 0 and dirty:
        print("ci_local: %d uncommitted path(s) are read too; a push sends only commits"
              % len(dirty.splitlines()), flush=True)

    t0 = time.monotonic()
    with ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
        results = list(pool.map(lambda s: run_step(bash, s, base_sha), steps))
    for r in results:
        print("  %-7s %5s  %s%s" % (r["status"], "%.1fs" % r["secs"] if r["status"] != "SKIPPED" else "",
                                     r["name"], (" -- " + r["why"]) if r["why"] else ""))
    print("ci_local: checks done in %.1f s" % (time.monotonic() - t0), flush=True)
    failed = [r["name"] for r in results if r["status"] == "FAIL"]
    skipped = [r["name"] for r in results if r["status"] == "SKIPPED"]
    for r in results:
        if r["status"] == "FAIL":
            lines = r["out"].splitlines()
            print("\n--- FAIL: %s (last %d of %d lines)" % (r["name"], min(TAIL, len(lines)), len(lines)))
            print("\n".join(lines[-TAIL:]))

    if suite:
        if run_suite(args.suite_jobs) != 0:
            failed.append("suite (reports/suite_runs/, newest folder)")
    elif args.mode == "suite" or (args.mode == "auto" and (paths is None or touches_godot(paths))):
        skipped.append("suite")  # wanted, not run (another Godot, an unreadable change); auto's "not needed" is no skip
    if events:
        for k, rc, tail in run_events(events_shards(wf), args.jobs):
            if rc != 0:
                failed.append("events shard %d" % k)
                print("\n--- FAIL: events shard %d (exit %d)\n%s" % (k, rc, tail))
    elif args.events:
        skipped.append("events probe")

    if failed:
        print("\nci_local: RED -- %d failed: %s" % (len(failed), "; ".join(failed)))
        return 1
    note = (" (SKIPPED, so not all of CI: %s)" % "; ".join(skipped)) if skipped else ""
    print("\nci_local: GREEN%s" % note)
    return 0


def selftest() -> int:
    bad = 0

    def check(label, got, want):
        nonlocal bad
        if got != want:
            print("SELFTEST FAIL: %s -> %r, want %r" % (label, got, want))
            bad += 1

    wf = load_workflow(WORKFLOW.read_text(encoding="utf-8"))
    steps = checks_steps(wf)
    names = [s["name"] for s in steps]
    check("ui map step read", "UI map is current" in names, True)
    check("no pip line left", any("pip install" in s["run"] for s in steps), False)
    check("one pr-only step", sum(s["pr_only"] for s in steps), 1)
    check("reuse needs its dist", [s["pip"] for s in steps if "reuse lint" in s["run"]], [["reuse"]])
    check("events shards", events_shards(wf), [1, 2, 3, 4])

    synthetic = load_workflow(
        "jobs:\n  checks:\n    steps:\n"
        "      - uses: actions/checkout@x\n"
        "      - name: A\n        run: |\n          pip install --quiet pillow==10.4.0\n          python a.py\n"
        "      - name: B\n        if: github.event_name == 'pull_request'\n        run: python c.py --check-pr HEAD^1\n"
        "      - name: C\n        if: runner.os == 'Linux'\n        run: echo c\n"
        "      - run: echo unnamed\n")
    s = checks_steps(synthetic)
    check("uses skipped", len(s), 4)
    check("pip stripped", (s[0]["pip"], s[0]["run"].strip()), (["pillow"], "python a.py"))
    check("pr substitution", pr_command(s[1]["run"], "abc123"), "python c.py --check-pr abc123")
    check("other if skipped", bool(s[2]["skip_reason"]), True)
    check("unnamed step named", s[3]["name"], "step 5")
    check("missing dist", missing_dists(["no-such-dist-ci-local"]), ["no-such-dist-ci-local"])

    check("godot: unread only", touches_godot([".claude/settings.json", "changelog.d/x.md", "AGENTS.md"]), False)
    check("godot: nothing changed", touches_godot([]), False)
    for p in ["src/ui/x.gd", "tests/test_a.gd", "data/i18n/fr/ui.json", "tools/ci_local.py", "docs/a.md",
              ".github/workflows/tests.yml", "project.godot", "version.json", "docs/README.md"]:
        check("godot: %s" % p, touches_godot([".claude/x", p]), True)
    check("events: book", touches_events(["data/events/x.json"]), True)
    check("events: ui", touches_events(["src/ui/x.gd"]), False)

    check("checks mode", decide("checks", False, ["src/a.gd"], [], False)[:2], (False, False))
    check("suite mode", decide("suite", False, [], [], False)[:2], (True, False))
    check("suite beside godot", decide("suite", False, [], ["godot.exe"], False)[:2], (False, False))
    check("suite allowed concurrent", decide("suite", False, [], ["godot.exe"], True)[:2], (True, False))
    check("auto unread only", decide("auto", False, ["changelog.d/a.md"], [], False)[:2], (False, False))
    check("auto code", decide("auto", False, ["src/a.gd"], [], False)[:2], (True, False))
    check("auto events", decide("auto", False, ["data/events/a.json"], [], False)[:2], (True, True))
    check("auto unreadable change", decide("auto", False, None, [], False)[:2], (False, False))
    check("unreadable processes", decide("suite", True, [], None, False)[:2], (False, False))
    check("events flag", decide("checks", True, [], [], False)[:2], (False, True))

    # The tree runner: an exit code, the output, and a timeout that kills a child that sleeps.
    py = sys.executable
    rc, out = run_tree([py, "-c", "print('caf\\u00e9 \\u202f%')"], REPO, 60, env=utf8_env())
    check("run_tree output, UTF-8", (rc, out.strip()), (0, "café  %"))
    check("run_tree stdin", run_tree([py, "-c", "import sys; print(sys.stdin.read().upper())"], REPO, 60,
                                     stdin_text="abc")[1].strip(), "ABC")
    t0 = time.monotonic()
    rc, _ = run_tree([py, "-c", "import subprocess,sys; subprocess.run([sys.executable,'-c','import time; "
                      "time.sleep(20)']); print('late')"], REPO, 2)
    check("run_tree timeout kills the tree", (rc, time.monotonic() - t0 < 15), (None, True))

    if bad:
        return 1
    print("ci_local selftest: all checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
