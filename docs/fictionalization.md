---
title: Fictionalization Rule
tags:
  - convention
  - content
---

# Fictionalization Rule

The single content rule that governs every document, every data file, and every line of dialogue in this project.

## The rule

**Nations are real. People, companies, and political parties are invented.**

France is France. It has France's borders, France's population, France's neighbours, France's seat on the UN Security Council, and France's real starting economy. The player recognises the country they are playing.

Everything inside that country that has a *name attached to a person or an organisation* is fictional. The President of France in this game is **Daniel Moucron**. The oil major headquartered in La Défense is **Tatol**. The governing centrist party is **Renouveau Civique**. None of these exist.

## Why the split

Real nations give the game its hook — the player wants to run *France*, not Ruritania. Fictional people and organisations give three things back:

1. **Freedom to balance.** A fictional party can be tuned to whatever ideology slot the simulation needs without anyone arguing that the real one wouldn't do that.
2. **No dating.** Real leaders leave office. A game shipped with a 2026 cabinet is stale in 2027. Fictional leaders never go out of date.
3. **No portrayal problem.** Simulating a named living person's approval collapse, corruption scandal, or ousting is a liability the game gains nothing from.

## What counts as what

| Category | Treatment | Example |
|---|---|---|
| Country name, borders, flag, capital | Real | France, Paris, the Hexagon |
| Population, GDP, debt, unemployment | Real, rounded — see [[data-sources]] | ~68M people, ~110% debt-to-GDP |
| Institutions by *role* | Real | National Assembly, Senate, Constitutional Council |
| Institutions by *proper name* | Real if the name is structural, invented if it's a brand | "National Assembly" stays; a specific newspaper does not |
| Heads of state and government | **Invented** | Daniel Moucron |
| Ministers, party leaders, opposition figures | **Invented** | — |
| Political parties | **Invented**, in real ideological slots | Front Souverainiste |
| Companies | **Invented** | Tatol |
| Cities, regions, rivers | Real | Lyon, Occitanie, the Rhône |

## Naming conventions

**People** — every person lives in `data/people/<NATION>.json` as an `{id, name}` record, and nothing else in `data/` spells a person's name out; see [[people-model]]. The id is `<NATION>_<surname>`, ASCII-folded by the nation's own convention (`Müller → DEU_mueller`), with a nobiliary particle kept because it belongs to the surname (`Van Craen → BEL_van_craen`) and a regnal name slugged whole because it has none (`Baudouin III → BEL_baudouin_iii`). Two people sharing a surname inside one nation take the forename initial. No surname is reused across the ten, so a `check_names.sh` hit is always traceable to one file.

Use names that sound native to the nation. French leaders get French names, German leaders get German names. Avoid names of currently serving or recently serving officeholders anywhere in the world, and avoid names of internationally famous figures generally.

**Parties** — build from real political vocabulary, but never reproduce a real party's actual name or its common abbreviation. The name should telegraph the ideology slot so a player can read the assembly at a glance.

**Companies** — the near-miss style is fine and intentional: *Tatol* for a French oil major reads as a deliberate wink rather than a mistake. Keep the sector legible. Do not reuse a real company's actual name, logo, slogan, or trademarked styling.

## Worked examples — France

Leader: **Daniel Moucron**, President of the Republic.

Parties, six slots covering the usable spectrum:

| Party | Ideology slot |
|---|---|
| Renouveau Civique | Centrist liberal |
| Union Conservatrice | Centre-right |
| Parti Social Uni | Social democratic |
| Alliance Verte | Green |
| Front Souverainiste | Nationalist right |
| Gauche Populaire | Left populist |

Companies, for the [[v1]] economic layer:

| Company | Sector |
|---|---|
| Tatol | Oil and gas |
| Sarbius | Aerospace |
| Vialtel | Telecoms |
| Bancorde | Banking |

## Enforcement

This is checkable, so it gets checked. A banned-names list lives alongside the project and is grepped over the whole repository before any milestone commit: real heads of state and government, real party names and abbreviations, and real company names for every nation in scope. Zero hits, or the content is wrong.

**`tools/check_names.sh` reads only tracked files (one `git grep`, formerly a loop over `git ls-files`), so it cannot see an untracked file.** U6b added `data/people/` and the first run of the check over it passed with zero hits and zero files scanned. Any session authoring a NEW content directory must `git add` before the check means anything — the largest exposure this check has ever had was, for one run, not being checked at all.

The check is cheap now and gets expensive to retrofit once there are hundreds of data files, which is exactly why it starts at session S2.

## Portraits — the counterpart grounding (author calls, 2026-09-13)

The portrait layer grounds every fictional person in the real politician they play on — the author's instruction, with the Eversim/Power & Revolution precedent: a simulation may closely follow a real officeholder's appearance as long as the NAME differs. The line this project draws, recorded so the next session knows exactly where it sits:

- **Names stay invented** — this page's rule above is untouched for names, parties and companies; the ban list keeps guarding every committed file except the attribution record below and the credits made from it.
- **Portraits are img2img over the real politician's Wikimedia Commons photograph** (the author's call of 2026-09-13, on top of the same day's trait-grounding decision: per-person age, skin, eyes, build and bust from the counterpart, twisted ≤3 years where a twist applies). `tools/fetch_photos.py` fetches only free licences (CC0/CC-BY/CC-BY-SA/public domain); NC and ND are refused because the portraits are derivatives and the game may be sold. The denoise level (0.55) keeps the face recognisable while the prompt's traits and emotion steer.
- **Attribution is committed, the mapping is not** (2026-12-06): `docs/portrait-attribution.md` credits every source photograph by author, licence and Commons page id — where real names legitimately appear, because the licences require it — but not which person a photo grounds, and no file title. That map (person → file, page id, credit) is the gitignored `tools/portraits_photo_sources.json`; `tools/curate_references.py` writes the record from it (a CC0 photo has no author in the record or the credits, which it does not owe; a credit never holds a file name; a photo added by the untracked `tools/fetch_photos.py` needs its `pageid` and `credit` by hand first, see the docstring of `tools/curate_references.py`). Earlier commits of the record still carry the old rows; history is not rewritten. `PORTRAIT_CREDITS.txt` is made from it by `tools/portrait_credits.py` and ships in the game's credits (2026-12-05): author, licence, what changed and the photo's Commons page by page id; never which character a photo became, and no file title or link that spells one, since those name the person. `tools/check_names.sh` excludes those two files by documented exception; everywhere else the ban list holds.
- **The counterpart mapping itself is deliberately UNCOMMITTED** (`tools/portraits_counterparts.json`, gitignored): the fictional-to-real pairing never enters the repository, `data/`, or any prompt. `portraits_generate.py --self-check` enforces the no-leak against the mapping and the ban list on every suite run — mechanically, not as a promise.
- **People without a real counterpart** (invented royal claimant lines, thin-knowledge stand-ins, failed photo fetches) render from described traits alone through the seed-locked text path — the same pipeline as their pictured colleagues, minus the photo.

---

Related: [[index]] · [[data-sources]] · [[data-architecture]] · [[scope]]
