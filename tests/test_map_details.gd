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
	if not legend.credits.is_inside_tree() or legend.credits.get_parent() != legend.get_parent():
		_fail("the credit strip is not the plate's sibling in its column")
	if legend.credits._label.text != "BM · NE · EG":
		_fail("the opening strip reads '%s', want the photograph, Natural Earth and EuroGeographics" % legend.credits._label.text)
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


func _press(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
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
