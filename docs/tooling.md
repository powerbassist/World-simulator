---
title: Tooling
tags:
  - tooling
  - setup
---

# Tooling

Machine setup. Not game code — none of this ships.

## Godot

**4.7.2-stable**, installed with winget rather than the portable zip, so upgrades are a command rather than a manual re-download.

```bash
winget install --id GodotEngine.GodotEngine --exact
```

Non-Mono build. The project is GDScript-only per [[engine-decision]]; the Mono build adds a .NET toolchain for nothing.

Binary lands at `%LOCALAPPDATA%\Microsoft\WinGet\Links\godot.exe` and is on `PATH` as `godot`. Upgrade with `winget upgrade --id GodotEngine.GodotEngine`.

`project.godot` pins `config/features` to `4.7`. Bump that line deliberately when the engine moves, and re-run the tests before committing the bump.

> [!note] Why 4.7 and not the 4.3 S0 started on
> Session S0 scaffolded against 4.3. The MCP editor bridge of the day (mkdevkit/godot-mcp, since replaced) required 4.4+, which forced the upgrade. S1's tests passed unchanged on 4.7.1 against a fresh `.godot` cache, so nothing was owed for the jump.

## Godot MCP

[NPGameDev/godot-mcp-toolkit](https://github.com/NPGameDev/godot-mcp-toolkit) — a Godot editor plugin plus an npm bridge that let an AI assistant read the scene tree, edit scripts, launch a playtest, screenshot the running game, inspect live nodes and inject input.

Architecture is three pieces, and the direction of the arrows is the whole point:

```
Claude Code  <--stdio-->  npm bridge (client)  --WS-->  Godot editor  :6550-6560
                                               --WS-->  running game :6570-6585
```

**Each Godot process owns its listener; the bridge dials in.** That is the opposite of what this project ran before, and it is why the setup is no longer fragile — see the box at the end of this section.

### Install

Bridge, installed globally once so no call ever waits on the npm registry:

```bash
npm install -g @npgamedev/godot-mcp-server
```

The editor plugin has to live inside the project, because that is how Godot loads addons. It goes in `addons/godot_mcp_toolkit/` and is enabled in Project Settings → Plugins.

Register the bridge in a project-root `.mcp.json` — either from the plugin's own **Project → Tools → MCP Toolkit → Write .mcp.json**, or by hand:

```json
{
  "mcpServers": {
    "godot-mcp-toolkit": {
      "command": "node",
      "args": ["C:/Users/<you>/AppData/Roaming/npm/node_modules/@npgamedev/godot-mcp-server/dist/index.js"],
      "env": {
        "GODOT_MCP_CONFIG_VERSION": "1",
        "GODOT_MCP_EDITOR_PORT": "6550"
      }
    }
  }
}
```

`node <absolute path>` rather than the `cmd /c npx -y @npgamedev/godot-mcp-server` the plugin writes by default: `npx` resolves the package at every launch, which is a network dependency, and it measured ~11 s of startup against instant. The plugin's health check reads the entry's `env` and never compares `command`/`args`, so the dock stays green on either form.

`.mcp.json` is **gitignored** — it names an absolute path to a global npm install, and the addon it talks to is gitignored too.

### The autoload is a LOCAL step, and it is not committed

Enabling the plugin makes Godot write an autoload into `project.godot`:

```
[autoload]

MCPRuntimeServer="*res://addons/godot_mcp_toolkit/runtime/mcp_runtime_server.gd"
```

**That line must not be committed**, and this is the one step of the install that a
clone cannot inherit. `addons/` is gitignored except `dialogue_manager/`, so on any other
machine the path does not exist and Godot logs three errors *per startup* — including
every `tools/run_tests.sh` run, which still exits 0, which is exactly why it went
unnoticed for a year. That was **V5** in [[playability-audit]], the one finding a new
contributor meets before they have played anything.

It is also two of AGENTS.md's own rules at once: *no autoloads in the game code*, and
*`src/` may reference an addon file only if that file is committed*.

So:

- **The committed `project.godot` has no `[autoload]` section at all.**
- **Your working copy will keep re-growing one**, because the plugin rewrites the file
  whenever it is enabled. Leave it there — it is what publishes the runtime port the
  bridge dials into. Just never stage it.
- `bash tools/check_mcp.sh` checks exactly this, against **the staged file when
  something is staged** and against `HEAD` otherwise, so it catches the mistake at the
  moment it would be made rather than after the push.

The same argument applies to the `[editor_plugins]` `enabled=` line, and it is **left
committed on purpose**: a missing editor plugin is inert under `--headless --script`, so
it costs a clone nothing on the path that matters, and the line is what tells a new
machine which addon this project expects. An autoload is loaded by every process; an
editor plugin is not.

### Preflight

```bash
bash tools/check_mcp.sh
```

One line per check, no log dumps, exit 1 only when the bridge genuinely cannot run. It validates the node version, the registration and its entry point, the addon and the enable line, the machine registry (including a **stale entry naming a dead pid**, which a force-killed game leaves behind), the auth token, the port pin against the port the editor actually bound, and what is really listening in both bands.

Godot being closed is reported, never failed — that is a normal state, not a broken one.

### Using it

**The editor must be open.** Runtime tools reach the game through the editor channel, so a game launched standalone with `godot --path` publishes a runtime port the bridge cannot route to on its own.

**Re-enabling a plugin that went dark** (measured 2026-10-20): with the editor CLOSED, hand-edit the LOCAL `project.godot` -- the `MCPRuntimeServer` autoload line and `res://addons/godot_mcp_toolkit/plugin.cfg` in `[editor_plugins] enabled=` -- or tick it in Project Settings → Plugins; never commit either. An `AUTH_FAILED` "auth timeout" on the first call from a session that started before the editor was up is transient: retry it.

The loop for looking at the running game:

```
game_start           scene_path:"main", if_running:"return"
discover_tools       request:"runtime"        # activates runtime_get_node_state etc.
runtime_screenshot   image_response_mode:"disk", image_detail:"mid"
input_simulate       events:[...]
```

> [!important] Always screenshot to disk
> `image_response_mode:"disk"` returns a **path**; the default `"inline"` returns a base64 PNG that overflows the token limit on a 1920x1080 frame. `image_detail` (`full`/`mid`/`low`) caps the *inline* image's long edge at —/1024/512 and is echoed back, so a size reduction is never silent. The file on disk is always full resolution — `Read` it.

> [!warning] Gotcha — input arguments are strict, and a wrong shape reports success
> `input_simulate` returns `dispatched: true` for an event it built out of nothing, so **assert on the effect, not on the response**. Two shapes bite:
>
> - `keycode` is an **integer** Godot `KEY_*` value, not a name. `"Down"` parses to `0` and the key event goes nowhere. `KEY_DOWN` is `4194320`, `KEY_ENTER` is `4194309`.
> - `position` is a **dict**, not an array. `[960, 501]` falls through `_parse_mouse_position` to `Vector2.ZERO` and the click lands in the top-left corner. Use `{"x": 960, "y": 501}`.
>
> Both were measured here, and both looked exactly like the tool being broken. With the right shapes a click activates a real Button and a key press moves focus.

> [!warning] Gotcha — the plugin writes an autoload into `project.godot`, and it must not be committed
> Enabling the plugin registers `MCPRuntimeServer` under `[autoload]`, pointing into gitignored `addons/`. On a fresh clone that path does not exist. Measured: three `ERROR:` lines per process and the test still passes — noise rather than breakage, but 55 tests' worth of it. `tools/check_mcp.sh` warns when the autoload is in **what the next commit would contain** — the index if `project.godot` is staged, HEAD otherwise — so the working tree can legitimately carry it while the plugin is on. Still worth a glance at `git diff project.godot` after any editor session.
>
> Godot also **strips comments** from `project.godot` when it saves. The `[display]` block's note about the 1920x1080 base has been lost that way once; if the diff shows a comment disappearing, put it back.

> [!note] Why this replaced mkdevkit/godot-mcp and mcp-compressor
> The old stack was never usable, for four compounding reasons measured together:
>
> 1. **The port squat was self-perpetuating.** The Node server *hosted* the WebSocket on a fixed 6505 and the plugin dialled in, so only one Claude session could ever bind. On collision the server did not degrade — an unhandled `EADDRINUSE` killed it — and with no stdin-close handler the Node child outlived its parent and held the port forever. Every later session then died the same way.
> 2. **`mcp-compressor -c medium` collapsed all 173 tools into 3 meta-tools**, so no tool was reachable by name and `ToolSearch` found nothing. Measured 36.6 % of the raw list at `medium` against 36.7 % at `low` — the level was never the point.
> 3. **Three autoloads pointing at a gitignored addon were committed** in `project.godot`.
> 4. **Every input tool was a silent no-op** — the bridge node was looked up in the editor process, where its script has no `@tool` annotation and never runs, and each call returned `{"queued": true}` anyway. `tools/send_input.py` existed to work around exactly this and is deleted: `input_simulate` does the job, verified by effect.
>
> The toolkit inverts the ownership, which removes (1) structurally: a live process owns its port, an orphan cannot squat one, and any number of sessions can dial the same editor. A clean exit deregisters from the machine registry; a force-kill leaves a stale entry, which is what the preflight looks for.

> [!warning] Known bridge bug — why the editor port is pinned
> With the game running and the editor closed, the registry publishes the editor port as `-1`. Bridge 1.0.0 interpolates a discovered port straight into a URL, so `ws://127.0.0.1:-1` throws `ERR_INVALID_URL` and takes the **whole server** down at startup — which looks precisely like the server never being registered.
>
> `GODOT_MCP_EDITOR_PORT` in `.mcp.json` sidesteps it: with a pin the bridge never reads that field, and an unreachable editor becomes a retry loop with a named error instead of a crash. The cost is that the pin and the editor must agree — the editor scans `6550-6560` and takes the first free port, so it lands on 6550 unless something else holds it. `tools/check_mcp.sh` compares the two and says so.

## The in-game dev console (V5.1-0b)

F12 in a debug build (or any build started with `--dev-console`) opens a console over the game: an Errors tab fed by Godot's Logger, a `perf` overlay and a command table (`help` lists it; `version` prints the build string, the save format it reads and the engine). Dev only: a release build builds none of it. The design and the commands are in [[history]] (V5.1-0b).

**Driving the game from an agent.** The console node is `/root/Main/DevConsole` and has one method, `run_command(text) -> String`. A running game is not an edited scene, so `node_call_method` (editor-only) cannot reach it; use the runtime channel of `execute_code`, which takes an expression:

```
game_start       scene_path:"main", if_running:"return"
execute_code     channel:"runtime",
                 code:"get_node('/root/Main/DevConsole').call('run_command', 'skip 2')"
```

It returns what the console printed (`skipped 2 months -- now 2026-03-01`). The line and its answer also appear in the panel, so a human watching sees what the agent did. A command that changes the game answers `a month is closing -- try again in a moment` while a month runs across frames; retry. Reads (`get`, `person`, `errors`, `help`) answer at once.

Useful lines: `get me.deficit_pct_gdp`, `set me.gdp_eur_bn 3000`, `skip 12`, `term_start`, `event com_gas_squeeze`, `open budget`, `save` / `load`, `errors 20`. `set` takes a number, flag or text field of `src/core/nation_fields.gd` and settles on the next month's tick like any other change.

## The Windows build (`tools/export_windows.py`)

`build/NationSimulator.exe` + `NationSimulator.pck` (+ `NationSimulator.console.exe`, the same game with a console window that prints its log), built from the committed `export_presets.cfg` ("Windows Desktop", release, x86_64, unsigned, no secrets). Run the exe from the folder holding the `.pck`; nothing is installed. `build/` is gitignored.

**One-time: the export templates.** Download `Godot_v4.7.2-stable_export_templates.tpz` (about 1.3 GB) from the [official 4.7.2-stable release](https://github.com/godotengine/godot/releases/tag/4.7.2-stable) together with its `SHA512-SUMS.txt`, check the hash (`sha512sum`), then unzip only `templates/version.txt` and `templates/windows_*_x86_64*.exe` into a folder of your own. Do not install them into `%APPDATA%\Godot`: the build points Godot at a private APPDATA, so the editor's user dir is untouched.

```bash
python tools/export_windows.py --templates PATH/TO/that/folder --smoke
```

`--smoke` then runs two checks, each in a private user dir, each failing on any `ERROR` line: the exe boots headless to the menu and quits (`--quit-after`), and `tools/exe_smoke.gd` runs under the stock engine with the PCK as its main pack (an export template ignores `--script`, measured on 4.7.2): the menu scene, the real New Game boot, a month, a save and load, and a voice clip, a music bed, a portrait, an icon, a font and the summit scenes, all read out of the PCK. The script also audits the PCK's own file list: no `tools/`, `tests/`, `docs/`, `reports/` or dev-console file, and every raw file the game reads is there. Headless throughout, so no window and no cursor.

**Why a stage.** The game reads its icons, audio and summit scenes as bytes or text, never `load()`, and an export keeps an imported file only as its converted form. The script builds a throwaway copy of the tracked tree and sets `importer="keep"` on those `.import` files in the COPY (the webp and jpg already use it), so the committed files do not change. A new asset kind the game reads as bytes needs its extension in `KEEP_EXT` there; the audit fails the build when a raw file is missing. The dev console (`dev_console.gd` and what only it loads) is excluded by the preset's filter; `main.gd` loads it behind `ResourceLoader.exists()`, so its absence is silent, and a release template has no debug build for it anyway.

**The build string.** The stage's `version.json` gets the string the menu corner and the dev console's `version` command show: the bare version when HEAD carries the tag `v<version>` and the stage roots match HEAD (a kit the author plays, cut first -- AGENTS.md "Versions and changelog"), otherwise `dev build <sha> (after <version>)`. The export prints it (`stage: build string ...`) and `exe_smoke.gd` prints it again from the PCK (`exe_smoke: build ...`). A kit's `RELEASE.md` opens with that line and the version's section of `CHANGELOG.md`:

```bash
python tools/changelog.py notes 0.5.3-gate.3
```

`python tools/changelog.py --check` (version.json against CHANGELOG.md, every `changelog.d/` fragment) and `--check-pr BASE` (a PR that changes `src/`, `data/` or `assets/` adds a fragment) run in CI; `cut VERSION --label TEXT` is the cut.

## The probes on GitHub (`.github/workflows/probes.yml`)

The heavy probes run on GitHub's runners on demand, so they spend no local CPU. Standard runners are free on this public repo (4 vCPU each, 20 jobs at once across the account). The workflow is `workflow_dispatch` only: it never runs on a push or a PR, and only someone with write access can start it.

**Start it.** `head` is required. A full 40-character sha works for any commit, a rebased PR's old head included; a short sha or a name must be reachable from a branch or tag. `base` is optional: give main's sha to probe both sides in one run.

```bash
gh workflow run probes.yml -f head=<sha> -f base=<main sha> -f shadows=true -f balance=true -f density=true
```

`seeds` (default `0-199`) narrows shadows: `-f seeds=0-24` is a cheap spot-check. `shadows` defaults to on, `balance` and `density` to off.

**Its size.** Shadows is one job per regime and side: 5 for head only, 10 with a base. Balance and density are one job per side each. Every PR push already uses 9 of the 20 concurrent jobs, so a full dispatch with a base (14 jobs) makes PR checks queue behind it while it runs. Measured wall times (2026-11-13): shadows at 200 seeds, head only, 30 min (S1, which carries `--exact`, is the longest job; a local run is 55 min per side); seeds 0-24, head only, 16 min; every probe on both sides at seeds 0-24, 15 min (balance 9 min, density 2.5 min).

**Read it back.**

```bash
gh run list --workflow probes.yml --limit 3
gh run watch <run id> --exit-status
gh run download <run id> -p "probe-*" -D <dir>
```

The tables are `probe-shadows-<side>/shadows-<side>.json`, `probe-balance-<side>/balance-<side>.json` and `probe-density-<side>/density-<side>.json` (with the probe's log and `exit-code.txt`). With a base, the "Head against base" job prints `cmp` for each probe, and `balance_diff.py` for balance, in the run's summary. A difference is reported, never failed on. Artifacts are kept 7 days.

**What compares with what** (the parent's ruling, 2026-11-13):
- **Same platform, always a raw `cmp`.** That covers CI head against CI base (the run's "Head against base" job does it) and a local table against a local one. Byte-identity is what proves a refactor moves no number: a reordered float sum shows only in the last bit, well under any tolerance, so no tolerant compare is allowed here.
- **Across platforms, and only then, `tools/json_close.py`:** a CI (Linux) table against a Windows one, `python tools/json_close.py shadows-head.json windows.json`.
  - At 3060c143 (200 seeds), all 1010 shadows rows were byte-identical, and one summary float of about 60 printed differently: `0.363652173913044` on Windows, `…043` on Linux.
  - It is the same double (4182/11500). Godot's `JSON.stringify` rounds the 15th digit differently on Windows, and a two-line script prints both.
  - `json_close.py` parses both files and needs keys, ints, strings and list order to match exactly. Floats must agree to 2e-14 relative, and it prints every float it let through with both values and the relative difference.
- **Balance across platforms:** `python tools/balance_diff.py windows.json balance-head.json`, its own verdict-level check. A few vote shares differ in their last printed digit, with 0 verdict flips.
- **Density:** cross-platform is unmeasured. Compare CI head with CI base only. The probe exits 1 on an accepted exception, so judge the JSON, not the job's exit code.
- Windows-only behaviour (paths, CRLF, the user dir) is invisible on Linux. That is why QA keeps one local Windows cold suite per PR.

**Changing it.** The jobs check out the probed commit, not the workflow's, so all of the workflow's logic is inline. The merge job rebuilds what the end of `tools/shadows_parallel.py`'s `main()` writes: keep the two in step. The regime list (`SHADOWS_REGIMES`) must match `shadows_parallel.py`'s default `--regimes`, and the merge job fails when it does not.

## A prepared save for a staged gate (`tools/gate_save.gd`)

`tools/gate_save.gd` makes the save a staged play gate starts from: a nation played N months through the game's own month (`WorldMonth.tick_month`) under the balance probe's `managed` budget, every card on the desk answered the way the probe's `soft` rule answers it, written as an ordinary save slot (#314). `--make --months=33 --nation=FRA --out=PATH` builds it, `--verify --in=PATH --more=6` proves it loads and ticks on, and `--verify-main` loads it through `main.gd`'s own load handler. Run it under an isolated user dir (`APPDATA="$(mktemp -d)"`): it writes to `user://saves/` first and reads no player's save. The save carries the save version of the build that made it, so rebuild it after a bump.

## French drafts through the API (`tools/translate_api.py`)

`tools/translate_api.py` drafts French for ONE table through the Claude API, dev-only and never shipped (#337). It reads what `tools/i18n_extract.py --todo fr` lists as untranslated, sends each row's strings with their context and the language skill, and writes a worklist that `i18n_extract.py --apply` reads: a reviewer edits it, the tool never writes into `data/i18n/`. Every answer must keep the English's tokens (`%` placeholders, `{{variables}}`, `[g=id]` and `[/g]`), or it goes to `_rejected`. The spend is capped (default and maximum 5 USD), checked before every request, and a billing or authentication error stops the run at once. The key is read by the SDK from the environment and never by the script. `python tools/translate_api.py --selftest` needs no network.

## Godot docs MCP

[Nihilantropy/godot-mcp-docs](https://github.com/Nihilantropy/godot-mcp-docs) — the full official Godot documentation, served locally. Two tools: `get_documentation_tree` and `get_documentation_file`.

Chosen because it does not overlap the editor bridge at all. One drives the editor, the other answers "how does `Control` anchoring actually work" without a web round-trip or a guess from stale model memory.

### Install

Runs in Docker, registered at user scope:

```bash
git clone --depth 1 https://github.com/Nihilantropy/godot-mcp-docs.git ~/.mcp/godot-mcp-docs
cd ~/.mcp/godot-mcp-docs
docker build -f deploy/Dockerfile -t godot-mcp-docs:local .
claude mcp add --scope user godot-docs -- docker run --rm -i godot-mcp-docs:local
```

The build downloads `godot-docs` **master** and converts it with pandoc — 1604 markdown files baked into the image. Docs are therefore current as of the build date, not as of the repo's last commit.

Refresh when the engine moves:

```bash
docker build -f deploy/Dockerfile -t godot-mcp-docs:local ~/.mcp/godot-mcp-docs --no-cache
```

> [!warning] `get_documentation_file` returns whole files, with no search and no pagination
> The big class references are enormous — `classes/class_control.md` alone is **232 KB**, roughly 60k tokens in a single tool call. Fetching two or three of those will fill a context window on its own.
>
> Use `get_documentation_tree` to find the narrowest file that answers the question, and prefer the focused tutorial pages (`tutorials/ui/…`) over the class reference when either would do. For a single property or method, plain model knowledge or a targeted web search is usually the cheaper tool.

Pandoc conversion leaves RST artefacts in the output — `{.interpreted-text role="ref"}` around cross-references. Noisy, still readable.

## Editor addons

`addons/` is gitignored, so this is the only record of what is installed. All of these came from the Godot Asset Library and are reinstalled per machine.

Only `godot_mcp_toolkit` is **enabled** — `project.godot`'s `[editor_plugins]` lists it alone. The rest are installed and dormant, which costs nothing until one is switched on.

| Addon | What it is | Where it could land |
|---|---|---|
| `at-icons` | Icon pack, MIT, icons by Voxy | **Retired.** V5.1a's Material Symbols replaced its icons; V5.1-c removed the committed files |
| `dialogue_manager` | Branching dialogue trees with choices | Plausibly [[v1\|V1.8]] Events. Nothing before it has dialogue |
| `limboai` | Behaviour trees and hierarchical state machines | Would be V1.3 nation AI — but see the collision below |
| `materialLayers` | Layered PBR material authoring, 3D | Nowhere, unless [[scope]]'s "no 3D" constraint changes |
| `road-generator` | Procedural 3D road meshes along curves | Same |
| `godot_mcp_toolkit` | The editor bridge above | In use |

One more is **not** in `addons/` at all, because it is not an addon: `MapCamera2D` is a single 255-line `Camera2D` subclass adding zoom, pan and drag. No `plugin.cfg`, no autoload, no GDExtension, and the UI layer is allowed to be scene-tree bound — so it is vendored and committed at `src/ui/vendor/MapCamera2D.gd` rather than ignored, with its MIT licence beside it.

> [!warning] It unpacked a bare `LICENSE` into the project root
> Asset Library downloads do not all land under `addons/`. This one dropped
> `MapCamera2D.gd` and a root `LICENSE` reading "Copyright (c) 2024 Julian Vos".
> A root `LICENSE` states the licence of **this** project, so it was renamed to
> `MapCamera2D.LICENSE.txt` and moved next to the file it covers. Worth checking
> the repo root after any Asset Library install — `road_demos/`, `demo/` and the
> `@icons` picker page all landed there too, and are gitignored.

### The committing rule (at-icons was its first case)

`addons/` is ignored, but an **asset a scene preloads is not tooling**. A missing plugin is a warning Godot skips; a missing icon a panel preloads is a hard load failure on a fresh clone, and `tools/run_tests.sh` runs headless straight from the repo.

So an addon file `src/` references is committed at its `res://` path (`git add -f addons/<addon>/<file>`), its licence alongside and credited in `ATTRIBUTION.md`. `at-icons` was the first case, until V5.1a's Material Symbols replaced its icons and V5.1-c removed the files. **Nothing under `src/` may reference an addon file that is not committed** — that is the whole rule, and it replaced a vaguer "no plugins in the game code" line in [AGENTS.md](../AGENTS.md).

> [!warning] LimboAI cannot hold the nation AI, and the reason is structural
> Behaviour trees are the obvious tool for [[v1|V1.3]]'s AI foreign policy, which
> that block itself calls "the actual hard part". LimboAI is the wrong vehicle
> here anyway: `BTTask` and `BTPlayer` are `Node`-derived and run inside the
> scene tree, and nation AI lives in `src/sim/`, which
> [[engine-decision|Rule 2]] tests by requiring **a full ten-year run headless
> with no scene tree**. `tools/run_tests.sh` runs `--headless --script`.
>
> Using it would mean either moving simulation logic into the scene tree — the
> one thing the architecture is tested against — or running two AI systems. It
> also ships as a GDExtension in most builds, which pins to the engine version
> and fights the deliberate `4.7.2` pin.
>
> Written down here so a V1.3 session does not rediscover it after wiring half a
> tree. If behaviour trees are wanted, the plain-GDScript version is a few
> hundred lines of `RefCounted` and stays headless.

`materialLayers` and `road-generator` both assume 3D. [[scope]] fixes "2D map plus dense UI panels, no 3D" as a constraint everything else is designed around, so neither has a use path without changing that — noted rather than judged; they cost nothing sitting there. **V3.4 settled `road-generator`'s case by building the thing it was parked for.** The road layer shipped as 2D lon/lat spines drawn straight into `map_view.gd`'s `_draw()`; the addon generates 3D meshes along splines and was never a candidate. See [data-sources.md](data-sources.md)'s `road-generator` callout for the full reasoning, recorded there so the addon's NAME cannot re-open a question its shape already closes.

## `tools/screenshot.gd` is CRLF where the rest of the tree is LF

Noted because a scripted text edit against it fails **silently**: a
search-and-replace written with LF endings simply matches nothing, and the tool
goes on running with the old behaviour while the session believes the flag was
added. Use an editor that matches the file's real bytes. `tools/balance_probe.gd`
and `src/ui/budget_panel.gd` are the same.

## Claude Code, in the repo

These pieces are committed under `.claude/` and `tools/` so a worktree session and a fresh clone get them; the rest of that folder is per-machine (see `.gitignore`).

- **`tools/protect_files.py`**, a PreToolUse hook on `Edit|Write|MultiEdit` (wired in `.claude/settings.json`). It *denies* an edit to `.godot/**`, `reports/suite_runs/**` and `*.uid` (the engine or the runner writes them) and *asks* before `project.godot` or a `*.import` (a deliberate edit is sometimes right: an engine bump, an autoload fix). Paths are judged relative to the project root, so a `.claude/worktrees/` checkout is guarded the same way. The *staging* half of the same footgun is guarded at user level, not here. Opt-in since 2026-12-04: when the edited file's checkout (the nearest `project.godot`) holds `.claude/card-files.txt` (gitignored, UTF-8 with or without a BOM; one glob a line, `**` any depth, `*` one name, a trailing `/` everything under a folder, `#` a comment), an Edit or Write to a file no glob matches *asks*, naming the card; a card file it cannot read asks too. An edit made through Bash is not seen. The parent writes the file when it briefs a child (the card's "files it may touch"); without it nothing changes. The deny rules still win over it.
- **`tools/lint_on_edit.py`**, a PostToolUse hook on `Edit|Write|MultiEdit`. After an edit it runs the lint that edit can break: `event_lint.py --check` for `data/events/`, `law_lint.py --check` for `data/laws/`, `i18n_extract.py --check` for every `data/` file (rows carry the translatable fields, so a renamed id strands a translation key) and `src/ui/*.gd` (the only `.gd` files that tool reads). A failure comes back as `additionalContext` for the next step. It never blocks (fail-open: a bad payload, a timeout or a missing script passes), starts no Godot, and judges the file against its own checkout (the nearest `project.godot`), so a worktree lints its own tree.
- **`tools/guard_commit_shards.py`**, a PreToolUse hook on `Bash`. On a `git commit` that stages a `tests/test_*.gd` (or names one on the same command line, as in `git add ... && git commit`) it runs CI's shard check, `bash tools/run_tests.sh --print-tests | python tools/ci_shards.py --check`, and answers `permissionDecision: "ask"` with the check's own output when it fails. That closes the recorded bite: a new test registered in `run_tests.sh` but absent from `tools/ci_shards.json` passes the local gate and fails CI. It never denies, and a missing `bash` passes. It reads the index of the checkout the commit runs in: a leading `cd <path> &&` and each `git -C <path>` are followed (a path it cannot resolve, such as a `$VAR`, falls back to the session's own root), so a test staged in a worktree is seen from a session elsewhere. Only `git [global options] commit` counts as a commit; `git log --grep commit`, `git commit-tree` and an alias named commit do not. The settings entry carries `"if": "Bash(git*commit*)"` so Python starts only for a command with a `git ... commit` subcommand in it (the harness checks each `&&`/`;` part separately); the filter is best-effort by the harness's own account, so the script repeats the match. The edit hook's timeout (50 s) covers the two lints an edit under `data/events/` or `data/laws/` runs.
- **`tools/guard_push.py`**, a PreToolUse hook on `Bash` (`"if": "Bash(git*push*)"`). On a `git push` it runs `tools/ci_local.py` in the checkout the push runs from (found as the commit guard finds it, whose parser it imports) and answers `"ask"` with the red steps when it fails (ci_local's own RED line; a crash or a timeout passes). A green with steps not run (a missing `pip` package, a suite left out) passes with a `systemMessage` naming them. The mode is `NATION_PREPUSH`: `checks` (the default; CI's `checks` job, no Godot, ~20 s), `suite` (plus the whole suite), `auto` (plus the suite unless every changed path is one no test reads -- `.claude/`, `changelog.d/`, a root `.md`, the rest of `NOT_READ_PREFIXES` in `ci_local.py` -- and only when no other Godot runs; `ci_local.py` says which it chose) or `off`. Set it per machine in `.claude/settings.local.json`'s `"env"`. `--delete` and `--dry-run` pushes pass, as does a checkout without `ci_local.py`. Its 2 700 s timeout covers a suite run; past it the push goes ahead unchecked.
- **`/qa-gate`** (`.claude/skills/qa-gate/SKILL.md`). QA's checklist for one PR: claims against the tree, `ci_local.py`, the cold suite, mutants on what the new tests pin (`k/n red`), balance, saves, frames at 1.0 and 0.75, review pass 2, CI once, the verdict. The protocol stays `qa-brief.md` (gitignored, in the main checkout's `.superpowers/sdd/`); the skill makes each step leave a line of evidence or a "not run: why".
- **`tools/gate_pr.py <PR>`** and **`.claude/agents/{qa,balance,design,copy}-gate.md`**. The gates of one PR in parallel: one detached worktree each (balance gets a second at the base) under `.claude/worktrees/gate-<PR>-<gate>`, one headless `claude -p` each with its role read from THIS checkout's agent file (`--append-system-prompt`, so an older PR branch is gated the same), `--permission-mode dontAsk` and the agent's tools. Each writes a JSON verdict; the merge is MERGE (all PASS), FIX ROUND (a TAKE) or BLOCKED (a gate with no readable verdict), in `.superpowers/sdd/gates/PR-<N>/verdict.md` with the QA brief's one line printed last. The Godot gates (qa, balance, copy) split the cores, at most 8 each; it will not start beside another Godot without `--allow-concurrent`, and removes its worktrees unless `--keep`. `--dry-run` prints each gate's command and stdin prompt and starts nothing, though it still reads the PR and fetches. Each prompt goes on stdin (Windows caps a command line at 32 767 characters), and a gate past its 4-hour timeout is killed with everything it started. It never pushes, merges or comments; it spends one Claude session per gate, and `claude -p` must be logged in on the machine (`claude /login` once in a terminal).
- **`tools/card_runner.py`**. A queue of cards in `.superpowers/sdd/cards/queue/` (frontmatter: `branch`, `base`, `depends_on` PRs, `owned_files`, `model`, `effort`; `cards/EXAMPLE-card.md`), worked one at a time: the first whose dependencies are merged gets a kept worktree `.claude/worktrees/card-<id>`, its `owned_files` as `.claude/card-files.txt`, and a fresh headless `claude -p` with the card, the newest handoff and a fixed protocol (AGENTS.md "Around a card"; stop at about 70 % context). The session's handoff (`cards/handoffs/<id>-NNN.md`, frontmatter `state: DONE | CONTINUE | BLOCKED`, `pr`, `ci`) moves the card to `done/` or `blocked/` (with a line in `cards/inbox.md`) or leaves it for the next session; `--loop` goes on until the queue empties or a card blocks. It never merges.
- **`/block-closeout`** (`.claude/skills/block-closeout/SKILL.md`, user-invoked only). The gates AGENTS.md names, in order: tree state, `.uid` pairs, the suite, the cheap checks (names, size, vault, uids, reuse, the event, law and i18n lints, the voice selftest, the shard check), the balance probe for a sim or data change, the windowed screenshot for UI, scratch.
- **`strategy-sim-design-decisions`** (`.claude/skills/strategy-sim-design-decisions/SKILL.md`, model-invoked). The design audit a session runs before a call on a panel, a decision surface or a scene: the player's path, a friction map, Meier's decision test, the goal horizons, the "can the player see why" rules, then one minimal fix on one named surface with the budget it spends. Written 2026-11-06 from primary sources (MDA, Meier's GDC 2012, Harris's Democracy posts, the Victoria 3 UX diary) after a search of the open skills ecosystem found nothing for strategy-sim design above the quality bar and the two with a method were PolyForm-Noncommercial; the author chose a project skill over them.

Hooks are read when a session starts, so a change to either takes effect in the next session. Test a script by piping it a payload: `echo '{"tool_input":{"file_path":"project.godot"},"cwd":"."}' | python tools/protect_files.py`. `protect_files.py`, `lint_on_edit.py`, `guard_commit_shards.py` and `guard_push.py` also take `--selftest` (their routing, no lint run). On Windows give them a real Windows path (`cygpath -m "$PWD"` in Git Bash): a `/f/Dev/...` path is read as relative to the current drive and the hook finds no project.

## The real mouse cursor

A windowed Godot run reads the OS cursor: `Viewport.get_mouse_position()` and every `Control.get_local_mouse_position()` are the real pointer, a pushed `InputEventMouseMotion` does not change them, and a `RichTextLabel`'s meta hover reads the OS cursor alone (measured on 4.7.2, windowed). Headless there is no cursor: `DisplayServer.mouse_get_position()` reads `(0, 0)` throughout, a warp is a no-op, and `tools/suite_runner.py` passes `--headless` for every test it runs. So the suite never moved the author's pointer; the windowed tools did.

- **One helper owns every move**: `tools/os_cursor.gd` (`const OsCursor = preload("res://tools/os_cursor.gd")`). `OsCursor.warp(viewport, at)` warps only when `NATION_OS_CURSOR=1` and the display is not headless, and returns whether it did. `tests/test_os_cursor.gd` fails the suite on any other call of the engine's warp function under `tests/`, `tools/` or `src/` (with a positive control for the scanner).
- **A capture does not need the pointer**: `OsCursor.quiet_window()` forces the window to `WINDOW_MODE_WINDOWED` (a fullscreen or maximized window ignores `window_set_position`; an un-isolated run reads the author's `settings.cfg`), moves it to (-30000, -30000) and reads the position back, returning whether it took. There it still renders and returns a correct viewport image, and no hand can reach it. It re-checks each call rather than remembering it moved once, because the saved settings are applied after a script's `_init` and can re-centre or re-fullscreen the window: `screenshot.gd`, `motion_frames.gd` and `label_probe.gd` call it every frame, and `tests/click.gd` on every half-click (a windowed click test: no real motion can land between a pushed press and release). A minimized window does not render (the readback came out blank), so it never minimizes. Not called by the timing probes (`frame_probe`, `month_frame_probe`, `placement_probe`, `boot_stages_probe`), whose numbers a moved window could change; those open a normal window.
- **A windowed run still takes the keyboard, unless it is created without activation, and that needs the author's go otherwise.** Moving the window does nothing for focus. Measured with a victim window holding the foreground and Godot launched as its child (the case Windows allows to steal): the Godot window became the foreground window in 3 of 7 launches, with or without the window off screen, and `window_is_focused()` said true throughout, so the author's keystrokes can go to a game they cannot see. Setting `WINDOW_FLAG_NO_FOCUS` from the script changed no Win32 style bit (it is applied after the window exists). What worked, 6 of 6 launches and `window_is_focused()` false: the project setting `display/window/size/no_focus=true`, which is read when the window is created, so it must be in an `override.cfg` beside `project.godot` before the launch. `tools/screenshot_all.py` writes one for the length of its run and deletes it after (`/override.cfg` is gitignored; a stale one leaves the game mute and without keyboard focus, so delete it if a run was killed). The same file sets `[audio] driver/driver="Dummy"`, so a capture run plays no sound (measured on 4.7.2 with `--display-driver headless`, which leaves the driver to the setting: `AudioServer.get_driver_name()` reads `WASAPI` without it and `Dummy` with it). Any other windowed launch (a direct `godot --path . --script res://tools/screenshot.gd`, a probe) takes the keyboard about 4 times in 10: do it only with the author's go, or write that same `override.cfg` for the run and remove it. A direct launch also plays the game's sound unless that file or `--audio-driver Dummy` says otherwise. The window also shows for the first moments of the boot, before a script can move it (`--position` is clamped onto a monitor), and a tool that boots the MENU has it put fullscreen on the nearest monitor by the menu's own `SettingsPanel.apply_saved()` (an isolated `APPDATA` has no `settings.cfg`, so the default, fullscreen, applies): `screenshot.gd` and `motion_frames.gd` call `quiet_window()` right after adding the scene to narrow that to the frames before the call, and again every frame (measured: `screenshot.gd --menu` frame 1920x1080, `motion_frames.gd` 6 captures all 1920x1080, 0 cursor teleports). The exposure that remains is those boot frames.
- **When the proof IS the pointer** (an RTL meta hover, a tooltip's popup `Window`): run with `NATION_OS_CURSOR=1` on the command line and say so in the report, while the author is away. The flag is never set by a script, a hook or CI.
- **Measure it, do not assume it**: `tools/screenshot.gd`'s two former warps are measured with a busy-polled cursor watcher (a "teleport" is two samples 400 px apart; a hand cannot do that); the old code produced one per run and the new produces none.

## Frame dumps and the panel-critique page

Every frame `tools/screenshot.gd` saves, `tools/screenshot_all.py` runs included, has `<frame>.json` beside it (`tools/panel_dump.gd`): the visible Control tree, one node per line, with class, node path, owning script, rect and clip in window pixels, theme variation, text, colours, font and box. To find what draws something on a frame, grep its dump for the text and read `script` and `path`. Measured over seven states at 2560x1440 (2026-11-27): 2 to 47 ms and 8 to 320 KB per frame, against 13 to 40 s for the whole run, so there is no off switch. A frame copied or renamed takes its `.json` with it.

For comments on a picture of a panel that lead back to the code, capture with `--bare` (adds `<frame>_bare.png`, the frame without what the page redraws: about 0.75 s and 2.7 MB more per frame), then build the page and publish `index.html` with the two PNGs as a private artifact:

`python tools/panel_page.py DIR/books.json --out PAGE_DIR --state "Books, France, 1 January 2026" --commit <sha>`

Every node is an element whose opening tag carries `data-script` and `data-node`, and a comment on the published page quotes that tag. Without a bare frame the page is the game frame with the same elements over it; with one, text and flat boxes are redrawn from the theme values. The rebuild is proven on every page (197 of 197 frames with dumps). Limits: rich text, icons, sliders and custom drawing are shown as game pixels; a SubViewport is not walked. A node that draws something (text, a box that shows, game pixels) is a comment target, a sheet, pane or tile among them on a page without a bare frame; a container that draws nothing lets the click through to what lies under it.

Every review page carries a "What changed" box (on the page, "Ce qui a changé"), on by default (the author, 2026-11-29). The page's own words are French and it opens at 75 % zoom (the author, 2026-12-12). Give the next version the earlier page folder (each run writes `dump.json` beside `index.html` for this) or an earlier dump:

`python tools/panel_page.py DIR/books.json --out PAGE_DIR2 --base PAGE_DIR --commit <sha2>`

Each node that is new, retexted, restyled (another theme variation, or a colour, font, box or icon of its own), moved or resized by more than 2 px, or drawn differently, wears a dashed amber outline, and a header line names them, removed nodes included (the first 20 of each, then a count). Unticked, the page plays as before; the hover outline works either way. Without `--base` the header says "Première version, rien à comparer"; a base that knows no commit (a raw frame dump, a run without `--commit`) is named by its file or folder. When the two captures differ in size, or fewer than half the nodes pair, the header first asks whether the base is the same screen. A named node path (no `@`) pairs on path, class and script whatever its text; the rest pair as `element_catalogue.py diff` pairs them (the four passes below): an auto name such as `@Label@932` is a counter, so pairing by node path alone marked 233 nodes new and 233 removed on two Books dumps that differ in a few. A page folder written before this has no `dump.json`: pass the dump of that capture instead. A dump older than the `variation` and `index_path` fields, on either side, is refused. "Drawn differently" is for what the game draws itself (a chart, a slider, an image; every node on a page without a bare frame), whose text, style and rect can all stay while its picture changes: the two full frames are compared inside the node, leaving out what is drawn over it (4 px around each later node, for antialiasing and shadows) and what another mark already explains, and a difference of one level per channel is noise. It needs Pillow and the base's frame (a page folder keeps it; a raw dump's is the `.png` beside it); the header says how many nodes were compared by picture, and the table marks each "à l'image"; without either, the header says drawn content was not compared and why. Measured on the #468 Books frames: the waterfall chart, a lever and a stack bar whose fields all stayed are outlined, and two captures of one head still read "Rien n'a changé".

To see every element on its own, across screens or across two heads (needs Pillow; it captures nothing, it reads frame folders):

`python tools/element_catalogue.py build DIR/t100 --out CAT_DIR`

`python tools/element_catalogue.py diff OLD_CAT NEW_CAT --out DIFF_DIR`

`build` cuts one PNG per visible element to `CAT_DIR/crops/` (equal pixels are one file), lists them in `catalogue.json`, and writes `index.html`: grouped by theme variation, then class, one tile per look (the node's theme values, plus its script when it draws itself or has none) with its count, heights and number of frame states. The images are inline, so that one file publishes as a private artifact; the tool says when it passes 16 MB. `diff` reports added, removed, moved, resized, restyled, retexted and pixel-changed elements of the frame states both catalogues hold (a covered node that differs in pixels only is listed apart, as `covered-pixels`; a difference of one level per channel is ignored), with old and new crops in `diff.html` (publishing that one needs its `crops/` too). Skipped: a container or label that draws nothing, and a frame with no dump beside it (named on the console). Limits: a SubViewport is not walked; rich text and custom drawing are compared as pixels; a crop is cut from the whole frame, so a tile marked covered shows what lies on top of it, and a pixel change can come from what lies under or over a node; a node's own repaint is not reported when a child of it changed too. Two frames of one state in a folder are told apart by their number order and named on the console; two catalogues of one set each must name the same set (a 1.0 set against a 0.75 one is refused) unless `--any-sets` is passed. A node is found again in four passes, each over what the one before left: (1) node path with the same class, script, text and variation, and for a node without text on an auto-named path the same style too; (2) class, script, text and variation, plus the style for a node without text, when one node on each side has them; (3) index path with the same class, script, text and variation; (4) index path, class and script. Siblings without text that share one look cannot be told apart, so an insert among them reads as moves. Measured on main's full set at 1.0 (206 frames, 2026-11-29): 34 628 elements, 10 595 distinct crops, 233 looks, a 12.4 MB page, about 2 minutes.

### One zone of a frame instead of the whole screen

To judge one item, read that item (the author, 2026-11-30). Both commands read one frame and its dump (`<frame>.json`, a page folder's `dump.json`, or `--dump`):

`python tools/element_catalogue.py zones FRAME.png --out DIR`

`python tools/element_catalogue.py crop FRAME.png --zone NAME --out DIR`

A zone is a pane, sheet, tile or popover by its theme variation, a plain panel with a box of its own (the modals), or a custom-drawn node of at least 80x32 px. Nothing is placed by hand. `zones` writes `zones.txt` (one row per zone: number, rect, name; a child zone is indented), `zones.json` (the manifest: name, script file, node path, rect, parent, covered, under_dim, file names), and per zone `NN.png` (its clip rect at native size) and `NN.txt` (the rects, styles and words of what shows mostly inside it). A zone's name is `<script file>:<heading>`, else its node name, else its first words, with `#2` for a second one; it follows the words shown, so it changes with the text or the language. A zone under a dim layer (a shade over the whole window: the modal backdrop, a see-through `ColorRect` that paints), or more than nine tenths under opaque panels painted after it, or showing no whole pixel, is listed and not cut; what is so hidden is left out of the text view and the crop's node list. A zone partly under something is cut and marked `covered`.

`crop` takes `--zone` (the name or a part only one name has), `--node` (a node path or its end) or `--rect x,y,w,h`, keeps `--pad` px around it (default 16), and writes a JSON beside the PNG: `origin`, `size`, the target's `rect`, the frame's size and SHA-256, the commit when the dump carries one, the interface size (from a `t100` / `t075` folder, else `--scale`, else null) and the nodes mostly inside. Every coordinate is the whole frame's: a point in the crop is `origin` plus that point.

Measured on the current set 0c029cb5 (2026-11-30). Cut from all 412 frames (206 at 1.0, 206 at 0.75), the 7 356 zone crops, pasted back at their manifest places, equal their frames pixel for pixel, and every zone rect is its dump's clip rect in whole pixels (under 1 px of slack). The token rule is Anthropic's ([vision, "Resolution and token cost"](https://platform.claude.com/docs/en/build-with-claude/vision)): one token per 28x28 patch; a 1920x1080 frame is 2 691 tokens on the high-resolution tier (not resized) and 1 560 on the standard tier (resized to 1456x819). Claude Code's Read sent a frame at 1920x1080, re-encoded as JPEG, to a `claude-sonnet-5-5` subagent for 2 710 tokens, and a 1112x647 crop as PNG for 979 (one measurement each). On five screens at both sizes the median zone costs 12 to 153 tokens; the largest sheet costs 567 to 1 632, which saves 39 to 79 % of the frame on the high tier and as little as 1 % on the standard one. A zone's `.txt` is dearer than its crop: one 3 293-character view cost 2 060 tokens against the crop's 960, and at that ratio the 218 views of those ten frames come to about 2.5 times their crops (cheaper in 10). Use it for exact pixel numbers, not to save tokens; it also cannot show what a chart draws itself (its labels and bars are not nodes).

## Deliberately not installed

Ten-plus other Godot MCP servers exist. Two are installed, and they were chosen to **not** overlap: one drives the editor, one serves docs.

The rest are near-duplicates of the editor bridge — the same APIs wrapped in different tool names. Every installed server's tool schemas compete for the same context budget, so a second editor bridge would add hundreds of ambiguous near-duplicate tools and buy nothing. 173 tools is already a large surface.

The rule: if a server is missing something, **replace** it with the one that has that capability. Do not stack servers that do the same job.

---

Related: [[index]] · [[engine-decision]]
