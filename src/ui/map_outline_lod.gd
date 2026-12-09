extends RefCounted

## V5.4b. The national strokes by zoom band, and the played nation's drawn again above the water.
##
## Since #536 an outline is the dissolve of the nation's regions, twice the vertices of the 1:50m
## one: from far out the coast reads rough and rings of a pixel or two speckle it. Below the last
## band each ring is simplified (Visvalingam-Whyatt; Geometry2D has none, and Douglas-Peucker keeps
## the tips of the very spikes that read rough); past it the file's own rings draw, so at depth the
## line is still the region edges. Two kinds of vertex are never dropped, whichever ring they are
## met on: where three lines meet, so two neighbours simplify the same chain between the same ends
## and a shared border stays one line; and each ring's westmost, eastmost, southmost and northmost,
## so a thin ring (a spit has next to no area) keeps its width in every band, and the size that
## decides whether it is stroked.
## Every band is built once per setup(), each from the one above, and the home line's meshes when the
## viewer is first known: a zoom only picks a node.
## Degrees are pixels over one scale on both axes, so a tolerance in degrees needs no cos(lat).

const MapFillMesh = preload("res://src/ui/map_fill_mesh.gd")
const MapLineMesh = preload("res://src/ui/map_line_mesh.gd")
const MapDrawLayer = preload("res://src/ui/map_draw_layer.gd")

## [the zoom the band ends at, its tolerance in degrees: about 1.5 px mid-band]; past the last band,
## full detail. A vertex goes while the triangle it makes with its neighbours is under tolerance².
const BANDS := [[1.5, 0.12], [2.5, 0.063], [4.5, 0.036]]
## A ring narrower than this at the top of its band gets no stroke; a nation's largest always does.
const MIN_RING_PX := 4.0

var rings: Array = []  ## [band][nation index] -> Array of PackedVector2Array
var nodes: Array = []  ## one per band, children of the roster's lines (their transform and visibility)
var home: Node2D = null
var home_nodes: Array = []  ## one per band, children of `home`
var _meshes: Array = []
var _home_meshes: Array = []
var _home_nation := -1


static func band_of(zoom: float) -> int:
	for b in BANDS.size():
		if zoom < float(BANDS[b][0]):
			return b
	return BANDS.size()


## `above` is the first layer that must stay over the home line (the roads, so every water line is
## under it).
func attach(host: Control, lines: Node2D, material: Material, above: Node) -> void:
	home = _layer("HomeOutline", material, Callable())
	home.show_behind_parent = true
	host.add_child(home)
	host.move_child(home, above.get_index())
	for b in BANDS.size() + 1:
		var node := _layer("Outline%d" % b, material, _draw_band.bind(b))
		lines.add_child(node)
		nodes.append(node)
		var own := _layer("Home%d" % b, material, _draw_home.bind(b))
		home.add_child(own)
		home_nodes.append(own)


## `polygons`: each nation's rings, in palette-index order.
func build(polygons: Array, px_per_deg: float) -> void:
	var pins := _pins(polygons)
	rings.resize(BANDS.size() + 1)
	rings[BANDS.size()] = polygons
	for b in range(BANDS.size() - 1, -1, -1):
		var min_deg: float = MIN_RING_PX / (px_per_deg * float(BANDS[b][0]))
		rings[b] = rings[b + 1].map(func(nation: Array) -> Array: return _thinned(nation, float(BANDS[b][1]), min_deg, pins))
	_meshes.clear()
	_home_nation = -1  # the rings moved: the next project() builds the home meshes again
	for b in rings.size():
		var tagged: Array = []
		for n in rings[b].size():
			for ring: PackedVector2Array in rings[b][n]:
				tagged.append([n, ring])
		_meshes.append(MapLineMesh.build(tagged))
		nodes[b].queue_redraw()


func project(transform: Transform2D, zoom: float, nation: int, shown: bool) -> void:
	var band := band_of(zoom)
	for b in nodes.size():
		nodes[b].visible = b == band
		home_nodes[b].visible = b == band
	home.transform = transform
	home.visible = shown and nation >= 0
	if nation != _home_nation and not rings.is_empty():
		_home_nation = nation
		_build_home()


func home_index() -> int:
	return _home_nation


## Every band's home mesh at once, so crossing a band edge builds nothing.
func _build_home() -> void:
	_home_meshes.clear()
	for b in rings.size():
		var own: Array = [] if _home_nation < 0 else rings[b][_home_nation]
		_home_meshes.append(MapLineMesh.build(own.map(func(ring: PackedVector2Array) -> Array: return [_home_nation, ring])))
		home_nodes[b].queue_redraw()


func _layer(layer_name: String, material: Material, painter: Callable) -> Node2D:
	var node: Node2D = MapDrawLayer.new()
	node.name = layer_name
	node.material = material
	node.painter = painter
	return node


func _draw_band(canvas: CanvasItem, b: int) -> void:
	if b < _meshes.size() and _meshes[b] != null:
		canvas.draw_mesh(_meshes[b], null)


func _draw_home(canvas: CanvasItem, b: int) -> void:
	if b < _home_meshes.size() and _home_meshes[b] != null:
		canvas.draw_mesh(_home_meshes[b], null)


## The vertices no band drops: those with more than two neighbours over all the rings (where a shared
## border begins and ends) and the four extremes of every ring.
static func _pins(polygons: Array) -> Dictionary:
	var neighbours := {}
	var out := {}
	for nation: Array in polygons:
		for raw: PackedVector2Array in nation:
			var ring := MapFillMesh._clean(raw)
			for i in ring.size():
				var a := ring[i]
				var b := ring[(i + 1) % ring.size()]
				neighbours.get_or_add(a, {})[b] = true
				neighbours.get_or_add(b, {})[a] = true
			if ring.is_empty():
				continue
			var south := ring[0]
			var north := ring[0]
			var west := ring[0]
			var east := ring[0]
			for p in ring:
				west = p if p < west else west
				east = p if p > east else east
				south = p if Vector2(p.y, p.x) < Vector2(south.y, south.x) else south
				north = p if Vector2(p.y, p.x) > Vector2(north.y, north.x) else north
			for p: Vector2 in [west, east, south, north]:
				out[p] = true
	for p: Vector2 in neighbours:
		if neighbours[p].size() > 2:
			out[p] = true
	return out


static func _thinned(nation: Array, tolerance: float, min_deg: float, pins: Dictionary) -> Array:
	var spans := PackedFloat32Array()
	var largest := 0.0
	for ring: PackedVector2Array in nation:
		var box := Rect2(ring[0], Vector2.ZERO) if not ring.is_empty() else Rect2()
		for p in ring:
			box = box.expand(p)
		spans.append(maxf(box.size.x, box.size.y))
		largest = maxf(largest, spans[spans.size() - 1])
	var out: Array = []
	for i in nation.size():
		if spans[i] >= min_deg or spans[i] >= largest:
			out.append(_simplified(MapFillMesh._clean(nation[i]), tolerance, pins))
	return out


## Visvalingam-Whyatt over a closed ring, in passes: every vertex whose triangle is under
## tolerance² and smaller than both neighbours' goes. The order is total (area, then the point) and
## reads the same in either direction, so a chain two nations share thins identically.
static func _simplified(ring: PackedVector2Array, tolerance: float, pins: Dictionary) -> PackedVector2Array:
	var points := ring
	var least := tolerance * tolerance
	while points.size() > 3:
		var n := points.size()
		var areas := PackedFloat64Array()
		areas.resize(n)
		for i in n:
			var a := points[(i + n - 1) % n]
			var c := points[(i + 1) % n]
			if c < a:
				var swap := a
				a = c
				c = swap
			areas[i] = INF if pins.has(points[i]) else absf((points[i] - a).cross(c - a)) * 0.5
		var kept := PackedVector2Array()
		for i in n:
			var area := areas[i]
			var drop := area < least
			if drop:
				var l := (i + n - 1) % n
				var r := (i + 1) % n
				drop = (area < areas[l] or (area == areas[l] and points[i] < points[l])) \
						and (area < areas[r] or (area == areas[r] and points[i] < points[r]))
			if not drop:
				kept.append(points[i])
		if kept.size() == n or kept.size() < 3:
			break
		points = kept
	return points
