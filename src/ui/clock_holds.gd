extends RefCounted

## Who may run the clock. The player runs it; whatever interrupts it -- an arrival, a
## scene, a system screen -- takes a hold here and gives it back, and the last release
## restores what the player had before the first hold: a paused clock stays paused.
## The one place main.gd and its drivers write Clock.paused (a load pauses in game_reload.gd). Four patches to
## "set it back to running" at each site is why (the 5.3 closing gate, pain 3).

const ScreenStack = preload("res://src/ui/screen_stack.gd")

var _clock: Node
var _reasons := {}
var _before := false


func _init(clock: Node) -> void:
	_clock = clock


func hold(reason: String) -> void:
	if _reasons.is_empty():
		_before = _clock.paused
	_reasons[reason] = true
	_clock.paused = true


## A reason not held (the player's press dropped it, a new game owns the clock) changes nothing.
func release(reason: String) -> void:
	if _reasons.erase(reason) and _reasons.is_empty():
		_clock.paused = _before


## The player's own press overrides every hold; the caller then toggles.
func by_hand() -> void:
	_reasons.clear()


## Stopped, with nothing to give it back: a new or loaded game, a load that failed.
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
