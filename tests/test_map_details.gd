extends SceneTree

## Headless test: godot --headless --script res://tests/test_map_details.gd
## Non-zero exit on any failure.
##
## V5.4b legend C. The eight switches left the plate for the "Map details" sheet; this pins what fails silently:
## the plate carries no switch and no credit; the button opens the sheet at the plate's right with its foot on the
## plate's foot, and the button, Escape, a click outside and hiding the plate each close it; a click on the plate's own
## button is not "outside"; the count on the button and the credit strip follow the switches; Land cover is the one
## switch that sets the ground wash. Driven through the legend's own button and the screen stack's own Escape.

const GroundCover = preload("res://src/ui/ground_cover.gd")
const MapCredits = preload("res://src/ui/map_credits.gd")
const ScreenStack = preload("res://src/ui/screen_stack.gd")
const MapNet = preload("res://src/ui/map_net.gd")
const MapLegend = preload("res://src/ui/map_legend.gd")
const MapLayersRelations := "relations"

var _failures: Array[String] = []
var _main
var _frame := 0
var _cover_was := false


func _init() -> void:
	MapCredits.table = [
		{"id": "blue_marble", "credit": "BM", "layers": ["ground"]},
		{"id": "natural_earth", "credit": "NE", "layers": ["border", "lake", "river", "waterway", "road", "railway", "port", "airport"]},
		{"id": "euro_geographics", "credit": "EG", "layers": ["border", "river", "waterway", "road"]},
		{"id": "esa_worldcover", "credit": "WC", "layers": ["landcover"]}]
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)
	_cover_was = GroundCover.on


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 6:  # the strip joins the column a frame after the plate
		return false
	_run()
	GroundCover.on = _cover_was
	MapCredits.table = []
	if _failures.is_empty():
		print("test_map_details: OK")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
	return true


func _run() -> void:
	var legend = _main._hud.map_legend
	var sheet = legend.sheet
	var stack = _main._stack
	var texts := PackedStringArray()
	_collect(legend, texts, sheet)
	for t in texts:
		if t.contains("EuroGeographics") or t.to_upper() == "NETWORK":
			_fail("the plate still carries '%s'" % t)
	if sheet.visible:
		_fail("the sheet starts open")
	if not legend.credits.is_inside_tree() or legend.credits.get_parent().get_parent() != legend.get_parent():
		_fail("the credit strip is not the plate's sibling in its column")
	if legend.credits._label.text != "BM · NE · EG":
		_fail("the opening strip reads '%s', want the photograph, Natural Earth and EuroGeographics" % legend.credits._label.text)
	var column: Control = legend.get_parent()
	var gap: float = legend.credits.get_global_rect().position.y - legend.get_global_rect().end.y
	if column.has_theme_constant_override("separation") or absf(gap - MapLegend.CREDIT_GAP) > 0.5:
		_fail("the strip's gap is %s px and the shared column's separation must stay untouched" % gap)
	legend._details.pressed.emit()
	if not sheet.visible:
		_fail("the button does not open the sheet")
		return
	var plate: Rect2 = legend.get_global_rect()
	var at: Rect2 = sheet.get_global_rect()
	if absf(at.position.x - (plate.end.x + sheet.GAP)) > 0.5 or absf(at.end.y - plate.end.y) > 0.5:
		_fail("the sheet %s is not 8 px right of the plate %s with its foot on the plate's" % [at, plate])
	if stack.top() != ScreenStack.INBOX or stack.accepts_hotkeys() == false:
		_fail("an open sheet must hold the INBOX rank (Escape) and leave the hotkeys alone")
	if not stack.cancel() or sheet.visible:
		_fail("Escape does not put the sheet away")
	# The button again closes; a press on that button is not 'outside'.
	legend._details.pressed.emit()
	_press(legend._details.get_global_rect().get_center())
	if not sheet.visible:
		_fail("a press on the plate's own button closed the sheet before its toggle could")
	_press(legend._buttons[MapLayersRelations].get_global_rect().get_center())
	if not sheet.visible:
		_fail("a press on a layer row closed the sheet")
	for wheel in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_MIDDLE]:
		_press(Vector2(900, 300), wheel)
		if not sheet.visible:
			_fail("a wheel tick or middle press over the map closed the sheet (button %d)" % wheel)
			return
	_press(Vector2(900, 300), MOUSE_BUTTON_RIGHT)
	if sheet.visible:
		_fail("a right click on the map does not close the sheet")
	legend._details.pressed.emit()
	_press(Vector2(900, 300))
	if sheet.visible:
		_fail("a click on the map does not close the sheet")
	legend._details.pressed.emit()
	legend._details.pressed.emit()
	if sheet.visible:
		_fail("the button does not close an open sheet")
	# The count and the strip follow the switches; Land cover sets the wash.
	var boxes: Dictionary = legend.switches()
	if legend._count.text != "7 on ›":
		_fail("the count reads '%s' with every network row on and Land cover off" % legend._count.text)
	(boxes["river"] as CheckBox).button_pressed = false
	(boxes["lake"] as CheckBox).button_pressed = false
	if legend._count.text != "5 on ›" or legend.credits._label.text != "BM · NE · EG":
		_fail("river and lake off: count '%s', strip '%s'" % [legend._count.text, legend.credits._label.text])
	GroundCover.on = false
	(boxes["cover"] as CheckBox).button_pressed = true
	if not GroundCover.on or legend.credits._label.text != "BM · NE · EG · WC":
		_fail("Land cover on: wash %s, strip '%s'" % [GroundCover.on, legend.credits._label.text])
	(boxes["cover"] as CheckBox).button_pressed = false
	if GroundCover.on:
		_fail("Land cover off left the wash on")
	# Hiding the plate (a tab covers the map) puts the sheet and the strip away with it.
	legend._details.pressed.emit()
	legend.hide()
	if sheet.visible or legend.credits.visible:
		_fail("hiding the plate left the sheet or the strip showing")
	legend.show()
	if sheet.river_sample_px(0.0) < 1.0 or sheet.river_sample_px(22.2) < 1.0:
		_fail("the River sample is under 1 px: at interface size 1.0 it covers no pixel row and reads as an absent line")
	for id: String in legend._buttons:  # picked and not: the spec's 13 px, as the sheet's rows
		var px: int = (legend._buttons[id] as Button).get_theme_font_size("font_size")
		if px != 13:
			_fail("the plate's %s row is %d px, the spec says 13" % [id, px])
	_row_words_keep_their_size(sheet)
	_samples_follow_camera(sheet)
	_strip_width(legend)
	_strip_freed()


## A switch changes a row's tone, never its words' size (13 px on and off).
func _row_words_keep_their_size(sheet) -> void:
	for id: String in sheet.buttons:
		var box: CheckBox = sheet.buttons[id]
		var label: Label = box.get_parent().get_child(box.get_index() - 1)
		var sizes := []
		var tones := []
		for on: bool in [true, false, true]:
			box.button_pressed = on
			sizes.append(label.get_theme_font_size("font_size"))
			tones.append(label.get_theme_color("font_color"))
		if sizes[0] != sizes[1] or sizes[0] != sizes[2] or tones[0] == tones[1]:
			_fail("the %s row's words are %s px over on, off, on, tones %s" % [id, sizes, tones])
		if id == "cover":
			box.button_pressed = false


## The samples read the camera MapNet.project() last saw, so project() must write it.
func _samples_follow_camera(sheet) -> void:
	var net := MapNet.new()
	var widths := []
	for zoom: float in [2.0, 7.0]:
		net.project(Transform2D.IDENTITY, 12.0 * zoom, zoom, 1.0)
		widths.append(sheet.line_sample_px("road"))
		if not is_equal_approx(MapNet.view_ppd, 12.0 * zoom) or not is_equal_approx(widths[-1], MapNet.width_at("road", zoom)):
			_fail("after a projection at zoom %s the samples read ppd %s and a road of %s px" % [zoom, MapNet.view_ppd, widths[-1]])
	if widths[1] <= widths[0]:
		_fail("the road sample does not widen from zoom 2 to 7: %s" % [widths])


## The strip gives up the inbox's width only while the inbox shows, and never asks for more than its column.
func _strip_width(legend) -> void:
	var long := ""
	for i in 80:
		long += "credit words "
	MapCredits.table = [{"id": "blue_marble", "credit": long, "layers": ["ground"]}]
	var inbox: Control = _main._hud.inbox
	var wide: float = legend.credits.get_parent().size.x
	inbox.show()
	legend._refresh()
	var beside: float = legend.credits.custom_minimum_size.x
	inbox.hide()
	var alone: float = legend.credits.custom_minimum_size.x
	if absf(beside - maxf(wide - inbox.custom_minimum_size.x - 12.0, 160.0)) > 1.0 or absf(alone - wide) > 1.0:
		_fail("strip %s with the inbox, %s without it, in a column of %s" % [beside, alone, wide])
	var slot := Control.new()
	root.add_child(slot)
	slot.size = Vector2(100, 40)
	var strip := MapCredits.new()
	slot.add_child(strip)
	strip.show_for({})
	if strip.custom_minimum_size.x > 100.0:
		_fail("in a 100 px column the strip asks for %s" % strip.custom_minimum_size.x)
	slot.free()


## The strip is not the plate's child, so it must go when the plate does: mounted, or never mounted (a scene freed
## before the deferred call).
func _strip_freed() -> void:
	for mounted in [false, true]:
		var column := VBoxContainer.new()
		root.add_child(column)
		var plate := MapLegend.new()
		column.add_child(plate)
		if mounted:
			plate._mount()
		var strip: Node = plate.credits.get_parent() if mounted else plate.credits
		plate.free()
		if is_instance_valid(strip) and not strip.is_queued_for_deletion():
			_fail("freeing the plate left its strip alive (mounted %s)" % mounted)
		column.free()


func _press(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.global_position = point
	event.position = point
	_main._hud.map_legend.sheet._input(event)


func _collect(node: Node, out: PackedStringArray, skip: Node) -> void:
	if node == skip:
		return
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	for child in node.get_children():
		_collect(child, out, skip)


func _fail(msg: String) -> void:
	_failures.append(msg)
