extends SceneTree

## Headless test: godot --headless --script res://tests/test_tooltip_clicks.gd
## Non-zero exit on any failure.
##
## The mouse play before 0.5.4-gate.1: the sidebar's Inbox "lost" a click now and then. A tooltip is a window
## the engine opens at the pointer plus its tooltip offset; a shadow wider than that offset grows the window back
## over the pointer, and a press under any embedded window never reaches the control (passthrough or not). So a
## shown tooltip must not take the next press: not under a resting pointer, not once the hand has slid onto it,
## not where the engine flips it at the screen's edge.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")

## Past the engine's own delay (0.5 s), wall clock: the tooltip timer is not frame counted.
const WAIT_MS := 5000

var _failures: Array[String] = []
var _main


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)
	_run()


func _run() -> void:
	await _frames(3)
	root.size = Vector2i(1920, 1080)
	await _frames(6)
	_check_the_bound()
	var sidebar = _main._hud.sidebar
	var inbox = _main._hud.inbox
	var entry: Button = sidebar._entries["inbox"]
	# The column over Finances with a draft: closed, opened, closed, opened, the pointer resting on the entry.
	_main._windows.open("finances")
	await _frames(8)
	var finances = _main._windows.content("finances")
	finances._draft.set_value(FinanceDraft.TAX, "vat", float(_main._state.player().tax_rates_pct["vat"]) + 2.0)
	finances.mark_dirty()
	for empty in [false, true]:
		if empty:
			inbox.clear()
		for turn in 4:
			var was: bool = inbox.visible
			await _rest_and_press(entry, "the Inbox entry, turn %d, empty %s" % [turn, empty])
			if inbox.visible == was:
				_fail("turn %d, empty %s: the column did not toggle (visible %s)" % [turn, empty, inbox.visible])
	# The hand slides onto the tooltip without leaving the entry: the engine keeps it up, where it first opened.
	await _rest(entry)
	var tip := _tip()
	if tip != null:
		var onto := Vector2(tip.position) + Vector2(3, 3)
		if not entry.get_global_rect().has_point(onto):
			_fail("premise: the tooltip at %s is not over the entry %s" % [tip.position, entry.get_global_rect()])
		_move(onto)
		await _frames(1)
		await _press(entry, onto, "the Inbox entry, the hand slid onto its tooltip")
	# Every side the engine may flip it to: the right-most and the lowest buttons that carry a tooltip.
	_main._windows.close_all()
	await _frames(8)
	var tipped: Array = _main.find_children("*", "Button", true, false).filter(func(b: Button) -> bool:
		return b.is_visible_in_tree() and b.tooltip_text != "" and not b.disabled)
	for edge in [func(r: Rect2) -> float: return r.end.x, func(r: Rect2) -> float: return r.end.y]:
		tipped.sort_custom(func(a: Button, b: Button) -> bool: return edge.call(a.get_global_rect()) > edge.call(b.get_global_rect()))
		if tipped.is_empty():
			_fail("premise: no button with a tooltip is left to press")
			break
		var button: Button = tipped[0]
		# Only the press is measured: what the button does is not this test's.
		for wired: Dictionary in button.pressed.get_connections():
			button.pressed.disconnect(wired["callable"])
		await _rest_and_press(button, "'%s' at %s" % [button.tooltip_text, button.get_global_rect()])
	for line in _failures:
		printerr("FAIL: " + line)
	print("test_tooltip_clicks: %s" % ("OK" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)


## No side of the tooltip's shadow reaches back over the engine's offset from the pointer.
func _check_the_bound() -> void:
	var box := UiTheme.build().get_stylebox("panel", "TooltipPanel") as StyleBoxFlat
	var offset: Vector2 = ProjectSettings.get_setting("display/mouse_cursor/tooltip_position_offset")
	var reach: Vector2 = box.shadow_offset.abs() + Vector2(box.shadow_size, box.shadow_size)
	if reach.x >= offset.x or reach.y >= offset.y:
		_fail("the tooltip's shadow reaches %s from its box, the pointer is %s away" % [reach, offset])


func _rest(button: Button) -> void:
	_move(Vector2(900, 600))
	await _frames(2)
	_move(button.get_global_rect().get_center())
	var since := Time.get_ticks_msec()
	while _tip() == null and Time.get_ticks_msec() - since < WAIT_MS:
		await process_frame
	await _frames(2)
	if _tip() == null:
		_fail("premise: no tooltip on '%s'" % button.tooltip_text)


func _rest_and_press(button: Button, what: String) -> void:
	await _rest(button)
	await _press(button, button.get_global_rect().get_center(), what)


func _press(button: Button, at: Vector2, what: String) -> void:
	var heard: Array = []
	var hear := func() -> void: heard.append(true)
	button.pressed.connect(hear)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = at
		click.global_position = at
		root.push_input(click, true)
		await _frames(1)
	button.pressed.disconnect(hear)
	if heard.is_empty():
		_fail("a press with its tooltip up is lost: %s" % what)


func _tip() -> Window:
	for popup: Window in root.find_children("*", "PopupPanel", true, false):
		if popup.visible and popup.theme_type_variation == &"TooltipPanel":
			return popup
	return null


func _move(to: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = to
	move.global_position = to
	root.push_input(move, true)


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _fail(line: String) -> void:
	_failures.append(line)
