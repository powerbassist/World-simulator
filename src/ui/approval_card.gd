extends PanelContainer

## Approval causes, option A (the author's pick, 2026-11-28): the card pinned to the approval
## figure by the portrait. What the poll says and how sure it is, where the causes pull, the
## three largest with their exact points and last year, the rest behind a fold, and a door
## where something can be done about one.
##
## A child of the screen stack, first in draw order so a scene covers it, watched at the
## inbox's rank: Escape puts it away before the tab under it, and the window hotkeys still work.
## It closes when a scene or a system screen arrives, and does not open under one. UI only.

const ApprovalDraw = preload("res://src/ui/approval_draw.gd")
const ApprovalMove = preload("res://src/ui/approval_move.gd")
const ApprovalReading = preload("res://src/ui/approval_reading.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const Num = preload("res://src/ui/num.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const TipOn = preload("res://src/ui/tip_on.gd")
const PollNoise = preload("res://src/ui/poll_noise.gd")
const RingScroll = preload("res://src/ui/ring_scroll.gd")
const ScreenStack = preload("res://src/ui/screen_stack.gd")
const Strings = preload("res://src/ui/strings.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

const TOGGLE_KEY := KEY_H
const WIDTH := 452.0
## Outside the popover's own margins (13 and 10): 16 at the sides and the foot. None at the top, where the
## cross's row is taller than its words.
const PAD := Vector2i(3, 6)
const ROW_H := 34.0
const GLYPH_W := 12.0
const NAME_W := 128.0
const POINTS_W := 44.0
const GAP := 10
const CLOSE_SIDE := 30.0
## The unfolded rows never get less than this, however short the screen: the card moves up instead.
const REST_LEAST := 120.0
## From the portrait card's bottom left corner.
const PINNED := Vector2(16.0, 2.0)
## How often one frame may place the card; a layout settles in two or three. The next waits a frame.
const PASSES := 4

var close_button: Button
var fold_button: Button
var all_button: Button
## The doors of the rows shown, from the top.
var doors: Array[Button] = []

var _state
var _open: Callable
var _anchor: Control
var _figure: Button
var _stack
var _body: VBoxContainer
var _unfolded := false
var _shown := ""
var _top_doors := 0
## The unfolded rows' scroll area, null while folded: a long term books more causes than a screen holds.
var _rest: ScrollContainer
## What held the keyboard when the card opened.
var _back: Control
var _by_mouse := false
var _pass_frame := -1
var _passes := 0


func _ready() -> void:
	theme_type_variation = UiTheme.POPOVER_PANEL
	hide()
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_%s" % side, PAD.x)
	margin.add_theme_constant_override("margin_bottom", PAD.y)
	add_child(margin)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 6)
	margin.add_child(_body)
	minimum_size_changed.connect(_place, CONNECT_DEFERRED)


## `open` opens a window by its id; `anchor` is the card it is pinned under, `figure` the
## button that opens it.
func setup(state, open: Callable, anchor: Control, figure: Button) -> void:
	close(false)
	_state = state
	_open = open
	_anchor = anchor
	_figure = figure
	if _stack == null:
		_stack = get_parent()
		_stack.top_changed.connect(_on_top_changed)
	# A resized window moves the pane's foot, and with it the room the list has.
	var pane := _pane()
	if pane != null and not pane.resized.is_connected(_place):
		pane.resized.connect(_place, CONNECT_DEFERRED)


func toggle() -> void:
	if visible:
		close()
	else:
		show_card()


func show_card() -> void:
	if _state == null or _stack.top() >= ScreenStack.SCENE:
		return
	_unfolded = false
	# A clicked figure still holds the keyboard here; handed back to it, the next Space would reopen
	# the card instead of running the clock (QA #54's shape).
	_back = null if _by_mouse else get_viewport().gui_get_focus_owner()
	_build()
	show()
	_place()


## `restore` false leaves the keyboard to whatever is taking the screen. Closed by the mouse,
## nothing keeps it: Space stays the clock's.
func close(restore := true) -> void:
	if not visible:
		return
	var held := get_viewport().gui_get_focus_owner()
	var inside := held != null and is_ancestor_of(held)
	hide()
	_figure.focus_next = NodePath()
	if not restore or not (held == null or inside):
		return
	if not _by_mouse and _back != null and is_instance_valid(_back) and _back.is_visible_in_tree():
		_back.grab_focus()
	elif inside:
		held.release_focus()


## Daily, from the portrait card: rebuilt only when what it shows has changed.
func refresh() -> void:
	if visible and var_to_str(ApprovalReading.read(_state)) != _shown:
		_rebuild()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_by_mouse = true
	elif event is InputEventKey:
		_by_mouse = false


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != TOGGLE_KEY or key.is_command_or_control_pressed() or key.alt_pressed:
		return
	if _stack == null or not (visible or _stack.accepts_hotkeys()):
		return
	_by_mouse = false
	toggle()
	if visible:
		close_button.grab_focus()
	get_viewport().set_input_as_handled()


func _on_top_changed(_from: int, to: int) -> void:
	if to >= ScreenStack.SCENE:
		close(false)


func _go(window: String) -> void:
	close(false)
	if _open.is_valid():
		_open.call(window)


## The keyboard and the list's place both survive: a month can turn under a player reading it.
func _rebuild() -> void:
	var held := _chain().find(get_viewport().gui_get_focus_owner())
	var read_to := _rest.scroll_vertical if _rest != null else 0
	_build()
	if _rest != null and read_to > 0:
		_scroll_back(_rest.get_v_scroll_bar(), read_to)
	if held >= 0 and not _by_mouse:
		var chain := _chain()
		chain[mini(held, chain.size() - 1)].grab_focus()


## Once, as soon as the new bar is long enough to hold the place.
func _scroll_back(bar: VScrollBar, to: int) -> void:
	var done := [false]
	bar.changed.connect(func() -> void:
		if not done[0] and bar.max_value - bar.page >= to:
			done[0] = true
			bar.value = to)


## Tab's order: the figure, the cross, the doors from the top, the fold and "All causes",
## then the doors the fold opened.
func _chain() -> Array:
	var out: Array = [_figure, close_button] + doors.slice(0, _top_doors)
	for button in [fold_button, all_button]:
		if button != null:
			out.append(button)
	return out + doors.slice(_top_doors)


func _place() -> void:
	if not visible or _anchor == null:
		return
	# Its own resize brings it back in the same frame: bounded, so a size that never settles cannot hang the frame.
	if _pass_frame != Engine.get_process_frames():
		_pass_frame = Engine.get_process_frames()
		_passes = 0
	_passes += 1
	if _passes > PASSES:
		if not get_tree().process_frame.is_connected(_place):
			get_tree().process_frame.connect(_place, CONNECT_ONE_SHOT)
		return
	var from := _anchor.get_global_rect()
	var view := get_viewport_rect().size.y
	if _rest != null:
		# The room left under the pin for the unfolded rows, at most what they take.
		var others := get_combined_minimum_size().y - _rest.get_combined_minimum_size().y
		var wanted: float = (_rest.get_child(0) as Control).get_combined_minimum_size().y + RingScroll.ROOM * 2.0
		var room := _pane_foot() - (from.end.y + PINNED.y) - others
		_rest.custom_minimum_size.y = floorf(minf(maxf(room, REST_LEAST * UiTheme.text_scale()), wanted))
	reset_size()
	global_position = Vector2(from.position.x + PINNED.x,
		maxf(minf(from.end.y + PINNED.y, view - size.y - UiTheme.GAP_PANE), 0.0))


## The foot of the pane the anchor stands in (the sidebar): under it is the time bar, whose clock an
## unfolded list must not cover. The screen's own margin with no pane around.
func _pane_foot() -> float:
	var pane := _pane()
	return pane.get_global_rect().end.y if pane != null else get_viewport_rect().size.y - UiTheme.GAP_PANE


func _pane() -> Control:
	var at: Node = _anchor
	while at is Control:
		if (at as Control).theme_type_variation == UiTheme.PANE:
			return at
		at = at.get_parent()
	return null


# -- Building -----------------------------------------------------------------

func _build() -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	doors.clear()
	fold_button = null
	all_button = null
	_rest = null
	_top_doors = 0
	custom_minimum_size.x = WIDTH * UiTheme.text_scale()
	var read: Dictionary = ApprovalReading.read(_state)
	_shown = var_to_str(read)
	_head(read)
	if not read["compared"]:
		_wrapped(_body, tr("No comparison yet: the causes appear after the next month ends."), UiTheme.CAPTION)
	else:
		_causes(read)
	# One group, one class: the longest door's, in the language shown.
	var group: Array = doors + ([all_button] if all_button != null else [])
	if not group.is_empty():
		PanelKit.same_class(group, PanelKit.BTN_H_ROW)
	var chain := _chain()
	for i in range(chain.size() - 1):
		chain[i].focus_next = chain[i].get_path_to(chain[i + 1])
		chain[i + 1].focus_previous = chain[i + 1].get_path_to(chain[i])


## The figure, its margin, the track and its legend: all the card has with no causes yet.
func _head(read: Dictionary) -> void:
	var top := _line(_body, 0)
	var title := _label(top, tr("APPROVAL"), UiTheme.MICRO)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_button = PanelKit.icon_button("close", tr("Close"), 18)  # i18n: ok a glyph's name
	close_button.theme_type_variation = ControlStyle.ROW_ICON
	close_button.custom_minimum_size = Vector2(CLOSE_SIDE, CLOSE_SIDE) * UiTheme.text_scale()
	close_button.pressed.connect(close)
	top.add_child(close_button)
	var figure := _line(_body, GAP)
	_label(figure, Strings.t("%s%%") % Num.f(read["poll"], 0), UiTheme.FIGURE)
	_wrapped(figure, tr("a poll, %d points either way") % roundi(PollNoise.NOISE_MAX_PCT), UiTheme.CAPTION)
	var move := ApprovalMove.line(ApprovalMove.split(_state))
	if not move.is_empty():
		TipOn.put(_wrapped(_body, move, UiTheme.CAPTION),
			tr("Each poll can be off by %d points; the causes are exact.") % roundi(PollNoise.NOISE_MAX_PCT))
	var track := ApprovalDraw.Track.new()
	_body.add_child(track)
	track.setup(read["poll"], read["target"], PollNoise.NOISE_MAX_PCT)
	var legend := HFlowContainer.new()
	legend.add_theme_constant_override("h_separation", 6)
	_body.add_child(legend)
	_key(legend, true, tr("the poll and its margin"))
	if read["compared"]:
		_key(legend, false, tr("where the causes pull"))


func _key(parent: Control, band: bool, text: String) -> void:
	var pair := _line(parent, 6)
	var swatch := ApprovalDraw.Swatch.new()
	pair.add_child(swatch)
	swatch.setup(band)
	_label(pair, text, UiTheme.CAPTION)


func _causes(read: Dictionary) -> void:
	var s := UiTheme.text_scale()
	_wrapped(_body, read["headline"], ControlStyle.STRONG)
	var heads := _line(_body, GAP)
	var left := _wrapped(heads, tr("What pulls it now"), UiTheme.MICRO)
	left.uppercase = true
	var right := _wrapped(heads, tr("points · 12 months"), UiTheme.MICRO)
	right.uppercase = true
	right.size_flags_horizontal = Control.SIZE_FILL
	right.custom_minimum_size.x = (WIDTH - 32.0 - GLYPH_W - NAME_W - GAP * 2.0) * s
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 4)
	_body.add_child(rows)
	var domain := ApprovalDraw.Trace.domain_of(read["top"])
	for row in read["top"]:
		_row(rows, row, read["months"], domain, false)
	_top_doors = doors.size()
	var rest: Array = read["rest"]
	if not rest.is_empty():
		_fold(rows, rest.size(), read["fold"])
		if _unfolded:
			_divider(rows)
			var below := _scrolled(rows)
			for row in rest:
				_row(below, row, read["months"], domain, true)


## A column inside its own scroll area, sized by _place() to the room under the pin. The bar stands
## in the card's right padding, so the rows under the fold end where the rows above it do.
func _scrolled(parent: Control) -> VBoxContainer:
	var gutter := MarginContainer.new()
	parent.add_child(gutter)
	_rest = RingScroll.new()
	_rest.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# The bar's width is always held: a width that follows it re-wraps the text above, which moves the room
	# _place gives the list, which shows or hides the bar again, until the engine crashes.
	_rest.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_rest.add_theme_constant_override("scrollbar_h_separation", RingScroll.ROOM)
	gutter.add_child(_rest)
	gutter.add_theme_constant_override("margin_right",
		-ceili(_rest.get_v_scroll_bar().get_combined_minimum_size().x) - RingScroll.ROOM)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.minimum_size_changed.connect(_place, CONNECT_DEFERRED)
	_rest.add_child(column)
	return column


func _row(parent: Control, row: Dictionary, months: Array, domain: Vector2, dim: bool) -> void:
	var s := UiTheme.text_scale()
	if parent.get_child_count() > 0:
		_divider(parent)
	var line := _line(parent, GAP)
	line.custom_minimum_size.y = ROW_H * s
	var value: float = row["value"]
	var flat := ApprovalReading.points_text(value) == ApprovalReading.points_text(0.0)
	var tone := ControlStyle.POINTS_FLAT if flat else (ControlStyle.POINTS_GOOD if value > 0.0 else ControlStyle.POINTS_BAD)
	var glyph := _label(line, "·" if flat else ("▲" if value > 0.0 else "▼"), tone)  # i18n: ok marks
	glyph.custom_minimum_size.x = GLYPH_W * s
	var cause := _wrapped(line, row["name"], UiTheme.CAPTION if dim else ControlStyle.STRONG)  # i18n: row-ok already shown text
	cause.size_flags_horizontal = Control.SIZE_FILL
	cause.custom_minimum_size.x = NAME_W * s
	_points(line, value, tone)
	var trace := ApprovalDraw.Trace.new()
	line.add_child(trace)
	trace.setup(row["trace"], months, domain)
	if String(row["door"]).is_empty():
		var note := _wrapped(line, row["text"], UiTheme.CAPTION)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	else:
		doors.append(_door(line, row["text"], row["tip"], row["door"]))


func _fold(parent: Control, count: int, points: float) -> void:
	var s := UiTheme.text_scale()
	_divider(parent)
	var line := _line(parent, GAP)
	fold_button = Button.new()
	fold_button.text = "%s  %s" % ["▾" if _unfolded else "▸", tr_n("%d smaller", "%d smaller", count) % count]  # i18n: ok marks
	fold_button.theme_type_variation = ControlStyle.FLUSH
	fold_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	fold_button.custom_minimum_size = Vector2(GLYPH_W + GAP + NAME_W, ROW_H) * s
	fold_button.tooltip_text = tr("Click: hide them") if _unfolded else tr("Click: show them")
	fold_button.pressed.connect(func() -> void:
		_unfolded = not _unfolded
		_rebuild())
	line.add_child(PanelKit.sized(fold_button))
	_points(line, points, ControlStyle.POINTS_FLAT)
	var spare := Control.new()
	spare.custom_minimum_size.x = ApprovalDraw.Trace.SIZE.x * s
	spare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(spare)
	all_button = _door(line, tr("All causes ›"), tr("Opens Opinion › Society: every cause, month by month"), "society")


func _door(parent: Control, text: String, tip: String, window: String) -> Button:
	var door := PanelKit.button(text, PanelKit.Size.S, PanelKit.BTN_H_ROW)
	door.tooltip_text = tip  # i18n: row-ok the caller passes shown text
	door.theme_type_variation = ControlStyle.DOOR
	door.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	door.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END  # at the row's right end
	door.size_flags_vertical = Control.SIZE_FILL  # the row's height is the target's
	door.pressed.connect(_go.bind(window))
	parent.add_child(door)
	return door


func _points(parent: Control, value: float, tone: String) -> void:
	var label := _label(parent, ApprovalReading.points_text(value), tone)
	label.custom_minimum_size.x = POINTS_W * UiTheme.text_scale()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _divider(parent: Control) -> void:
	var rule := ColorRect.new()
	rule.color = UiTheme.LINE
	rule.custom_minimum_size.y = 1.0
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)


func _line(parent: Control, gap: int) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", gap)
	parent.add_child(line)
	return line


func _label(parent: Control, text: String, variation: String) -> Label:
	var label := Label.new()
	label.text = text  # i18n: row-ok the caller passes shown text
	label.theme_type_variation = variation
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label


## A label that wraps in the room left to it, rather than widening the card.
func _wrapped(parent: Control, text: String, variation: String) -> Label:
	var label := _label(parent, text, variation)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label
