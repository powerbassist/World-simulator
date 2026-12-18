extends RefCounted

## The one owner of the clock's pause and speed: every door sends it an event, and no other file
## of the interface writes either. The chart is docs/design/clock-states.md,
## tests/test_clock_states.gd drives every cell of it, and a new door is a new row there.
##
## One rule: what the GAME stopped, only the player starts. A scene or a decision it raised (an
## audience, a state visit, an election result, the term's programme, a desk decision) holds
## with `stay`. A modal the PLAYER opened (save and load, settings, the finance bill, the phone)
## gives back what it found: a paused clock stays paused, a running one runs.
##
## The month closing across frames is not here: that is Clock.held, month_runner.gd's.

const ScreenStack = preload("res://src/ui/screen_stack.gd")
const Sound = preload("res://src/ui/sound.gd")
const HoldReason = preload("res://src/ui/hold_reason.gd")

var _clock: Node
var _reasons := {}
var _before := false  # what the last hold to go gives back
var _owed := 0  # the speed a request's arrival took, given back once it is seen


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


func holds(reason: String) -> bool:
	return _reasons.has(reason)


func has_any() -> bool:
	return not _reasons.is_empty()


## The pause button, which only ever stops: news had just stopped the clock, the player's
## press meant for the running one toggled it back, and the next did the same (blind play
## 2026-12-05, two months lost). Every hold goes with it but the term's programme, whose offer
## the next play still has to show (main.gd's guard).
static func press_pause(main) -> void:
	var owner = main._holds
	if not main._clock.paused:
		Sound.cue(main, "pause")
	var decision: bool = owner.holds("decision")
	var offer: bool = owner.holds("programme")
	owner.stop()
	if offer:
		owner.hold("programme", true)
	if decision:  # the line was the game's; the pause is now the player's
		main._hud.clock_cluster.refresh(main._clock, HoldReason.line(main))
	main._update_top_bar()


## The player's own play or pause (Space, a speed on a paused clock): it overrides every hold.
func by_hand() -> void:
	var paused: bool = _clock.paused
	_reasons.clear()
	_clock.paused = not paused


## Stopped, with nothing to give it back: a new game, a load, the pause button.
func stop() -> void:
	_reasons.clear()
	_clock.paused = true


## The dev console's named state: now, and what any open hold gives back.
func force(paused: bool) -> void:
	_before = paused
	_clock.paused = paused


## A speed picked by hand (or handed over by a load): nothing is owed after it.
func pick_speed(speed: int) -> void:
	_owed = 0
	_clock.set_speed(speed)


## A request's arrival slows the clock; a second one keeps the first speed to give back.
func slow() -> void:
	if _clock.speed > 1:
		_owed = _clock.speed
	_clock.set_speed(1)


func give_back_speed() -> void:
	if _owed > 1:
		_clock.set_speed(_owed)
	_owed = 0


## Every system screen holds while it is the top of the stack (save and load, settings,
## the pause menu), whichever door opened it.
func on_screen(from: int, to: int) -> void:
	if to >= ScreenStack.SYSTEM:
		hold("system")
	elif from >= ScreenStack.SYSTEM:
		release("system")
