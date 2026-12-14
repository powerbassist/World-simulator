extends PanelContainer

## V5.4d's build sheet, what every kind shares (docs/design/v5.4-build-model.md section 2): in
## the inbox's place while something is placed, the title and its cross, the kinds, "Opening"
## against the player's election, one main action and Cancel. station_sheet.gd and
## unit_build_sheet.gd say what is in between.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Inbox = preload("res://src/ui/inbox.gd")
const ResultTone = preload("res://src/ui/result_tone.gd")
const DateText = preload("res://src/ui/date_text.gd")
const Trends = preload("res://src/ui/trends.gd")

signal kind_picked(id: String)
signal order_pressed
signal cancel_pressed

## The last press's refusal, shown under the buttons until the next change.
var refusal := ""

var _loader
var _state
var _body: VBoxContainer
## [meta, value] of the button holding the keyboard across a rebuild, [] without one.
var _held: Array = []


func setup(loader, state) -> void:
	_loader = loader
	_state = state


func _ready() -> void:
	theme_type_variation = UiTheme.PLATE
	custom_minimum_size.x = Inbox.WIDTH
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", PanelKit.SECTION_SEPARATION)
	add_child(_body)


## The sheet emptied and its head put back.
func _head(title: String) -> void:
	_held = []
	var focused: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	# Only a keyboard's focus (a shown ring): a click's is hidden, and restored it would turn
	# the next Space into a second press instead of the clock's pause (QA #54's rule).
	if focused != null and focused.has_focus(true) and is_ancestor_of(focused):
		for key in ["step", "kind", "order", "leave", "cancel"]:
			if focused.has_meta(key):
				_held = [key, focused.get_meta(key)]
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var head := HBoxContainer.new()
	_body.add_child(head)
	var label := PanelKit.heading(head, title)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cross := PanelKit.icon_button("close", tr("Cancel"))  # i18n: ok an icon name
	cross.pressed.connect(func() -> void: cancel_pressed.emit())
	head.add_child(cross)


## The middle that scrolls, added to the body by the caller once what sits above it is in.
func _middle() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", PanelKit.SECTION_SEPARATION)
	scroll.add_child(middle)
	return scroll


## `options` are [{id, name}] (names already shown text), one of them down.
func _kinds(options: Array, picked: String) -> void:
	var flow := PanelKit.buttons(_body)
	for option in options:
		var id := String(option["id"])
		var b := PanelKit.toggle(PanelKit.button(String(option["name"]), PanelKit.Size.S))  # i18n: row-ok already shown text
		b.set_pressed_no_signal(id == picked)
		b.set_meta("kind", id)
		b.pressed.connect(func() -> void: kind_picked.emit(id))
		flow.add_child(b)


## The month it opens, `months` from today, against the player's next vote.
func _opening(into: Control, months: int) -> void:
	PanelKit.heading(into, tr("Opening"))
	var vote := Trends.vote_date(_state.player())
	var month := int(_state.year) * 12 + int(_state.month) - 1 + months
	var when := DateText.month_long_year(month % 12 + 1, month / 12)
	var text := tr("Opens in %s, before the election.") if month < vote.x * 12 + vote.y - 1 else tr("Opens in %s, after the election.")
	PanelKit.plain_line(into, text % when, PanelKit.Tone.PLAIN).set_meta("opening", true)


## One main action (`label` "" for none) and Cancel, `refusal` under them.
func _foot(label: String, tip: String, disabled: bool) -> void:
	var buttons := PanelKit.buttons(_body)
	if label != "":
		var order := PanelKit.button(label, PanelKit.Size.L, PanelKit.BTN_H_MAIN)  # i18n: row-ok already shown text
		order.theme_type_variation = UiTheme.PRIMARY
		order.tooltip_text = tip
		order.disabled = disabled
		order.set_meta("order", true)
		order.pressed.connect(func() -> void: order_pressed.emit())
		buttons.add_child(order)
	var cancel := PanelKit.button(tr("Cancel"), PanelKit.Size.L, PanelKit.BTN_H_MAIN)
	cancel.set_meta("cancel", true)
	cancel.pressed.connect(func() -> void: cancel_pressed.emit())
	buttons.add_child(cancel)
	if refusal != "":
		var line := PanelKit.plain_line(_body, refusal, PanelKit.Tone.PLAIN)
		line.set_meta("refusal", true)
		ResultTone.tint(line, ResultTone.BLOCKED)
	_refocus()


## The rebuild freed the focused button: its new twin takes the keyboard back. A twin left
## disabled ignores it, so the other step, the main action or Cancel takes it instead.
func _refocus() -> void:
	if _held.is_empty():
		return
	var buttons := find_children("*", "Button", true, false)  # i18n: ok a class name
	for wanted in [_held, ["step"], ["order"], ["cancel"]]:
		for node in buttons:
			if not node.disabled and node.has_meta(wanted[0]) and (wanted.size() == 1 or node.get_meta(wanted[0]) == wanted[1]):
				node.grab_focus()
				return
