#!/usr/bin/env python3
"""A queue of cards, worked one at a time by fresh headless Claude sessions.

  python tools/card_runner.py [--loop] [--max-sessions N] [--dry-run]
  python tools/card_runner.py --selftest

THE QUEUE lives in the main checkout's gitignored .superpowers/sdd/cards/:
  queue/<order>-<id>.md   a card: frontmatter, then the brief (goal, done-when, tests, frames)
  handoffs/<id>-NNN.md    what each session left; the next session starts from the newest
  logs/<id>-NNN.json      each session's `claude -p --output-format json` output
  done/, blocked/         where a card goes when a handoff says so
  inbox.md                one line per finished or blocked card, for the parent

A card's frontmatter (YAML):
  branch: interface/v5.3-x        required: the PR branch the card works on
  base: origin/main               where a new branch starts (default origin/main)
  depends_on: [491, 494]          PRs that must be MERGED before it starts
  owned_files: [src/ui/x.gd, tests/test_x.gd]   written to .claude/card-files.txt
  model: claude-opus-5-5          optional; effort: high (optional)

ONE CARD AT A TIME (version session rule 4: blocks run in sequence). The runner picks
the first card in name order whose dependencies are merged, gives it a worktree at the
main checkout's .claude/worktrees/card-<id> (kept between sessions; the parent removes
it after the merge), writes its owned files, and starts `claude -p` there with the card,
the newest handoff and the protocol below. The session ends by writing handoff NNN:

  state: DONE | CONTINUE | BLOCKED     DONE = the PR is open, CI green, handed to QA
  pr: <number or null>
  ci: green | red | pending | none

DONE moves the card to done/, BLOCKED (or no handoff) to blocked/ and stops the loop,
CONTINUE leaves it queued for a fresh session (--loop starts it at once, up to
--max-sessions per card). The runner never merges; a lock file keeps it single.
Dev-only, never ships.
"""
from __future__ import annotations

import argparse
import datetime
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

from ci_local import run_tree
from gate_pr import main_checkout, run, split_frontmatter

REPO = Path(__file__).resolve().parent.parent
SESSION_TIMEOUT_S = 6 * 3600
TOOLS = "Read,Edit,Write,Grep,Glob,Bash"
STATES = ("DONE", "CONTINUE", "BLOCKED")

PROTOCOL = """\
You are a builder child working ONE card, headless: nobody answers a question, so
decide within the card or stop BLOCKED. Read AGENTS.md first, its "Around a card" rules
above all. Your checkout is this worktree, on branch {branch}.

- Edit only the files in .claude/card-files.txt; an Edit or Write off it is refused. The
  guard cannot see an edit script run through Bash, so keep any script to those files too.
  A fix that needs another file goes in your handoff as BLOCKED, with the file and why.
- Run targeted tests only (python tools/suite_runner.py --ci tests/test_x.gd ...),
  never the full suite. Add every new test to tools/run_tests.sh and tools/ci_shards.json.
- Before every push: python tools/ci_local.py, green. Stage by name, never project.godot.
- Open or update the PR for {branch}; never merge it.
- Write .superpowers/sdd files to {sdd} (absolute: this worktree cannot see them).

Stop when the card's done-when is met (PR open, CI green), when you are blocked, or at
about 70 % context, whichever comes first. Before stopping, write {handoff} with this
exact frontmatter, then the sections, and stop:

---
state: DONE | CONTINUE | BLOCKED
pr: <number or null>
ci: green | red | pending | none
---
## Done
## Unverified (frames not shot, tests not run)
## Next (one concrete step)
"""


def now() -> str:
    return datetime.datetime.now().strftime("%Y-%m-%d %H:%M")


def pr_merged(pr: int) -> bool:
    done = subprocess.run(["gh", "pr", "view", str(pr), "--json", "state", "-q", ".state"],
                          cwd=str(REPO), capture_output=True, text=True)
    return done.returncode == 0 and done.stdout.strip() == "MERGED"


def card_id(path: Path) -> str:
    """queue/010-money-euro.md -> money-euro (the order prefix is only for sorting)."""
    return re.sub(r"^\d+-", "", path.stem)


def deps_of(meta: dict) -> list[int]:
    """depends_on as PR numbers; one number alone is a list of one. ValueError on anything else."""
    raw = meta.get("depends_on") or []
    raw = raw if isinstance(raw, list) else [raw]
    if any(isinstance(d, bool) or not isinstance(d, int) for d in raw):
        raise ValueError("depends_on must be PR numbers, got %r" % (meta.get("depends_on"),))
    return raw


def owned_of(meta: dict) -> list[str]:
    raw = meta.get("owned_files")
    return [raw] if isinstance(raw, str) else raw if isinstance(raw, list) else []


def card_problem(meta: dict) -> str:
    """Why a card cannot start as written, "" when it can."""
    if not isinstance(meta.get("branch"), str) or not meta["branch"].strip():
        return "no `branch:` in its frontmatter"
    try:
        deps_of(meta)
    except ValueError as e:
        return str(e)
    owned = owned_of(meta)
    # Without a list every edit would be refused (the card guard asks; headless, ask is no).
    if not owned or not all(isinstance(g, str) and g.strip() for g in owned):
        return "owned_files must be a non-empty list of globs"
    return ""


def pick(queue: list[Path], merged) -> tuple[Path | None, list[str]]:
    """The first card whose depends_on are all merged, and why each earlier one waits."""
    waits = []
    for path in sorted(queue):
        try:
            meta, _ = split_frontmatter(path.read_text(encoding="utf-8"))
        except Exception as e:  # OSError, yaml.YAMLError
            waits.append("%s: unreadable (%s)" % (path.name, str(e).splitlines()[0]))
            continue
        problem = card_problem(meta)
        if problem:
            waits.append("%s: %s" % (path.name, problem))
            continue
        open_deps = [d for d in deps_of(meta) if not merged(d)]
        if open_deps:
            waits.append("%s: waits on PR %s" % (path.name, ", ".join(map(str, open_deps))))
            continue
        return path, waits
    return None, waits


def handoffs_of(folder: Path, cid: str) -> list[Path]:
    return sorted(folder.glob("%s-[0-9][0-9][0-9].md" % cid))


def next_handoff(folder: Path, cid: str) -> Path:
    have = handoffs_of(folder, cid)
    n = int(have[-1].stem.rsplit("-", 1)[1]) + 1 if have else 1
    return folder / ("%s-%03d.md" % (cid, n))


def handoff_state(path: Path) -> tuple[str, dict]:
    """(DONE | CONTINUE | BLOCKED, frontmatter); a missing or malformed handoff is BLOCKED."""
    try:
        meta, _ = split_frontmatter(path.read_text(encoding="utf-8"))
    except OSError:
        return "BLOCKED", {"why": "no handoff written"}
    except Exception as e:  # yaml.YAMLError: a frontmatter the session wrote wrong
        return "BLOCKED", {"why": "handoff frontmatter unreadable: %s" % str(e).splitlines()[0]}
    state = str(meta.get("state", "")).strip().upper()
    if state not in STATES:
        return "BLOCKED", {**meta, "why": "handoff state %r is not one of %s" % (state, "/".join(STATES))}
    return state, meta


def card_files_text(card_name: str, globs: list[str]) -> str:
    return "# Owned files of card %s (tools/card_runner.py writes this; tools/protect_files.py reads it)\n%s\n" % (
        card_name, "\n".join(str(g) for g in globs))


def has_ref(ref: str) -> bool:
    return subprocess.run(["git", "rev-parse", "--verify", "--quiet", ref], cwd=str(REPO),
                          capture_output=True).returncode == 0


def ensure_worktree(wt: Path, branch: str, base: str) -> None:
    if wt.exists():
        # A CONTINUE picks up the same checkout -- but only a real worktree on the card's branch:
        # a half-removed folder would let git walk up to the main checkout and commit there.
        top = subprocess.run(["git", "-C", str(wt), "rev-parse", "--show-toplevel"], capture_output=True, text=True)
        head = subprocess.run(["git", "-C", str(wt), "branch", "--show-current"], capture_output=True, text=True)
        if top.returncode or Path(top.stdout.strip()).resolve() != wt.resolve() or head.stdout.strip() != branch:
            raise SystemExit("card_runner: %s exists but is not a worktree on %s; remove it "
                             "(`git worktree remove`) or fix the card" % (wt, branch))
        return
    run(["git", "fetch", "-q", "origin"], REPO)
    if has_ref("refs/heads/" + branch) or has_ref("refs/remotes/origin/" + branch):
        # git makes a local branch tracking origin's when only that exists: the PR's commits, kept.
        run(["git", "worktree", "add", str(wt), branch], REPO)
    else:
        run(["git", "worktree", "add", "-b", branch, str(wt), base], REPO)


def one_session(cards: Path, card: Path, claude: str, dry_run: bool) -> str:
    meta, brief = split_frontmatter(card.read_text(encoding="utf-8"))
    cid = card_id(card)
    root = main_checkout()
    wt = root / ".claude" / "worktrees" / ("card-" + cid)
    handoff = next_handoff(cards / "handoffs", cid)
    previous = handoffs_of(cards / "handoffs", cid)
    prompt = "# Card %s\n\n%s\n\n" % (cid, brief)
    if previous:
        prompt += "# The previous session's handoff (%s)\n\n%s\n\n" % (
            previous[-1].name, previous[-1].read_text(encoding="utf-8"))
    prompt += PROTOCOL.format(branch=meta["branch"], sdd=root / ".superpowers" / "sdd", handoff=handoff)
    # The prompt goes on stdin: a card plus a long handoff can pass Windows' 32 767-character command line.
    cmd = [claude, "-p", "--permission-mode", "dontAsk", "--allowedTools", TOOLS,
           "--add-dir", str(cards / "handoffs"), "--add-dir", str(root / ".superpowers" / "sdd"),
           "--output-format", "json"]
    if meta.get("model"):
        cmd += ["--model", str(meta["model"])]
    if meta.get("effort"):
        cmd += ["--effort", str(meta["effort"])]
    print("card_runner: %s -> %s (handoff %s)" % (card.name, wt, handoff.name), flush=True)
    if dry_run:
        print("  " + " ".join(cmd) + "  < prompt on stdin (%d chars):\n%s" % (len(prompt), prompt[:400]))
        return "DRY"

    ensure_worktree(wt, str(meta["branch"]), str(meta.get("base") or "origin/main"))
    (wt / ".claude").mkdir(exist_ok=True)
    (wt / ".claude" / "card-files.txt").write_text(card_files_text(cid, owned_of(meta)), encoding="utf-8")
    rc, out = run_tree(cmd, wt, SESSION_TIMEOUT_S, stdin_text=prompt)  # a timeout kills its Godots too
    log = cards / "logs" / (handoff.stem + ".json")
    log.write_text(out + ("" if rc is not None else "\ncard_runner: timed out after %d s\n" % SESSION_TIMEOUT_S),
                   encoding="utf-8")

    state, info = handoff_state(handoff)
    if state == "CONTINUE":
        return state
    dest = cards / ("done" if state == "DONE" else "blocked") / card.name
    shutil.move(str(card), str(dest))
    with open(cards / "inbox.md", "a", encoding="utf-8") as f:
        f.write("- %s [%s] %s, PR %s, CI %s -- handoffs/%s%s\n" % (
            now(), cid, state, info.get("pr"), info.get("ci"), handoff.name,
            (" (" + info["why"] + ")") if info.get("why") else ""))
    return state


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--loop", action="store_true", help="keep going until the queue is empty or a card blocks")
    ap.add_argument("--max-sessions", type=int, default=5, help="fresh sessions per card in one --loop run")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    args = ap.parse_args(argv)
    if args.selftest:
        return selftest()
    claude = shutil.which("claude")
    if not claude:
        print("card_runner: no `claude` on PATH", file=sys.stderr)
        return 2
    cards = main_checkout() / ".superpowers" / "sdd" / "cards"
    for sub in ("queue", "handoffs", "logs", "done", "blocked"):
        (cards / sub).mkdir(parents=True, exist_ok=True)
    lock = cards / ".runner.lock"
    try:
        fd = os.open(str(lock), os.O_CREAT | os.O_EXCL | os.O_WRONLY)
    except FileExistsError:
        print("card_runner: %s exists -- another runner, or a crashed one (delete it then)" % lock, file=sys.stderr)
        return 2
    os.write(fd, json.dumps({"pid": os.getpid(), "since": now()}).encode())
    os.close(fd)
    sessions: dict[str, int] = {}
    try:
        while True:
            card, waits = pick(list((cards / "queue").glob("*.md")), pr_merged)
            for w in waits:
                print("card_runner: " + w)
            if card is None:
                print("card_runner: no card ready")
                return 0
            cid = card_id(card)
            if sessions.get(cid, 0) >= args.max_sessions:
                print("card_runner: %s had %d sessions in this run; stopping" % (cid, sessions[cid]))
                return 1
            sessions[cid] = sessions.get(cid, 0) + 1
            state = one_session(cards, card, claude, args.dry_run)
            print("card_runner: %s -> %s" % (cid, state))
            if state == "BLOCKED":
                return 1
            if not args.loop or args.dry_run:
                return 0
    finally:
        lock.unlink(missing_ok=True)


def selftest() -> int:
    import tempfile
    bad = 0

    def check(label, got, want):
        nonlocal bad
        if got != want:
            print("SELFTEST FAIL: %s -> %r, want %r" % (label, got, want))
            bad += 1

    with tempfile.TemporaryDirectory() as tmp:
        q = Path(tmp)
        (q / "010-a.md").write_text("---\nbranch: x/a\ndepends_on: [5]\nowned_files: [a.gd]\n---\nA\n",
                                    encoding="utf-8")
        (q / "020-b.md").write_text("---\nbranch: x/b\nowned_files: [src/ui/b.gd]\n---\nB\n", encoding="utf-8")
        (q / "005-c.md").write_text("no frontmatter\n", encoding="utf-8")
        (q / "006-d.md").write_text("---\nbranch: [\n---\n", encoding="utf-8")
        (q / "007-e.md").write_text("---\njust words\n---\n", encoding="utf-8")
        cards = sorted(q.glob("*.md"))
        got, waits = pick(cards, lambda pr: False)
        check("blocked dep skipped", got.name if got else None, "020-b.md")
        check("waits named", len(waits), 4)
        got, _ = pick(cards, lambda pr: True)
        check("dep merged", got.name if got else None, "010-a.md")
        check("card id", card_id(q / "010-money-euro.md"), "money-euro")

    ok = {"branch": "x/a", "owned_files": ["a.gd"]}
    check("good card", card_problem(ok), "")
    check("one dep alone", deps_of({"depends_on": 491}), [491])
    check("no deps", deps_of({}), [])
    for value in (["#491"], "491", [True], [1.5]):
        check("bad deps %r" % (value,), bool(card_problem({**ok, "depends_on": value})), True)
    check("one owned file alone", (card_problem({**ok, "owned_files": "src/ui/x.gd"}),
                                   owned_of({"owned_files": "src/ui/x.gd"})), ("", ["src/ui/x.gd"]))
    for value in (None, [], [""], [3]):
        check("bad owned %r" % (value,), bool(card_problem({**ok, "owned_files": value})), True)
    check("blank branch", bool(card_problem({**ok, "branch": " "})), True)

    with tempfile.TemporaryDirectory() as tmp:
        h = Path(tmp) / "h"
        h.mkdir()
        check("first handoff", next_handoff(h, "a").name, "a-001.md")
        (h / "a-001.md").write_text("---\nstate: continue\npr: 12\nci: red\n---\n", encoding="utf-8")
        (h / "a-002.md").write_text("---\nstate: DONE\npr: 12\nci: green\n---\n## Done\n", encoding="utf-8")
        check("next handoff", next_handoff(h, "a").name, "a-003.md")
        check("other card's handoffs ignored", next_handoff(h, "ab").name, "ab-001.md")
        check("state lower-case", handoff_state(h / "a-001.md")[0], "CONTINUE")
        check("state done", handoff_state(h / "a-002.md")[1].get("ci"), "green")
        check("missing handoff", handoff_state(h / "a-009.md")[0], "BLOCKED")
        (h / "a-004.md").write_text("---\nstate: maybe\n---\n", encoding="utf-8")
        check("bad state", handoff_state(h / "a-004.md")[0], "BLOCKED")
        (h / "a-005.md").write_text("---\nstate: DONE | CONTINUE\npr: [\n---\n", encoding="utf-8")
        check("broken yaml", handoff_state(h / "a-005.md")[0], "BLOCKED")
        check("not a mapping", handoff_state(h / "a-001.md")[0], "CONTINUE")

    check("card files", card_files_text("b", ["src/ui/b.gd", "tests/**"]).splitlines()[1:], ["src/ui/b.gd", "tests/**"])
    check("protocol fills", "{" in PROTOCOL.format(branch="b", sdd="S", handoff="H"), False)
    if bad:
        return 1
    print("card_runner selftest: all checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
