extends "res://src/ui/finance_lever.gd"

## A row of the Finances list: the row IS the bar (the author's pick, 2026-12-15). It fills from the row's left edge, its
## length the row's money a year on the one scale the whole list shares (`scale`, finance_look.gd px_per_bn), under the
## words the row carries. A draft adds a brighter piece after it or leaves the part it cuts dashed, ending where the row's
## own amount says: what a tax brings at a new rate, never the rate at today's yield. The picked row wears a light outline
## and a white grip at that end. A press picks the row; once picked, a drag moves its rate in small steps of the pointer's
## travel, as the sheet's slider does (fine_slider.gd), and the grip follows the money. An HSlider still, so the arrows
## are the engine's.

const ControlStyle = preload("res://src/ui/control_style.gd")
const FinanceLook = preload("res://src/ui/finance_look.gd")

const GRIP := Vector2(6.0, 6.0)  # its width, and what the row keeps over and under it
const GROUND := Color(1, 1, 1, 0.022)
const GROUND_OVER := Color(1, 1, 1, 0.05)
const OUTLINE := Color(1, 1, 1, 0.55)
const LEAST := 3.0
const FADE := 48.0
## The piece a raise adds, and under the row's words, where the brighter one would leave them under 4.5 to 1.
const ADDED := 0.8
const ADDED_UNDER := 0.55

## {"k": px for a billion a year}: one dictionary for the list, written when the list is laid out.
var scale_shared := {"k": 1.0}
## The row's money a year: today's, and with the draft, as its figures write it (finance_list.gd paint()).
var today_bn := 0.0
var amount_bn := 0.0
var picked := false:
	set(value):
		picked = value
		mouse_default_cursor_shape = Control.CURSOR_HSIZE if picked and can_drag() else Control.CURSOR_POINTING_HAND
		queue_redraw()
## A row no rate sets: dimmer, with no edge and no grip.
var still := false
## Where the row's name starts; its words (the name, who pays): a fill that stops under one loses its edge, so no line
## runs through a word.
var name_start := 0.0
var words: Array = []
## What the row's figures take at its right: a fill that would run under them stops there, its end cut.
var figures := 0.0
## What the row's change column says on hover, "" with no change: from `change_from` px off the right edge to `change_to`.
var change_tip := ""
var change_from := 0.0
var change_to := 0.0
## What a drag does, beside the grip of the picked row, until the first change of any rate (finance_list.gd); "" says nothing.
var hint := ""
var _over := false
var _pressed := false


func _init() -> void:
	super()
	size_flags_vertical = Control.SIZE_FILL
	mouse_entered.connect(func() -> void: _over = true; queue_redraw())
	mouse_exited.connect(func() -> void: _over = false; queue_redraw())


func setup(per_unit: float, scale_bn: float, live: float, color: Color) -> void:
	super(per_unit, scale_bn, live, color)
	picked = picked  # the cursor, after the base set its own


func lock() -> void:
	super()
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _get_tooltip(at: Vector2) -> String:
	return change_tip if change_tip != "" and at.x >= size.x - change_from and at.x < size.x - change_to else super(at)


func x_bn(bn: float) -> float:
	return clampf(bn * float(scale_shared["k"]), 0.0, size.x - figures)


func ring_x() -> float:
	return x_bn(today_bn)


## Where the row ends: its amount.
func end_x() -> float:
	return x_bn(amount_bn)


## The row holds more than it can draw: its figures say the rest.
func is_cut() -> bool:
	return amount_bn * float(scale_shared["k"]) > size.x - figures + 0.5


## How dense the piece a raise adds is drawn: the words it runs under stay readable.
func added_alpha() -> float:
	for word: Control in words:
		var span := _span(word)
		if span.y > span.x and ring_x() < span.y and end_x() > span.x:
			return ADDED_UNDER
	return ADDED


## The first press picks the row and moves nothing; a picked row's press is the slider's own.
func _gui_input(event: InputEvent) -> void:
	if picked and can_drag():
		super(event)
		return
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if _pressed and not button.pressed and Rect2(Vector2.ZERO, size).has_point(button.position):
			clicked.emit()
		_pressed = button.pressed
	elif event.is_action_pressed("ui_accept"):
		accept_event()
		clicked.emit()


func _draw() -> void:
	_piece(0.0, size.x, GROUND_OVER if picked or _over else GROUND, GROUND_OVER if picked or _over else GROUND, true)
	var live := ring_x()
	var at := end_x()
	var fill := maxf(minf(live, at), LEAST)
	var base := maxf(live, LEAST)
	if fill < name_start:
		# Under the glyph's own width it fades out: an end there would read as an empty box (Design, 2026-12-16).
		_piece(0.0, fill, Color(_color, 0.2 if still else 0.5), Color(_color, 0.06), true)
	elif _under_a_word(fill):
		_faded(0.0, fill, 0.15 if still else 0.34)
	elif still:
		_piece(0.0, fill, Color(_color, 0.15), Color(_color, 0.15), true)
	else:
		_piece(0.0, fill, Color(_color, 0.16), Color(_color, 0.46), true)
		draw_rect(Rect2(fill - 2.0, FinanceLook.RADIUS, 2.0, size.y - 2.0 * FinanceLook.RADIUS), _color)
	if at > live + 0.5:
		var dense := Color(_color, added_alpha())
		if _under_a_word(at):
			_faded(base, at, dense.a)
		else:
			_piece(base, at, dense, dense, false)
		if is_cut():
			_cut(at)
	elif at < live - 0.5:
		_dashed(Rect2(fill, 0.5, live - fill, size.y - 1.0), Color(_color, 0.7))
	if picked or has_focus():
		var ring := StyleBoxFlat.new()
		ring.draw_center = false
		ring.set_corner_radius_all(int(FinanceLook.RADIUS))
		ring.set_border_width_all(2)
		ring.border_color = UiTheme.accent() if has_focus() else OUTLINE
		draw_style_box(ring, Rect2(Vector2.ZERO, size))
	if picked and can_drag():
		var grip := Rect2(clampf(at - GRIP.x * 0.5 - 1.0, 0.0, size.x - GRIP.x), GRIP.y, GRIP.x, size.y - 2.0 * GRIP.y)
		if _under_a_word(grip.get_center().x):
			# Over a letter the grip opens around the line of text, so it never strikes a word out.
			var like: Control = words[0]
			var stub := maxf((size.y - like.get_theme_font("font").get_height(like.get_theme_font_size("font_size"))) * 0.5 - 2.0, 4.0)
			_rounded(Rect2(grip.position.x, 2.0, grip.size.x, stub), UiTheme.TEXT, 2)
			_rounded(Rect2(grip.position.x, size.y - 2.0 - stub, grip.size.x, stub), UiTheme.TEXT, 2)
		else:
			_rounded(grip.grow(4.0), Color(0, 0, 0, 0.35), 5)
			_rounded(grip, UiTheme.TEXT, 3)
		_say(grip.end.x)


## The hint, after the grip and the row's words; left out where it would reach the figures.
func _say(from: float) -> void:
	if hint == "":
		return
	for word in words:
		from = maxf(from, _span(word).y)
	from += 2.0 * FinanceLook.PAD
	# The face and size of the row's last word: a slider asking the theme for the caption's gets the engine's own face.
	var like: Control = words[-1]
	var font := like.get_theme_font("font")
	var tall := like.get_theme_font_size("font_size")
	if from + font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x <= size.x - figures:
		var base := (size.y + font.get_ascent(tall) - font.get_descent(tall)) * 0.5
		draw_string(font, Vector2(from, base), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, get_theme_color("font_color", UiTheme.CAPTION))


## Where a word's text starts and ends in the row.
func _span(word: Control) -> Vector2:
	var from := word.global_position.x - global_position.x
	var wide := word.get_theme_font("font").get_string_size(String(word.get("text")), HORIZONTAL_ALIGNMENT_LEFT, -1, word.get_theme_font_size("font_size")).x
	return Vector2(from, from + minf(wide, word.size.x))


func _under_a_word(x: float) -> bool:
	for word: Control in words:
		var span := _span(word)
		if x > span.x - 3.0 and x < span.y + 3.0:
			return true
	return false


## A piece that ends under a word: no end may cross it, so the last stretch fades out.
func _faded(from: float, to: float, dense: float) -> void:
	var turn := to - minf(FADE, (to - from) * 0.5)
	_piece(from, turn, Color(_color, dense), Color(_color, dense), from <= 0.0, false)
	draw_polygon(PackedVector2Array([Vector2(turn, 0.0), Vector2(to, 0.0), Vector2(to, size.y), Vector2(turn, size.y)]),
		PackedColorArray([Color(_color, dense), Color(_color, 0.0), Color(_color, 0.0), Color(_color, dense)]))


## Two slanted gaps through a fill's end: the bar goes on past what is drawn.
func _cut(at: float) -> void:
	for back in [7.0, 14.0]:
		draw_line(Vector2(at - back - 3.0, size.y), Vector2(at - back + 3.0, 0.0), UiTheme.SHEET, 3.0, true)


func _rounded(rect: Rect2, color: Color, radius: int) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	draw_style_box(box, rect)


## A piece of the row from `from` to `to`, one colour running into the other; rounded at its right unless it goes on
## (`ends`), at its left too when it starts the row.
func _piece(from: float, to: float, left: Color, right: Color, starts: bool, ends := true) -> void:
	if to - from < 1.0:
		return
	if to - from < 4.0:  # too thin to round
		draw_rect(Rect2(from, 0.0, to - from, size.y), left)
		return
	var r := minf(FinanceLook.RADIUS, (to - from) * 0.5 - 0.5)
	var points := PackedVector2Array()
	var corners := [[Vector2(to - r, r), -PI * 0.5], [Vector2(to - r, size.y - r), 0.0]] if ends else []
	if not ends:
		points.append_array([Vector2(to, 0.0), Vector2(to, size.y)])
	if starts:
		corners.append_array([[Vector2(from + r, size.y - r), PI * 0.5], [Vector2(from + r, r), PI]])
	for corner in corners:
		for i in 5:
			points.append(corner[0] + Vector2.from_angle(float(corner[1]) + PI * 0.125 * i) * r)
	if not starts:
		points.append_array([Vector2(from, size.y), Vector2(from, 0.0)])
	var colors := PackedColorArray()
	for point in points:
		colors.append(left.lerp(right, (point.x - from) / (to - from)))
	draw_polygon(points, colors)


func _dashed(rect: Rect2, color: Color) -> void:
	if rect.size.x < 1.0:
		return
	var far := rect.end.x - 0.5
	draw_dashed_line(rect.position, Vector2(far, rect.position.y), color, -1.0, 3.0)  # a hairline: a width of 1 vanishes at the small interface size
	draw_dashed_line(Vector2(far, rect.position.y), Vector2(far, rect.end.y), color, -1.0, 3.0)
	draw_dashed_line(Vector2(far, rect.end.y), Vector2(rect.position.x, rect.end.y), color, -1.0, 3.0)
