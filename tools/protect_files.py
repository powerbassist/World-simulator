"""PreToolUse hook (Edit|Write|MultiEdit): stop edits to files a machine owns.

Wired in .claude/settings.json. The git-staging half of this footgun is guarded
at user level (repo-guards, godot-stage-guard.py); nothing guarded the EDIT.

  deny -- the engine or the runner generates it, a hand edit is always wrong:
          .godot/**, reports/suite_runs/**, *.uid
  ask  -- a real edit is sometimes right (AGENTS.md: an engine bump, an autoload
          fix, the committed icon imports), so the human decides:
          project.godot, *.import

Paths are judged relative to the project root (or, under
.claude/worktrees/<name>/, to that worktree's root), so every checkout is
guarded the same way. A file outside the
root, or a payload this script cannot read, passes: a guard that fails closed
would block every edit on a malformed event.

  ask  -- (opt-in) the checkout holds .claude/card-files.txt and the file is not
          on it: the card's owned files, one glob a line (`**` any depth, `*`
          one name, `#` a comment), written by the parent when it briefs a
          child. A fix that needs a file off the list goes to the parent first
          (AGENTS.md, Workflow). No card file, no check.

Dev-only, never ships.   python tools/protect_files.py --selftest
"""

import json
import os
import re
import sys

from lint_on_edit import find_root

CARD_FILE = ".claude/card-files.txt"

DENY_PREFIXES = (".godot/", "reports/suite_runs/")
DENY_SUFFIXES = (".uid",)
ASK_NAMES = ("project.godot",)
ASK_SUFFIXES = (".import",)


def relative_path(payload):
    tool_input = payload.get("tool_input")
    path = str(tool_input.get("file_path") or "") if isinstance(tool_input, dict) else ""
    if not path:
        return None
    root = os.environ.get("CLAUDE_PROJECT_DIR") or str(payload.get("cwd") or "")
    if not root:
        return None
    if not os.path.isabs(path):
        path = os.path.join(root, path)
    try:
        rel = os.path.relpath(os.path.normpath(path), os.path.normpath(root))
    except ValueError:  # another drive on Windows
        return None
    rel = rel.replace("\\", "/").lower()
    if rel.startswith("../") or rel == "..":
        return None
    # A session in the main checkout can edit a worktree's files; judge them
    # by their own root, as the worktree's own session would.
    if rel.startswith(".claude/worktrees/"):
        rel = "/".join(rel.split("/")[3:])
    return rel


def decide(rel):
    if rel.startswith(DENY_PREFIXES) or rel.endswith(DENY_SUFFIXES):
        return "deny", (
            rel + " is generated (the engine or the test runner writes it); "
            "regenerate it instead of editing it."
        )
    if rel in ASK_NAMES:
        return "ask", (
            "project.godot is rewritten by every editor open and is never staged "
            "(AGENTS.md). Approve only for a deliberate change such as an engine "
            "bump or an autoload fix."
        )
    if rel.endswith(ASK_SUFFIXES):
        return "ask", (
            rel + " is an import record the editor writes; edit it by hand only "
            "for a deliberate import setting."
        )
    return None, ""


def glob_regex(glob):
    """A card glob as a regex over a root-relative, lower-case, slash path."""
    out, i = [], 0
    while i < len(glob):
        if glob.startswith("**/", i):
            out.append("(?:.*/)?")
            i += 3
        elif glob.startswith("**", i):
            out.append(".*")
            i += 2
        elif glob[i] == "*":
            out.append("[^/]*")
            i += 1
        elif glob[i] == "?":
            out.append("[^/]")
            i += 1
        else:
            out.append(re.escape(glob[i]))
            i += 1
    return re.compile("".join(out) + r"\Z")


def card_globs(text):
    globs = [line.strip().replace("\\", "/").removeprefix("./").lower() for line in text.splitlines()
             if line.strip() and not line.strip().startswith("#")]
    return [g + "**" if g.endswith("/") else g for g in globs]  # a folder: everything under it


def on_card(rel, globs):
    return any(glob_regex(g).match(rel) for g in globs)


def card_verdict(payload):
    """("ask", reason) when the checkout has a card file and the edit is off it."""
    tool_input = payload.get("tool_input")
    path = str(tool_input.get("file_path") or "") if isinstance(tool_input, dict) else ""
    if not path:
        return None, ""
    if not os.path.isabs(path):
        base = os.environ.get("CLAUDE_PROJECT_DIR") or str(payload.get("cwd") or "")
        if not base:
            return None, ""
        path = os.path.join(base, path)
    root = find_root(path)
    if root is None:
        return None, ""
    try:
        # utf-8-sig: PowerShell 5.1 writes a BOM, which would glue itself to the first glob.
        with open(os.path.join(root, CARD_FILE), encoding="utf-8-sig") as f:
            globs = card_globs(f.read())
    except FileNotFoundError:  # no card file: the check is off
        return None, ""
    except (OSError, ValueError):  # there but unreadable (UTF-16, locked): ask rather than drop the guard
        return "ask", (CARD_FILE + " exists but cannot be read as UTF-8; ask the parent before editing.")
    try:
        rel = os.path.relpath(os.path.normpath(path), root).replace("\\", "/").lower()
    except ValueError:
        return None, ""
    if on_card(rel, globs):
        return None, ""
    return "ask", (
        rel + " is not on this card's files (" + CARD_FILE + "). Another child may own it: "
        "ask the parent before editing it (AGENTS.md, Workflow). Approve only if the parent "
        "or the author already granted it."
    )


def main():
    if "--selftest" in sys.argv[1:]:
        return selftest()
    try:
        payload = json.load(sys.stdin)
    except Exception:
        return 0
    if not isinstance(payload, dict):  # valid JSON, but a list or a number
        return 0
    rel = relative_path(payload)
    verdict, reason = decide(rel) if rel is not None else (None, "")
    if not verdict:
        verdict, reason = card_verdict(payload)
    if verdict:
        print(json.dumps({
            "hookSpecificOutput": {
                "hookEventName": "PreToolUse",
                "permissionDecision": verdict,
                "permissionDecisionReason": reason,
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

    globs = card_globs("# card V5.3-x\nsrc/ui/budget_*.gd\ntests/**\n./docs/A.md\n\nchangelog.d/*.md\n")
    check("globs", globs, ["src/ui/budget_*.gd", "tests/**", "docs/a.md", "changelog.d/*.md"])
    for rel, want in [("src/ui/budget_panel.gd", True), ("src/ui/sub/budget_panel.gd", False),
                      ("tests/test_a.gd", True), ("tests/deep/x/test_b.gd", True),
                      ("docs/a.md", True), ("docs/ab.md", False), ("src/sim/finance_bill.gd", False),
                      ("changelog.d/interface-x.md", True), (".claude/card-files.txt", False)]:
        check("on_card(%r)" % rel, on_card(rel, globs), want)
    check("dot folder kept", card_globs(".claude/skills/**"), [".claude/skills/**"])
    check("trailing slash is a folder", on_card("src/ui/x/y.gd", card_globs("src/ui/")), True)
    check("bare folder is a file", on_card("src/ui/y.gd", card_globs("src/ui")), False)
    check("**/ any depth", on_card("a/b/c.gd", ["**/c.gd"]), True)
    check("**/ zero depth", on_card("c.gd", ["**/c.gd"]), True)
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        open(os.path.join(tmp, "project.godot"), "w").close()
        os.makedirs(os.path.join(tmp, ".claude"))
        card = os.path.join(tmp, ".claude", "card-files.txt")
        with open(card, "w", encoding="utf-8-sig") as f:  # PowerShell 5.1's BOM
            f.write("src/a.gd\n")
        edit = lambda rel: card_verdict({"tool_input": {"file_path": os.path.join(tmp, rel)}})[0]
        check("BOM card, first glob kept", edit("src/a.gd"), None)
        check("BOM card, off-card asks", edit("src/b.gd"), "ask")
        with open(card, "w", encoding="utf-16") as f:
            f.write("src/a.gd\n")
        check("UTF-16 card asks, not silent", edit("src/a.gd"), "ask")
    check("deny wins", decide("x.uid")[0], "deny")
    check("plain passes", decide("src/ui/a.gd")[0], None)
    if bad:
        return 1
    print("protect_files selftest: all checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
