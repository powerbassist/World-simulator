extends SceneTree

## Headless test: godot --headless --script res://tests/test_finance_lever.gd
## Non-zero exit on any failure.
##
## G3 S4, Books in C ("the bill is the page"): each line's bar is its own lever. The bar is drawn to ONE
## money scale shared by every row (bn a year). A drag is relative and fine (fine_slider.gd): a press moves
## nothing, travel adds a fifth of a step a pixel at most; the rate snaps to the row's step; the ring
## stays at today and the dot follows the draft; a row at vote or not set here takes no press; the
## keyboard still steps it (an HSlider underneath, so the editor and the goal panel's Go reach it as before).

const FinanceLever = preload("res://src/ui/finance_lever.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

var _failures: Array[String] = []
var _frame := 0
var _lever: FinanceLever
var _locked: FinanceLever
var _changes := 0
## Pass 2 on #443: a scrolled list with a live bar and a dead one (no money per point) in it.
var _scroll: ScrollContainer
var _in_scroll: FinanceLever
var _dead: FinanceLever
var _released := 0


func _init() -> void:
	var host := PanelContainer.new()
	host.size = Vector2(600, 200)
	root.add_child(host)
	UiTheme.apply(host)
	var box := VBoxContainer.new()
	host.add_child(box)
	_lever = FinanceLever.new()
	_lever.custom_minimum_size = Vector2(412, 20)
	_lever.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(_lever)
	# 10 bn a year per point; the shared scale is 400 bn; today 20 %, so 200 bn; steps of 0.5 between 0 and 30.
	_lever.setup(10.0, 400.0, 20.0, Color("#d95926"))
	_lever.min_value = 0.0
	_lever.max_value = 30.0
	_lever.step = 0.5
	_lever.value = 20.0
	_lever.value_changed.connect(func(_v: float) -> void: _changes += 1)
	_locked = FinanceLever.new()
	_locked.custom_minimum_size = Vector2(412, 20)
	_locked.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(_locked)
	_locked.setup(10.0, 400.0, 20.0, Color("#56616A"))
	_locked.max_value = 30.0
	_locked.value = 20.0
	_locked.lock()
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(0, 220)
	_scroll.size = Vector2(500, 120)
	root.add_child(_scroll)
	UiTheme.apply(_scroll)
	var tall := VBoxContainer.new()
	tall.custom_minimum_size = Vector2(480, 900)
	_scroll.add_child(tall)
	_in_scroll = FinanceLever.new()
	_in_scroll.custom_minimum_size = Vector2(412, 20)
	_in_scroll.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tall.add_child(_in_scroll)
	_in_scroll.setup(10.0, 400.0, 20.0, Color.WHITE)
	_in_scroll.max_value = 30.0
	_in_scroll.step = 0.5
	_in_scroll.value = 20.0
	# A tax in force at 0 % (France's wealth tax) has no money per point: its bar draws nothing.
	_dead = FinanceLever.new()
	_dead.custom_minimum_size = Vector2(412, 20)
	_dead.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tall.add_child(_dead)
	_dead.setup(0.0, 400.0, 0.0, Color.WHITE)
	_dead.max_value = 30.0
	_dead.step = 0.5
	_dead.value = 0.0
	_lever.released.connect(func() -> void: _released += 1)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 3:
		_check_geometry()
		_check_drag_is_relative()
		_check_pass_two()
		_check_locked()
		_check_keys()
		_check_off_grid()
		_check_wheel()
		_check_dead()
		_check_home()
		_finish()
		return true
	return false


func _check_geometry() -> void:
	# Today's 200 bn is half of the 400 bn scale: the ring is half way along the bar's inner width.
	var mid: float = FinanceLever.PAD + (_lever.size.x - 2.0 * FinanceLever.PAD) * 0.5
	if absf(_lever.x_of(20.0) - mid) > 0.5:
		_fail("today's 200 bn sits at %s, not half way (%s)" % [_lever.x_of(20.0), mid])
	if absf(_lever.x_of(0.0) - FinanceLever.PAD) > 0.5:
		_fail("a rate of 0 is not at the bar's start: %s" % _lever.x_of(0.0))
	# A value past the scale is drawn at the bar's end, never past the control.
	if _lever.x_of(80.0) > _lever.size.x - FinanceLever.PAD + 0.5:
		_fail("800 bn on a 400 bn scale is drawn past the end: %s" % _lever.x_of(80.0))
	if not _lever.is_moved():
		_lever.value = 22.0
		if not _lever.is_moved():
			_fail("a draft at 22 against 20 today is not moved")
		_lever.value = 20.0
	if _lever.is_moved():
		_fail("the draft at today's value reads as moved")



## A press moves nothing wherever it lands; travel adds a fifth of the 0.5 step a pixel (0.1), snapped to the step,
## and never more than most_per_px.
func _check_drag_is_relative() -> void:
	_changes = 0
	_released = 0
	_click(_lever, _lever.x_of(26.0))
	if not is_equal_approx(_lever.value, 20.0) or _changes != 0 or _released != 0:
		_fail("a click away from the dot moved the rate: %s (%d changes, %d released)" % [_lever.value, _changes, _released])
	# Pass 1 on #443: a mouse hand lets go with the button; a focus kept held the Books page's rebuild off.
	if _lever.has_focus() or _lever.is_dragging():
		_fail("a released press left the lever focused or dragging")
	_travel(_lever, _lever.x_of(26.0), [25.0])
	if not is_equal_approx(_lever.value, 22.5):
		_fail("25 px of travel from 20 gave %s, not 22.5" % _lever.value)
	# Pass 2 T9: the page reads at_today() when the hand lets go.
	if _released != 1:
		_fail("a drag let go emitted %d released" % _released)
	_travel(_lever, 40.0, [-10.0])
	if not is_equal_approx(_lever.value, 21.5):
		_fail("10 px back gave %s, not 21.5" % _lever.value)
	# Out and back is a drag too: released, at the value it started from.
	_released = 0
	_travel(_lever, 40.0, [25.0, 0.0])
	if not is_equal_approx(_lever.value, 21.5) or _released != 1:
		_fail("a drag out and back left %s with %d released" % [_lever.value, _released])
	# Past the control's own end the drag still follows.
	_travel(_lever, _lever.x_of(21.5), [_lever.size.x + 100.0])
	if not is_equal_approx(_lever.value, 30.0):
		_fail("a drag past the control's end stopped at %s" % _lever.value)
	# QA on #507 (its accumulating mutant): the value is the press's plus the whole travel, so 25 motions of 1 px reach
	# what one of 25 does. Added motion by motion, each fifth of a step would snap away and the bar never move.
	_lever.value = 20.0
	_travel(_lever, 40.0, range(1, 26))
	if not is_equal_approx(_lever.value, 22.5):
		_fail("25 motions of 1 px from 20 gave %s, not 22.5" % _lever.value)
	_lever.value = 20.0
	_lever.most_per_px = 0.02
	_travel(_lever, 40.0, [100.0])
	if not is_equal_approx(_lever.value, 22.0):
		_fail("100 px at 0.02 a pixel gave %s, not 22" % _lever.value)
	_lever.most_per_px = INF
	# A touch too small to move the rate is no drag: no release, so a figure typed near today is not put back to it.
	_lever.value = 20.0
	_released = 0
	_travel(_lever, 40.0, [1.0])
	if not is_equal_approx(_lever.value, 20.0) or _released != 0:
		_fail("a 1 px touch left %s with %d released" % [_lever.value, _released])
	if not is_equal_approx(_lever.ring_x(), _lever.x_of(20.0)):
		_fail("the ring is not at today")


## A press at the lever's `x`, motion to each offset from it in turn, a release at the last.
func _travel(control: Control, x: float, offsets: Array) -> void:
	_press(control, x, true)
	for dx in offsets:
		var move := InputEventMouseMotion.new()
		move.position = control.get_global_rect().position + Vector2(x + dx, 10.0)
		move.global_position = move.position
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(move, true)
	_press(control, x + offsets.back(), false)


## Pass 2 on #507.
func _check_pass_two() -> void:
	# A rate of 0 has no money per point: its bar takes no drag either.
	_travel(_dead, 100.0, [200.0])
	if not is_equal_approx(_dead.value, 0.0) or _dead.is_dragging():
		_fail("a bar that draws nothing was dragged to %s" % _dead.value)
	# A rate off the grid (Germany's 20.83) moves nothing until the travel is worth half a step.
	var odd := FinanceLever.new()
	odd.custom_minimum_size = Vector2(412, 20)
	_lever.get_parent().add_child(odd)
	odd.setup(10.0, 400.0, 20.83, Color.WHITE)
	odd.max_value = 30.0
	odd.step = 1.0
	odd.value = 20.83
	var moves := [0]
	odd.value_changed.connect(func(_v: float) -> void: moves[0] += 1)
	var start := odd.value
	for px in [1.0, -1.0, 2.0, -2.0]:  # 0.2 a pixel: all under half the step
		odd._gui_input(_button(Vector2.ZERO, true))
		odd._gui_input(_motion(Vector2(px, 0.0), MOUSE_BUTTON_MASK_LEFT))
		odd._gui_input(_button(Vector2(px, 0.0), false))
	if moves[0] != 0 or odd.value != start:
		_fail("a touch under half a step moved an off-grid rate to %s from %s (%d changes)" % [odd.value, start, moves[0]])
	odd.queue_free()
	# The step the player drags by divides the sim's: 0.2 under a 0.5 sim step would not hold the sim's grid.
	for case in [[0.5, 0.3], [5.0, 0.19], [5.0, 0.55], [2.0, 0.45], [10.0, 2.4], [1.0, 0.24], [0.05, 0.02]]:
		var sim: float = case[0]
		var step: float = FinanceLever.step_for(sim, 10.0, float(case[1]) * 10.0 / 0.001)
		var times := sim / step
		if step > sim + 1e-9 or absf(times - roundf(times)) > 1e-6:
			_fail("step_for(%s, most %s) gives %s, which does not divide the sim's" % [sim, case[1], step])
	for gdp in [0.0, -5.0]:
		if not is_equal_approx(FinanceLever.step_for(2.0, 10.0, gdp), 2.0):
			_fail("a GDP of %s gives a step of %s" % [gdp, FinanceLever.step_for(2.0, 10.0, gdp)])
	# A drag never outlives its button: lost button, lost focus, hidden.
	_lever.value = 20.0
	_lever._gui_input(_button(Vector2.ZERO, true))
	_lever._gui_input(_motion(Vector2(50.0, 0.0), 0))
	if _lever.is_dragging() or not is_equal_approx(_lever.value, 20.0):
		_fail("a motion with the button up dragged to %s (dragging %s)" % [_lever.value, _lever.is_dragging()])
	_lever.grab_focus()
	_lever._gui_input(_button(Vector2.ZERO, true))
	_lever.release_focus()
	if _lever.is_dragging():
		_fail("a lever that lost the focus is still dragged")
	_lever._gui_input(_button(Vector2.ZERO, true))
	_lever.hide()
	if _lever.is_dragging():
		_fail("a hidden lever is still dragged")
	_lever.show()
	_lever.value = 20.0


func _button(at: Vector2, down: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at
	event.global_position = at
	return event


func _motion(at: Vector2, mask: int) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.button_mask = mask
	return event


func _check_locked() -> void:
	_click(_locked, _locked.x_of(10.0))
	if not is_equal_approx(_locked.value, 20.0):
		_fail("a locked lever took a press: %s" % _locked.value)
	if _locked.focus_mode != Control.FOCUS_NONE:
		_fail("a locked lever takes the keyboard")


func _check_keys() -> void:
	_lever.grab_focus()
	var key := InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.physical_keycode = KEY_RIGHT
	key.pressed = true
	root.push_input(key, true)
	if not is_equal_approx(_lever.value, 20.5):
		_fail("the right arrow did not step the lever by 0.5: %s" % _lever.value)


func _check_off_grid() -> void:
	# Gate round on #443: a rate today off the step grid (Germany's 20.83 %) is not a move -- the slider snaps its value,
	# the dot draws the draft's.
	var odd := FinanceLever.new()
	odd.custom_minimum_size = Vector2(412, 20)
	_lever.get_parent().add_child(odd)
	odd.setup(10.0, 400.0, 20.83, Color.WHITE)
	odd.max_value = 30.0
	odd.step = 0.5
	odd.value = 20.83
	odd.shown = 20.83
	if odd.is_moved():
		_fail("a rate today off the step grid reads as moved (the snapped %s against %s)" % [odd.value, 20.83])
	odd.queue_free()


## Pass 2 T1 on #443: the wheel over a bar scrolls the list, never the rate (a draft changed unseen).
func _check_wheel() -> void:
	_scroll.scroll_vertical = 0
	_wheel(_in_scroll)
	if not is_equal_approx(_in_scroll.value, 20.0):
		_fail("the wheel over a bar moved its rate to %s" % _in_scroll.value)
	if _scroll.scroll_vertical <= 0:
		_fail("the wheel over a bar did not scroll the list under it")


## Pass 2 T2 on #443: a bar that draws nothing takes no press, and the wheel over it still scrolls the list.
func _check_dead() -> void:
	_click(_dead, _dead.x_of(0.0) + 200.0)
	if not is_equal_approx(_dead.value, 0.0):
		_fail("a bar that draws nothing set a rate on a click: %s" % _dead.value)
	_scroll.scroll_vertical = 0
	_wheel(_dead)
	if _scroll.scroll_vertical <= 0:
		_fail("the wheel over a dead bar did not scroll the list")


## Pass 2 T9 on #443: a rate today off the grid (Germany's 20.83 % on a 0.5 step) or past the track's end: a release
## on the grid point nearest today reads as today, so the row can be put back to "no change" by hand.
func _check_home() -> void:
	var odd := FinanceLever.new()
	odd.custom_minimum_size = Vector2(412, 20)
	_lever.get_parent().add_child(odd)
	odd.setup(10.0, 400.0, 20.83, Color.WHITE)
	odd.max_value = 30.0
	odd.step = 0.1
	odd.value = 20.8
	if not odd.at_today():
		_fail("20.8 on a 0.1 grid is not read as today's 20.83")
	odd.value = 20.9
	if odd.at_today():
		_fail("20.9 is read as today's 20.83")
	# Half a step exactly (20.85 against 20.8 on the grid), float error included.
	odd.setup(10.0, 400.0, 20.85, Color.WHITE)
	odd.value = 20.8
	if not odd.at_today():
		_fail("a grid point half a step from today is not read as today")
	# Today past the track's end: the end on today's side is today.
	odd.setup(10.0, 400.0, 34.0, Color.WHITE)
	odd.value = 30.0
	if not odd.at_today():
		_fail("the track's end on today's side is not read as today (34 past a 30 end)")
	odd.queue_free()


func _wheel(control: Control) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_DOWN
		event.pressed = down
		event.factor = 1.0
		event.position = control.get_global_rect().position + Vector2(100.0, 10.0)
		event.global_position = event.position
		root.push_input(event, true)


func _click(control: Control, x: float) -> void:
	_press(control, x, true)
	_press(control, x, false)


func _press(control: Control, x: float, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = control.get_global_rect().position + Vector2(x, 10.0)
	event.global_position = event.position
	root.push_input(event, true)


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("PASS test_finance_lever")
		quit(0)
		return
	for message in _failures:
		printerr("FAIL: " + message)
	quit(1)
