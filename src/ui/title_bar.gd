extends HBoxContainer

## The title bar's tools -- V5.1-c2.3, the BUREAU board's: back and forward over the
## player's own path, the chief's mark, the requests waiting, save and the menu. The date
## and the speeds left it for the horizon (V5.3).
##
## G3 S1: no pane of its own. The top strip (top_bar.gd) is ONE glass pane with the figures,
## and this row docks at its right end (TopBar.dock_tools). Where the player is, nobody
## prints: the breadcrumb went (the author, 2026-11-29); the header's title and tab say it.
##
## Proposes, never commands: every button goes back to main.gd as a signal, and
## main.gd decides -- back under a scene is refused there, not here, because this
## bar does not know what a scene is.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Motion = preload("res://src/ui/motion.gd")
const ChiefMark = preload("res://src/ui/chief_mark.gd")

const HOVER_LIFT := Color(1.15, 1.15, 1.15)


## The figure is already in the button's accessible name, so a screen reader skips the pill.
class CountLabel extends Label:
	func _notification(what: int) -> void:
		if what == NOTIFICATION_ACCESSIBILITY_UPDATE:
			AccessibilityServer.update_set_flag(get_accessibility_element(), AccessibilityServer.FLAG_HIDDEN, true)


signal back_requested
signal forward_requested
signal save_load_requested
signal settings_requested
signal requests_pressed
## G1: the chief's mark clicked -- main's briefing driver opens his read.
signal chief_pressed

var _back: Button
var _forward: Button
var _held: Label
var _requests_box: HBoxContainer
var _requests: Button
var _requests_count: Label
var chief_mark: ChiefMark
var _windows


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	var row := self

	var history := HBoxContainer.new()
	history.add_theme_constant_override("separation", 4)
	row.add_child(history)
	_back = _button(history, "<", tr("Back"))
	_back.pressed.connect(func(): back_requested.emit())
	_forward = _button(history, ">", tr("Forward"))
	_forward.pressed.connect(func(): forward_requested.emit())
	set_history(false, false)

	# G1: the chief's mark, left of the requests: the month's first priority, read
	# while the clock runs (he no longer stops it to say so).
	chief_mark = ChiefMark.new()
	row.add_child(chief_mark)
	chief_mark.pressed.connect(func(): chief_pressed.emit())

	# V5.2b: the "requests waiting" mark by the clock. A request never holds the
	# clock, so the mark is the clock's only word about them (decision-surfaces.md).
	# A button since the pre-gate (the author's call, 2026-10-24): a small amber
	# line was missed while requests lapsed, and the click opens the oldest. A ghost
	# word and its count in the amber pill since the Overview's buttons C (2026-11-29).
	_requests_box = HBoxContainer.new()
	_requests_box.add_theme_constant_override("separation", 4)
	_requests_box.hide()
	row.add_child(_requests_box)
	_requests = PanelKit.button(tr("Requests"), PanelKit.Size.S, PanelKit.BTN_H_ROW)
	_requests.tooltip_text = tr("Open the oldest request")
	_requests.theme_type_variation = UiTheme.GHOST
	_requests.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_requests.focus_mode = Control.FOCUS_NONE
	_requests.pressed.connect(func(): requests_pressed.emit())
	_requests_box.add_child(_requests)
	_requests_count = CountLabel.new()
	_requests_count.theme_type_variation = UiTheme.COUNT_PILL
	_requests_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_requests_count.tooltip_text = _requests.tooltip_text
	_requests_count.mouse_filter = Control.MOUSE_FILTER_STOP
	# The pill is a Label, so it has to say itself that it can be clicked: a pointer and a lighter amber.
	_requests_count.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_requests_count.mouse_entered.connect(func(): _requests_count.self_modulate = HOVER_LIFT)
	_requests_count.mouse_exited.connect(func(): _requests_count.self_modulate = Color.WHITE)
	_requests_count.gui_input.connect(_on_count_input)
	_requests_box.add_child(_requests_count)

	_held = Label.new()
	_held.theme_type_variation = UiTheme.BAD_TEXT
	_held.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_held.hide()
	row.add_child(_held)

	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 4)
	row.add_child(tools)
	# Ghosts (G3 spec section 2: "Save", "Menu" are quiet links), in sentence case.
	var save := _button(tools, tr("Save"), tr("Save and load (S)"))
	save.theme_type_variation = UiTheme.GHOST
	save.pressed.connect(func(): save_load_requested.emit())
	var menu := _button(tools, tr("Menu"), tr("Pause menu (Esc)"))
	menu.theme_type_variation = UiTheme.GHOST
	menu.pressed.connect(func(): settings_requested.emit())


## The bar follows the window manager itself: every open and every close moves
## the history buttons. Reading, never commanding.
func follow(windows) -> void:
	_windows = windows
	windows.opened.connect(func(_id: String): _sync_history())
	windows.closed.connect(func(_id: String): _sync_history())
	_sync_history()


func _sync_history() -> void:
	set_history(_windows.can_back(), _windows.can_forward())


func set_history(can_back: bool, can_forward: bool) -> void:
	_back.disabled = not can_back
	_forward.disabled = not can_forward


## How many audience requests wait for an answer; none hides the mark.
func set_requests(count: int) -> void:
	_requests_count.text = str(count)
	# Read out as one sentence: the pill is a second node, so the button's own name carries the count.
	_requests.accessibility_name = tr_n("%d request waiting", "%d requests waiting", count) % count
	_requests_box.visible = count > 0


## The mark as the player reads it, "" while hidden.
func requests_text() -> String:
	return "%s %s" % [_requests.text, _requests_count.text] if _requests_box.visible else ""


## A month brought a request: the mark says so as the clock slows.
func pulse_requests() -> void:
	if _requests_box.visible:
		Motion.pulse(_requests_box)


## The count is part of the mark: a click on the pill opens the oldest, as on the word -- and, as
## on a button, a release dragged off it cancels.
func _on_count_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT or click.pressed:
		return
	if Rect2(Vector2.ZERO, _requests_count.size).has_point(click.position):
		requests_pressed.emit()


## Why the clock is not running, or "" when nothing holds it.
func set_held(text: String) -> void:
	_held.text = text
	_held.visible = not text.is_empty()


## No focus, as on every piece of chrome: a clicked button that kept the focus
## would take Space, the pause key, for itself (V5.1-0c's forfeited Agenda).
func _button(parent: Control, text: String, tip: String) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tip
	button.theme_type_variation = UiTheme.SUBROW_BUTTON
	button.focus_mode = Control.FOCUS_NONE
	parent.add_child(button)
	return button
