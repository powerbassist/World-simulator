---
title: The clock's states — who stops it, who gives it back
tags:
  - design
  - v5.3
  - clock
---

# The clock's states

The clock's pause and speed have one owner, `src/ui/clock_holds.gd` (redone once, 2026-12-05). One rule: **what
the game stopped, only the player starts; a modal the player opened gives back what it found.**
`tests/test_clock_states.gd` drives the cells of this chart through the real doors; a new door is a new row there
and here.

## Three machines

| machine | values | owner |
|---|---|---|
| pause | running, or stopped with a reason | `clock_holds.gd`: the set of holds, and `_before`, what the last hold to go gives back |
| speed | 1, 2, 3, and the speed owed back after a request's slow-down | `clock_holds.gd`; `audience_driver` keeps only which requests it slowed for |
| month closing | open, closing, replaying the deferred input | `Clock.held`, `month_runner.replaying`. Not "paused": no day passes, and input waits and is replayed |

## Pause states

| state | clock | entered by |
|---|---|---|
| **RUN** | runs | the player's play |
| **STOP** | stopped, nothing holds | the player's pause, a new game, a load |
| **DECISION** | stopped; settled, stays stopped | an arrival the pause band stops, the lapse guard, the month's stop |
| **INTERRUPT** | stopped; settled, stays stopped | an interrupt (arrival, month end, load, leaving a scene) |
| **PROGRAMME** | stopped; settled, stays stopped. Offer *unseen* or *seen* on the Folder | an unchosen term-start programme |
| **SCENE** | stopped; closed, stays stopped | audience, state visit, polls closed and the result |
| **MODAL** | stopped; closed, **gives back** what it found (one exception for the finance bill and the phone: "Things settling") | Save / Load, settings, pause menu (`system`), finance bill, phone |

Holds stack: the clock runs only when the set is empty. One scene-type or interrupt hold makes the whole stack
stay stopped.

## Which door reaches which state

- Space is refused under a scene and a system screen (the stack's `accepts_clock()`); it works with a placement armed.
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
| Space | →STOP | →RUN | →RUN | →RUN | opens the Folder | →RUN (declines) | — | — |
| speed 1/2/3 | speed set | set, →RUN | set, →RUN | set, →RUN | set, opens the Folder | set, →RUN | speed set only | speed set only |
| Space, speed with a placement armed | as without | as without | as without | as without | as without | as without | — | — |
| Space replayed after a month close | →STOP | = | = | = | = | = | = | = |
| pause button replayed | →STOP | = | →STOP | →STOP | = | = | →STOP | →STOP |
| speed replayed | set | set, stays | set, stays | set, stays | set, stays | set, stays | set | set |
| programme chosen | — | = | — | — | →STOP | →STOP | — | — |

A play by hand (Space or a speed that runs) drops **every** hold. The decision card and the offer stay. Space is a
toggle on what the clock shows, also on a hold the game took (ruled 2026-12-05: a visible "paused by the game"
mark is the answer to that trap, not a first press that does nothing).
The press that opens the offer drops an armed placement first.

### The game's events

| event | RUN | STOP | stopped by a hold |
|---|---|---|---|
| holding arrival, lapse guard | →DECISION | →DECISION | adds the hold |
| quiet arrival | = | = | →STOP: a new turn means the clock ran, so it releases the hold of every event already on the desk (`MonthStop.release_passed`); the arrival adds none. The lapse guard holds again in a passed event's last month |
| month's stop (`month_stop`: at the month's end, one a month, pause bands ignored) | →DECISION | →DECISION | adds the hold; none on a turn that already holds a decision or counted an election |
| interrupt | →INTERRUPT | →INTERRUPT | adds the hold |
| programme offered | →PROGRAMME | →PROGRAMME | adds the hold |
| offer emptied without a choice | = | = | drops the offer hold, stays stopped |
| audience, summit, polls closed | →SCENE | →SCENE | adds the hold |
| Save / Load, settings, pause menu, finance bill, phone opens | →MODAL | →MODAL | adds the hold |
| request arrives | speed 1, old speed owed | same | same |
| request seen | the owed speed comes back; after a speed picked by hand nothing is owed | same | same |

### Things settling

| event | result |
|---|---|
| decision or interrupt answered (card or Folder), or it left the desk | the decision hold goes; the clock **stays stopped** |
| its card closed with X | an ordinary decision's hold goes, stays stopped; an interrupt's stays |
| the month's stop on a request: answered (booked, delegated, declined), or its card closed with X | the decision hold goes, stays stopped; a call does not answer it |
| one of several decisions answered | hold stays until none holds and no interrupt is pending |
| scene closed with a decision or interrupt still holding | the decision hold is raised again, also over a player who had played past the interrupt |
| finance bill or phone closed, interrupt pending | the same: both sit at the stack's scene rank, so the clock stays stopped, also if it was running when they opened |
| Save / Load, settings or pause menu closed, interrupt pending | raised again only if the clock is stopped; a player who ran past the interrupt keeps running |
| modal closed, no other hold, no interrupt pending | gives back RUN or STOP |
| election result dismissed, defeat | to the menu |

### The clock's mark

Under the date the clock says who stopped it and what starts it (`hold_reason.gd`'s `line`, drawn by
`clock_cluster.gd`; the author's pick A, 2026-12-06). A running clock says nothing; a stopped one says two lines:

| state | line 1 | line 2 (the way out) | click |
|---|---|---|---|
| RUN | | | |
| STOP | Paused by you (grey) | Space to resume | none |
| DECISION, INTERRUPT | Paused by the game (amber) | Answer "{event}", then Space | the card to the top of the inbox |
| DECISION, the month's stop on a request | Paused by the game (amber) | Answer {person} by {month}, then Space | the card to the top of the inbox |
| PROGRAMME | Paused by the game | Choose the term's programme, then Space | opens the Folder at the offer |
| SCENE: state visit, audience, phone, result | Paused by the game | Close the state visit / Close the audience / End the call / Close the result, then Space | none (the player is in it) |
| MODAL: pause menu, Save / Load, Settings, finance bill | Paused while {screen} is open | | none |

Several holds: the screen on top, then the scene, then the decision, then the programme. The cause clips with
an ellipsis inside the column and is whole in its tooltip. The date rises 15 px when two lines stand under it
(it is centred with them); it is not held still. `tests/test_clock_states.gd` pins every row and both clicks.

### Boot, load, tools

| event | result |
|---|---|
| new game | STOP, then PROGRAMME |
| load that reads | new main: STOP at the saved speed, then INTERRUPT / PROGRAMME if pending. An owed speed is lost |
| load that fails | only the Save / Load hold, which gives back |
| window close during a month close | waits for the month, then the pause menu (MODAL) |
| dev console `pause on/off` | the named state, and what open modals give back. `off` under a scene or a modal runs the clock with that hold still set: the dev tool's own state |
| dev console `speed n`, month advance, staged event | a hand-picked speed; days advance by hand; a staged event is an arrival |

## Outside the owner

Readers: `clock_cluster`, `map_flows`, `front_page`, `hold_reason` (also raises the card it names),
`chief_mark_view`, the title bar's "A decision is waiting", `pause_menu` and `save_manager` (the day only).
`tools/` probes and `screenshot` write the clock directly; they are not the game.

Known and not here: after a load the desk's cards return but the unseen set stays empty
(`desk_cards.restore_after_load` calls `push()` only), so the lapse guard skips a quiet decision.
