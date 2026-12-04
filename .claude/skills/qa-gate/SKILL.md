---
name: qa-gate
description: Use when verifying a pull request as QA in Nation Simulator ("verify PR N", "QA PR N", "gate PR N") -- runs the QA brief's protocol as a fixed checklist and ends in one MERGE / FIX ROUND / BLOCKED verdict. Not for building or fixing code.
---

# qa-gate

The protocol is `qa-brief.md` in the MAIN checkout's `.superpowers/sdd/` (gitignored: a
worktree reaches it by absolute path, the parent folder of `git rev-parse --git-common-dir`).
Read it first, every time; where it and this list differ, the brief wins. This skill
is the checklist each verdict must show, so no step is skipped silently. QA never writes
game code, never pushes, never merges.

## Checklist (one line of evidence each in the report, or "not run: why")

1. **Claims against the tree.** PR body and the parent's merge conditions checked
   against `git diff`, not the prose.
2. **CI's checks, locally.** `python tools/ci_local.py` in the PR's worktree: every step
   PASS; a SKIPPED step is named in the verdict.
3. **Cold full suite** in a detached worktree with no `.godot/`, the merge with main if
   the PR is behind (brief, step 2): `python tools/suite_runner.py --ci`. Record
   `passed/total`. Alone, or isolated in a separate checkout (AGENTS.md, "One Godot at a time").
4. **The new tests have teeth.** For each behaviour the PR's tests claim to pin, apply one
   mutant to the code under test in that worktree (flip a comparison, drop a call, swap an
   order), run the targeted test, and expect RED; restore with `git checkout -- <file>`.
   Record `k/n mutants red`; a surviving mutant is a TAKE.
5. **Sim moved?** `src/sim`, `src/core` or `data/` changed: the balance table at the tip
   against the base's (brief, step 3); `cmp` when the builder claims byte-identity.
6. **Saves.** `SAVE_VERSION` or a NationState field changed: `tests/test_save_load.gd` and
   `tests/test_nation_fields.gd` in the suite run are the gate; read the `absent_ok` call.
7. **Frames.** A UI change: frames at 1.0 and 0.75 (`python tools/screenshot_all.py
   --interface-size 1` and `4`), checked for wraps, a returning scrollbar, a row jump, a
   cut edge, a zero figure (`0.0 bn`). The MCP smoke run stays the brief's step 5.
8. **Review pass 2** (brief, step 4), at the builder's severity bar.
9. **CI once**: `gh pr checks <N>`, at the end. Never poll.
10. **Verdict**: the full text in `qa-report.md`, the parent gets the brief's ONE line.
