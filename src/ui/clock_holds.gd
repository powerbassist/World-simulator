extends RefCounted

## Who may run the clock. The player runs it; whatever interrupts it -- an arrival, a
## scene, a system screen -- takes a hold here and gives it back. A modal the player
## opened (save and load, the bill document, the phone) gives back what they had: a
## paused clock stays paused, a running one runs. A scene the game opened (an audience,
## a state visit, an election result, the term's programme, an interrupt) holds with
## `stay` and leaves it paused: the player has just read it, and a clock that ran again
## read as time restarting by itself.
##
## The one place main.gd and its drivers write Clock.paused, but for the pause a load
## sets in game_reload.gd. Setting it back to running at each site is what let it start
## by itself (the 5.3 closing gate, pain 3).

const ScreenStack = preload("res://src/ui/screen_stack.gd")
const Sound = preload("res://src/ui/sound.gd")

var _clock: Node
var _reasons := {}
var _before := false


func _init(clock: Node) -> void:
	_clock = clock


## `stay`: when the last hold goes, the clock stays paused whatever ran before.
func hold(reason: String, stay := false) -> void:
	if _reasons.is_empty():
		_before = _clock.paused
	if stay:
		_before = true
	_reasons[reason] = true
	_clock.paused = true


## A reason not held (the player's press dropped it, a new game owns the clock) changes nothing.
func release(reason: String) -> void:
	if _reasons.erase(reason) and _reasons.is_empty():
		_clock.paused = _before


## The pause button, which only ever stops: news had just stopped the clock, the player's
## press meant for the running one toggled it back, and the next did the same (blind play
## 2026-12-05, two months lost). Every hold goes with it, so no answer gives the clock back.
## Space is the toggle and a speed is the way back (main.gd).
static func press_pause(main) -> void:
	if not main._clock.paused:
		Sound.cue(main, "pause")
	main._holds.stop()
	main._paused_for_decision = false  # or a closed system screen takes the hold again
	main._update_top_bar()


## The player's own press overrides every hold; the caller then toggles.
func by_hand() -> void:
	_reasons.clear()


## Stopped, with nothing to give it back: a new game, or the pause button.
func stop() -> void:
	_reasons.clear()
	_clock.paused = true


## The dev console's named state: now, and what any open hold gives back.
func force(paused: bool) -> void:
	_before = paused
	_clock.paused = paused


## Every system screen holds while it is the top of the stack (save and load, settings,
## the pause menu), whichever door opened it.
func on_screen(from: int, to: int) -> void:
	if to >= ScreenStack.SYSTEM:
		hold("system")
	elif from >= ScreenStack.SYSTEM:
		release("system")
