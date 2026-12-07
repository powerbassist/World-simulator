extends RefCounted

## V5.4b, legend C, "The ribbon: polygons". The water areas of data/network/: the river
## surfaces, and the ring bridging they share with the lakes (map_net.gd).
##
## A river polygon takes over from its line reach by reach: from the zoom where its
## narrowest tenth (w_p10_m) is as wide as the line's floor, the fill draws and the line
## on that reach does not, so a swap changes nothing the eye can see. That zoom is one
## byte per vertex, the HAND code (map_net.hand_code), read by the line shader and by
## map_net_water.gdshader from the same px_per_deg: one threshold, both sides.
##
## THREE LEVELS (the file's `lod`), one drawn at a time: each is simplified for the zoom
## it tops out at, and drawing two would blend the water twice.

const FILES := ["rivers_egm_poly.geojson", "rivers_osm_poly.geojson"]
## The top zoom of levels 1 and 2; level 3 is everything past.
const LEVEL_TOPS := [4.0, 12.0]
## Triangulation runs in a local frame, degrees x LOCAL from the ring's first vertex: in raw
## lon/lat a small river polygon is under the engine's precision and comes back empty.
const LOCAL := 1000.0
## A ring the simplification left crossing itself is re-cut, by the first of these that
## triangulates. 0 is a union with nothing: cut at its crossings, no bank moved and no lobe
## lost. The rest are outward offsets (0.3 is about 30 m), which keep only the lobes wound
## like the ring: a last resort, not the cut.
const REPAIR := [0.0, 0.001, 0.005, 0.02, 0.05, 0.15, 0.3]


## The index (0..2) of the level drawn at this zoom.
static func level_for(zoom: float) -> int:
	return 0 if zoom <= LEVEL_TOPS[0] else 1 if zoom <= LEVEL_TOPS[1] else 2


## The polygons of `dir`'s files as one mesh per level (null where a level is empty).
## code_of turns a w_p10_m into its hand code. Returns {"meshes": [3], "count": [3],
## "hand": {reach: code}, "skipped": polygons that did not triangulate}. A reach is in
## "hand" only if every one of its finest polygons reached the mesh: a line never leaves
## for a gap. Code 0 is never due, so its polygon is left out and the line stays.
static func build(dir: String, code_of: Callable) -> Dictionary:
	var verts := [PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
	var colors := [PackedColorArray(), PackedColorArray(), PackedColorArray()]
	var indices := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	var count := [0, 0, 0]
	var hand := {}
	var skipped := 0
	var broken := {}  ## reach -> true: a finest part of it did not triangulate
	for file: String in FILES:
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(dir + file))
		if not parsed is Dictionary:
			continue
		for feature in parsed.get("features", []):
			var props: Dictionary = feature["properties"]
			var level := clampi(int(props["lod"]), 1, 3) - 1
			var code: int = code_of.call(float(props["w_p10_m"]))
			if code == 0:
				continue
			var parts := triangulated(bridged(feature["geometry"]["coordinates"]))
			if parts.is_empty():
				skipped += 1
				if level == 2:
					broken[String(props["reach"])] = true
				continue
			for part: Array in parts:
				var base: int = verts[level].size()
				for p: Vector2 in part[0]:
					verts[level].append(p)
					colors[level].append(Color(0.0, code / 255.0, 0.0, 1.0))
				for i: int in part[1]:
					indices[level].append(base + i)
			count[level] += 1
			if level == 2:
				hand[String(props["reach"])] = code
	for reach: String in broken:
		hand.erase(reach)
	var meshes: Array = [null, null, null]
	for level in 3:
		if indices[level].is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts[level]
		arrays[Mesh.ARRAY_COLOR] = colors[level]
		arrays[Mesh.ARRAY_INDEX] = indices[level]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		meshes[level] = mesh
	return {"meshes": meshes, "count": count, "hand": hand, "skipped": skipped}


## A ring as [[points, triangle indices], ...]: itself, or its repaired parts. Empty when
## nothing triangulates.
static func triangulated(ring: PackedVector2Array) -> Array:
	var tri := _triangles(ring)
	if not tri.is_empty():
		return [[ring, tri]]
	if ring.size() < 3:
		return []
	var local := _local(ring)
	if Geometry2D.is_polygon_clockwise(local):
		local.reverse()
	for delta: float in REPAIR:
		var out: Array = []
		var whole := true
		var offset := Geometry2D.merge_polygons(local, PackedVector2Array()) if delta == 0.0 else Geometry2D.offset_polygon(local, delta)
		var outers := offset.filter(func(p: PackedVector2Array): return not Geometry2D.is_polygon_clockwise(p))
		# Parts wound the other way are holes, left wet; all of them so wound are the shape itself.
		for part: PackedVector2Array in (offset if outers.is_empty() else outers):
			var part_tri := Geometry2D.triangulate_polygon(part)
			if part_tri.is_empty():
				whole = false
				break
			var back := PackedVector2Array()
			for p in part:
				back.append(p / LOCAL + ring[0])
			out.append([back, part_tri])
		if whole and not out.is_empty():
			return out
	return []


static func _local(ring: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in ring:
		out.append((p - ring[0]) * LOCAL)
	return out


static func _triangles(ring: PackedVector2Array) -> PackedInt32Array:
	return Geometry2D.triangulate_polygon(_local(ring)) if ring.size() >= 3 else PackedInt32Array()


static func points(coords: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for c in coords:
		out.append(Vector2(float(c[0]), float(c[1])))
	return out


## A polygon with its holes as ONE ring: each hole, wound against the outer ring, is
## joined to it by a zero-width bridge between their two nearest vertices, so the
## triangulation (one ring at a time) leaves the island dry. A hole it cannot bridge
## cleanly is dropped, which only washes that island with water.
static func bridged(coords: Array) -> PackedVector2Array:
	var ring := _dedupe(points(coords[0]))
	for k in range(1, coords.size()):
		var hole := _dedupe(points(coords[k]))
		if hole.size() < 3:
			continue
		if Geometry2D.is_polygon_clockwise(hole) == Geometry2D.is_polygon_clockwise(ring):
			hole.reverse()
		var best := INF
		var i := 0
		var j := 0
		for a in ring.size():
			for b in hole.size():
				var d := ring[a].distance_squared_to(hole[b])
				if d < best:
					best = d
					i = a
					j = b
		var joined := PackedVector2Array()
		joined.append_array(ring.slice(0, i + 1))
		joined.append_array(hole.slice(j))
		joined.append_array(hole.slice(0, j + 1))
		joined.append_array(ring.slice(i))
		if not _triangles(joined).is_empty():
			ring = joined
	return ring


static func _dedupe(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in line:
		if out.is_empty() or not out[out.size() - 1].is_equal_approx(p):
			out.append(p)
	if out.size() > 1 and out[0].is_equal_approx(out[out.size() - 1]):
		out.remove_at(out.size() - 1)
	return out
