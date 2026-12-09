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
const MapWater = preload("res://src/ui/map_water.gd")
const MapView = preload("res://src/ui/map_view.gd")
const MapGround = preload("res://src/ui/map_ground.gd")
const MapLegend = preload("res://src/ui/map_legend.gd")
const MapCredits = preload("res://src/ui/map_credits.gd")
const GroundCover = preload("res://src/ui/ground_cover.gd")

## What the files hold (data/network/, V5.4a): lines per layer, points per glyph.
const COUNTS := {"road": 917, "railway": 794, "waterway": 3616, "river": 916, "lake": 170}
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
	_check_river_polygons()
	_check_hand_over_edges()
	_check_repair()
	_check_lines_hand_over()
	_check_mouths()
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


## Rivers to scale, rule B (the spec's table: the Rhine, the Loire, the lower Danube at zoom 32, 384 px per degree).
## A river with no width on the file takes the floor at the minimum opacity.
func _check_rivers() -> void:
	var ppd := 12.0 * 32.0
	for case in [[300.0, 1.036, 1.0], [200.0, 0.75, 0.923], [1500.0, 5.18, 1.0], [0.0, 0.75, 0.50], [90000.0, MapNet.RIVER_MAX_PX, 1.0]]:
		var stroke := MapNet.river_stroke(case[0], ppd)
		if absf(stroke.x - case[1]) > 0.01 or absf(stroke.y - case[2]) > 0.01:
			_fail("a %s m river at zoom 32 draws %s, want %.3f px at %.3f" % [case[0], stroke, case[1], case[2]])
	# Under the floor the width never shrinks and the opacity never passes its minimum, from the planet to the ceiling.
	for ppd_try in [12.0, 24.0, 100.0, 384.0]:
		for w in [0.0, 5.0, 60.0, 400.0]:
			var s := MapNet.river_stroke(w, ppd_try)
			if s.x < MapNet.RIVER_FLOOR_PX - 0.0001 or s.y < MapNet.RIVER_MIN_OPACITY - 0.0001 or s.y > 1.0:
				_fail("a %s m river at %s px/deg draws %s, outside the floor and the minimum opacity" % [w, ppd_try, s])
	# The hook: the class's midpoint, the one bound, a plain width, or 0.
	var hook := {
		"both": [{"width_lo_m": 3, "width_hi_m": 5}, 4.0], "only hi": [{"width_lo_m": -32768, "width_hi_m": 15}, 15.0],
		"only lo": [{"width_lo_m": 6}, 6.0], "single": [{"width_m": 70}, 70.0], "none": [{}, 0.0], "nulls": [{"width_lo_m": -32768, "width_hi_m": -32768}, 0.0]}
	for name in hook:
		if MapNet.river_width_m(hook[name][0]) != hook[name][1]:
			_fail("river_width_m (%s) = %s, want %s" % [name, MapNet.river_width_m(hook[name][0]), hook[name][1]])
	if MapNet.river_class(0.0) != 0 or MapNet.river_class(20.0) != 1 or MapNet.river_class(300.0) != 5 or MapNet.river_class(5000.0) != MapNet.RIVER_CLASS_M.size() - 1:
		_fail("river_class does not cut 0 / 20 / 300 / 5000 m into classes 0, 1, 5 and the last")
	# The palette the map's rivers read: the class-0 column is the floor at the minimum opacity.
	var host := Control.new()
	var net := MapNet.new()
	net.attach(host)
	net.build()
	net.project(Transform2D(Vector2(24, 0), Vector2(0, -24), Vector2.ZERO), 24.0, 2.0, 0.5)
	var image: Image = net._layer("river")["image"]
	if absf(image.get_pixel(0, 0).a - MapNet.water_color(0.5).a * 0.50) > 0.001 or image.get_pixel(0, 1).r != MapNet.RIVER_FLOOR_PX:
		_fail("a river with no width on the file is not drawn as the floor stroke at the minimum opacity")
	host.free()


## THE HAND-OVER, per reach (legend C): a polygon takes over where its narrowest tenth is the floor
## stroke, the reach's line carries the same code and leaves, and every other line stays at 0.
func _check_river_polygons() -> void:
	for w in [217.0, 423.0, 1170.0, 3027.0]:
		var z_h: float = 0.75 * (111195.0 / 12.0) / w
		var got: float = MapNet.hand_code(w) * MapNet.HAND_STEP / 12.0
		if absf(got - z_h) > MapNet.HAND_STEP / 24.0 + 0.001:
			_fail("a %s m reach hands over at zoom %.2f, the spec says %.2f" % [w, got, z_h])
	# Past the map's closest zoom there is no hand-over to give: code 0, not a code nothing reaches.
	if MapNet.HAND_REACH_PPD != MapView.BASE_SCALE * MapView.MAX_ZOOM:
		_fail("HAND_REACH_PPD %s is not the map's closest scale %s" % [MapNet.HAND_REACH_PPD, MapView.BASE_SCALE * MapView.MAX_ZOOM])
	if MapNet.hand_code(0.0) != 0 or MapNet.hand_code(216.0) != 0 or MapNet.hand_code(1.0) != 0 or MapNet.hand_code(217.0) * MapNet.HAND_STEP != MapNet.HAND_REACH_PPD:
		_fail("hand_code: 217 m is due at the closest zoom, narrower or no width never (got %d, %d)" % [MapNet.hand_code(216.0), MapNet.hand_code(217.0)])

	var water := MapWater.build(MapNet.DIR, MapNet.hand_code)
	if water["skipped"] != 0:
		_fail("%d river polygons did not triangulate" % water["skipped"])
	# No reach loses its line with no polygon to show: it is on every level whose zooms reach its hand-over.
	var levels := [{}, {}, {}]
	var widths := {}
	var features := 0
	for file in MapWater.FILES:
		for feature in JSON.parse_string(FileAccess.get_file_as_string(MapNet.DIR + file))["features"]:
			var props: Dictionary = feature["properties"]
			features += 1
			levels[int(props["lod"]) - 1][props["reach"]] = true
			widths[props["reach"]] = float(props["w_p10_m"])
	if water["count"][0] + water["count"][1] + water["count"][2] != features:
		_fail("the polygon meshes hold %s polygons, the files %d" % [water["count"], features])
	var tops := [MapWater.LEVEL_TOPS[0], MapWater.LEVEL_TOPS[1], 32.0]
	var gaps := 0
	for reach in widths:
		for level in 3:
			if MapNet.hand_code(widths[reach]) * MapNet.HAND_STEP <= 12.0 * tops[level] and not levels[level].has(reach):
				gaps += 1
	if gaps != 0:
		_fail("%d times a reach is due at a level that has no polygon for it" % gaps)

	var host := Control.new()
	var net := MapNet.new()
	net.attach(host)
	net.build()
	var lines := {}  ## hand code -> true, off the river line mesh
	var mesh := net.mesh_of("river")
	for surface in mesh.get_surface_count():
		for c: Color in mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]:
			lines[roundi(c.g * 255.0)] = true
	var want := {0: true}
	for feature in JSON.parse_string(FileAccess.get_file_as_string(MapNet.DIR + "rivers_ne.geojson"))["features"]:
		var reach := String(feature["properties"].get("reach", ""))
		if widths.has(reach):
			want[MapNet.hand_code(widths[reach])] = true
	if want.size() < 2 or lines.size() != want.size() or not lines.has_all(want.keys()):
		_fail("the river lines carry hand codes %s, want %s" % [lines.keys(), want.keys()])

	# ONE LEVEL a zoom, over the lines and under the waterways, on the River switch.
	var t := Transform2D(Vector2(36, 0), Vector2(0, -36), Vector2.ZERO)
	var node := net.layer_node("river_poly")
	for case in [[3.0, 0], [4.0, 0], [8.0, 1], [12.0, 1], [20.0, 2]]:
		net.project(t, 12.0 * case[0], case[0], 1.0)
		if not node.visible or net.mesh_of("river_poly") != net._water["meshes"][case[1]]:
			_fail("zoom %s does not draw polygon level %d" % [case[0], case[1] + 1])
	if not (net.layer_node("river").get_index() < node.get_index() and node.get_index() < net.layer_node("waterway").get_index()):
		_fail("the river polygons are not between the river lines and the waterways")
	for param in ["px_per_deg", "hand_step"]:
		var value = node.material.get_shader_parameter(param)
		if value == null or value != net.layer_node("river").material.get_shader_parameter(param):
			_fail("line and polygon read a different %s: their hand-over would not be one threshold" % param)
	net.set_row("river", false)
	net.project(t, 96.0, 8.0, 1.0)
	if node.visible:
		_fail("the River switch leaves the polygons drawn")

	# THE SAME WATER: the polygon asks MapNet.water_color, as the lake does (the lake takes its wash: half over the photograph, full on the paper).
	for ground in [0.0, 1.0]:
		net.project(t, 96.0, 8.0 + ground, ground)
		var poly: Color = (net._layer("river_poly")["image"] as Image).get_pixel(0, 0)
		var lake: Color = (net._layer("lake")["image"] as Image).get_pixel(0, 0)
		var ink := MapNet.water_color(ground)
		if not poly.is_equal_approx(ink) or not lake.is_equal_approx(Color(ink, ink.a * MapNet.lake_share(ground))):
			_fail("ground %s: polygon %s and lake %s are not water_color %s" % [ground, poly, lake, ink])
	# The wash rises with the paper: half at ground 0, the polygon's own strength at 1, never past it.
	if not is_equal_approx(MapNet.lake_share(0.0), MapNet.LAKE_SHARE) or not is_equal_approx(MapNet.lake_share(1.0), 1.0):
		_fail("the lake's wash is not half on the photograph and full on the paper: %s, %s" % [MapNet.lake_share(0.0), MapNet.lake_share(1.0)])
	var mid := (MapNet.INK_FROM + MapNet.INK_TO) / 2.0
	if MapNet.lake_share(mid) <= MapNet.lake_share(MapNet.INK_FROM) or MapNet.lake_share(mid) >= MapNet.lake_share(MapNet.INK_TO):
		_fail("the lake's wash does not rise with the ink's blend between INK_FROM and INK_TO")
	host.free()


## A REACH LEAVES ITS LINE ONLY FOR A WHOLE POLYGON: one finest part that will not triangulate
## keeps the line, and a reach too narrow to be due at any zoom draws no polygon over it.
func _check_hand_over_edges() -> void:
	var dir := "user://map_net_hand/"
	DirAccess.make_dir_recursive_absolute(dir)
	var good := [[[0.0, 0.0], [0.1, 0.0], [0.1, 0.1], [0.0, 0.1], [0.0, 0.0]]]
	var bad := [[[0.0, 0.0], [0.1, 0.0], [0.0, 0.0]]]
	var features: Array = []
	for row: Array in [["split", 300.0, good], ["split", 300.0, bad], ["whole", 300.0, good], ["narrow", 100.0, good]]:
		features.append({"properties": {"reach": row[0], "w_p10_m": row[1], "lod": 3}, "geometry": {"type": "Polygon", "coordinates": row[2]}})
	for k in MapWater.FILES.size():
		FileAccess.open(dir + MapWater.FILES[k], FileAccess.WRITE).store_string(JSON.stringify({"features": features if k == 0 else []}))
	var water := MapWater.build(dir, MapNet.hand_code)
	for file: String in MapWater.FILES:
		DirAccess.remove_absolute(dir + file)
	DirAccess.remove_absolute(dir)
	if water["hand"] != {"whole": MapNet.hand_code(300.0)}:
		_fail("hand-over %s: only the reach whose polygons all built may leave its line" % water["hand"])
	if water["skipped"] != 1 or water["count"][2] != 2:
		_fail("the synthetic set drew %d and skipped %d, want 2 (not the narrow one) and 1" % [water["count"][2], water["skipped"]])


## A SELF-CROSSING RING KEEPS ITS WATER: both lobes of a bow-tie, and the body (not only the
## hole) of a ring whose loop closes inside itself.
func _check_repair() -> void:
	var at := Vector2(10.0, 45.0)
	for case: Array in [
			["bow-tie", [Vector2(0, 0), Vector2(10, 10), Vector2(10, 0), Vector2(0, 10)], 50.0, 50.0],
			["looped", [Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10), Vector2(0, 1), Vector2(3, 3), Vector2(7, 3), Vector2(7, 7), Vector2(3, 7), Vector2(0, -1)], 99.4, 99.4]]:
		var ring := PackedVector2Array()
		for p: Vector2 in case[1]:
			ring.append(at + p / 1000.0)
		var area := 0.0
		for part: Array in MapWater.triangulated(ring):
			for t in range(0, part[1].size(), 3):
				var a: Vector2 = part[0][part[1][t]]
				area += absf((part[0][part[1][t + 1]] - a).cross(part[0][part[1][t + 2]] - a)) * 0.5 * 1e6
		if area < case[2] * 0.98 or area > case[3] * 1.02:
			_fail("the repaired %s has area %.2f, want %.0f to %.0f" % [case[0], area, case[2], case[3]])


## THE LINE THAT LEAVES IS THE RIGHT ONE, AT FULL INK: every code sits on its own reach's line,
## whose class is by then at least the polygon's width (Design, #548: no pop). The two shaders
## test that code from opposite sides; headless draws nothing, so their text is the pin.
func _check_lines_hand_over() -> void:
	var hand: Dictionary = MapWater.build(MapNet.DIR, MapNet.hand_code)["hand"]
	var at := {}  ## data point -> {the codes the lines through it may carry}
	for feature in JSON.parse_string(FileAccess.get_file_as_string(MapNet.DIR + "rivers_ne.geojson"))["features"]:
		var geometry: Dictionary = feature["geometry"]
		for line in (geometry["coordinates"] if geometry["type"] == "MultiLineString" else [geometry["coordinates"]]):
			for p: Vector2 in MapWater.points(line):
				at.get_or_add(p, {})[int(hand.get(String(feature["properties"].get("reach", "")), 0))] = true
	var net := MapNet.new()
	net.build()
	var mesh := net.mesh_of("river")
	var wrong := 0
	var faint := 0
	var kept := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var verts: PackedVector2Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in verts.size():
			var code := roundi(colors[i].g * 255.0)
			if code == 0:
				if at.has(verts[i]) and not at[verts[i]].has(0):
					kept += 1
				continue
			if at.has(verts[i]) and not at[verts[i]].has(code):
				wrong += 1
			if MapNet.river_stroke(MapNet.RIVER_CLASS_M[roundi(colors[i].r * 255.0)], code * MapNet.HAND_STEP).y < 0.6:
				faint += 1
	if wrong != 0:
		_fail("%d line vertices carry another reach's hand code" % wrong)
	if faint != 0:
		_fail("%d line vertices are under 0.6 ink where their polygon takes over: a pop" % faint)
	if kept == 0:
		_fail("no handed line keeps a mouth on a lake: the Dnipro stops short of the Kyiv reservoir again")
	for pin: Array in [["map_net.gdshader", "px_per_deg >= hand"], ["map_net_water.gdshader", "px_per_deg < round(COLOR.g * 255.0) * hand_step"]]:
		if not FileAccess.get_file_as_string("res://src/ui/" + pin[0]).contains(pin[1]):
			_fail("%s no longer tests '%s': line and polygon would not swap at one zoom" % pin)


## A LINE ENDING ON A LAKE KEEPS ITS STRETCH TO THE BANK, from either end; the rest leaves.
func _check_mouths() -> void:
	var lake := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var bank := PackedVector2Array([Vector2(0.4, 1.2), Vector2(0.6, 1.2), Vector2(0.6, 3), Vector2(0.4, 3)])
	var line := PackedVector2Array([Vector2(0.5, 0.99), Vector2(0.5, 2.0)])
	var back := line.duplicate()
	back.reverse()
	for pts: PackedVector2Array in [line, back]:
		var kept := PackedVector2Array()
		var gone := PackedVector2Array()
		for part: Array in MapWater.split_mouths(pts, MapWater.boxed([bank]), MapWater.boxed([lake])):
			(gone if part[1] else kept).append_array(part[0])
		if kept.is_empty() or gone.is_empty() or not (kept.has(Vector2(0.5, 0.99)) and gone.has(Vector2(0.5, 2.0))):
			_fail("a line off a lake split into kept %s, handed %s" % [kept, gone])
		elif absf(Array(kept).map(func(v: Vector2): return v.y).max() - 1.2) > 0.002:
			_fail("the mouth ends at %s, not at the bank (y 1.2)" % [kept])
	var dry: Array = MapWater.split_mouths(PackedVector2Array([Vector2(5, 1), Vector2(5, 2)]), MapWater.boxed([bank]), MapWater.boxed([lake]))
	if dry.size() != 1 or not dry[0][1]:
		_fail("a line that ends on no lake was cut: %s" % [dry])
	var short: Array = MapWater.split_mouths(PackedVector2Array([Vector2(0.5, 0.99), Vector2(0.5, 1.1)]), MapWater.boxed([bank]), MapWater.boxed([lake]))
	if short.size() != 1 or short[0][1]:
		_fail("a line that never meets its polygon must stay a line: %s" % [short])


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
	var ring := MapWater.bridged([square.call(0.0, 0.0, 10.0), square.call(4.0, 4.0, 2.0)])
	if absf(_area(ring) - 96.0) > 0.001:
		_fail("a square with a 2x2 hole triangulates to area %f, want 96" % _area(ring))
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/network/lakes_ne.geojson"))
	var holed := 0
	for feature in parsed["features"]:
		var coords: Array = feature["geometry"]["coordinates"]
		if coords.size() < 2:
			continue
		holed += 1
		var want := absf(_shoelace(MapWater.points(coords[0])))
		for k in range(1, coords.size()):
			want -= absf(_shoelace(MapWater.points(coords[k])))
		var got := _area(MapWater.bridged(coords))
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
	# The river switch draws the OSM polygons, so ODbL's credit comes with it.
	if MapCredits.text_for(all_on) != "BM · NE · EG · OSM · WC":
		_fail("the strip with roads, rivers and cover on reads '%s'" % MapCredits.text_for(all_on))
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
	if not MapCredits.text_for({"river": true}).contains("OpenStreetMap"):
		_fail("the rivers are on and the strip does not credit OpenStreetMap")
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
