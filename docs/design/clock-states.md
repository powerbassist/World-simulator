---
title: The clock's states — who stops it, who gives it back
tags:
  - design
  - v5.3
  - clock
---

# The clock's states

The audit and chart for the clock redo (2026-12-05, one owner for pause and speed). "Today" is `origin/main`
after #508, **read from the code, not run**; the table test of the build is what runs it. "Proposed" differs
only in the rows marked **Q**, which need a ruling before the build.

## Three machines

| machine | values | owner today | owner proposed |
|---|---|---|---|
| pause | running, or stopped with a reason | `Clock.paused`, `ClockHolds` (`_reasons`, `_before`), `main._paused_for_decision`, `main._paused_for_programme` | `src/ui/clock_holds.gd` alone: `_play` (what runs when nothing holds) and the set of holds. `Clock.paused` = not `_play` or any hold |
| speed | 1, 2, 3, and the speed owed back after a request's slow-down | `Clock.speed`, `audience_driver` `resume_speed` / `slowed_for` | `clock_holds.gd` writes the speed and keeps the speed owed; the driver keeps which requests it slowed for |
| month closing | open, closing, replaying the deferred input | `Clock.held`, `month_runner.replaying` | unchanged (core and the month runner). It is not "paused": no day passes, and input waits and is replayed |

## Pause states

| state | clock | entered by |
|---|---|---|
| **RUN** | runs | the player's play |
| **STOP** | stopped, nothing holds | the player's pause, a new game, a load |
| **DECISION** | stopped; settled, it **runs again** if it was running | an arrival the pause band stops, the lapse guard |
| **INTERRUPT** | stopped; settled, stays stopped | an interrupt (arrival, month end, load, leaving a scene) |
| **PROGRAMME** | stopped; settled, stays stopped. Offer *unseen* or *seen* on the Folder | an unchosen term-start programme |
| **SCENE** | stopped; closed, stays stopped | audience, state visit, polls closed and the result |
| **MODAL** | stopped; closed, **gives back** what it found | Save / Load, settings, pause menu (`system`), finance bill, phone |

Holds stack: the clock runs only when the set is empty. One scene-type or interrupt hold makes the whole stack
stay stopped.

## Which door reaches which state

- Space is refused under a scene, a system screen **and an armed placement** (the stack's `accepts_hotkeys()`).
- Keys 1 / 2 / 3 and the speed buttons always store the speed; the play half is refused where Space is.
- The pause button is never refused in code. The mouse cannot reach it under a dimmed layer (election, finance
  bill, phone, pause menu); it can under an audience, a state visit, Save / Load and settings.

## Events × states

`→X` = goes to state X. `=` = nothing changes. `—` = cannot happen (the clock is stopped, so no day passes; or
the layer refuses it).

### The player's doors

| event | RUN | STOP | DECISION | INTERRUPT | PROGRAMME unseen | PROGRAMME seen | SCENE | MODAL |
|---|---|---|---|---|---|---|---|---|
| pause button | →STOP | = | →STOP | →STOP | = (offer hold kept) | = (kept) | →STOP behind the scene | →STOP behind the modal |
| Space | →STOP | →RUN | →RUN **Q2** | →RUN **Q2** | opens the Folder | →RUN (declines) | — | — |
| speed 1/2/3 | speed set | set, →RUN | set, →RUN | set, →RUN | set, opens the Folder | set, →RUN | speed set only | speed set only |
| armed placement: Space, speed | refused **Q3** | refused **Q3** | refused | refused | refused | refused | — | — |
| pause or Space replayed after a month close | →STOP | = | = | = | = | = | = | = |
| speed replayed | set | set, stays | set, stays | set, stays | set, stays | set, stays | set | set |
| programme chosen | — | = | — | — | →STOP | →STOP | — | — |

A play by hand (Space or a speed that runs) drops **every** hold. The decision card and the offer stay.

### The game's events

| event | RUN | STOP | stopped by a hold |
|---|---|---|---|
| holding arrival, lapse guard | →DECISION | stays stopped (settled: stays) | adds the hold |
| quiet arrival | = | = | = |
| interrupt | →INTERRUPT | →INTERRUPT | adds a stay |
| programme offered | →PROGRAMME | →PROGRAMME | adds a stay |
| offer emptied without a choice | = | = | drops the offer hold, stays stopped |
| audience, summit, polls closed | →SCENE | →SCENE | adds a stay |
| Save / Load, settings, pause menu, finance bill, phone opens | →MODAL | →MODAL | adds the hold |
| request arrives | speed 1, old speed owed | same | same |
| request seen | owed speed back if the speed is still 1 **Q4** | same | same |

### Things settling

| event | result |
|---|---|
| ordinary decision answered (card or Folder), its card closed with X, or it left the desk | DECISION drops its hold; **running before → RUN** **Q1** |
| interrupt answered, nothing else holding | stays stopped (an X on its card does not settle it) |
| one of several decisions answered | hold stays until none holds and no interrupt is pending |
| scene closed with a decision or interrupt still holding | the decision hold is raised again, also over a player who had played past the interrupt |
| system screen closed | holds again only if the clock is already stopped |
| modal closed, no other hold | gives back RUN or STOP |
| election result dismissed, defeat | to the menu |

### Boot, load, tools

| event | result |
|---|---|
| new game | STOP, then PROGRAMME |
| load that reads | new main: STOP at the saved speed, then INTERRUPT / PROGRAMME if pending. Owed speed is lost |
| load that fails | only the Save / Load hold, which gives back |
| window close during a month close | waits for the month, then the pause menu (MODAL) |
| dev console `pause on/off` | the named state, and what open modals give back |
| dev console `speed n`, month advance, staged event | speed written; days advance by hand; a staged event is an arrival |

## Cells to rule

| Q | today | proposed (recommended first) |
|---|---|---|
| **Q1** an ordinary decision settled | the clock runs again by itself (answer, or the card's X). Interrupts, scenes and the programme leave it stopped | **leave it stopped.** One rule: what the game stopped, only the player starts; only a modal the player opened gives back. DECISION and INTERRUPT then behave alike. Changes `test_playability` and others that expect the resume. Other choice: keep the resume |
| **Q2** Space on a DECISION or INTERRUPT hold | runs: the trap #508 closed for the button, still open by key | **the first Space does what the button does** (→STOP), the next plays; speeds still play at once. Other choice: Space stays a toggle |
| **Q3** Space and speeds while a placement is armed | refused, so Space cannot pause a running clock | **allow them** (the placement is not a scene). Other choice: leave |
| **Q4** speed 1 picked by hand while slowed for a request | seeing the request restores the old speed over the pick | **any hand pick forgets the owed speed** |
| **Q5** the "Paused: X needs an answer" line after the player took the clock | read from the unseen set, so it can return on a clock the player paused | **shown only while the game holds** (the decision hold, or a pending interrupt on a held clock); a player's pause has no line. The visible "by the game / by you" mark stays Design's |

**Red on main.** The pause-button sequence of the replay is already fixed on main (#508), so the table test can
only be red there on a ruled change: Q2 (news stops the clock, Space runs it) or Q1 (answering runs it).

## Writers today and their fate

| writer | writes | fate |
|---|---|---|
| `clock_holds.gd` `hold`, `release`, `stop`, `force` | `paused` | stays, the only writer; `_before` becomes `_play` |
| `main._toggle_pause_by_hand` → `Clock.toggle_pause` | `paused` | sends "play / pause by hand" to the owner |
| `game_reload.set_clock` | `paused`, `speed` | sends "loaded" to the owner |
| `main._set_speed_by_hand`, `audience_driver._slow_for` / `_seen`, dev console | `speed` | send to the owner |
| `main._paused_for_decision` (set, resume, toggle, `press_pause`) | flag | deleted: "the decision hold is in the set" |
| `main._paused_for_programme` (enforce, choice, toggle) | flag | deleted: "the programme hold is in the set"; `press_pause` keeps that one |
| `phone_driver` `was_paused` | nothing reads it | deleted |
| `holds.hold` / `release` callers: `main` (summit, election, decision, programme), `audience_talks`, `phone_driver`, `finances_driver`, the stack (`system`) | hold events | unchanged |

Readers, unchanged: `clock_cluster`, `map_flows`, `front_page`, `hold_reason` (also raises the card it names),
`chief_mark_view` (the programme flag), the title bar's "A decision is waiting", `pause_menu` and `save_manager`
(the day only).

Outside `src/`: 23 test files read or set the two flags and follow the change. `tools/frame_probe.gd` reads
`_paused_for_decision` and writes `paused`; `month_frame_probe`, `placement_probe` and `screenshot` write the
clock directly.

## Found, not in this change

- After a load the desk's cards return but the unseen set stays empty (`desk_cards.restore_after_load` calls
  `push()` only), so the lapse guard skips a quiet decision: it can be decided for the player without a stop.
