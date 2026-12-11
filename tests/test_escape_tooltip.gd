extends SceneTree

## Escape with a hint showing under the resting pointer. Godot's own GUI step answers that press by
## hiding the tooltip and marking it handled (viewport.cpp, _gui_input_event), between _input and the
## unhandled keys where main reads Escape: the key went dead until the pointer moved off. The real
## tooltip is raised here (a pushed motion over a sidebar entry, then the engine's own delay), never
## a stand-in, so the test fails on the engine's behaviour and not on a model of it.

const ScreenStack = preload("res://src/ui/screen_stack.gd")
const WAIT_MSEC := 5000

var _failures: Array[String] = []
var _main
var _frame := 0
var _hits := 0
var _phase := "control"
var _since := 0


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 5:
		return false
	match _phase:
		"control":
			# What Escape does with no hint up: the held rank is cancelled.
			_main._stack.hold(ScreenStack.PLACEMENT, func() -> void: _hits += 1)
			_escape()
			_check(_hits == 1, "premise: Escape reaches the stack with no tooltip up (%d)" % _hits)
			_hits = 0
			_hover("economy")
			_phase = "hover"
		"hover":
			if not _tip_up():
				return _gave_up()
			_main._stack.hold(ScreenStack.PLACEMENT, func() -> void: _hits += 1)
			_escape()
			_check(_hits == 1, "Escape reaches the stack with a tooltip up (%d)" % _hits)
			_check(_tip() == null, "and the tooltip is put away")
			_hits = 0
			# The popup was freed by hand, not by the viewport's own cancel: a second hover must
			# raise a fresh tooltip over the freed one's pointers (review pass 2, TAKE 1).
			_hover("diplomacy")
			_phase = "again"
		"again":
			if not _tip_up():
				return _gave_up()
			_main._stack.hold(ScreenStack.PLACEMENT, func() -> void: _hits += 1)
			_escape()
			_check(_hits == 1, "Escape reaches the stack with a second tooltip up (%d)" % _hits)
			_check(_tip() == null, "and the second tooltip is put away")
			return _finish()
	return false


## A pushed motion over a sidebar entry; the engine's own delay then raises its tooltip.
func _hover(id: String) -> void:
	var entry: Button = _main._hud.sidebar._entries[id]
	var motion := InputEventMouseMotion.new()
	motion.position = entry.get_global_rect().get_center()
	motion.global_position = motion.position
	root.push_input(motion, true)  # window coordinates: the headless window is scaled
	_since = Time.get_ticks_msec()


func _tip_up() -> bool:
	return _tip() != null


func _gave_up() -> bool:
	if Time.get_ticks_msec() - _since > WAIT_MSEC:
		_fail("premise: the engine raised no tooltip over a sidebar entry")
		return _finish()
	return false


func _escape() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.physical_keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key, true)


## The engine's hint, a PopupPanel of the "TooltipPanel" look, wherever its owner put it.
func _tip() -> Window:
	for popup: Node in root.find_children("*", "PopupPanel", true, false):
		if (popup as Window).theme_type_variation == &"TooltipPanel":
			return popup
	return null


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fail(what)


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> bool:
	for f in _failures:
		printerr("FAIL: ", f)
	print("test_escape_tooltip: %s" % ("ok" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)
	return true
