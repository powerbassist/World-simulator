extends SceneTree

## Headless test: godot --headless --script res://tests/test_map_view.gd
## Non-zero exit on any failure.
##
## Loads the actual main scene, same shape test_law_panel.gd and
## test_election_panel.gd use. Driven a frame at a time because a Control
## outside the scene tree has not run _ready() and signals don't emit -- see
## docs/engine-decision.md.

const MapLayers = preload("res://src/ui/map_layers.gd")
const Diplomacy = preload("res://src/sim/diplomacy.gd")
const Motion = preload("res://src/ui/motion.gd")
const Roster = preload("res://src/core/roster.gd")

var _failures: Array[String] = []
var _main
var _frame := 0
var _stage: int = 0
var _layer_stage: int = 0
var _layer_gens: Dictionary = {}
var _layer_played := ""
var _layer_home: Array = []
var _layer_home_gen := 0
var _layer_origin := Vector2.ZERO
var _hover_target := ""


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 2:
		return false  # let the scene's _ready() run

	if _frame == 2:
		_run()

	# V3.4's staged checks hold the report back until each has had its own
	# settled frame; a run that never built a map view has nothing to stage and
	# has already recorded that failure in _run().
	if _main._map_view == null or (_check_roads_staged() and _check_layers_staged()):
		_finish()
	return false


func _run() -> void:
	if _main._state == null:
		_fail("main scene did not build a GameState")
		return
	if _main._map_view == null:
		_fail("main scene did not build a map view")
		return
	if _main._nation_panel == null:
		_fail("main scene did not build a nation panel")
		return

	var loader = _main._loader
	var map = _main._map_view

	_check_geometry(loader)
	_check_world_geometry(loader, map)
	_check_raster(map)
	_check_ground_band(map)
	_check_border_kinds(loader, map)
	_check_projected_layers(map)
	_check_outline_lod(map)
	_check_city_labels(map)
	_check_nation_names_survive(map)
	_check_hover_label_reserved(map)
	_check_projection_and_hit_test(map)
	_check_outline_hover(map)
	_check_pan_zoom(map)
	_check_camera(map)
	_check_layer_state(map)
	_check_click_opens_panel_with_live_values(map)
	_check_roads_take_no_clicks()
	_check_draw_order_and_labels()
	_check_legend_key_samples()


## B6, read from source the way _check_roads_take_no_clicks() reads: draw order
## is a literal sequence in _draw() and a headless suite cannot photograph it.
## Labels must ride ABOVE the city crosses (a brass cross over near-white text
## buried the name) and BELOW the interactive pins, which stay last.
func _check_draw_order_and_labels() -> void:
	var text := FileAccess.get_file_as_string("res://src/ui/map_view.gd")
	var draw_start := text.find("func _draw()")
	var draw_stop := text.find("\nfunc ", draw_start + 1)
	var body := text.substr(draw_start, draw_stop - draw_start)
	var cities := body.find("_draw_cities()")
	var labels := body.find("_draw_labels()")
	var markers := body.find("_draw_markers()")
	if cities < 0 or labels < 0 or markers < 0:
		_fail("_draw() is missing one of the cities/labels/markers passes")
		return
	if labels <= cities:
		_fail("_draw_labels() must come AFTER _draw_cities() -- the crosses drew over the country names (B6)")
	if markers <= labels:
		_fail("_draw_markers() must stay LAST -- interactive pins stay on top of text")
	# The contrast half of B6 lives in _draw_labels(): the near-white labels now
	# carry a draw_string_outline halo, and the 1px offset shadow it replaced is
	# gone (outline + shadow would double-darken every glyph edge).
	var labels_start := text.find("func _draw_labels()")
	var labels_stop := text.find("\nfunc ", labels_start + 1)
	var labels_body := text.substr(labels_start, labels_stop - labels_start)
	if not labels_body.contains("draw_string_outline"):
		_fail("_draw_labels() does not draw a draw_string_outline halo")
	if labels_body.contains("+ Vector2.ONE"):
		_fail("_draw_labels() still draws the old 1px offset shadow alongside the outline")


## V5.4b: the Map details sheet takes its samples from MapNet, the map's own
## colours, one switch per row, and the legend forwards the switch. Read from source; the samples draw
## inside a lambda a headless suite cannot inspect on a built control.
func _check_legend_key_samples() -> void:
	var text := FileAccess.get_file_as_string("res://src/ui/map_details_sheet.gd")
	var start := text.find("func _draw_sample")
	var stop := text.find("\nfunc ", start + 1)
	var body := text.substr(start, stop - start if stop > start else -1)
	if body.contains("MapNetwork") or not body.contains("MapNet.land_color") or not body.contains("MapNet.water_color"):
		_fail("the legend's network samples do not draw the map's own MapNet colours")
	if not FileAccess.get_file_as_string("res://src/ui/map_legend.gd").contains("network_toggled.emit"):
		_fail("a network row has no switch")


func _check_geometry(loader) -> void:
	if loader.geo_features.size() != loader.nations.size():
		_fail("expected geometry for %d features, loaded %d" % [loader.nations.size(), loader.geo_features.size()])
	for id in loader.nations.keys():
		var n = loader.nations[id]
		var polys: Array = loader.geo_features.get(n.geo_id, [])
		if polys.is_empty():
			_fail("%s: no polygons loaded for geo_id '%s'" % [id, n.geo_id])
			continue
		for ring in polys:
			if ring.size() < 3:
				_fail("%s: an outer ring has fewer than 3 points" % id)


## U5b's backdrop. The assertion that matters is the *negative* one: a country the
## game does not simulate must hit-test to nothing, which is what makes "the edge
## of the game is visible without a click that leads nowhere" true rather than
## aspirational.
func _check_world_geometry(loader, map) -> void:
	if loader.world_features.is_empty():
		_fail("no world features loaded -- data/geo/world.geojson missing or unparsed")
		return
	if loader.world_features.size() < 100:
		_fail("only %d world features loaded, expected well over 100" % loader.world_features.size())

	for id in loader.nations.keys():
		var geo_id: String = loader.nations[id].geo_id
		if loader.world_features.has(geo_id):
			_fail("%s is in both europe.geojson and world.geojson; it would be drawn twice" % geo_id)

	# Kaliningrad. Inside Russia's exclave, which the game renders and does not
	# simulate. (This point was Warsaw through the ten-nation era and Oslo from
	# V3.3; each roster growth made the old probe a nation, and V4.11's
	# neighbourhood took Norway. The exclave is the strongest negative case left:
	# on screen at the opening fit and walled in by POL and LTU, so a hit-test
	# that leaked a neighbour's ring across the border would fire here.)
	var outside: Vector2 = map._lonlat_to_screen(20.51, 54.71)
	var hit: String = map.nation_at_screen_point(outside)
	if hit != "":
		_fail("a point inside a non-simulated country hit-tested as '%s'" % hit)

	# Every nation the labels name must be one of the ten.
	for id in map._labels.keys():
		if not loader.nations.has(id):
			_fail("map labels a nation that is not in the roster: '%s'" % id)
	if map._labels.size() != loader.nations.size():
		_fail("expected a label point for all %d nations, got %d" % [loader.nations.size(), map._labels.size()])


## The fresh-clone check, and the reason map_raster.gd decodes bytes rather than
## calling load(). A load()-based raster passes in the editor and fails here.
func _check_raster(map) -> void:
	if map._texture == null:
		_fail("map raster did not load -- assets/map/ missing, or loaded via load() instead of from bytes")
		return
	if map._texture.get_width() < 1000:
		_fail("map raster is %d px wide, far below the shipped asset" % map._texture.get_width())


## V4.10a. The ground takes over by the derived band and only by it: none at the
## furthest zoom out, all of it at max zoom, and none at all when the asset is
## missing -- which is the whole fresh-clone fallback, and a ground_alpha() that
## stayed positive with no texture would hand draw_texture_rect a null.
func _check_ground_band(map) -> void:
	var zoom_before: float = map._zoom
	map._zoom = map.min_zoom()
	if map.ground_alpha() != 0.0:
		_fail("ground shows at the furthest zoom out: alpha %f" % map.ground_alpha())
	map._zoom = map.MAX_ZOOM
	if map._ground == null:
		_fail("map view did not take the ground texture in setup()")
	elif map.ground_alpha() != 1.0:
		_fail("ground not fully drawn at max zoom: alpha %f" % map.ground_alpha())
	var ground = map._ground
	map._ground = null
	if map.ground_alpha() != 0.0:
		_fail("ground_alpha() is %f with no ground texture" % map.ground_alpha())
	map._ground = ground
	map._zoom = zoom_before


## V4.10b. Borders weighted by kind, the third key the roster grade (author's
## call): the table has exactly the four kinds, their widths are a hierarchy a
## player can read (playable heaviest, the regional hairline lightest), and every
## nation's kind IS its derived grade -- a stored copy would drift from Roster.
func _check_border_kinds(loader, map) -> void:
	var kinds: Array = map.BORDER_KINDS.keys()
	kinds.sort()
	if kinds != ["outline", "playable", "regional", "simulated"]:
		_fail("BORDER_KINDS keys are %s" % [kinds])
		return
	var w := func(k: String) -> float: return float(map.BORDER_KINDS[k]["width"])
	if not (w.call("playable") > w.call("simulated") and w.call("simulated") > w.call("outline") and w.call("outline") > w.call("regional")):
		_fail("border widths are not a hierarchy: %s" % [map.BORDER_KINDS])
	for id in loader.nations.keys():
		if map.border_kind_of(String(id)) != Roster.grade(loader, String(id)):
			_fail("%s strokes as %s, its grade is %s" % [id, map.border_kind_of(String(id)), Roster.grade(loader, String(id))])
			return
	for id in loader.outlines.keys():
		if map.border_kind_of(String(id)) != "outline":
			_fail("outline %s strokes as %s" % [id, map.border_kind_of(String(id))])
			return
	# The stroke follows the ground: photo colour at globe view, ink at depth.
	var z: float = map._zoom
	map._zoom = map.min_zoom()
	var photo: Color = map.border_color("playable")
	map._zoom = map.MAX_ZOOM
	var paper: Color = map.border_color("playable")
	map._zoom = z
	if not photo.is_equal_approx(map.BORDER_KINDS["playable"]["photo"]) or (map._ground != null and not paper.is_equal_approx(map.BORDER_KINDS["playable"]["paper"])):
		_fail("border colour does not follow the ground band: %s / %s" % [photo, paper])


## V4.10c. The projected layers: four children (eleven since V5.4b) behind the map's own draw, in
## the old single pass's order, and a palette that holds every roster nation's
## fill as drawn, exactly (float texels), and a fill mesh no live ring was
## dropped from.
func _check_projected_layers(map) -> void:
	var names: Array = []
	for child in map.get_children():
		if child is Node2D and child.show_behind_parent:
			names.append(String(child.name))
	# V5.4b: the network's seven layers follow the roster's fills, under every mark; the roster's lines
	# sit over the lakes (a border across a lake, #555) and under the rivers; the home outline sits after
	# the water ones and before the roads.
	if names != ["RasterLayer", "GroundLayer", "WorldLines", "RosterFills", "Net_lake", "RosterLines", "Net_river", "Net_river_poly", "Net_waterway", "HomeOutline", "Net_road", "Net_railway", "Net_port", "Net_airport"]:
		_fail("projected layers are %s, expected raster, ground, world lines, fills, then the lakes, the roster lines, then the network rivers to airports with HomeOutline between the waterways and the roads" % [names])
	if map._fill_mesh == null:
		_fail("the roster built no fill mesh")
	if map._fill_skipped != 0:
		_fail("%d roster rings failed to triangulate in lon/lat -- they draw no fill" % map._fill_skipped)
	if not (map._fill_node.material is ShaderMaterial):
		_fail("the fill layer carries no materials shader")
	map.set_layer(MapLayers.RELATIONS)
	map._sync_fill_palette()
	var fills: Dictionary = map._shown_fills(map.viewer_id())
	for i in map._palette_ids.size():
		var id: String = map._palette_ids[i]
		var texel: Color = map._palette_image.get_pixel(i, 0)
		var want: Color = fills[id]
		if not texel.is_equal_approx(want):
			_fail("palette texel for %s is %s, its fill is %s" % [id, texel, want])
			break
	map.set_layer(MapLayers.POLITICAL)
	map._sync_fill_palette()


## V4.10c, THE LEVER, asserted as behaviour rather than by a frame time: a pan
## MOVES the projected layers (their transform) and re-records none of them;
## neither does a zoom or a hover -- the lines' colour and width are palette
## texels the shader reads, so a hover is a texel, not a re-record. The raster
## re-records with every frame.
func _check_layers_staged() -> bool:
	var map = _main._map_view
	match _layer_stage:
		0:
			map.set_zoom_for_test(3.0)
			map.center_on_lonlat(10.0, 50.0)
			_layer_stage = 1
		1:
			_layer_gens = _gens(map)
			_layer_origin = map._fill_node.transform.origin
			map.pan_by(Vector2(40.0, 0.0))
			_layer_stage = 2
		2:
			var g := _gens(map)
			if map._fill_node.transform.origin.is_equal_approx(_layer_origin):
				_fail("a pan did not move the fill layer's transform")
			for layer in ["fills", "lines", "world"]:
				if g[layer] != _layer_gens[layer]:
					_fail("a pan re-recorded the %s layer (%d -> %d)" % [layer, _layer_gens[layer], g[layer]])
			if g["raster"] <= _layer_gens["raster"]:
				_fail("a pan did not re-record the raster layer")
			_layer_gens = g
			map.set_zoom_for_test(3.5)
			_layer_stage = 3
		3:
			var g := _gens(map)
			for layer in ["fills", "lines", "world"]:
				if g[layer] != _layer_gens[layer]:
					_fail("a zoom re-recorded the %s layer" % layer)
			_layer_gens = g
			_hover_target = "DEU" if map.viewer_id() != "DEU" else "FRA"
			map._hovered_id = _hover_target
			map.queue_redraw()
			_layer_stage = 4
		4:
			var g := _gens(map)
			for layer in ["fills", "lines", "world"]:
				if g[layer] != _layer_gens[layer]:
					_fail("a hover re-recorded the %s layer" % layer)
			var n: int = map._palette_ids.find(_hover_target)
			var width: float = map._roster_line_image.get_pixel(n, 1).r
			if not is_equal_approx(width, map.HOVER_WIDTH):
				_fail("the hovered nation's line width texel is %.2f, not HOVER_WIDTH" % width)
			var home: int = map._palette_ids.find(map.viewer_id())
			if not map._roster_line_image.get_pixel(home, 0).is_equal_approx(map.UiTheme.accent()):
				_fail("the home nation's line texel is not the accent")
			map._hovered_id = ""
			map.set_zoom_for_test(2.0)
			_layer_stage = 5
		5:
			_check_outline_shown(map, 2.0)
			_layer_home = map._outline._home_meshes.duplicate()
			map.set_zoom_for_test(map.MAX_ZOOM)
			_layer_stage = 6
		6:
			_check_outline_shown(map, map.MAX_ZOOM)
			if _layer_home.size() != map._outline.nodes.size() or map._outline._home_meshes != _layer_home:
				_fail("crossing a band edge built the home line again")
			_layer_home_gen = map._outline.home_nodes[-1].generation
			var played: String = map._state.player_nation_id
			map._state.player_nation_id = "DEU"
			map.queue_redraw()
			_layer_played = played
			_layer_stage = 7
		7:
			if map._outline.home_index() != map._palette_ids.find("DEU"):
				_fail("the home line did not follow the viewer to DEU")
			if map._outline._home_meshes == _layer_home or map._outline.home_nodes[-1].generation <= _layer_home_gen:
				_fail("the new viewer's home line was never drawn")
			map._state.player_nation_id = _layer_played
			map.queue_redraw()
			return true
	return false


func _check_outline_shown(map, zoom: float) -> void:
	var band: int = map._outline.band_of(zoom)
	for b in map._outline.nodes.size():
		if map._outline.nodes[b].visible != (b == band) or map._outline.home_nodes[b].visible != (b == band):
			_fail("at zoom %.1f band %d of the outline or the home line has the wrong visibility" % [zoom, b])
	if not map._outline.home.visible or map._outline.home.transform != map._lines_node.transform:
		_fail("at zoom %.1f the home line is hidden or off the camera" % zoom)
	if map._outline.home_index() != map._palette_ids.find(map.viewer_id()):
		_fail("the home line is not the viewer's")


func _gens(map) -> Dictionary:
	return {
		"raster": map._raster_node.generation,
		"world": map._world_node.generation,
		"fills": map._fill_node.generation,
		"lines": map._lines_node.generation,
	}


## The national strokes by zoom band (map_outline_lod.gd): fewer vertices from far away, the
## file's own rings -- the region edges, test_national_outline.gd -- at depth, a shared border
## the same line from both sides, and the home line drawn again above the water.
func _check_outline_lod(map) -> void:
	var lod = map._outline
	var ids: Array = map._palette_ids
	var fra: int = ids.find("FRA")
	var full: int = lod.band_of(map.MAX_ZOOM)
	var far: int = lod.band_of(2.0)
	if lod.rings[full][fra] != map._polygons["FRA"]:
		_fail("at max zoom France's outline is not the file's own rings")
	var whole := _points(lod.rings[full][fra])
	var thin := _points(lod.rings[far][fra])
	if thin >= whole * 0.6 or thin < 100:
		_fail("at zoom 2 France's outline has %d of %d vertices" % [thin, whole])
	# A shared vertex one side keeps, every other side keeps too: no doubled border.
	var kept_at: Array = lod.rings[far].map(_point_set)
	# Only the rings still drawn far out: one too small to see has no line to double.
	var whole_at: Array = []
	for n in ids.size():
		whole_at.append(_point_set(lod.rings[full][n].filter(func(ring: PackedVector2Array) -> bool:
			var inside := 0
			for p in ring:
				inside += 1 if kept_at[n].has(p) else 0
			return inside >= 3)))
	var shared := 0
	var lone := 0
	for n in ids.size():
		for p in kept_at[n]:
			for m in ids.size():
				if m != n and whole_at[m].has(p):
					shared += 1
					if not kept_at[m].has(p):
						lone += 1
	if lone > 0 or shared < 100:
		_fail("shared borders at zoom 2: %d of %d kept vertices are on one side only" % [lone, shared])
	for n in ids.size():
		if lod.rings[0][n].is_empty():
			_fail("%s has no outline at all at the far band" % ids[n])
	_check_outline_keeps(map, lod)


## Which rings are stroked is decided by the size they have in the file: per band, exactly the
## rings MIN_RING_PX wide at the band's top, and each still as wide as it is there.
func _check_outline_keeps(map, lod) -> void:
	var skipped := 0
	for b in lod.BANDS.size():
		var min_deg: float = lod.MIN_RING_PX / (map.BASE_SCALE * float(lod.BANDS[b][0]))
		var wrong := 0
		for n in map._palette_ids.size():
			var file: Array = lod.rings[lod.BANDS.size()][n].map(_box)
			var want: Array = file.filter(func(box: Rect2) -> bool: return maxf(box.size.x, box.size.y) >= min_deg)
			skipped += file.size() - want.size()
			var got: Array = lod.rings[b][n].map(_box)
			# To 0.001 deg: float sums, and MapFillMesh._clean drops points that all but coincide.
			var same := got.size() == want.size()
			for i in mini(got.size(), want.size()):
				same = same and (got[i].position - want[i].position).length() < 0.001 and (got[i].end - want[i].end).length() < 0.001
			if not same:
				wrong += 1
		if wrong > 0:
			_fail("band %d: %d nations do not stroke their rings of %.3f deg and over, at full width" % [b, wrong, min_deg])
	if skipped == 0:
		_fail("no ring is small enough to be skipped")
	var speck := PackedVector2Array([Vector2(0, 0), Vector2(0.01, 0), Vector2(0.01, 0.01)])
	if lod._thinned([speck], 0.05, 1.0, {}).size() != 1:
		_fail("a nation made of one speck has no outline")


func _box(ring: PackedVector2Array) -> Rect2:
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	return box


func _points(rings: Array) -> int:
	var n := 0
	for ring: PackedVector2Array in rings:
		n += ring.size()
	return n


func _point_set(rings: Array) -> Dictionary:
	var out := {}
	for ring: PackedVector2Array in rings:
		for p in ring:
			out[p] = true
	return out


## V4.10b. City names at depth. Over Paris at max zoom the placer must name
## cities (a label pass that silently placed nothing is the failure no frame
## counter shows), never overlap two names, and never name the hovered city
## twice -- its hover label (name, population, unrest) is the one it gets.
func _check_city_labels(map) -> void:
	var zoom_before: float = map._zoom
	var pan_before: Vector2 = map._pan_offset
	var hovered_before: String = map._hovered_city
	map._zoom = map.MAX_ZOOM
	map.center_on_lonlat(2.35, 48.86)
	var placed: Array = map._place_labels()
	var city_id := ""
	for p in placed:
		if String(p["id"]).begins_with("city:"):
			city_id = String(p["id"]).trim_prefix("city:")
			break
	if city_id == "":
		_fail("no city name placed over Paris at max zoom")
	else:
		for i in placed.size():
			for j in range(i + 1, placed.size()):
				if (placed[i]["rect"] as Rect2).intersects(placed[j]["rect"]):
					_fail("labels overlap: %s and %s" % [placed[i]["id"], placed[j]["id"]])
		map._hovered_city = city_id
		for p in map._place_labels():
			if String(p["id"]) == "city:" + city_id:
				_fail("the hovered city %s also got a permanent label" % city_id)
	map._hovered_city = hovered_before
	map._pan_offset = pan_before
	map._zoom = zoom_before


## V4.10b review pass 1. A nation's name is centred on one point and has no
## other anchor, so if a capital's ring or a big city's cross may block it, half
## the roster loses its name at the opening fit (Spain to Madrid, Poland to Lodz)
## -- names every earlier version drew. Every roster nation whose label point is
## on screen must be named, at the opening fit and at max zoom over Paris.
func _check_nation_names_survive(map) -> void:
	var zoom_before: float = map._zoom
	var pan_before: Vector2 = map._pan_offset
	for z in [2.08, map.MAX_ZOOM]:
		map._zoom = z
		map.center_on_lonlat(2.35, 48.86)
		var named := {}
		for p in map._place_labels():
			named[String(p["id"])] = true
		var view := Rect2(Vector2.ZERO, map.size).grow(-40.0)
		for id in map._labels.keys():
			var lonlat: Vector2 = map._labels[id]["pos"]
			if view.has_point(map._lonlat_to_screen(lonlat.x, lonlat.y)) and not named.has("nation:%s" % id):
				_fail("at zoom %.2f the on-screen nation %s lost its name" % [z, id])
	map._pan_offset = pan_before
	map._zoom = zoom_before


## V4.10b review pass 1. The hovered city's full label (name, population, unrest)
## is the text the player pointed at; no permanent name may be placed over it.
func _check_hover_label_reserved(map) -> void:
	var zoom_before: float = map._zoom
	var pan_before: Vector2 = map._pan_offset
	var hovered_before: String = map._hovered_city
	map._zoom = map.MAX_ZOOM
	map.center_on_lonlat(7.0, 51.4)
	# A tier-3 city in the thick of the Ruhr: its hover label is wide and its
	# neighbours are named.
	var target := ""
	var view := Rect2(Vector2.ZERO, map.size).grow(-200.0)
	for city in map._cities:
		var lonlat: Vector2 = city["lonlat"]
		if int(city.get("tier", 3)) == 3 and view.has_point(map._lonlat_to_screen(lonlat.x, lonlat.y)):
			target = String(city["city_id"])
			break
	if target == "":
		_fail("no tier-3 city on screen over the Ruhr to hover")
	else:
		map._hovered_city = target
		var hover_rect: Rect2 = map._hover_label_rect()
		if hover_rect.size.x <= 0.0:
			_fail("no hover label rect for hovered city %s" % target)
		for p in map._place_labels():
			if (p["rect"] as Rect2).intersects(hover_rect):
				_fail("%s is placed over the hover label of %s" % [p["id"], target])
				break
	map._hovered_city = hovered_before
	map._pan_offset = pan_before
	map._zoom = zoom_before


func _check_projection_and_hit_test(map) -> void:
	var polys: Array = map._polygons.get("FRA", [])
	if polys.is_empty():
		_fail("no polygon loaded for FRA, cannot test hit-testing")
		return

	var ring: PackedVector2Array = polys[0]
	var centroid := Vector2.ZERO
	for p in ring:
		centroid += p
	centroid /= ring.size()

	# The centroid of a ring is not guaranteed to be inside a concave shape,
	# but France's mainland outline is convex enough near its centre for this
	# to hold -- confirmed empirically rather than asserted geometrically.
	var screen_point: Vector2 = map._lonlat_to_screen(centroid.x, centroid.y)
	var hit: String = map.nation_at_screen_point(screen_point)
	if hit != "FRA":
		_fail("expected FRA's own centroid to hit-test as FRA, got '%s'" % hit)

	var far_away := Vector2(-100000, -100000)
	var miss: String = map.nation_at_screen_point(far_away)
	if miss != "":
		_fail("expected a point far outside every polygon to hit nothing, got '%s'" % miss)

	# V3.3's bbox pre-reject must be behaviour-invisible: a lon/lat grid over
	# the roster's full extent, tested against a naive full scan of the same
	# polygons, agrees everywhere or the reject is answering a different
	# question than the rings are.
	var grid_hits := 0
	var lon := -12.0
	while lon <= 35.0:
		var lat := 34.0
		while lat <= 71.0:
			var pt := Vector2(lon, lat)
			var rejected: String = map._nation_at_lonlat(pt)
			var naive := ""
			for id in map._polygons.keys():
				if naive != "":
					break
				for naive_ring: PackedVector2Array in map._polygons[id]:
					# A ring's own box guards the engine's ray cast: its parity flips when the
					# ray runs through a vertex, and at 13.00,42.50 it reports Croatia's main
					# ring (box 13.49..19.45, 42.94..46.54) as holding a point in Abruzzo.
					if naive_ring.size() >= 3 and _ring_box(naive_ring).has_point(pt) and Geometry2D.is_point_in_polygon(pt, naive_ring):
						naive = id
						break
			if rejected != naive:
				_fail("bbox pre-reject disagrees with a full scan at %.2f,%.2f: '%s' vs '%s'" % [lon, lat, rejected, naive])
			if rejected != "":
				grid_hits += 1
			lat += 0.5
		lon += 0.5
	if grid_hits < 29:
		_fail("grid found only %d nation-hitting points across 29 nations" % grid_hits)


## V4.11c. An outline answers a HOVER through its own test and nothing else: no
## nation hover, no click, and `_nation_at_lonlat` still never reads the outline
## register -- "you cannot click Poland", restated for the block that made
## outlines readable.
func _check_outline_hover(map) -> void:
	var outline_id := ""
	var pt := Vector2.ZERO
	var ids: Array = map._world_polygons.keys()
	ids.sort()
	for id in ids:
		for ring: PackedVector2Array in map._world_polygons[id]:
			if ring.size() < 50:
				continue
			var c := Vector2.ZERO
			for q in ring:
				c += q
			c /= ring.size()
			if Geometry2D.is_point_in_polygon(c, ring) and map._nation_at_lonlat(c) == "":
				outline_id = id
				pt = c
				break
		if outline_id != "":
			break
	if outline_id == "":
		_fail("no outline ring with an inside centroid -- cannot test the outline hover")
		return
	if map._outline_at_lonlat(pt) != outline_id:
		_fail("the outline test missed %s at its own centroid (got '%s')" % [outline_id, map._outline_at_lonlat(pt)])

	var hovered: Array = []
	var clicked: Array = []
	var on_hover := func(id: String) -> void: hovered.append(id)
	var on_click := func(id: String) -> void: clicked.append(id)
	map.nation_hovered.connect(on_hover)
	map.nation_clicked.connect(on_click)
	var screen: Vector2 = map._lonlat_to_screen(pt.x, pt.y)
	var move := InputEventMouseMotion.new()
	move.position = screen
	map._gui_input(move)
	if map._hovered_outline != outline_id:
		_fail("hovering %s set the outline hover to '%s'" % [outline_id, map._hovered_outline])
	if map._hovered_id != "" or hovered.has(outline_id):
		_fail("hovering the outline %s reached the nation hover" % outline_id)
	map._gui_input(_mouse_event(MOUSE_BUTTON_LEFT, true, screen))
	map._gui_input(_mouse_event(MOUSE_BUTTON_LEFT, false, screen))
	if not clicked.is_empty():
		_fail("a click on the outline %s emitted nation_clicked %s" % [outline_id, str(clicked)])
	# Leaving the map takes the readout with it -- no later motion would.
	map._gui_input(move)
	map.notification(Control.NOTIFICATION_MOUSE_EXIT)
	if map._hovered_outline != "":
		_fail("the outline readout outlived the cursor leaving the map ('%s')" % map._hovered_outline)

	# A roster nation under the cursor wins: the readout never competes with one.
	var fra: PackedVector2Array = map._polygons["FRA"][0]
	var fc := Vector2.ZERO
	for q in fra:
		fc += q
	fc /= fra.size()
	move = InputEventMouseMotion.new()
	move.position = map._lonlat_to_screen(fc.x, fc.y)
	map._gui_input(move)
	if map._hovered_outline != "":
		_fail("over France the outline hover still read '%s'" % map._hovered_outline)
	map.nation_hovered.disconnect(on_hover)
	map.nation_clicked.disconnect(on_click)

	var text := FileAccess.get_file_as_string("res://src/ui/map_view.gd")
	var start := text.find("func _nation_at_lonlat")
	var stop := text.find("
func ", start + 1)
	var body := text.substr(start, stop - start)
	for forbidden in ["_world_polygons", "_outline_at_lonlat", "_ring_boxes_world"]:
		if body.contains(forbidden):
			_fail("_nation_at_lonlat() reads %s -- an outline would become clickable" % forbidden)


func _check_pan_zoom(map) -> void:
	var zoom_before: float = map._zoom
	var pan_before: Vector2 = map._pan_offset

	# A small pan, well inside the world, so the clamp has nothing to do and the
	# delta arrives intact. A pan large enough to hit the clamp is checked below.
	map.pan_by(Vector2(37, -19))
	if not (map._pan_offset - (pan_before + Vector2(37, -19))).is_zero_approx():
		_fail("pan_by did not move _pan_offset by the given delta")

	map.zoom_by(1.5, map._control_center())
	if is_equal_approx(map._zoom, zoom_before):
		_fail("zoom_by did not change _zoom")
	if map._zoom > map.MAX_ZOOM or map._zoom < map.min_zoom():
		_fail("zoom_by produced an out-of-range zoom: %s" % map._zoom)

	# Clamp holds even for an extreme factor.
	map.zoom_by(1000.0, map._control_center())
	if map._zoom > map.MAX_ZOOM:
		_fail("zoom_by did not clamp to MAX_ZOOM")

	map.zoom_by(0.00001, map._control_center())
	if map._zoom < map.min_zoom() - 0.0001:
		_fail("zoom_by went below the cover fit: %s < %s" % [map._zoom, map.min_zoom()])

	# Reset so the click test below hit-tests against the original projection.
	map._pan_offset = pan_before
	map._zoom = zoom_before


## The camera surface U5b added, and the one it changed. min_zoom() is derived
## from the control's size rather than being a constant, so the furthest zoom out
## is exactly the whole world -- assert that, not a number.
func _check_camera(map) -> void:
	var zoom_before: float = map._zoom
	var pan_before: Vector2 = map._pan_offset

	if map.size.x <= 0.0 or map.size.y <= 0.0:
		_fail("map view has no size; the camera checks below would be meaningless")
		return

	# At exactly min_zoom the world covers the control on both axes, with no
	# margin to spare on the tighter one.
	map._zoom = map.min_zoom()
	map._clamp_pan()
	var visible: Rect2 = map.visible_lonlat_rect()
	if visible.size.x > 360.5 and visible.size.y > 180.5:
		_fail("at min_zoom the view is larger than the world on both axes: %s" % visible.size)
	if visible.size.x < 359.5 and visible.size.y < 179.5:
		_fail("at min_zoom the world does not cover the control on either axis: %s" % visible.size)

	# Panning far past the edge cannot leave the world behind.
	map.pan_by(Vector2(100000, 100000))
	var clamped: Rect2 = map.visible_lonlat_rect()
	if clamped.position.x < -181.0 or clamped.position.x + clamped.size.x > 181.0:
		_fail("pan escaped the world in longitude: %s" % clamped)
	if clamped.position.y < -91.0 or clamped.position.y + clamped.size.y > 91.0:
		_fail("pan escaped the world in latitude: %s" % clamped)

	# center_on_lonlat puts the point under the control centre. Zoomed in, so the
	# clamp is not what decides where the view ends up.
	map._zoom = 4.0
	map.center_on_lonlat(2.35, 48.86)  # Paris
	var back: Vector2 = map._screen_to_lonlat(map._control_center())
	if absf(back.x - 2.35) > 0.01 or absf(back.y - 48.86) > 0.01:
		_fail("center_on_lonlat(2.35, 48.86) left %s under the control centre" % back)

	# Zooming in shrinks the window, which is what the minimap's rectangle reads.
	var wide: Rect2 = map.visible_lonlat_rect()
	map.zoom_by(2.0, map._control_center())
	var close: Rect2 = map.visible_lonlat_rect()
	if close.size.x >= wide.size.x or close.size.y >= wide.size.y:
		_fail("zooming in did not shrink visible_lonlat_rect: %s -> %s" % [wide.size, close.size])

	map._pan_offset = pan_before
	map._zoom = zoom_before


## U5c's half of the map's own contract. The ramps themselves are
## tests/test_map_layers.gd's; what belongs here is that this control asks the
## registry rather than colouring anything itself, and that **hover does not
## touch the fill on a data layer** -- U5b's hover lifted it toward the accent,
## which on the political layer picks a country out and on a relations layer
## would say a pair is warmer than it is.
func _check_layer_state(map) -> void:
	if map.layer() != MapLayers.POLITICAL:
		_fail("the map did not open on the political layer, but on '%s'" % map.layer())

	var viewer: String = map.viewer_id()
	if viewer != _main._state.player_nation_id:
		_fail("map viewer is '%s', not the player nation" % viewer)

	map.set_layer(MapLayers.RELATIONS)
	if map.layer() != MapLayers.RELATIONS:
		_fail("set_layer did not take")

	var hovered_before: String = map._hovered_id
	var target := "DEU" if viewer != "DEU" else "FRA"

	var plain: Color = MapLayers.color_for(map.layer(), _main._state, viewer, target)
	map._hovered_id = target
	var hovered: Color = MapLayers.color_for(map.layer(), _main._state, viewer, target)
	if not plain.is_equal_approx(hovered):
		_fail("hovering %s changed its fill on a data layer: %s -> %s" % [target, plain, hovered])

	# And the fill is the ramp at that pair's live score, not a table in this
	# control -- the end-to-end version of "one place picks a fill colour".
	var expected := MapLayers.ramp(
		MapLayers.RELATIONS, Diplomacy.score(_main._state, viewer, target)
	)
	expected.a = MapLayers.alpha(MapLayers.RELATIONS)
	if not plain.is_equal_approx(expected):
		_fail("%s's fill is %s, the ramp at its live score is %s" % [target, plain, expected])

	map._hovered_id = hovered_before
	map.set_layer(MapLayers.POLITICAL)
	_check_layer_crossfade(map, viewer, target)


## V4.9b. A layer toggle crossfades the fills: headless (motion off) the new
## layer is drawn at once; with motion on the fill starts at what was SHOWN and
## lands on the new layer's own colours, and a second toggle mid-fade starts
## from the mid-fade colour, not from either layer's.
func _check_layer_crossfade(map, viewer: String, target: String) -> void:
	if map._layer_blend != 1.0 or not map._fill_from.is_empty():
		_fail("with motion off a layer toggle left a fade behind (blend %.2f)" % map._layer_blend)
	var political: Color = map._layer_fills(viewer)[target]
	Motion.override = 1
	map.set_layer(MapLayers.RELATIONS)
	var relations: Color = map._layer_fills(viewer)[target]
	if not map._shown_fills(viewer)[target].is_equal_approx(political):
		_fail("the crossfade did not start from the colour on screen")
	var tween: Tween = map.get_meta(&"motion_tween")
	tween.custom_step(Motion.LAYER_S * 0.5)
	var mid: Color = map._shown_fills(viewer)[target]
	if mid.is_equal_approx(political) or mid.is_equal_approx(relations):
		_fail("half a crossfade draws %s, expected between %s and %s" % [mid, political, relations])
	map.set_layer(MapLayers.TRADE)
	if not map._shown_fills(viewer)[target].is_equal_approx(mid):
		_fail("a toggle mid-fade jumped from %s to %s" % [mid, map._shown_fills(viewer)[target]])
	Motion.finish(map)
	if map._layer_blend != 1.0 or not map._fill_from.is_empty():
		_fail("finish() left the crossfade at blend %.2f" % map._layer_blend)
	if not map._shown_fills(viewer)[target].is_equal_approx(map._layer_fills(viewer)[target]):
		_fail("a finished crossfade does not draw the layer's own fill")
	map.set_layer(MapLayers.POLITICAL)
	Motion.finish(map)
	Motion.override = -1


func _check_click_opens_panel_with_live_values(map) -> void:
	var ns = _main._state.player()  # FRA
	var n = _main._loader.nations["FRA"]

	# Move GDP away from the static data file's figure, so the panel can only
	# be showing live simulation values if it displays the moved number.
	ns.gdp_eur_bn += 123.0

	var polys: Array = map._polygons.get("FRA", [])
	var ring: PackedVector2Array = polys[0]
	var centroid := Vector2.ZERO
	for p in ring:
		centroid += p
	centroid /= ring.size()
	var screen_point: Vector2 = map._lonlat_to_screen(centroid.x, centroid.y)

	map._gui_input(_mouse_event(MOUSE_BUTTON_LEFT, true, screen_point))
	map._gui_input(_mouse_event(MOUSE_BUTTON_LEFT, false, screen_point))

	# V5.1-d4 (G2): a click on a nation opens its country box, not the file; the box
	# is what must show the live figures now (the file is one press further).
	var box = null
	for child in _main._stack.get_children():
		if child.has_method("show_verbs"):
			box = child
	if box == null or not box.visible:
		_fail("clicking a nation on the map did not open its country box")
		return
	var text := _collect_text(box)

	# The box's heading is set in capitals (PanelKit.heading).
	if not text.to_lower().contains(String(n.nation_name).to_lower()):
		_fail("the country box does not show the clicked nation's name: %s" % text)

	var live_gdp_text := "%.0f" % ns.gdp_eur_bn
	if not text.contains(live_gdp_text):
		_fail("the country box does not show the live GDP figure (%s): %s" % [live_gdp_text, text])

	var static_gdp_text := "%.0f" % n.gdp_eur_bn
	if static_gdp_text != live_gdp_text and text.contains(static_gdp_text):
		_fail("the country box shows the static data GDP figure instead of the live one: %s" % text)


## V5.4b. The network layers follow the zoom, and the map reaches zoom 32. Staged
## because a layer's visibility is set by the pass that runs when the engine next draws.
## Returns true once every stage has been asserted.
func _check_roads_staged() -> bool:
	var map = _main._map_view
	var net = map.net()
	match _stage:
		0:
			map.set_zoom_for_test(net.MIN_ZOOM - 0.2)
			_stage = 1
		1:
			if net.layer_node("road").visible:
				_fail("the road layer is drawn below MapNet.MIN_ZOOM")
			map.set_zoom_for_test(net.MIN_ZOOM + 0.7)
			_stage = 2
		2:
			if not net.layer_node("road").visible or not net.layer_node("railway").visible:
				_fail("the road and railway layers are not drawn at the opening zoom")
			if net.layer_node("waterway").visible:
				_fail("waterways are drawn below zoom %s" % net.WATERWAY_ZOOM)
			map.set_zoom_for_test(1000.0)
			_stage = 3
		3:
			if map.zoom() != 32.0 or map.MAX_ZOOM != 32.0:
				_fail("MAX_ZOOM is not reachable: zoom %s, want 32" % map.zoom())
			if not net.layer_node("waterway").visible:
				_fail("waterways are not drawn at zoom 32")
			# The flatten shader is the GROUND layer's alone: on the photograph's layer it
			# would paper over a shallow sea (pass 2).
			if map._raster_node.material != null or map._ground_node.material != map.get("_ground_material"):
				_fail("the ground material is not on the GroundLayer alone")
			var flat: float = (map.get("_ground_material") as ShaderMaterial).get_shader_parameter("flat_amount")
			# V5.4b: the tile pyramid carries the relief to zoom 40, so at 32 the ground is
			# NOT papered over; without the pyramid it would be (MapGround.flat_for).
			if not is_equal_approx(flat, 0.0):
				_fail("the ground is papered over at zoom 32 although the tiles cover it (flat_amount %s)" % flat)
			map.set_zoom_for_test(1.0)
			_stage = 4
		4:
			# A stale 1.0 here would paper the photograph over after a deep zoom.
			var back: float = (map.get("_ground_material") as ShaderMaterial).get_shader_parameter("flat_amount")
			if not is_equal_approx(back, 0.0):
				_fail("flat_amount stayed %s after zooming back out" % back)
			_stage = 5
			return true
		5:
			return true
	return false


## A ROAD SWALLOWS NO CLICKS. The chain is placement -> plants -> projects ->
## cities -> nations and this block adds nothing to it. Read from the source the
## way tests/test_map_cities.gd and tests/test_map_plants.gd read theirs: a hit
## test that learned about spines would be a hit test answering for two things.
func _check_roads_take_no_clicks() -> void:
	var text := FileAccess.get_file_as_string("res://src/ui/map_view.gd")
	for fn in ["func _city_at_screen_point", "func _nation_at_lonlat", "func _project_at_screen_point", "func _plant_at_screen_point"]:
		var start := text.find(fn)
		if start < 0:
			_fail("map_view.gd has no %s()" % fn)
			continue
		var stop := text.find("\nfunc ", start + 1)
		var body := text.substr(start, stop - start if stop > start else -1)
		for forbidden in ["_spines", "MapNetwork", "_net"]:
			if body.contains(forbidden):
				_fail("%s() reaches %s -- a road takes no clicks" % [fn, forbidden])


func _mouse_event(button: int, pressed: bool, pos: Vector2) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = pos
	return e


func _collect_text(node) -> String:
	var out := ""
	if node is Label or node is Button:
		out += node.text + "\n"
	for child in node.get_children():
		out += _collect_text(child)
	return out


func _ring_box(ring: PackedVector2Array) -> Rect2:
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	return box


func _fail(message: String) -> void:
	if _failures.size() < 20:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_map_view: all checks passed")
		quit(0)
	else:
		for f in _failures:
			printerr(f)
		quit(1)
