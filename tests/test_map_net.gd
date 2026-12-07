extends SceneTree

## Headless test: godot --headless --script res://tests/test_map_net.gd
## Non-zero exit on any failure.
##
## V5.4b, the real network on the map. Pixels are screenshot.gd's job; this pins every
## silent failure the drawing carries: a layer that stopped reading its file (a count
## drifts), a switch that no longer hides its layer, a legend row without a switch, the
## straight spines creeping back, a ground that does not fade past zoom 8, and a mesh
## whose ties (the along-line distance) or miters are wrong.

const MapNet = preload("res://src/ui/map_net.gd")
const MapNetMesh = preload("res://src/ui/map_net_mesh.gd")
const MapGround = preload("res://src/ui/map_ground.gd")
const MapLegend = preload("res://src/ui/map_legend.gd")

## What the files hold (data/network/, V5.4a): lines per layer, points per glyph.
const COUNTS := {"road": 917, "railway": 794, "waterway": 3616, "river": 1079, "lake": 170}
const GLYPHS := {"port": 325, "airport": 142}

var _failures: Array[String] = []
var _legend: MapLegend
var _frames := 0
var _toggles: Array = []


func _init() -> void:
	_check_layers_draw_from_the_files()
	_check_switches()
	_check_widths_and_ground()
	_check_mesh()
	_check_lake_holes()
	_check_spines_gone()
	_legend = MapLegend.new()
	_legend.network_toggled.connect(func(id: String, on: bool): _toggles.append([id, on]))
	root.add_child(_legend)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	_check_legend()
	_finish()
	return true


## A COUNT PIN: each layer holds exactly the lines of its files, and each has a mesh.
func _check_layers_draw_from_the_files() -> void:
	var net := MapNet.new()
	net.build()
	for id in COUNTS:
		if net.count(id) != COUNTS[id]:
			_fail("layer %s drew %d lines from its files, want %d" % [id, net.count(id), COUNTS[id]])
		if net.mesh_of(id) == null:
			_fail("layer %s has no mesh" % id)
	for id in GLYPHS:
		if net.glyph_count(id) != GLYPHS[id]:
			_fail("%s: %d glyphs, want %d" % [id, net.glyph_count(id), GLYPHS[id]])


## THE LEGEND'S SWITCH HIDES A LAYER, and the zoom gates are the schedule's.
func _check_switches() -> void:
	# THE ROW SWITCHES SURVIVE A REBUILD: map_view.setup() runs build() on a nation change
	# and a load, and a layer the player switched off stays off (the legend keeps its box).
	var kept := MapNet.new()
	kept.set_row("road", false)
	kept.build()
	if kept.row_on("road"):
		_fail("build() switched a row the player had turned off back on")

	var host := Control.new()
	var net := MapNet.new()
	net.attach(host)
	net.build()
	var t := Transform2D(Vector2(36, 0), Vector2(0, -36), Vector2.ZERO)
	net.project(t, 36.0, 3.0, 0.5)
	for id in ["lake", "river", "road", "railway"]:
		if not net.layer_node(id).visible:
			_fail("%s is not drawn at zoom 3" % id)
	if net.layer_node("waterway").visible:
		_fail("waterways are drawn at zoom 3, before zoom %s" % MapNet.WATERWAY_ZOOM)
	net.project(t, 48.0, 4.0, 1.0)
	if not net.layer_node("waterway").visible:
		_fail("waterways are not drawn at zoom 4")
	for id in ["port", "airport"]:
		if net.mesh_of(id) == null or not net.layer_node(id).visible:
			_fail("the %s badges are not drawn at the nation zoom" % id)
	net.project(t, 30.0, 2.5, 0.5)
	if net.layer_node("port").visible:
		_fail("badges are drawn below the nation zoom")
	net.set_row("port", false)
	net.project(t, 48.0, 4.0, 1.0)
	if net.layer_node("port").visible or not net.layer_node("airport").visible:
		_fail("switching the port row off did not hide exactly the port badges")
	net.set_row("port", true)
	net.set_row("road", false)
	net.project(t, 48.0, 4.0, 1.0)
	if net.layer_node("road").visible or not net.layer_node("railway").visible:
		_fail("switching the road row off did not hide exactly the road layer")
	net.set_row("road", true)
	net.project(t, 6.0, 0.5, 1.0)
	if net.layer_node("road").visible:
		_fail("the network is drawn at the whole-planet view")
	host.free()


func _check_widths_and_ground() -> void:
	if not is_equal_approx(MapNet.width_at("road", MapNet.WIDTH_FROM), 1.2) or not is_equal_approx(MapNet.width_at("road", 8.0), 1.9):
		_fail("road width is not 1.2 at the opening zoom and 1.9 at 8")
	if MapNet.width_at("railway", 32.0) != MapNet.width_at("railway", 8.0):
		_fail("widths change past zoom 8; they stay as at 8")
	# The ink is a SWITCH (a blend crosses the ground's own tone and the line vanishes):
	# whole cream below the hand-over, whole dark above, nothing between but a step.
	if MapNet.ink_share(MapNet.INK_FROM - 0.01) != 0.0 or MapNet.ink_share(MapNet.INK_TO + 0.01) != 1.0 or MapNet.INK_TO - MapNet.INK_FROM > 0.1:
		_fail("the ink hand-over is not a narrow switch")
	# MAX_ZOOM 32 is test_map_view's (it zooms there); the ground fades from 8 to plain
	# paper at 16, in one place.
	if MapGround.flat_alpha(8.0) != 0.0 or MapGround.flat_alpha(16.0) != 1.0 or not is_equal_approx(MapGround.flat_alpha(12.0), 0.5):
		_fail("the ground's fade is not 0 at 8, 1 at 16 and half at 12")
	if MapGround.flat_alpha(1.0) != 0.0 or MapGround.flat_alpha(32.0) != 1.0:
		_fail("the ground's fade does not hold at the ends")


## A lake's island stays dry: the bridged ring triangulates to the outer area less the
## hole's, on a synthetic square and on every holed lake of the file.
func _check_lake_holes() -> void:
	# THE AIRPORT IS A PLANE, not a cross (a cross read as a medical plus and as the
	# capital's circle-X): five segments, three of them (fuselage, wings) off both axes once the nose is turned.
	var plane: Array = MapNetMesh.glyph("airport")
	var off_axis := 0
	for seg: Array in plane:
		var d: Vector2 = seg[1] - seg[0]
		if absf(d.x) > 0.05 and absf(d.y) > 0.05:
			off_axis += 1
	if plane.size() != 5 or off_axis < 3:
		_fail("the airport glyph is not the turned plane (%d segments, %d off both axes)" % [plane.size(), off_axis])

	var square := func(x: float, y: float, s: float) -> Array:
		return [[x, y], [x + s, y], [x + s, y + s], [x, y + s], [x, y]]
	var ring := MapNet.bridged([square.call(0.0, 0.0, 10.0), square.call(4.0, 4.0, 2.0)])
	if absf(_area(ring) - 96.0) > 0.001:
		_fail("a square with a 2x2 hole triangulates to area %f, want 96" % _area(ring))
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/network/lakes_ne.geojson"))
	var holed := 0
	for feature in parsed["features"]:
		var coords: Array = feature["geometry"]["coordinates"]
		if coords.size() < 2:
			continue
		holed += 1
		var want := absf(_shoelace(MapNet._points(coords[0])))
		for k in range(1, coords.size()):
			want -= absf(_shoelace(MapNet._points(coords[k])))
		var got := _area(MapNet.bridged(coords))
		if absf(got - want) > want * 0.02:
			_fail("a holed lake triangulates to %f, want %f" % [got, want])
	if holed == 0:
		_fail("no holed lake in lakes_ne.geojson; this check has nothing to prove")


func _shoelace(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		s += p[i].x * q.y - q.x * p[i].y
	return s * 0.5


func _area(ring: PackedVector2Array) -> float:
	var tri := Geometry2D.triangulate_polygon(ring)
	var s := 0.0
	for t in range(0, tri.size(), 3):
		s += absf(((ring[tri[t + 1]] - ring[tri[t]]).cross(ring[tri[t + 2]] - ring[tri[t]])) * 0.5)
	return s


func _check_mesh() -> void:
	# A FERRY LEG IS NOT DRAWN IN ROAD INK: a 4-degree hop (Iceland to the Faroes) cuts the
	# line, so each coast keeps its own run and nothing crosses the sea.
	var hop := PackedVector2Array([Vector2(0, 60), Vector2(0.1, 60), Vector2(4, 60), Vector2(4.1, 60)])
	var cut := MapNetMesh.build([hop], 0, MapNet.FERRY_HOP)
	var whole := MapNetMesh.build([hop])
	if (whole.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() != 18 or (cut.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() != 12:
		_fail("the ferry hop is still drawn: whole line 18 indices, cut line 12 expected")
	# The hop is measured east-west x cos(latitude): 0.7 degrees of longitude at 54 N is a
	# 0.41-degree road (kept), at the equator a 0.7 one (cut). Without the scaling 8 land
	# road segments of the data (Belarus, Poland, the Apennines) would be cut as ferries.
	var high := PackedVector2Array([Vector2(20, 54), Vector2(20.7, 54)])
	var low := PackedVector2Array([Vector2(20, 0), Vector2(20.7, 0)])
	if MapNetMesh.build([high], 0, MapNet.FERRY_HOP) == null:
		_fail("a 0.7-degree-of-longitude road at 54 N was cut as a ferry (cos latitude not applied)")
	if MapNetMesh.build([low], 0, MapNet.FERRY_HOP) != null:
		_fail("a 0.7-degree road at the equator was kept (it is over the ferry hop)")
	for spec in MapNet.LAYERS:
		if spec["id"] == "road" and float(spec.get("hop", 0.0)) != MapNet.FERRY_HOP:
			_fail("the road layer does not cut ferry legs")
	var line := PackedVector2Array([Vector2(0, 0), Vector2(0.01, 0), Vector2(0.03, 0)])
	var mesh := MapNetMesh.build([line, PackedVector2Array([Vector2(1, 1), Vector2(1, 1)])])
	if mesh == null:
		_fail("a three-point line built no mesh")
		return
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector2Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if verts.size() != 6 or (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() != 12:
		_fail("a three-point line is %d vertices, %d indices; want 6 and 12 (the degenerate line draws nothing)" % [verts.size(), (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size()])
		return
	# A straight line along x: the miter is the unit normal, up on one side, down on the other.
	if not uvs[2].is_equal_approx(Vector2(0, 1)) or not uvs[3].is_equal_approx(Vector2(0, -1)):
		_fail("a straight line's miter is %s / %s, want (0,1) and (0,-1)" % [uvs[2], uvs[3]])
	# The ties' ruler: 0.03 degrees from the start is 30 steps, low byte 30, high byte 0.
	var steps := roundi(colors[4].b * 255.0) + 256 * roundi(colors[4].a * 255.0)
	if steps != 30:
		_fail("the last vertex is %d along-steps from the start, want 30" % steps)
	# A right angle: the miter is stretched to 1/cos(45) and no more than the limit.
	var bend := MapNetMesh.build([PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)])])
	var bend_uv: PackedVector2Array = bend.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	if not is_equal_approx(bend_uv[2].length(), sqrt(2.0)):
		_fail("a right angle's miter is %f long, want sqrt(2)" % bend_uv[2].length())


## THE STRAIGHT SPINES ARE GONE from the map (the convoys keep the list).
func _check_spines_gone() -> void:
	var view_text := FileAccess.get_file_as_string("res://src/ui/map_view.gd")
	var net_text := FileAccess.get_file_as_string("res://src/ui/map_network.gd")
	if view_text.contains("_draw_spines") or view_text.contains("draw_spines") or net_text.contains("func draw_spines"):
		_fail("a straight spine is drawn again")
	if net_text.contains("refused on coverage"):
		_fail("the stale 'refused on coverage' comment is back in map_network.gd")


func _check_legend() -> void:
	var buttons: Dictionary = _legend.get("_network_buttons")
	if buttons.size() != MapNet.ROWS.size():
		_fail("the legend has %d network switches, want %d" % [buttons.size(), MapNet.ROWS.size()])
		return
	for id in buttons:
		if not (buttons[id] as Button).button_pressed:
			_fail("row %s starts off; every switch starts on" % id)
	(buttons["railway"] as Button).button_pressed = false
	if _toggles != [["railway", false]]:
		_fail("pressing the railway switch emitted %s" % [_toggles])
	var texts := PackedStringArray()
	_collect_text(_legend, texts)
	var all := "\n".join(texts)
	if not all.contains("EuroGeographics") or not all.contains("Natural Earth"):
		_fail("the legend's credit line is missing")
	if all.contains("OpenStreetMap"):
		_fail("the OpenStreetMap credit shows with no speed-coloured row drawn")


func _collect_text(node: Node, out: PackedStringArray) -> void:
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	for child in node.get_children():
		_collect_text(child, out)


func _fail(msg: String) -> void:
	_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("test_map_net: OK")
		quit(0)
	else:
		for f in _failures:
			print("FAIL: ", f)
		quit(1)
