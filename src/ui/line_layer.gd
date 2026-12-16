extends Control

## V5.4d card I2: the line being drawn, on the map -- its own node, as placement_reticle.gd
## is, because a map redraw costs about 73 ms. It draws what LineDraft holds and turns the
## pointer into intents; line_mode.gd decides what they mean.
##
## THE DRAFT IS WARN WITH A DARK CASING, never the nation's accent (spec section 3): form
## carries the meaning, an open stretch solid, a tunnel dashed.
##
## IT TAKES THE LEFT BUTTON AND NOTHING ELSE. mouse_filter PASS: the wheel and the pointer's
## motion still reach the map (zoom, its readout), but the press is accepted here, so the
## map never opens a nation under a click that placed a point; a drag of empty ground pans
## through the map's own pan_by().

const UiTheme = preload("res://src/ui/ui_theme.gd")
const MapCities = preload("res://src/ui/map_cities.gd")

signal hovered(at: Vector2)
signal left
signal clicked(at: Vector2)
signal point_clicked(index: int)
signal dragged(index: int, at: Vector2)
signal dropped(index: int, at: Vector2)

const CASING := Color(0.04, 0.05, 0.06, 0.85)
const WIDTH := 3.0
const CASING_WIDTH := 6.0
const DASH := 6.0
const MARK_R := 8.0
const RING_R := 6.0
const RING_CASING := 3.5
## To the outside of a ring's casing: the whole ring answers a click.
const RING_REACH := RING_R + RING_CASING * 0.5
const GRAB_R := 11.0
## Between the tag and the sheet.
const TAG_GAP := 8.0
## map_view.gd's own click-or-pan threshold.
const DRAG_PX := 4.0

var draft  # LineDraft
## [Vector2 lonlat] of the cities a click would snap to, ringed.
var rings: Array = []
## The mode's sheet, at the right: the tag stays left of it.
var sheet: Control

var _map
var _tag: PanelContainer
var _tag_lines: VBoxContainer
var _view_key: Array = []
var _pressed := false
var _press_at := Vector2.ZERO
var _last := Vector2.ZERO
var _moved := false
var _grabbed := -1


func setup(map_view, line_draft) -> void:
	_map = map_view
	draft = line_draft


func _ready() -> void:
	name = "LineLayer"  # i18n: ok a node name, found by tests
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tag = PanelContainer.new()
	_tag.theme_type_variation = UiTheme.PLATE
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag.visible = false
	add_child(_tag)
	_tag_lines = VBoxContainer.new()
	_tag_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag.add_child(_tag_lines)
	mouse_exited.connect(func() -> void: left.emit())


## The pointer's tag: its lines, beside `at`; no line hides it.
func show_tag(at: Vector2, lines: Array) -> void:
	_tag.visible = not lines.is_empty()
	for child in _tag_lines.get_children():
		_tag_lines.remove_child(child)
		child.queue_free()
	for text in lines:
		var label := Label.new()
		label.text = String(text)  # i18n: row-ok line_mode.gd passes shown text
		_tag_lines.add_child(label)
	_tag.reset_size()
	# Right and below the pointer, flipped to stay on screen and clear of the sheet.
	var spot := at + Vector2(18, 14)
	var right := size.x
	if sheet != null:
		right = sheet.global_position.x - global_position.x - TAG_GAP
	if spot.x + _tag.size.x > right:
		spot.x = at.x - _tag.size.x - 18
	if spot.y + _tag.size.y > size.y:
		spot.y = at.y - _tag.size.y - 14
	_tag.position = spot


func tag_text() -> Array:
	return _tag_lines.get_children().map(func(c): return (c as Label).text) if _tag.visible else []


## The point of the draft under `at`, -1 for none.
func point_under(at: Vector2) -> int:
	for i in range(draft.points.size() - 1, -1, -1):
		if _screen(draft.points[i]["lonlat"]).distance_to(at) <= GRAB_R:
			return i
	return -1


## The city a click at `at` means, "" for none: the nearest mark under it, or the largest city whose ring touches
## that one on screen. Zoomed out, a capital's suburbs are rings drawn into its own, and nobody aims at one of them;
## zoomed in until the rings part, each answers for itself. Measured from the mark, not from the pointer, so a ring
## has one answer wherever it is clicked. The map's own hit test (_city_at_screen_point) is for its crosses.
func city_under(at: Vector2) -> String:
	if _map._zoom < _map.CITY_MIN_ZOOM:
		return ""
	var hit := {}
	var near := INF
	for city in _map._cities:
		var away := _screen(city["lonlat"]).distance_to(at)
		# Another nation's city wears no ring: it answers for its own mark alone, never for a click on a ring beside it.
		if away < near and away <= maxf(RING_REACH if bool(city["own"]) else 0.0, MapCities.radius_of(city) + _map.MARKER_HIT_PAD):
			hit = city
			near = away
	if hit.is_empty() or not bool(hit["own"]):
		return String(hit.get("city_id", ""))
	var spot := _screen(hit["lonlat"])
	for city in _map._cities:
		if bool(city["own"]) and float(city["population"]) > float(hit["population"]) \
				and _screen(city["lonlat"]).distance_to(spot) <= 2.0 * RING_REACH:
			hit = city
	return String(hit["city_id"])


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			_pressed = true
			_moved = false
			_press_at = event.position
			_last = event.position
			_grabbed = point_under(event.position)
		elif _pressed:
			_pressed = false
			if _grabbed >= 0:
				if _moved:
					dropped.emit(_grabbed, event.position)
				else:
					point_clicked.emit(_grabbed)
			elif not _moved:
				clicked.emit(event.position)
			else:
				hovered.emit(event.position)  # a pan ends under a still pointer
			_grabbed = -1
	elif event is InputEventMouseMotion:
		if _pressed:
			accept_event()
			_moved = _moved or _press_at.distance_to(event.position) > DRAG_PX
			if _grabbed >= 0:
				if _moved:
					dragged.emit(_grabbed, event.position)
			else:
				_map.pan_by(event.position - _last)
			_last = event.position
		else:
			hovered.emit(event.position)


## Escape mid-drag: the point goes back.
func drop_grab() -> bool:
	var was := _pressed and _grabbed >= 0 and _moved
	if was:
		release()
	return was


## The press is over: its release is not coming, or must not count.
func release() -> void:
	_pressed = false
	_grabbed = -1


## A pan or a zoom moves the map's transform: redraw only then.
func _process(_delta: float) -> void:
	if not visible or _map == null:
		return
	var key := [_map.lonlat_to_screen(0.0, 0.0), _map.lonlat_to_screen(1.0, 1.0), size]
	if key != _view_key:
		_view_key = key
		queue_redraw()


func _draw() -> void:
	if draft == null or _map == null:
		return
	# Below this zoom the map draws no city and its hit test finds none.
	for lonlat in rings if _map._zoom >= _map.CITY_MIN_ZOOM else []:
		var at := _screen(lonlat)
		draw_arc(at, RING_R, 0.0, TAU, 24, CASING, RING_CASING)
		draw_arc(at, RING_R, 0.0, TAU, 24, UiTheme.TEXT, 1.5)
	var points: Array = draft.points
	# While a point is dragged or the pointer prices a click, the preview is what is drawn
	# in full; the line as it stands stays as a faint ghost.
	var through: Array = draft.preview if not draft.preview.is_empty() else points
	if not draft.preview.is_empty() and draft.preview.size() == points.size():
		_draw_through(points, 0.35)
	_draw_through(through, 1.0)
	var font := get_theme_default_font()
	for i in through.size():
		var kind := "free" if through[i]["city"] == "" else ("stop" if through[i]["stop"] else "pass")
		# A point already placed keeps its row's letter while the pointer prices the next.
		var placed := points if i < points.size() else through
		draw_mark(self, _screen(through[i]["lonlat"]), kind, letter(placed, i), font)


## "A" the start, "B" an end city, else the point's number.
static func letter(through: Array, i: int) -> String:
	if i == 0:
		return "A"  # i18n: ok
	if i == through.size() - 1 and through.size() > 1 and through[i]["city"] != "" and through[i]["stop"]:
		return "B"  # i18n: ok
	return str(i)


## One point's mark: a stop is a disc, a passed city a ring, a free point a diamond.
static func draw_mark(on: CanvasItem, at: Vector2, kind: String, text: String, font: Font) -> void:
	var ink := CASING
	if kind == "stop":
		on.draw_circle(at, MARK_R + 1.5, CASING)
		on.draw_circle(at, MARK_R, UiTheme.WARN)
	elif kind == "pass":
		on.draw_circle(at, MARK_R + 1.5, CASING)
		on.draw_arc(at, MARK_R - 1.5, 0.0, TAU, 24, UiTheme.WARN, 3.0)
		ink = UiTheme.TEXT
	else:
		var r := MARK_R + 1.0
		var diamond := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
		on.draw_colored_polygon(diamond, UiTheme.WARN)
		on.draw_polyline(diamond + PackedVector2Array([diamond[0]]), CASING, 1.5)
	if text != "":
		var px := UiTheme.SIZE_MICRO
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		on.draw_string(font, at + Vector2(-wide * 0.5, px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)  # i18n: row-ok a letter or a number


## The stretches between `through`'s points: traced ones along their path, tunnels dashed;
## one still being traced as dots between its two points; one with no route in BAD.
func _draw_through(through: Array, alpha: float) -> void:
	for i in range(1, through.size()):
		var r: Dictionary = draft.result_between(through[i - 1], through[i])
		var a := _screen(through[i - 1]["lonlat"])
		var b := _screen(through[i]["lonlat"])
		if r.is_empty():
			var n := maxi(1, int(a.distance_to(b) / (DASH * 2.0)))
			for k in range(1, n):
				draw_circle(a.lerp(b, float(k) / n), 2.0, Color(UiTheme.WARN, alpha))
		elif not bool(r["ok"]):
			draw_dashed_line(a, b, Color(UiTheme.BAD, alpha), WIDTH, DASH)
		else:
			_draw_path(r, alpha)


func _draw_path(r: Dictionary, alpha: float) -> void:
	var cells: Array = r["cells"]
	var tunnels := {}
	for item in r["items"]:
		if item["kind"] == "tunnel":
			tunnels[item["from"]] = item["to"]
	var solid := PackedVector2Array()
	var dashed: Array = []  # [from, to] screen pairs
	var until = null
	for k in range(1, cells.size()):
		var a: Vector2i = cells[k - 1]
		var b: Vector2i = cells[k]
		if until == null and tunnels.has(a):
			until = tunnels[a]
		var from := _screen(draft.lonlat_of(a))
		var to := _screen(draft.lonlat_of(b))
		if until != null:
			dashed.append([from, to])
			if b == until:
				until = null
		else:
			if solid.is_empty() or solid[-1] != from:
				_stroke(solid, alpha)
				solid = PackedVector2Array([from])
			solid.append(to)
	_stroke(solid, alpha)
	# Dashed by the length run, not per step: a step on screen is often shorter than a dash.
	var run := 0.0
	for pair in dashed:
		if int(run / DASH) % 2 == 0:
			draw_line(pair[0], pair[1], Color(CASING, CASING.a * alpha), CASING_WIDTH)
			draw_line(pair[0], pair[1], Color(UiTheme.WARN, alpha), WIDTH)
		run += (pair[0] as Vector2).distance_to(pair[1])


func _stroke(line: PackedVector2Array, alpha: float) -> void:
	if line.size() < 2:
		return
	draw_polyline(line, Color(CASING, CASING.a * alpha), CASING_WIDTH, true)
	draw_polyline(line, Color(UiTheme.WARN, alpha), WIDTH, true)


func _screen(lonlat: Vector2) -> Vector2:
	return _map.lonlat_to_screen(lonlat.x, lonlat.y)
