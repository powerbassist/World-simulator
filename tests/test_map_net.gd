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
const MapCredits = preload("res://src/ui/map_credits.gd")
const GroundCover = preload("res://src/ui/ground_cover.gd")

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
	_check_rivers()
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


## Two branches. A river with a width: rule B, to scale (the spec's table: the Rhine, the Loire, the lower Danube at
## zoom 32, 384 px per degree). A river with none: the stroke it had before legend C, 0.9 to 1.3 px in the whole ink.
func _check_rivers() -> void:
	var ppd := 12.0 * 32.0
	for case in [[300.0, 1.036, 1.0], [200.0, 0.75, 0.923], [1500.0, 5.18, 1.0], [1.0, 0.75, 0.30], [90000.0, MapNet.RIVER_MAX_PX, 1.0]]:
		var stroke := MapNet.river_stroke(case[0], ppd, 32.0)
		if absf(stroke.x - case[1]) > 0.01 or absf(stroke.y - case[2]) > 0.01:
			_fail("a %s m river at zoom 32 draws %s, want %.3f px at %.3f" % [case[0], stroke, case[1], case[2]])
	# Under the floor the width never shrinks and the opacity never passes its minimum, from the planet to the ceiling.
	for ppd_try in [12.0, 24.0, 100.0, 384.0]:
		for w in [5.0, 60.0, 400.0]:
			var s := MapNet.river_stroke(w, ppd_try, ppd_try / 12.0)
			if s.x < MapNet.RIVER_FLOOR_PX - 0.0001 or s.y < MapNet.RIVER_MIN_OPACITY - 0.0001 or s.y > 1.0:
				_fail("a %s m river at %s px/deg draws %s, outside the floor and the minimum opacity" % [w, ppd_try, s])
	for case in [[1.0, 0.9], [1.85, 0.9], [8.0, 1.3], [32.0, 1.3]]:
		var bare := MapNet.river_stroke(0.0, 12.0 * case[0], case[0])
		if not is_equal_approx(bare.x, case[1]) or bare.y != 1.0:
			_fail("a river with no width at zoom %s draws %s, want %s px in the whole ink" % [case[0], bare, case[1]])
	# The hook: the class's midpoint, the one bound, a plain width, or 0.
	var hook := {
		"both": [{"width_lo_m": 3, "width_hi_m": 5}, 4.0], "only hi": [{"width_lo_m": -32768, "width_hi_m": 15}, 15.0],
		"only lo": [{"width_lo_m": 6}, 6.0], "single": [{"width_m": 70}, 70.0], "none": [{}, 0.0], "nulls": [{"width_lo_m": -32768, "width_hi_m": -32768}, 0.0]}
	for name in hook:
		if MapNet.river_width_m(hook[name][0]) != hook[name][1]:
			_fail("river_width_m (%s) = %s, want %s" % [name, MapNet.river_width_m(hook[name][0]), hook[name][1]])
	if MapNet.river_class(0.0) != 0 or MapNet.river_class(20.0) != 1 or MapNet.river_class(300.0) != 5 or MapNet.river_class(5000.0) != MapNet.RIVER_CLASS_M.size() - 1:
		_fail("river_class does not cut 0 / 20 / 300 / 5000 m into classes 0, 1, 5 and the last")
	# The palette the map's rivers read: the class-0 column is the plain stroke, a width's column is B's.
	var host := Control.new()
	var net := MapNet.new()
	net.attach(host)
	net.build()
	net.project(Transform2D(Vector2(24, 0), Vector2(0, -24), Vector2.ZERO), 24.0, 2.0, 0.5)
	var column: Color = (net._layer("river")["image"] as Image).get_pixel(0, 0)
	var image: Image = net._layer("river")["image"]
	if absf(column.a - MapNet.water_color(0.5).a) > 0.001 or absf(image.get_pixel(0, 1).r - MapNet.width_at("river", 2.0)) > 0.001:
		_fail("a river with no width on the file is not drawn as the plain stroke in the whole ink")
	if absf(image.get_pixel(1, 0).a - MapNet.water_color(0.5).a * 0.30) > 0.001 or image.get_pixel(1, 1).r != MapNet.RIVER_FLOOR_PX:
		_fail("a 20 m river at zoom 2 is not B's floor stroke at the minimum opacity")
	host.free()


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
	var buttons: Dictionary = _legend.switches()
	if buttons.size() != MapNet.ROWS.size() + 1 or not buttons.has("cover"):
		_fail("the sheet has %d switches, want %d network rows and the ground's" % [buttons.size(), MapNet.ROWS.size()])
		return
	for id in buttons:
		if (buttons[id] as Button).button_pressed != (id != "cover"):
			_fail("row %s starts %s; every network switch starts on and Land cover off" % [id, "off" if id != "cover" else "on"])
	(buttons["railway"] as Button).button_pressed = false
	if _toggles != [["railway", false]]:
		_fail("pressing the railway switch emitted %s" % [_toggles])
	var was := GroundCover.on
	(buttons["cover"] as Button).button_pressed = true
	if not GroundCover.on or _toggles.back() != ["cover", true]:
		_fail("the Land cover switch did not set GroundCover.on and say so")
	(buttons["cover"] as Button).button_pressed = false
	GroundCover.on = was
	if _legend.switches_on() != MapNet.ROWS.size() - 1:
		_fail("the plate counts %d switches on, want %d" % [_legend.switches_on(), MapNet.ROWS.size() - 1])
	# The strip: the sources of the layers drawn, from the credit table (a stub: data/credits.json is Theo's).
	MapCredits.table = [
		{"id": "blue_marble", "credit": "BM", "layers": ["ground"]},
		{"id": "natural_earth", "credit": "NE", "layers": ["border", "lake", "river", "waterway", "road", "railway", "port", "airport"]},
		{"id": "euro_geographics", "credit": "EG", "layers": ["border", "river", "waterway", "road"]},
		{"id": "openstreetmap", "credit": "OSM", "layers": ["river"]},
		{"id": "esa_worldcover", "credit": "WC", "layers": ["landcover"]},
		{"id": "european_union", "credit": "EU", "layers": []}]
	var all_on := {"road": true, "river": true, "cover": true}
	if MapCredits.text_for(all_on) != "BM · NE · EG · WC":
		_fail("the strip with roads and cover on reads '%s'" % MapCredits.text_for(all_on))
	if MapCredits.text_for(all_on, true) != "BM · NE · EG · OSM · WC":
		_fail("the OSM credit is not in the strip when its polygons are drawn")
	# The borders are always drawn, so Natural Earth and EuroGeographics (both draw them) are always in; the wash is not.
	if MapCredits.text_for({}) != "BM · NE · EG":
		_fail("with every switch off the strip is not the photograph and the border sources: '%s'" % MapCredits.text_for({}))
	if MapCredits.text_for({"cover": true}) != "BM · NE · EG · WC":
		_fail("Land cover on does not add the WorldCover credit")
	MapCredits.table = []
	MapCredits._read = false
	var real := MapCredits.text_for({"cover": true})
	if not real.begins_with("NASA Blue Marble · Natural Earth") or not real.contains("ESA WorldCover") or real.contains("OpenStreetMap"):
		_fail("the real data/credits.json gives the strip '%s'" % real)
	var all_text := "\n".join(_texts())
	if all_text.contains("EuroGeographics"):
		_fail("the plate still carries the credit line; it left for the strip")
	if all_text.contains("OpenStreetMap"):
		_fail("the OpenStreetMap credit shows with no polygons drawn")


func _texts() -> PackedStringArray:
	var texts := PackedStringArray()
	_collect_text(_legend, texts)
	return texts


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
