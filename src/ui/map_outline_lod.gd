extends RefCounted

## V5.4b. The national strokes by zoom band, and the played nation's drawn again above the water.
##
## Since #536 an outline is the dissolve of the nation's regions, twice the vertices of the 1:50m
## one: from far out the coast reads rough and rings of a pixel or two speckle it. Below the last
## band each ring is simplified (Douglas-Peucker; Geometry2D has none) to about a pixel; past it the
## file's own rings draw, so at depth the line is still the region edges. The vertices where three
## lines meet are kept first, so two neighbours simplify the same chain between the same ends and a
## shared border stays one line. Every band is built once per setup(); a zoom only picks a node.
## Degrees are pixels over one scale on both axes, so a tolerance in degrees needs no cos(lat).

const MapFillMesh = preload("res://src/ui/map_fill_mesh.gd")
const MapLineMesh = preload("res://src/ui/map_line_mesh.gd")
const MapDrawLayer = preload("res://src/ui/map_draw_layer.gd")

## [the zoom the band ends at, its tolerance in degrees]; past the last band, full detail.
const BANDS := [[1.5, 0.07], [2.5, 0.035], [4.5, 0.022]]
## A ring narrower than this at the top of its band gets no stroke; a nation's largest always does.
const MIN_RING_PX := 4.0

var rings: Array = []  ## [band][nation index] -> Array of PackedVector2Array
var nodes: Array = []  ## one per band, children of the roster's lines (their transform and visibility)
var home: Node2D = null
var _meshes: Array = []
var _home_meshes: Dictionary = {}
var _home_key := Vector2i(0, -1)  ## band, nation index


static func band_of(zoom: float) -> int:
	for b in BANDS.size():
		if zoom < float(BANDS[b][0]):
			return b
	return BANDS.size()


## `above` is the first layer that must stay over the home line (the roads, so every water line is
## under it).
func attach(host: Control, lines: Node2D, material: Material, above: Node) -> void:
	for b in BANDS.size() + 1:
		var node := _layer("Outline%d" % b, material, _draw_band.bind(b))
		lines.add_child(node)
		nodes.append(node)
	home = _layer("HomeOutline", material, _draw_home)
	home.show_behind_parent = true
	host.add_child(home)
	host.move_child(home, above.get_index())


## `polygons`: each nation's rings, in palette-index order.
func build(polygons: Array, px_per_deg: float) -> void:
	var junctions := _junctions(polygons)
	rings.clear()
	_meshes.clear()
	_home_meshes.clear()
	for b in BANDS.size() + 1:
		var band: Array = polygons
		if b < BANDS.size():
			var min_deg: float = MIN_RING_PX / (px_per_deg * float(BANDS[b][0]))
			band = polygons.map(func(nation: Array) -> Array: return _thinned(nation, float(BANDS[b][1]), min_deg, junctions))
		rings.append(band)
		var tagged: Array = []
		for n in band.size():
			for ring: PackedVector2Array in band[n]:
				tagged.append([n, ring])
		_meshes.append(MapLineMesh.build(tagged))
		nodes[b].queue_redraw()
	home.queue_redraw()


func project(transform: Transform2D, zoom: float, nation: int, shown: bool) -> void:
	var band := band_of(zoom)
	for b in nodes.size():
		nodes[b].visible = b == band
	home.transform = transform
	home.visible = shown and nation >= 0
	var key := Vector2i(band, nation)
	if key != _home_key:
		_home_key = key
		home.queue_redraw()


func home_index() -> int:
	return _home_key.y


func _layer(layer_name: String, material: Material, painter: Callable) -> Node2D:
	var node: Node2D = MapDrawLayer.new()
	node.name = layer_name
	node.material = material
	node.painter = painter
	return node


func _draw_band(canvas: CanvasItem, b: int) -> void:
	if b < _meshes.size() and _meshes[b] != null:
		canvas.draw_mesh(_meshes[b], null)


func _draw_home(canvas: CanvasItem) -> void:
	if _home_key.y < 0 or rings.is_empty():
		return
	if not _home_meshes.has(_home_key):
		var tagged: Array = rings[_home_key.x][_home_key.y].map(func(ring) -> Array: return [_home_key.y, ring])
		_home_meshes[_home_key] = MapLineMesh.build(tagged)
	if _home_meshes[_home_key] != null:
		canvas.draw_mesh(_home_meshes[_home_key], null)


## The vertices with more than two neighbours over all the rings: where a shared border begins and ends.
static func _junctions(polygons: Array) -> Dictionary:
	var neighbours := {}
	for nation: Array in polygons:
		for raw: PackedVector2Array in nation:
			var ring := MapFillMesh._clean(raw)
			for i in ring.size():
				var a := ring[i]
				var b := ring[(i + 1) % ring.size()]
				neighbours.get_or_add(a, {})[b] = true
				neighbours.get_or_add(b, {})[a] = true
	var out := {}
	for p: Vector2 in neighbours:
		if neighbours[p].size() > 2:
			out[p] = true
	return out


static func _thinned(nation: Array, tolerance: float, min_deg: float, junctions: Dictionary) -> Array:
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
			out.append(_simplified(MapFillMesh._clean(nation[i]), tolerance, junctions))
	return out


## Douglas-Peucker over a closed ring, chain by chain between its anchors.
static func _simplified(ring: PackedVector2Array, tolerance: float, junctions: Dictionary) -> PackedVector2Array:
	var n := ring.size()
	if n < 4:
		return ring
	var anchors: Array[int] = []
	for i in n:
		if junctions.has(ring[i]):
			anchors.append(i)
	if anchors.size() < 2:
		var from := anchors[0] if not anchors.is_empty() else 0
		var far := from
		for i in n:
			if ring[i].distance_squared_to(ring[from]) > ring[far].distance_squared_to(ring[from]):
				far = i
		anchors = [mini(from, far), maxi(from, far)]
	var keep := {}
	for k in anchors.size():
		var start := anchors[k]
		var end := anchors[(k + 1) % anchors.size()]
		if end <= start:
			end += n
		keep[start] = true
		var chains: Array[Vector2i] = [Vector2i(start, end)]
		while not chains.is_empty():
			var chain: Vector2i = chains.pop_back()
			var p := ring[chain.x % n]
			var q := ring[chain.y % n]
			var worst := tolerance
			var at := -1
			for i in range(chain.x + 1, chain.y):
				var v := ring[i % n]
				var d := v.distance_to(Geometry2D.get_closest_point_to_segment(v, p, q))
				if d > worst:
					worst = d
					at = i
			if at >= 0:
				keep[at % n] = true
				chains.append(Vector2i(chain.x, at))
				chains.append(Vector2i(at, chain.y))
	var out := PackedVector2Array()
	for i in n:
		if keep.has(i):
			out.append(ring[i])
	return out if out.size() >= 3 else ring
