extends SceneTree

## Headless test: godot --headless --script res://tests/test_placement_points.gd
## Non-zero exit on any failure.
##
## The author's live gate, two placement bugs:
##   N1 -- a wind farm ordered off France (the Gulf of Lion) read `ns.nation_name`,
##   a field NationState does not have; the editor's debugger broke on it and the game
##   froze. A refused point is said at the pointer, through the loader's name
##   (tests/test_station_sheet.gd), and takes no pin; here, the sea.
##   N2 -- "the target marker ... dont update when mouse moves, only when zoom moves":
##   the reticle was drawn in the map's own _draw, which a mouse move never redraws
##   (a full redraw is ~73 ms). It follows the pointer now, as its own node.

var _failures: Array[String] = []
var _main
var _frame := 0
var _map


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		3:
			_check_a_point_in_the_sea()
			_arm_and_move(Vector2(300, 300))
		5:
			_check_reticle_at(Vector2(300, 300), "after the first move")
			_move(Vector2(640, 220))
		7:
			_check_reticle_at(Vector2(640, 220), "after a second move, with no zoom")
			_map.end_placement()
			if _map.get_node("Reticle").visible:
				_fail("the reticle stayed up after the placement ended")
			_finish()
			return true
	return false


func _check_a_point_in_the_sea() -> void:
	_main._station.open(String(_main._loader.energy_actions[0].id))
	if not _main._station.place(Vector2(4.163, 42.719)).is_empty():  # the Gulf of Lion
		_fail("a point in the sea has a price")
	_main._station.close()


func _arm_and_move(at: Vector2) -> void:
	_map = _main._map_view
	_map.begin_placement()
	_move(at)


func _move(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)


func _check_reticle_at(at: Vector2, when: String) -> void:
	var reticle = _map.get_node_or_null("Reticle")
	if reticle == null:
		_fail("the map has no placement reticle")
		return
	if not reticle.visible:
		_fail("the reticle is not shown while placing (%s)" % when)
	var want: Vector2 = at - _map.get_global_rect().position
	if reticle.drawn_at.distance_to(want) > 1.0:
		_fail("the reticle was drawn at %s, the pointer is at %s (%s)" % [reticle.drawn_at, want, when])


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_placement_points: all checks passed")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1)
