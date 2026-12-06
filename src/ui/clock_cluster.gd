extends HBoxContainer

## Date, pause and speed -- the left end of the horizon (ribbon.gd) since V5.3's bar
## rebuild: the title bar had it on the right, far from the days it counts. One
## segmented control (pause | 1 | 2 | 3, glyphs rather than the ASCII `|> >> >>>` the
## gate called "outdated"), then the date with, under it, the line that says why
## the clock holds.
##
## Proposes, never commands: pause and speed go back to main.gd as signals, the
## same shape Budget.commit() uses. main.gd is the one holding the Clock.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const Motion = preload("res://src/ui/motion.gd")
const DateText = preload("res://src/ui/date_text.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Icon = preload("res://src/ui/icon.gd")
const HoldReason = preload("res://src/ui/hold_reason.gd")

signal pause_pressed
signal speed_selected(speed: int)
## The cause line, when it is a link, was pressed (hold_reason.gd's `follow`).
signal cause_pressed(link: Dictionary)

## The English names, for tests and callers that want the table; the interface prints
## months through DateText, which translates them.
const MONTH_NAMES := DateText.SHORT

const ICON_PX := 20
## The year whose dates _fit_width measures: every month meets every weekday in a year, and the
## figures are tabular, so a day's or a year's digits never change the width.
const DATE_YEAR := 2026
## Own-drawn glyphs (assets/icons/ui), one file per speed so the speed reads as a
## pip count without a number: Material has no three-step play.
const GLYPHS := {
	"pause": "res://assets/icons/ui/pause.svg", 1: "res://assets/icons/ui/play1.svg",
	2: "res://assets/icons/ui/play2.svg", 3: "res://assets/icons/ui/play3.svg",
	"busy": "res://assets/icons/ui/hourglass.svg",
}

var _date_label: Label
## Who stopped the clock and what starts it, under the date (hold_reason.gd; the author's pick A,
## 2026-12-06): the head line, then the way out -- plain, or a link when it opens something. Gone
## when the clock runs. Every hold says so, whether or not the inbox moved.
var _head: Label
var _cause: Label
var _link: LinkButton
var _who := ""
var _line_link := {}
var _full := ""  # the cause whole, before any trim
## What a plain refresh reads for who holds the clock (hold_reason.gd's `wire`).
var source: Callable
var _fmt := ""  # the cause's sentence with %s for a name the column may trim, and that name
var _name := ""
var _column: Control
var _pause_button: Button
var _speed_buttons := {}
## Glyph key -> {dim, lit} textures: the lit one is drawn while the button is down.
var _textures := {}
## The clock last drawn, and whether it was held -- see _process().
var _clock: Node = null
var _shown_held := false


func _ready() -> void:
	add_theme_constant_override("separation", 16)
	alignment = BoxContainer.ALIGNMENT_BEGIN

	var segments := HBoxContainer.new()
	segments.add_theme_constant_override("separation", 2)
	segments.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(segments)
	_pause_button = _button(segments, tr("Pause (Space)"), "pause")
	_pause_button.pressed.connect(func(): pause_pressed.emit())
	for s in [1, 2, 3]:
		var button := _button(segments, tr("Speed %d (%d)") % [s, s], s)
		button.pressed.connect(func(): speed_selected.emit(s))
		_speed_buttons[s] = button

	_textures["busy"] = {"lit": Icon.load_icon(GLYPHS["busy"], UiTheme.TEXT, ICON_PX)}
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", -2)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# The column takes the slot's width left of the speeds, and the hold line ellipsises inside it:
	# a fixed floor under the date widened the horizon's clock slot whenever the clock held
	# (#439 pass 2 T4: 182 + 16 + 290 = 488 of 480).
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(text)
	_date_label = Label.new()
	_date_label.theme_type_variation = UiTheme.FIGURE
	_date_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_column = text
	text.resized.connect(_fit_cause)
	text.add_child(_date_label)
	_head = _line(text, UiTheme.WARN_TEXT)
	_cause = _line(text, UiTheme.CAPTION_CHROME)
	_link = LinkButton.new()
	_link.theme_type_variation = UiTheme.CLOCK_LINK
	_link.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_link.focus_mode = Control.FOCUS_NONE  # the chrome's rule: a focused link would take Space
	_link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_link.pressed.connect(func() -> void: cause_pressed.emit(_line_link))
	_link.hide()
	text.add_child(_link)
	_fit_width()


## A line under the date: trimmed with an ellipsis inside the column, never wider (the full
## sentence is its tooltip).
func _line(parent: Control, variation: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = variation
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.hide()
	parent.add_child(label)
	return label


func _notification(what: int) -> void:
	# Deferred: the cluster hears of a new theme before its date label's cache has the new size.
	if what == NOTIFICATION_THEME_CHANGED and _date_label != null:
		_fit_width.call_deferred()


## As wide as the speeds and the widest date this clock can print, measured in the face and size
## shown, so the horizon beside it never moves with the month (#439 pass 2 T4: a typed 480 slot
## widened on a long month at text 115).
func _fit_width() -> void:
	var font := _date_label.get_theme_font("font")
	var px := _date_label.get_theme_font_size("font_size")
	if font == null:
		return
	var widest := 0.0
	for month in range(1, 13):
		for day in range(1, DateText.days_in(month, DATE_YEAR) + 1):
			widest = maxf(widest, font.get_string_size(DateText.weekday_long(day, month, DATE_YEAR), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	var speeds := (get_child(0) as Control).get_combined_minimum_size().x
	custom_minimum_size.x = ceilf(speeds + get_theme_constant("separation") + widest)


## No focus, as on every piece of chrome: a clicked button that kept the focus
## would take Space, the pause key, for itself (V5.1-0c's forfeited Agenda).
func _button(parent: Control, tip: String, glyph) -> Button:
	var button := Button.new()
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	PanelKit.toggle(button)  # G3 S1: the running control is the accent fill (spec section 1)
	button.custom_minimum_size = Vector2(38, 32)
	_textures[glyph] = {"dim": Icon.load_icon(GLYPHS[glyph], UiTheme.TEXT_DIM, ICON_PX),
		"lit": Icon.load_icon(GLYPHS[glyph], UiTheme.TEXT, ICON_PX)}
	button.icon = _textures[glyph]["dim"]
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.expand_icon = false
	parent.add_child(button)
	return button


## V5.1-0a. A month closing across frames holds the clock (month_runner.gd),
## and nothing refreshes this while it does -- the held day_advanced is the
## refresh -- so the cluster watches for the hold itself.
func _process(_delta: float) -> void:
	if _clock != null and bool(_clock.held) != _shown_held:
		refresh(_clock)


## The first line, and the way out: "" while the clock runs.
func head_text() -> String:
	return _head.text


func cause_text() -> String:
	return _link.text if _link.visible else _cause.text


func cause_is_link() -> bool:
	return _link.visible


## The way out, when the game is what holds the clock ("" for the player's pause and the screens
## the player opened, which have nothing to answer).
func hold_reason() -> String:
	return _full if _who == "game" else ""


## `reason`: who holds the clock and why (hold_reason.gd's `line`); re-read from the source when not given.
## A running clock has none; a paused one nobody gave a reason for is the player's.
func refresh(clock: Node, reason = null) -> void:
	if clock == null:
		return
	if reason == null and source.is_valid():
		reason = source.call()
	if reason != null:
		_set_lines(reason)
	if not clock.paused:
		_set_lines({})
	elif _who.is_empty():
		_set_lines(HoldReason.said_by_you())
	_clock = clock
	_shown_held = bool(clock.held)
	# The month closing: the date dims as a paused one does and keeps last
	# month's text -- the 1st arrives with its day_advanced, when the hold lets
	# go and this is refreshed again -- and the pause button reads as busy.
	if _shown_held:
		_date_label.modulate.a = Motion.PAUSED_ALPHA
		_pause_button.button_pressed = true
		_pause_button.icon = _lit("busy")
		return
	var date := DateText.weekday_long(clock.day, clock.month, clock.year)
	# V4.9a. The clock shows its speed rather than stating it: one beat per
	# day, so the beats' own rhythm is the speed, and a paused date is dimmed --
	# still the date, visibly not moving. The dim is state, not motion, so it
	# holds with motion off too.
	# Alpha only: the beat tweens the colour channels, so a second refresh the
	# same day (a month boundary, any command) leaves it running.
	_date_label.modulate.a = Motion.PAUSED_ALPHA if clock.paused else 1.0
	if date != _date_label.text:
		var first := _date_label.text.is_empty()
		_date_label.text = date
		if not first and not clock.paused:
			Motion.pulse(_date_label)
	_pause_button.button_pressed = clock.paused
	_set_glyph(_pause_button, "pause", clock.paused)
	for s in _speed_buttons.keys():
		var on: bool = (not clock.paused) and clock.speed == s
		_speed_buttons[s].button_pressed = on
		_set_glyph(_speed_buttons[s], s, on)


## The dim glyph at rest, the lit one while the button is the clock's state.
func _set_glyph(button: Button, glyph, lit: bool) -> void:
	button.icon = _lit(glyph) if lit else _textures[glyph]["dim"]


## G3 S1: the lit glyph sits on the accent fill (PICKED), so it takes the fill's own label colour --
## white, or the dark one where white fails (German yellow) -- read when drawn, after the nation's
## accent is applied, and kept per colour.
func _lit(glyph) -> ImageTexture:
	var tone := UiTheme.on_accent_fill()
	var key := "lit_" + tone.to_html()
	if not _textures[glyph].has(key):
		_textures[glyph][key] = Icon.load_icon(GLYPHS[glyph], tone, ICON_PX)
	return _textures[glyph][key]


func _set_lines(said: Dictionary) -> void:
	_who = String(said.get("who", ""))
	var head := String(said.get("head", ""))
	var cause := String(said.get("cause", ""))
	_line_link = said.get("link", {})
	_full = cause
	_fmt = String(said.get("fmt", ""))
	_name = String(said.get("subject", ""))
	_head.text = head
	_head.theme_type_variation = UiTheme.WARN_TEXT if _who == "game" else UiTheme.CAPTION_CHROME
	_head.visible = not head.is_empty()
	var linked: bool = not _line_link.is_empty()
	_link.text = cause if linked else ""
	_link.visible = linked and not cause.is_empty()
	_cause.text = cause if not linked else ""
	_cause.visible = not linked and not cause.is_empty()
	for node in [_head, _cause, _link]:
		node.tooltip_text = node.text if node.visible else ""
	_fit_cause()


## A long name inside the cause is cut, with an ellipsis, so that the way out after it ("then Space")
## always shows; the tooltip keeps the whole sentence. Skipped until the column has a width.
func _fit_cause() -> void:
	if _fmt.is_empty() or not _link.visible or _column == null or _column.size.x < 10.0:
		return
	var font := _link.get_theme_font("font")
	var px := _link.get_theme_font_size("font_size")
	var shown := _fmt % _name
	var n := _name.length()
	while n > 1 and font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > _column.size.x:
		n -= 1
		shown = _fmt % (_name.left(n).strip_edges() + "…")
	_link.text = shown
