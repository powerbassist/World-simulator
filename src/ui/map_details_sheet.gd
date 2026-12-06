extends PanelContainer

## V5.4b legend C, section 2: the "Map details" sheet. The eight switches that change HOW the map is drawn (the seven
## network rows, then Land cover) leave the plate for a sheet beside it, one click further for what nobody toggles twice
## a session. A PLATE-grade sheet, opaque: a child of the plate (top_level, so the plate's layout never sees it) and
## watched by the screen stack at the inbox's rank, as the approval card is: Escape puts it away before anything under
## it, the window hotkeys keep working. A click outside closes it and is NOT eaten, so a click on the map does both.
##
## The samples draw the line the map draws, at the camera the map last projected (MapNet.view_zoom), so a sample is a
## true preview of the switch beside it -- in the photograph's inks always: the paper ground's dark ones vanish on a dark sheet. The ground's own switch is not a network: it paints, it draws no line.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const MapNet = preload("res://src/ui/map_net.gd")
const GroundCover = preload("res://src/ui/ground_cover.gd")

## A row's switch: proposes, never commands. "cover" is the ground's, which the map view's own handler ignores.
signal switched(row_id: String, on: bool)

const WIDTH := 236.0
## From the plate's right edge.
const GAP := 8.0
const ROW_H := 24.0
const SAMPLE := Vector2(32, 12)
## A sample's left inset and the gap after it, so the label starts at x = 54 from the sheet's edge (10 of its padding).
const SAMPLE_INSET := 2
const ROW_GAP := 10
const COVER_ROW := {"id": "cover", "label": "Land cover", "kind": "cover"}  # i18n: msgid

## Row id -> the box, in order: the seven rows of MapNet.ROWS, then "cover".
var buttons := {}
var _plate: Control
var _samples := []
var _seen := []


func _ready() -> void:
	theme_type_variation = UiTheme.PLATE
	top_level = true
	hide()
	custom_minimum_size.x = WIDTH
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	add_child(column)
	column.add_child(_heading(tr("NETWORK")))
	for row in MapNet.ROWS:
		column.add_child(_row(row))
	column.add_child(rule())
	column.add_child(_heading(tr("GROUND")))
	column.add_child(_row(COVER_ROW))
	buttons["cover"].button_pressed = GroundCover.on


## A hairline in the divider tone: drawn, not a ColorRect, so nothing that counts a legend's swatches counts it.
static func rule() -> Control:
	var line := Control.new()
	line.custom_minimum_size.y = 1
	line.draw.connect(func(): line.draw_rect(Rect2(Vector2.ZERO, line.size), UiTheme.LINE))
	return line


func _heading(text: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = UiTheme.MICRO
	label.text = text
	return label


## One switch: the sample of what it draws, its words, the box. A box ON is the accent; the sample and the words dim
## with it OFF. The words take the click too, the box being small.
func _row(row: Dictionary) -> Control:
	var id := String(row["id"])
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", ROW_GAP)
	line.custom_minimum_size.y = ROW_H * UiTheme.text_scale()
	var inset := Control.new()
	inset.custom_minimum_size.x = SAMPLE_INSET
	line.add_child(inset)
	var sample := Control.new()
	sample.custom_minimum_size = SAMPLE
	sample.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sample.draw.connect(func(): _draw_sample(sample, String(row["kind"])))
	line.add_child(sample)
	_samples.append(sample)
	var label := Label.new()
	label.text = tr(String(row["label"]))  # i18n: row-ok MapNet.ROWS is a const table of msgids, not a data row
	label.theme_type_variation = UiTheme.CHIP_TEXT  # 13 px: a switch off changes the tone only (CAPTION, same size)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	line.add_child(label)
	var box := CheckBox.new()
	box.theme_type_variation = UiTheme.OPTION_CHECK_ID
	box.button_pressed = true
	box.accessibility_name = label.text  # i18n: row-ok the row's own words, read out
	line.add_child(box)
	buttons[id] = box
	label.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			box.button_pressed = not box.button_pressed
	)
	box.toggled.connect(func(on: bool):
		sample.modulate.a = 1.0 if on else 0.35
		label.theme_type_variation = UiTheme.CHIP_TEXT if on else UiTheme.CAPTION  # off: the dim tone
		switched.emit(id, on)
	)
	return line


## Open at the plate's right, its foot on the plate's foot; follows the plate as it changes height (a layer's stops).
func open_beside(plate: Control) -> void:
	if _plate == null:
		_plate = plate
		plate.resized.connect(_place, CONNECT_DEFERRED)
	show()
	reset_size()
	_place()


func close() -> void:
	hide()


func toggle(plate: Control) -> void:
	if visible:
		close()
	else:
		open_beside(plate)


func _place() -> void:
	if not visible or _plate == null:
		return
	var rect := _plate.get_global_rect()
	global_position = Vector2(rect.end.x + GAP, rect.end.y - size.y)


## The camera moved under an open sheet: the samples are drawn again. Nothing runs while it is shut.
func _process(_delta: float) -> void:
	if not visible:
		return
	var seen := [roundi(MapNet.view_zoom * 20.0)]
	if seen != _seen:
		_seen = seen
		for sample: Control in _samples:
			sample.queue_redraw()
	_place()


## A click outside the sheet and off the plate's own button puts it away; it is not consumed. A click is left or right:
## a wheel tick is a pressed button too, and zooming the map under an open sheet is what its samples are for.
func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventMouseButton and event.pressed):
		return
	if event.button_index != MOUSE_BUTTON_LEFT and event.button_index != MOUSE_BUTTON_RIGHT:
		return
	var at := (event as InputEventMouseButton).global_position
	if not get_global_rect().has_point(at) and not (_plate != null and _plate.get_global_rect().has_point(at)):
		close()


## A line sample's width: the map's own at the camera it last projected.
static func line_sample_px(id: String) -> float:
	return MapNet.width_at(id, MapNet.view_zoom)


static func river_sample_px(ppd: float) -> float:
	return maxf(MapNet.river_stroke(0.0, ppd).x, 1.0)


func _draw_sample(sample: Control, kind: String) -> void:
	var mid := SAMPLE / 2.0
	var land := MapNet.land_color(0.0)
	var water := MapNet.water_color(0.0)
	match kind:
		"land", "rail", "water":
			var id: String = {"land": "road", "rail": "railway", "water": "waterway"}[kind]
			var colour := water if kind == "water" else land
			sample.draw_line(Vector2(0, mid.y), Vector2(SAMPLE.x, mid.y), colour, line_sample_px(id))
			if kind == "rail":
				var x := 1.0
				while x < SAMPLE.x:
					sample.draw_line(Vector2(x, mid.y - 1.5), Vector2(x, mid.y + 1.5), MapNet.TIE_PHOTO, 1.0)
					x += 6.0
		"river":
			# The class-0 stroke the map draws, straight: no wave, no icon (the author, 2026-12-06). Its width is the
			# map's, but at least 1 px (a 0.75 px line can fall between two pixel rows and draw nothing); its opacity is not the
			# map's either (0.30 would be nothing on a dark sheet). A sample never reads as an absent row.
			sample.draw_line(Vector2(0, mid.y), Vector2(SAMPLE.x, mid.y), water, river_sample_px(MapNet.view_ppd))
		"lake":
			sample.draw_rect(Rect2(Vector2(0, 0), SAMPLE), Color(water, water.a * MapNet.LAKE_SHARE))
		"cover":
			for i in 4:  # trees, open land, built-up, bare ground
				sample.draw_rect(Rect2(Vector2(i * SAMPLE.x / 4.0, 0), Vector2(SAMPLE.x / 4.0, SAMPLE.y)), GroundCover.CLASSES[i]["swatch"])
		_:
			MapNet.badge(sample, mid, 5.0, kind)
