"""PreToolUse hook (Bash): a `git push` hears what CI would say first.

Wired in .claude/settings.json beside guard_commit_shards.py. Most CI reds of V5.3
were a `checks` step or a suite test nobody ran before the push (ui_map, a pinned
money string, the pseudo-locale fit); each cost a fix round and a context.

On a `git push` it runs tools/ci_local.py in the checkout the push runs from, in the
mode NATION_PREPUSH names (the switch -- set it in .claude/settings.local.json's
"env", or the shell):

  checks  (default) CI's `checks` job, no Godot, ~20 s
  suite   checks + the whole suite (minutes; one Godot at a time still holds)
  auto    checks, + the suite unless the change is only paths no test reads, and no
          other Godot is running (ci_local.py decides and says why)
  off     nothing

On a red (ci_local's own "RED" line, never a crash) it answers permissionDecision "ask"
with the report's tail, so the human decides; it never denies. A green with steps not
run (a missing pip package, a suite left out), a timeout, or ci_local unable to run
(exit 2: no PyYAML, no bash) passes with a systemMessage saying what was not checked.
A green, a non-push command, `--delete` / `--dry-run`, a
checkout without tools/ci_local.py, or anything it cannot read passes silently
(fail-open, like every hook here). The checkout is found the way
guard_commit_shards.py finds a commit's: a leading `cd <path> &&`, then each
`git -C <path>`.

Dev-only, never ships.   python tools/guard_push.py --selftest
"""

import json
import os
import re
import sys

from ci_local import run_tree, utf8_env
from guard_commit_shards import _C_OPT, _CD, _GLOBAL, _unquote, resolve, toplevel

PUSH = re.compile(r"(?<![\w./-])git(?P<opts>%s)\s+push(?![\w-])(?P<rest>[^;&|\n]*)" % _GLOBAL)
MODES = ("checks", "suite", "auto", "off")
# A Godot suite can take tens of minutes; settings.json's timeout sits above the longest.
TIMEOUT_S = {"checks": 300, "suite": 2400, "auto": 2400}
TAIL = 60


def push_calls(command):
    """[(cd, [-C paths])] for each real `git ... push` in the command, in order."""
    calls = []
    for m in PUSH.finditer(command):
        if re.search(r"(?:^|\s)(?:--delete|-d|--dry-run|-n)(?:\s|$)", m.group("rest")):
            continue
        cd = None
        for c in _CD.finditer(command[:m.start()]):
            cd = _unquote(c.group(1))
        calls.append((cd, [_unquote(t) for t in _C_OPT.findall(m.group("opts") or "")]))
    return calls


def mode_from_env():
    mode = os.environ.get("NATION_PREPUSH", "checks").strip().lower() or "checks"
    return mode if mode in MODES else "checks"


def run_ci_local(root, mode):
    """("red", report) on a red, ("skipped", the GREEN line) when green with steps not run,
    ("", "") on a plain green or when it cannot be judged (fail-open)."""
    try:
        rc, out = run_tree([sys.executable, os.path.join(root, "tools", "ci_local.py"), "--mode", mode],
                           root, TIMEOUT_S[mode], env=utf8_env())
    except Exception:  # no python, a bad root: fail open
        return "", ""
    return judge(rc, out)


def judge(rc, out):
    lines = out.strip().splitlines()
    # Only ci_local's own verdict line counts: a crash (a traceback, exit 1) is not a red.
    if rc == 1 and any(l.startswith("ci_local: RED") for l in lines):
        kept = [l for l in lines if not l.startswith("  PASS")]
        return "red", "\n".join(kept[-TAIL:])
    green = [l for l in lines if l.startswith("ci_local: GREEN (SKIPPED")]
    if rc == 0 and green:
        return "skipped", green[-1]
    # Not checked at all (no PyYAML, no bash, a timeout): pass, but say so.
    if rc is None:
        return "skipped", "ci_local timed out, so nothing was checked"
    if rc == 2:
        return "skipped", "ci_local could not run (%s), so nothing was checked" % (lines[-1] if lines else "exit 2")
    return "", ""


def main():
    if "--selftest" in sys.argv[1:]:
        return selftest()
    mode = mode_from_env()
    if mode == "off":
        return 0
    try:
        payload = json.load(sys.stdin)
    except Exception:
        return 0
    if not isinstance(payload, dict):
        return 0
    tool_input = payload.get("tool_input")
    command = str(tool_input.get("command") or "") if isinstance(tool_input, dict) else ""
    calls = push_calls(command)
    if not calls:
        return 0
    base = os.environ.get("CLAUDE_PROJECT_DIR") or str(payload.get("cwd") or "")
    if not base:
        return 0
    reports, skips, seen = [], [], set()
    for call in calls:
        root = toplevel(resolve(base, call))
        if root is None or root in seen:
            continue
        seen.add(root)
        if not os.path.isfile(os.path.join(root, "tools", "ci_local.py")):
            continue
        kind, text = run_ci_local(root, mode)
        if kind == "red":
            reports.append("%s:\n%s" % (root.replace("\\", "/"), text))
        elif kind == "skipped":
            skips.append(text)
    if skips and not reports:
        # Green with steps not run is not all of CI: say so, never block on it.
        print(json.dumps({"systemMessage": "guard_push (%s): %s" % (mode, " | ".join(skips))}))
    if reports:
        print(json.dumps({
            "hookSpecificOutput": {
                "hookEventName": "PreToolUse",
                "permissionDecision": "ask",
                "permissionDecisionReason": (
                    "tools/ci_local.py --mode %s is RED, so CI will be too. Fix and re-run "
                    "it before pushing (NATION_PREPUSH picks the mode).\n" % mode
                    + "\n\n".join(reports)
                ),
            }
        }))
    return 0


def selftest():
    bad = 0

    def check(label, got, want):
        nonlocal bad
        if got != want:
            print("SELFTEST FAIL: %s -> %r, want %r" % (label, got, want))
            bad += 1

    cases = [
        ("git push", [(None, [])]),
        ("git push -u origin feature/x", [(None, [])]),
        ("cd wt && git push origin HEAD", [("wt", [])]),
        ("git -C wt push", [(None, ["wt"])]),
        ('git -C "my wt" push --force-with-lease', [(None, ["my wt"])]),
        ("git add a && git commit -m x && git push", [(None, [])]),
        ("git push origin --delete old", []),
        ("git push -d origin old", []),
        ("git push --dry-run", []),
        ("git push -n", []),
        ("git status", []),
        ("git log --grep push", []),
        ("echo git push", [(None, [])]),  # a quoted mention still counts: asking is the safe side
        ("git push-all", []),
        ("git stash push -m x", []),
    ]
    for cmd, want in cases:
        check("push_calls(%r)" % cmd, push_calls(cmd), want)

    red = "ci_local: mode=checks\n  PASS 1s A\n  FAIL 1s B\n\nci_local: RED -- 1 failed: B"
    check("red", judge(1, red), ("red", "ci_local: mode=checks\n  FAIL 1s B\n\nci_local: RED -- 1 failed: B"))
    check("crash is not red", judge(1, "Traceback (most recent call last):\n  ...\nUnicodeEncodeError"), ("", ""))
    check("setup error", judge(2, "ci_local: no bash"),
          ("skipped", "ci_local could not run (ci_local: no bash), so nothing was checked"))
    check("timeout", judge(None, "ci_local: mode=suite"), ("skipped", "ci_local timed out, so nothing was checked"))
    check("green", judge(0, "ci_local: GREEN"), ("", ""))
    check("green with skips", judge(0, "x\nci_local: GREEN (SKIPPED, so not all of CI: suite)"),
          ("skipped", "ci_local: GREEN (SKIPPED, so not all of CI: suite)"))

    for value, want in [(None, "checks"), ("", "checks"), ("AUTO", "auto"), ("suite", "suite"),
                        ("off", "off"), ("bogus", "checks")]:
        old = os.environ.pop("NATION_PREPUSH", None)
        if value is not None:
            os.environ["NATION_PREPUSH"] = value
        check("mode %r" % value, mode_from_env(), want)
        os.environ.pop("NATION_PREPUSH", None)
        if old is not None:
            os.environ["NATION_PREPUSH"] = old

    if bad:
        return 1
    print("guard_push selftest: all checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
