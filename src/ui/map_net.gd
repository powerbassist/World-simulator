extends RefCounted

## V5.4b. The real network on the map: the roads, railways, waterways, rivers, lakes,
## ports and airports of data/network/, in look A, "Atlas" (Diane's page, the
## author's pick 2026-12-06). It REPLACES the V3.4 straight spines, which were
## derived city-to-city lines (map_network.gd keeps only the spine LIST, which the
## convoys of map_flows.gd still ride).
##
## ONE LAND INK, ONE WATER HUE. Land transport is cream over the photograph and dark
## brown over the paper ground (the same blend by ground_alpha() the borders use,
## map_view.BORDER_KINDS); water is the only hue, a slate-teal. Rank is weight and
## ties, never colour. No identity colour (the flag accent) and no status tone ever
## touches geography: the accent stays on what the player made.
##
## ORDER, bottom to top: lakes, river lines, river polygons (map_water.gd; a reach shows
## one or the other), waterways, roads, railways, then the port and
## airport badges -- all mesh layers behind map_view's own draw, after the roster's
## lines -- then every city, plant and project mark in that draw.
##
## THE MESHES ARE BUILT ONCE (V4.10c): colour and width are palette texels rewritten
## when the zoom or the ground band moves; a pan moves one transform per layer.
##
## Not drawn, on purpose: ferries are inside the road lines with no tag, so a road
## segment over FERRY_HOP degrees (a sea leg) is cut out until the importer tags them,
## waterways have no rank (all are drawn), and
## high-speed rail waits for the importer's line-to-edge list, which does not exist
## yet.

const MapDrawLayer = preload("res://src/ui/map_draw_layer.gd")
const MapNetMesh = preload("res://src/ui/map_net_mesh.gd")
const MapFillMesh = preload("res://src/ui/map_fill_mesh.gd")
const MapWater = preload("res://src/ui/map_water.gd")
const NET_SHADER = preload("res://src/ui/map_net.gdshader")
const FILL_SHADER = preload("res://src/ui/map_fill.gdshader")
const BADGE_SHADER = preload("res://src/ui/map_badge.gdshader")
const WATER_SHADER = preload("res://src/ui/map_net_water.gdshader")

const DIR := "res://data/network/"

## The legend's switches, in legend order, and the layers' draw order is LAYERS below.
## kind: how the row is drawn (the legend samples it the same way).
const ROWS := [
	{"id": "road", "label": "Road", "kind": "land"},  # i18n: msgid
	{"id": "railway", "label": "Railway", "kind": "rail"},  # i18n: msgid
	{"id": "waterway", "label": "Waterway", "kind": "water"},  # i18n: msgid
	{"id": "river", "label": "River", "kind": "river"},  # i18n: msgid
	{"id": "lake", "label": "Lake", "kind": "lake"},  # i18n: msgid
	{"id": "port", "label": "Port", "kind": "port"},  # i18n: msgid
	{"id": "airport", "label": "Airport", "kind": "airport"},  # i18n: msgid
]

## Draw order of the mesh layers, bottom first. Each: its row id, the files it reads
## and the width in screen pixels at the opening zoom and at zoom 8 (and beyond: the
## widths stay as they are at 8, the card's call, until the frames say otherwise).
## A road segment longer than this many degrees is a ferry leg (the files tag no ferry; a
## road's vertices are under half a degree apart bar one NE road at 0.51): not drawn in
## road ink across open water. Measured over roads_egm: legs of 0.55 to 3.98 degrees.
const FERRY_HOP := 0.53
const LAYERS := [
	{"id": "lake", "files": ["lakes_ne.geojson"]},
	{"id": "river", "files": ["rivers_ne.geojson"]},
	{"id": "river_poly", "files": [], "row": "river"},  # map_water.FILES, before "river" is built
	{"id": "waterway", "files": ["waterways_egm.geojson"], "w": [1.6, 2.3]},
	{"id": "road", "files": ["roads_egm.geojson", "roads_ne.geojson"], "w": [1.2, 1.9], "hop": FERRY_HOP},
	{"id": "railway", "files": ["rail_ne.geojson"], "w": [1.7, 3.0]},
]

## The badge layers, over the mesh layers: their file of points and the disc's colour.
const BADGES := [
	{"id": "port", "file": "ports_ne.geojson"},
	{"id": "airport", "file": "airports_ne.geojson"},
]

## Nothing is drawn below this: at the whole-planet view a network is a tangle, and
## it is the same floor the names use (map_view.LABEL_MIN_ZOOM). Waterways come on at
## zoom 4 (the Low Countries are a tangle before that), the badges and the ties at
## the nation zoom, 3.
const MIN_ZOOM := 1.4
const WATERWAY_ZOOM := 4.0
const GLYPH_ZOOM := 3.0
const TIE_ZOOM := 3.0
## The zoom the widths start to grow from (the opening fit) and where they stop.
const WIDTH_FROM := 1.85
const WIDTH_TO := 8.0

## Land: cream over the photograph, dark brown over the paper. Its ties are the other
## of the two, so they read on either body.
const LAND_PHOTO := Color(0.93, 0.90, 0.78, 0.92)
const LAND_PAPER := Color(0.20, 0.14, 0.09, 0.92)
const TIE_PHOTO := Color(0.20, 0.17, 0.13, 1.0)
const TIE_PAPER := Color(0.93, 0.88, 0.74, 1.0)
## Water, the one hue: pale on the dark sea and photograph, slate on the paper. Lakes
## take it washed at half over the photograph and rise to full on the paper, where the river
## polygons draw at full strength, so a ribbon meets its lake in one strength (card B, #548).
const WATER_PHOTO := Color(0.647, 0.847, 0.886, 0.95)  # look A's #A5D8E2: less saturated, off the accent's blue
const WATER_PAPER := Color(0.078, 0.247, 0.314, 0.95)  # look A's #143F50, 4.8:1 on the paper
const LAKE_SHARE := 0.5
const INK_FROM := 0.74
const INK_TO := 0.80
## The badges are drawn over either ground and carry their own rim.
const PORT_BADGE := Color(0.10, 0.34, 0.44, 0.96)
const AIRPORT_BADGE := Color(0.17, 0.13, 0.09, 0.96)
const BADGE_RIM := Color(0.93, 0.90, 0.78, 0.95)
const BADGE_RADIUS := [5.0, 6.5]

## Rivers to scale (legend C, the author's pick B, 2026-12-06). A river's true width w_m is drawn at the
## map's scale, t = w_m * px_per_deg / M_PER_DEG pixels. Under RIVER_FLOOR_PX the stroke stays that wide and
## its OPACITY carries the scale: t / RIVER_FLOOR_PX, never under RIVER_MIN_OPACITY, so a brook is faint and
## never gone. THE ONE tuning constant is RIVER_MIN_OPACITY. A cap stops a bad datum painting a lake.
const M_PER_DEG := 111195.0
const RIVER_FLOOR_PX := 0.75
const RIVER_MIN_OPACITY := 0.50  # the author, 2026-12-07, from 0.30: thin rivers stay readable from afar
const RIVER_MAX_PX := 32.0
## The hand code's step in px per degree, and the closest scale the map reaches (map_view
## BASE_SCALE x MAX_ZOOM): a hand-over past it never happens.
const HAND_STEP := 1.6
const HAND_REACH_PPD := 384.0
## The width classes, one palette column each (class 0 = no width on the file): their metres, and the
## geometric midpoints a river's width is cut at.
const RIVER_CLASS_M := [0.0, 20.0, 50.0, 100.0, 200.0, 400.0, 800.0, 1600.0]
const RIVER_EDGES_M := [32.0, 71.0, 141.0, 283.0, 566.0, 1131.0]

var _host: Control
var _layers := {}        ## row id -> {node, material, image, texture, mesh}
var _on := {}            ## row id -> bool, the legend's switches (all on)
var _badge_points := {}  ## badge row id -> PackedVector2Array lon/lat
var _key := []
var _lake_params_set := false
var _water := {}         ## map_water.build()'s result
var _px_per_deg := 12.0 * WIDTH_FROM  ## before the first project()
## The zoom as the last project() saw it: what the legend's samples are drawn at, so they preview the
## map's own lines without the legend knowing the map view.
static var view_zoom := WIDTH_FROM


func _init() -> void:
	for row in ROWS:
		_on[String(row["id"])] = true


## The mesh layers, as children of the map control in draw order. Called once, from
## map_view._ensure_layers(), so they sit behind its own draw and above the roster.
## `lines`, the roster's lines node, is moved to just above the lake: a lake is full water on the paper
## ground, so a national border across it stays drawn (#555, Design T1). The rivers and the rest draw over it.
func attach(host: Control, lines: Node2D = null) -> void:
	_host = host
	for spec in LAYERS + BADGES:
		var layer := _layer(String(spec["id"]))
		var node: Node2D = MapDrawLayer.new()
		node.name = "Net_" + String(spec["id"])
		node.show_behind_parent = true
		node.painter = func(canvas: CanvasItem) -> void:
			if layer["mesh"] != null:
				canvas.draw_mesh(layer["mesh"], null)
		node.material = layer["material"]
		layer["node"] = node
		host.add_child(node)
	if lines != null:
		host.move_child(lines, _layer("lake")["node"].get_index())  # the lake shifts down one as the lines leave from under it


## Reads the files and builds every mesh and glyph list. Missing or unreadable files
## leave their layer empty (a fresh clone without data/network/ draws a bare map), and
## a count of what was drawn is kept for the test.
func build() -> void:
	_water = MapWater.build(DIR, hand_code)
	var lakes: Array = []
	for spec in LAYERS:
		var id := String(spec["id"])
		var layer := _layer(id)
		var rings: Array = []
		var props: Array = []
		for file in spec["files"]:
			rings.append_array(_read(String(file), props))
		layer["count"] = rings.size()
		if id == "lake":
			layer["mesh"] = _lake_mesh(rings)
			lakes = MapWater.boxed(rings)  # before "river" in LAYERS: its lines end on them
		elif id == "river":
			layer["mesh"] = _river_mesh(rings, props, _water, lakes)
		elif id == "river_poly":
			layer["count"] = _water["count"][2]
			layer["mesh"] = _water["meshes"][2]
			layer["material"].set_shader_parameter("hand_step", HAND_STEP)
		else:
			layer["mesh"] = MapNetMesh.build(rings, 0, float(spec.get("hop", 0.0)))
		if id == "river":
			layer["material"].set_shader_parameter("hand_step", HAND_STEP)
		var side := 1 if id in ["lake", "river_poly"] else 3
		layer["image"] = Image.create(RIVER_CLASS_M.size() if id == "river" else 1, side, false, Image.FORMAT_RGBAF)
		layer["texture"] = ImageTexture.create_from_image(layer["image"])
		layer["material"].set_shader_parameter("palette", layer["texture"])
		if layer["node"] != null:
			layer["node"].queue_redraw()
	for spec in BADGES:
		var id := String(spec["id"])
		_badge_points[id] = _read_points(String(spec["file"]))
		_layer(id)["mesh"] = MapNetMesh.build_badges(_badge_points[id], id, BADGE_RIM, PORT_BADGE if id == "port" else AIRPORT_BADGE)
		if _layer(id)["node"] != null:
			_layer(id)["node"].queue_redraw()
	_key = []


func set_row(id: String, on: bool) -> void:
	if _on.has(id):
		_on[id] = on


func row_on(id: String) -> bool:
	return bool(_on.get(id, false))


## How many lines (rings, for the lakes) a layer drew from the files.
func count(id: String) -> int:
	return int(_layer(id).get("count", 0))


func glyph_count(id: String) -> int:
	return (_badge_points.get(id, PackedVector2Array()) as PackedVector2Array).size()


func layer_node(id: String) -> Node2D:
	return _layer(id).get("node")


## The built mesh of a layer, null when its file gave nothing.
func mesh_of(id: String) -> ArrayMesh:
	return _layer(id).get("mesh")


## Once per re-record: the layers take the camera's transform and their visibility,
## and the palettes are rewritten only when the zoom step or the ground band moved.
func project(transform: Transform2D, px_per_deg: float, zoom: float, ground_alpha: float, shown := true) -> void:
	var drawn := shown and zoom >= MIN_ZOOM
	for spec in LAYERS:
		var id := String(spec["id"])
		var layer := _layer(id)
		if layer["node"] == null:
			continue
		var node: Node2D = layer["node"]
		node.transform = transform
		node.visible = drawn and row_on(String(spec.get("row", id))) and (id != "waterway" or zoom >= WATERWAY_ZOOM)
		layer["material"].set_shader_parameter("px_per_deg", px_per_deg)
		if id == "river_poly" and not _water.is_empty():
			var mesh: ArrayMesh = _water["meshes"][MapWater.level_for(zoom)]
			if layer["mesh"] != mesh:
				layer["mesh"] = mesh
				node.queue_redraw()
	var radius := lerpf(BADGE_RADIUS[0], BADGE_RADIUS[1], clampf((zoom - GLYPH_ZOOM) / (WIDTH_TO - GLYPH_ZOOM), 0.0, 1.0))
	for spec in BADGES:
		var id := String(spec["id"])
		var layer := _layer(id)
		if layer["node"] == null:
			continue
		var node: Node2D = layer["node"]
		node.transform = transform
		node.visible = drawn and row_on(id) and zoom >= GLYPH_ZOOM
		layer["material"].set_shader_parameter("px_per_deg", px_per_deg)
		layer["material"].set_shader_parameter("radius_px", radius)
	view_zoom = zoom
	_px_per_deg = px_per_deg
	var key := [roundi(zoom * 20.0), roundi(ground_alpha * 40.0), zoom >= TIE_ZOOM]
	if key != _key:
		_key = key
		_sync_palettes(zoom, ground_alpha)


## The width of a layer's line at this zoom: its opening width growing to its width at
## zoom 8, and staying there.
static func width_at(id: String, zoom: float) -> float:
	for spec in LAYERS:
		if spec["id"] == id and spec.has("w"):
			var w: Array = spec["w"]
			return lerpf(float(w[0]), float(w[1]), clampf((zoom - WIDTH_FROM) / (WIDTH_TO - WIDTH_FROM), 0.0, 1.0))
	return 0.0


## The feature's width in metres, or 0 when the file gives none (class 0): the midpoint of the width class's
## bounds `width_lo_m` / `width_hi_m`, the one bound when only one is there, or a plain `width_m`. The ONLY place
## that changes when the data or the rule does; nothing names a river.
static func river_width_m(props: Dictionary) -> float:
	var lo := float(props.get("width_lo_m", 0.0))
	var hi := float(props.get("width_hi_m", 0.0))
	if lo > 0.0 and hi > 0.0:
		return (lo + hi) / 2.0
	return maxf(maxf(lo, hi), maxf(float(props.get("width_m", 0.0)), 0.0))


## The px per degree where a polygon of narrowest width w_p10_m takes its reach over from
## the line (the spec's z_h: that width is then the floor stroke), in HAND_STEPs. 0 = never:
## no width, or a zoom the map does not reach.
static func hand_code(w_p10_m: float) -> int:
	if w_p10_m <= 0.0:
		return 0
	var code := maxi(roundi(RIVER_FLOOR_PX * M_PER_DEG / w_p10_m / HAND_STEP), 1)
	return 0 if code * HAND_STEP > HAND_REACH_PPD else code


## The class column a width belongs to: 0 for none, then the nearest of RIVER_CLASS_M's metres.
static func river_class(w_m: float) -> int:
	if w_m <= 0.0:
		return 0
	var k := 1
	for edge: float in RIVER_EDGES_M:
		if w_m >= edge:
			k += 1
	return k


## The stroke of a river of `w_m` metres at `px_per_deg`: x the width in pixels, y the opacity (rule B). A river with no
## width (0) takes the floor at the minimum opacity: unmeasured must never look bolder than measured.
static func river_stroke(w_m: float, px_per_deg: float) -> Vector2:
	var t := w_m * px_per_deg / M_PER_DEG
	if t >= RIVER_FLOOR_PX:
		return Vector2(minf(t, RIVER_MAX_PX), 1.0)
	return Vector2(RIVER_FLOOR_PX, maxf(RIVER_MIN_OPACITY, t / RIVER_FLOOR_PX))


## The ink SWITCHES between the grounds, it does not blend: any mix of cream and brown
## sits at the ground's own luminance and the line vanishes (the first frames at zoom 2,
## and Diane's gate at 1.8: 1.1:1). So the hand-over is a narrow step where the two inks
## give the same contrast on the land. MEASURED on the frames (median land pixel of
## inland France, WCAG): band 0.53 cream 4.7 / brown 2.5; 0.76 cream 3.7 / brown 3.3;
## 0.93 cream 3.0 / brown 3.9. They cross at about 0.78 (zoom 2.1), 3.4:1 either side.
## (Diane's gate estimated 0.23 from a lighter photograph; the frames decide.)
static func ink_share(ground_alpha: float) -> float:
	return smoothstep(INK_FROM, INK_TO, ground_alpha)


## The lake's strength: the half wash over the photograph, full on the paper (the ink's own blend).
static func lake_share(ground_alpha: float) -> float:
	return lerpf(LAKE_SHARE, 1.0, ink_share(ground_alpha))


static func land_color(ground_alpha: float) -> Color:
	return LAND_PHOTO.lerp(LAND_PAPER, ink_share(ground_alpha))


static func water_color(ground_alpha: float) -> Color:
	return WATER_PHOTO.lerp(WATER_PAPER, ink_share(ground_alpha))


func _sync_palettes(zoom: float, ground_alpha: float) -> void:
	var land := land_color(ground_alpha)
	var water := water_color(ground_alpha)
	var tie := TIE_PHOTO.lerp(TIE_PAPER, ink_share(ground_alpha))
	for spec in LAYERS:
		var id := String(spec["id"])
		var layer := _layer(id)
		var image: Image = layer.get("image")
		if image == null:
			continue
		if id == "lake":
			image.set_pixel(0, 0, Color(water, water.a * lake_share(ground_alpha)))
		elif id == "river_poly":
			image.set_pixel(0, 0, water)  # a river's line past its floor, so the swap is not seen
		elif id == "river":
			for k in RIVER_CLASS_M.size():
				var stroke := river_stroke(RIVER_CLASS_M[k], _px_per_deg)
				image.set_pixel(k, 0, Color(water, water.a * stroke.y))
				image.set_pixel(k, 1, Color(stroke.x, 0, 0, 1))
				image.set_pixel(k, 2, Color(tie, 0.0))
		else:
			var is_rail := id == "railway"
			image.set_pixel(0, 0, land if (id == "road" or is_rail) else water)
			image.set_pixel(0, 1, Color(width_at(id, zoom), 0, 0, 1))
			image.set_pixel(0, 2, Color(tie, 1.0 if is_rail and zoom >= TIE_ZOOM else 0.0))
		(layer["texture"] as ImageTexture).update(image)
	if not _lake_params_set:
		_lake_params_set = true
		# The fill shader plain: no edge band, no weave -- a wash.
		var fill: ShaderMaterial = _layer("lake")["material"]
		for key: String in ["band_px", "pattern_strength"]:
			fill.set_shader_parameter(key, 0.0)
		fill.set_shader_parameter("cap_range_deg", MapFillMesh.CAP_RANGE_DEG)
		fill.set_shader_parameter("band_shade", 1.0)
		fill.set_shader_parameter("band_gain", 1.0)
		fill.set_shader_parameter("pattern_px", 7.0)


## One badge drawn by canvas calls, for the legend's key only: the map's own are the
## badge meshes (map_net_mesh.gd build_badges), the same disc, rim and glyph.
static func badge(canvas: CanvasItem, at: Vector2, radius: float, kind: String) -> void:
	canvas.draw_circle(at, radius + 0.8, BADGE_RIM)
	canvas.draw_circle(at, radius, PORT_BADGE if kind == "port" else AIRPORT_BADGE)
	var w := maxf(1.0, radius * 0.22)
	for seg: Array in MapNetMesh.glyph(kind):  # the mesh's own segments, y up
		canvas.draw_line(at + Vector2(seg[0].x, -seg[0].y) * radius, at + Vector2(seg[1].x, -seg[1].y) * radius, BADGE_RIM, w)


func _layer(id: String) -> Dictionary:
	if not _layers.has(id):
		var material := ShaderMaterial.new()
		material.shader = WATER_SHADER if id == "river_poly" else FILL_SHADER if id == "lake" else BADGE_SHADER if id in ["port", "airport"] else NET_SHADER
		_layers[id] = {"node": null, "material": material, "image": null, "texture": null, "mesh": null, "count": 0}
	return _layers[id]


## Every line (a polygon's outer ring, for the lakes) of a GeoJSON file, lon/lat.
static func _read(file: String, props_out: Array = []) -> Array:
	var out: Array = []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DIR + file))
	if not parsed is Dictionary:
		return out
	for feature in parsed.get("features", []):
		var geometry: Dictionary = feature["geometry"]
		var coords = geometry["coordinates"]
		var before := out.size()
		match String(geometry["type"]):
			"LineString":
				out.append(MapWater.points(coords))
			"MultiLineString":
				for part in coords:
					out.append(MapWater.points(part))
			"Polygon":
				out.append(MapWater.bridged(coords))
		var props = feature.get("properties", {})
		for i in range(before, out.size()):
			props_out.append(props if props is Dictionary else {})
	return out


static func _read_points(file: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DIR + file))
	if parsed is Dictionary:
		for feature in parsed.get("features", []):
			var c = feature["geometry"]["coordinates"]
			out.append(Vector2(float(c[0]), float(c[1])))
	return out


## The rivers as one mesh of one surface per width class (the class is the palette column the shader reads).
## A line whose reach has a polygon (water, map_water.build) also carries that polygon's hand
## code, and takes at least the polygon's width: by the hand-over it has climbed to full ink,
## so the fill taking over is no pop.
static func _river_mesh(rings: Array, props: Array, water: Dictionary, lakes: Array) -> ArrayMesh:
	var by_class := {}
	for i in rings.size():
		var reach := String(props[i].get("reach", ""))
		var code := int(water["hand"].get(reach, 0))
		var width := river_width_m(props[i])
		var parts := [[rings[i], false]]
		if code > 0:
			width = maxf(width, water["width"][reach])
			parts = MapWater.split_mouths(rings[i], water["banks"][reach], lakes)
		var k := river_class(width)
		if not by_class.has(k):
			by_class[k] = [[], []]
		for part: Array in parts:
			by_class[k][0].append(part[0])
			by_class[k][1].append(code if part[1] else 0)
	var out := ArrayMesh.new()
	for k in by_class:
		var part := MapNetMesh.build(by_class[k][0], k, 0.0, by_class[k][1])
		if part != null:
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.surface_get_arrays(0))
	return out if out.get_surface_count() > 0 else null


## The lakes as one fill mesh (map_fill_mesh.gd, one palette entry), holes bridged in.
static func _lake_mesh(rings: Array) -> ArrayMesh:
	return MapFillMesh.build([{"rings": rings, "regions": []}])["mesh"]
