#!/usr/bin/env python3
"""A PR's gates in parallel: QA, balance, design and copy, one headless Claude each.

  python tools/gate_pr.py <PR> [--gates qa,balance,design,copy] [--model M] [--effort E]
                               [--bar TEXT] [--allow-concurrent] [--keep] [--dry-run]
  python tools/gate_pr.py --selftest

Each gate gets its own detached worktree of the PR's head (the balance gate a second one
at the base) under the main checkout's .claude/worktrees/gate-<PR>-<gate>, and runs
`claude -p` with its role from .claude/agents/<gate>-gate.md -- read from THIS checkout
and passed as --append-system-prompt, so a PR branched before these files existed is
gated the same way. Each writes a JSON verdict; this merges them into one:

  MERGE      every gate PASS
  FIX ROUND  a gate has a TAKE (each listed with its gate and place)
  BLOCKED    a gate wrote no readable verdict, said BLOCKED, or timed out

The report is <main>/.superpowers/sdd/gates/PR-<N>/verdict.md (gitignored, beside the
qa folder), each gate's JSON and its session log beside it; the one line the QA brief
asks for is printed last. Worktrees are removed after the run unless --keep.

ONE GODOT AT A TIME (AGENTS.md): every gate runs isolated in its own checkout, which the
rule allows; a timing probe is never run here. It will not start beside another Godot
(the editor included) unless --allow-concurrent. The CPU is split between the gates
that run Godot: -j = cores // those gates, at most 8 (the runners' own measured cap).

It never pushes, merges or comments on the PR. Spends one Claude session per gate.
Dev-only, never ships.
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from ci_local import godot_processes, run_tree

REPO = Path(__file__).resolve().parent.parent
GATES = ("qa", "balance", "design", "copy")
GODOT_GATES = ("qa", "balance", "copy")  # the gates that start a Godot pool
GATE_TIMEOUT_S = 4 * 3600
JOBS_CAP = 8  # suite_runner.py and balance_parallel.py default to min(8, cores)
DEFAULT_BAR = ("breaks a playthrough or a visible UI flow; UI that fails silently; a "
               "test-enforced rule; a sim number outside the declared re-baseline")
VERDICT_SHAPE = ('{"gate": "<gate>", "verdict": "PASS" | "TAKE" | "BLOCKED", '
                 '"takes": [{"where": "file:line or frame/zone", "what": "...", "bar": "..."}], '
                 '"records": ["..."], "ran": ["command -> result"], "not_run": ["what -- why"]}')


def run(cmd: list[str], cwd: Path | str, check: bool = True) -> str:
    done = subprocess.run(cmd, cwd=str(cwd), capture_output=True, text=True, encoding="utf-8", errors="replace")
    if check and done.returncode != 0:
        raise SystemExit("gate_pr: `%s` failed:\n%s" % (" ".join(cmd), (done.stderr or done.stdout).strip()))
    return done.stdout.strip()


def main_checkout() -> Path:
    common = Path(run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], REPO))
    return common.parent


def split_frontmatter(text: str) -> tuple[dict, str]:
    """(frontmatter, body) of an agent or card file; ({}, text) without one."""
    import yaml
    lines = text.replace("\r\n", "\n").split("\n")
    if not lines or lines[0].strip() != "---":
        return {}, text
    try:
        end = lines.index("---", 1)
    except ValueError:
        return {}, text
    meta = yaml.safe_load("\n".join(lines[1:end]))
    return (meta if isinstance(meta, dict) else {}), "\n".join(lines[end + 1:]).strip()


def jobs_per_gate(gates: list[str], cores: int) -> int:
    n = sum(1 for g in gates if g in GODOT_GATES)
    return max(1, min(JOBS_CAP, cores // max(1, n)))


def merge_verdicts(gates: list[str], verdicts: dict) -> tuple[str, list[tuple[str, dict]]]:
    """(MERGE | FIX ROUND | BLOCKED, [(gate, take)]) from each gate's parsed JSON or None."""
    takes, blocked = [], False
    for g in gates:
        v = verdicts.get(g)
        if not isinstance(v, dict) or v.get("verdict") not in ("PASS", "TAKE", "BLOCKED"):
            blocked = True
            continue
        if v["verdict"] == "BLOCKED":
            blocked = True
        for t in v.get("takes") or []:
            takes.append((g, t if isinstance(t, dict) else {"what": str(t)}))
        if v["verdict"] == "TAKE" and not v.get("takes"):
            takes.append((g, {"what": "TAKE with no item listed"}))
    if blocked:
        return "BLOCKED", takes
    return ("FIX ROUND" if takes else "MERGE"), takes


def gate_label(v) -> str:
    return v.get("verdict", "?") if isinstance(v, dict) else "no verdict"


def report(pr: int, head: str, gates: list[str], verdicts: dict, overall: str, takes: list) -> tuple[str, str]:
    """(verdict.md text, the one line)."""
    states = ", ".join("%s %s" % (g, gate_label(verdicts.get(g))) for g in gates)
    word = "FIX ROUND (%d TAKEs)" % len(takes) if overall == "FIX ROUND" else overall
    line = "PR %d @ %s: %s -- %s" % (pr, head[:9], word, states)
    out = ["# Gate PR #%d @ %s -- %s" % (pr, head[:9], word), "", line, ""]
    if takes:
        out += ["## TAKEs", ""]
        out += ["- [%s] %s: %s%s" % (g, t.get("where", "?"), t.get("what", ""),
                                     (" (bar: %s)" % t["bar"]) if t.get("bar") else "") for g, t in takes]
        out.append("")
    for key, title in (("not_run", "Not run"), ("records", "Records"), ("ran", "Ran")):
        rows = [(g, r) for g in gates if isinstance(verdicts.get(g), dict) for r in verdicts[g].get(key) or []]
        if rows:
            out += ["## " + title, ""] + ["- [%s] %s" % (g, r) for g, r in rows] + [""]
    return "\n".join(out), line


def prompt_for(gate: str, pr: int, title: str, head: str, base: str, wt: Path, base_wt: Path | None,
               sdd: Path, jobs: int, bar: str, verdict_path: Path) -> str:
    lines = [
        "PR #%d \"%s\": head %s, base %s (the merge-base with main)." % (pr, title, head, base),
        "Your worktree: %s (detached at the head; you are in it)." % wt,
    ]
    if base_wt:
        lines.append("Base worktree: %s (detached at the base)." % base_wt)
    lines += [
        "Main checkout's sdd folder (qa-brief.md, qa/): %s" % sdd,
        "Files your instructions name under .claude/ or tools/ that your worktree lacks are in %s; "
        "run such a tool on your worktree with its --root flag where it has one "
        "(python %s --root <your worktree>)." % (REPO, REPO / "tools" / "ci_local.py"),
        "Your -j budget: %d. The other gates run beside you, each isolated in its own checkout." % jobs,
        "Severity bar: %s." % bar,
        "Write your verdict to %s as JSON, exactly this shape: %s" % (verdict_path, VERDICT_SHAPE.replace("<gate>", gate)),
    ]
    return "\n".join(lines)


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("pr", nargs="?", type=int)
    ap.add_argument("--gates", default=",".join(GATES))
    ap.add_argument("--model", default=None)
    ap.add_argument("--effort", default=None)
    ap.add_argument("--bar", default=DEFAULT_BAR)
    ap.add_argument("--allow-concurrent", action="store_true")
    ap.add_argument("--keep", action="store_true", help="keep the gate worktrees")
    ap.add_argument("--dry-run", action="store_true", help="print the plan and the commands, start nothing")
    ap.add_argument("--selftest", action="store_true")
    args = ap.parse_args(argv)
    if args.selftest:
        return selftest()
    if args.pr is None:
        ap.error("a PR number is required")
    gates = [g.strip() for g in args.gates.split(",") if g.strip()]
    bad = [g for g in gates if g not in GATES]
    if bad or not gates:
        ap.error("unknown gate(s) %s; choose from %s" % (bad, ",".join(GATES)))
    claude = shutil.which("claude")
    if not claude:
        print("gate_pr: no `claude` on PATH", file=sys.stderr)
        return 2
    running = godot_processes()
    godot_busy = not args.allow_concurrent and (running is None or bool(running))  # None: unreadable, the safe side
    if godot_busy and not args.dry_run:
        print("gate_pr: another Godot is running (%s); one Godot at a time. --allow-concurrent only "
              "if every other run is isolated in its own checkout." % (", ".join(running or ["unknown"])),
              file=sys.stderr)
        return 2

    root = main_checkout()
    sdd = root / ".superpowers" / "sdd"
    info = json.loads(run(["gh", "pr", "view", str(args.pr), "--json", "headRefOid,baseRefName,title"], REPO))
    head, title = info["headRefOid"], info["title"]
    run(["git", "fetch", "-q", "origin", "refs/pull/%d/head" % args.pr, info["baseRefName"]], REPO)
    if run(["git", "rev-parse", "FETCH_HEAD"], REPO) != head:
        print("gate_pr: the fetched head is not the PR's head %s (it moved?)" % head, file=sys.stderr)
        return 2
    base = run(["git", "merge-base", "origin/" + info["baseRefName"], head], REPO)
    jobs = jobs_per_gate(gates, os.cpu_count() or 1)
    out = sdd / "gates" / ("PR-%d" % args.pr)

    plan = []
    for g in gates:
        wt = root / ".claude" / "worktrees" / ("gate-%d-%s" % (args.pr, g))
        base_wt = wt.with_name(wt.name + "-base") if g == "balance" else None
        meta, body = split_frontmatter((REPO / ".claude" / "agents" / ("%s-gate.md" % g)).read_text(encoding="utf-8"))
        tools = str(meta.get("tools") or "Read,Grep,Glob,Bash,Write").replace(" ", "")
        prompt = prompt_for(g, args.pr, title, head, base, wt, base_wt, sdd, jobs, args.bar, out / ("%s.json" % g))
        cmd = [claude, "-p", "--append-system-prompt", body, "--permission-mode", "dontAsk", "--allowedTools", tools,
               "--add-dir", str(sdd), "--add-dir", str(REPO), "--add-dir", str(out), "--output-format", "json"]
        if base_wt:
            cmd += ["--add-dir", str(base_wt)]
        if args.model:
            cmd += ["--model", args.model]
        if args.effort:
            cmd += ["--effort", args.effort]
        plan.append((g, wt, base_wt, cmd, prompt))

    print("gate_pr: PR %d @ %s, base %s, gates %s, -j %d each" % (args.pr, head[:9], base[:9], ",".join(gates), jobs))
    if args.dry_run:
        for g, wt, base_wt, cmd, prompt in plan:
            print("\n[%s] worktree %s%s\n  %s\n  < stdin:\n%s" % (
                g, wt, (" + base " + str(base_wt)) if base_wt else "",
                " ".join(c if len(c) < 120 else c[:117] + "..." for c in cmd), prompt))
        if godot_busy:
            print("\ngate_pr: a real run would refuse now: another Godot is running (%s)"
                  % ", ".join(running or ["unknown"]))
        return 0

    for _, wt, base_wt, _, _ in plan:
        for path in [p for p in (wt, base_wt) if p]:
            if path.exists():
                print("gate_pr: %s exists -- a gate run still there? remove it with "
                      "`git worktree remove %s` first" % (path, path), file=sys.stderr)
                return 2
    out.mkdir(parents=True, exist_ok=True)
    made: list[Path] = []
    try:
        for g, wt, base_wt, _, _ in plan:
            run(["git", "worktree", "add", "--detach", str(wt), head], REPO)
            made.append(wt)
            if base_wt:
                run(["git", "worktree", "add", "--detach", str(base_wt), base], REPO)
                made.append(base_wt)
            (out / ("%s.json" % g)).unlink(missing_ok=True)

        def one(item):
            g, wt, _, cmd, prompt = item
            # Prompt on stdin; a timeout kills the session's whole tree, its Godot pools included.
            rc, text = run_tree(cmd, wt, GATE_TIMEOUT_S, stdin_text=prompt)
            if rc is None:
                text += "\ngate_pr: timed out after %d s\n" % GATE_TIMEOUT_S
            (out / ("%s.log.json" % g)).write_text(text, encoding="utf-8")
            try:
                return g, json.loads((out / ("%s.json" % g)).read_text(encoding="utf-8"))
            except (OSError, ValueError):
                return g, None

        with ThreadPoolExecutor(max_workers=len(plan)) as pool:
            verdicts = dict(pool.map(one, plan))
    finally:
        if not args.keep:
            for path in reversed(made):
                done = subprocess.run(["git", "worktree", "remove", "--force", str(path)], cwd=str(REPO),
                                      capture_output=True, text=True)
                if done.returncode:  # a locked file: say so, or the next run refuses with "exists"
                    print("gate_pr: could not remove %s: %s" % (path, (done.stderr or done.stdout).strip()),
                          file=sys.stderr)

    overall, takes = merge_verdicts(gates, verdicts)
    text, line = report(args.pr, head, gates, verdicts, overall, takes)
    (out / "verdict.md").write_text(text + "\n", encoding="utf-8")
    print("gate_pr: %s" % (out / "verdict.md"))
    print(line)
    return 0 if overall == "MERGE" else 1


def selftest() -> int:
    bad = 0

    def check(label, got, want):
        nonlocal bad
        if got != want:
            print("SELFTEST FAIL: %s -> %r, want %r" % (label, got, want))
            bad += 1

    ok = {"verdict": "PASS"}
    take = {"verdict": "TAKE", "takes": [{"where": "src/ui/a.gd:3", "what": "wraps"}]}
    check("all pass", merge_verdicts(["qa", "copy"], {"qa": ok, "copy": ok})[0], "MERGE")
    check("one take", merge_verdicts(["qa", "copy"], {"qa": ok, "copy": take}), ("FIX ROUND", [("copy", take["takes"][0])]))
    check("missing", merge_verdicts(["qa", "copy"], {"qa": ok, "copy": None})[0], "BLOCKED")
    check("blocked word", merge_verdicts(["qa"], {"qa": {"verdict": "BLOCKED"}})[0], "BLOCKED")
    check("bad word", merge_verdicts(["qa"], {"qa": {"verdict": "OK"}})[0], "BLOCKED")
    check("take without items", len(merge_verdicts(["qa"], {"qa": {"verdict": "TAKE"}})[1]), 1)
    check("string take", merge_verdicts(["qa"], {"qa": {"verdict": "TAKE", "takes": ["x"]}})[1], [("qa", {"what": "x"})])

    check("jobs 16 cores, 3 godot gates", jobs_per_gate(list(GATES), 16), 5)
    check("jobs 32 cores, 3 godot gates", jobs_per_gate(list(GATES), 32), 8)
    check("jobs design only", jobs_per_gate(["design"], 16), 8)
    check("jobs 2 cores", jobs_per_gate(list(GATES), 2), 1)

    meta, body = split_frontmatter("---\nname: x-gate\ntools: Read, Bash\n---\n\nBody line\n")
    check("frontmatter", (meta.get("name"), meta.get("tools"), body), ("x-gate", "Read, Bash", "Body line"))
    check("no frontmatter", split_frontmatter("plain"), ({}, "plain"))
    for g in GATES:
        meta, body = split_frontmatter((REPO / ".claude" / "agents" / ("%s-gate.md" % g)).read_text(encoding="utf-8"))
        check("agent %s named" % g, meta.get("name"), "%s-gate" % g)
        check("agent %s has a body" % g, len(body) > 200, True)

    text, line = report(7, "abcdef1234", ["qa", "copy"], {"qa": ok, "copy": take}, "FIX ROUND", [("copy", take["takes"][0])])
    check("one line", line, "PR 7 @ abcdef123: FIX ROUND (1 TAKEs) -- qa PASS, copy TAKE")
    check("take listed", "- [copy] src/ui/a.gd:3: wraps" in text, True)

    if bad:
        return 1
    print("gate_pr selftest: all checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
