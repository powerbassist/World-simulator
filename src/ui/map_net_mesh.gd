extends RefCounted

## V5.4b. OPEN polylines as ONE line mesh in lon/lat: the roads, railways, rivers and
## waterways of data/network/. map_line_mesh.gd's sibling, for lines that do not close.
## Same lever (V4.10c): a layer is one draw call and a pan or a zoom touches nothing;
## colour and width live in a palette the shader reads (map_net.gdshader).
##
## Vertex encoding (map_net.gdshader reads it):
##   VERTEX    lon, lat
##   COLOR.r   palette index / 255
##   COLOR.g   the hand code / 255: 0 for a line drawn at every zoom, else the line
##             leaves where its river polygon takes over (map_water.gd)
##   COLOR.ba  distance along the line from its start, in ALONG_STEP degrees, low byte
##             then high byte -- what the railway's ties are measured on
##   UV        the miter, signed for the side
## A BOUND: COLOR is read after the canvas multiplied it by the item's inherited
## modulate, which nothing sets (map_line_mesh.gd's note holds here too).
## shortcut: the along count wraps at 65 535 steps (65 deg), far past any one line of
## the data; a longer line would restart its ties' phase there, not break.

const MITER_LIMIT := 2.0
const ALONG_STEP := 0.001


## lines: Array[PackedVector2Array] in DRAW order. Returns null when no line had two
## distinct points. max_hop > 0 cuts a line at any segment longer than that many degrees
## (east-west scaled by cos latitude): a road's vertices are dense, so a long hop is a
## ferry leg across open water, and the line ends at each coast instead of crossing it.
## hands: one hand code per line, or empty for none.
static func build(lines: Array, palette_index := 0, max_hop := 0.0, hands: Array = []) -> ArrayMesh:
	assert(palette_index < 256, "the palette index is one byte of COLOR")
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for n in lines.size():
		var hand := float(hands[n]) / 255.0 if not hands.is_empty() else 0.0
		for pts in _runs(_clean(lines[n]), max_hop):
			_strip(pts, verts, colors, uvs, indices, palette_index / 255.0, hand)
	if indices.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The line cut at every hop over max_hop (the whole line when max_hop is 0).
static func _runs(pts: PackedVector2Array, max_hop: float) -> Array:
	if max_hop <= 0.0 or pts.size() < 2:
		return [pts]
	var out: Array = []
	var run := PackedVector2Array([pts[0]])
	for i in range(1, pts.size()):
		var d := pts[i] - pts[i - 1]
		d.x *= cos(deg_to_rad(pts[i].y))
		if d.length() > max_hop:
			out.append(run)
			run = PackedVector2Array()
		run.append(pts[i])
	out.append(run)
	return out


static func _strip(pts: PackedVector2Array, verts: PackedVector2Array, colors: PackedColorArray,
		uvs: PackedVector2Array, indices: PackedInt32Array, index: float, hand: float) -> void:
	var count := pts.size()
	if count < 2:
		return
	var normals := PackedVector2Array()
	for i in count - 1:
		var d := (pts[i + 1] - pts[i]).normalized()
		normals.append(Vector2(-d.y, d.x))
	var base := verts.size()
	var along := 0.0
	for i in count:
		if i > 0:
			along += pts[i].distance_to(pts[i - 1])
		var steps := int(roundf(along / ALONG_STEP)) % 65536
		var tag := Color(index, hand, float(steps & 255) / 255.0, float(steps >> 8) / 255.0)
		var miter := _miter(normals, i)
		verts.append(pts[i])
		colors.append(tag)
		uvs.append(miter)
		verts.append(pts[i])
		colors.append(tag)
		uvs.append(-miter)
	for i in count - 1:
		var a0 := base + 2 * i
		var a1 := base + 2 * (i + 1)
		indices.append_array([a0, a1, a0 + 1, a0 + 1, a1, a1 + 1])


## The vertex's push direction, over the half width: the two segments' normals joined,
## stretched to keep the line's width round a bend and clamped so a hairpin cannot
## throw a vertex across the map. An end takes its one segment's normal.
static func _miter(normals: PackedVector2Array, i: int) -> Vector2:
	if i == 0:
		return normals[0]
	if i == normals.size():
		return normals[i - 1]
	var after := normals[i]
	var m := normals[i - 1] + after
	if m.length_squared() < 1e-12:
		return after
	m = m.normalized()
	return m * minf(1.0 / maxf(m.dot(after), 1e-6), MITER_LIMIT)


## The line without repeated points (a zero-length segment has no normal).
static func _clean(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in line:
		if out.is_empty() or not out[out.size() - 1].is_equal_approx(p):
			out.append(p)
	return out


## The badges: one mesh for a list of lon/lat points. Each is a rim disc, a body disc
## and a small glyph, all as vertices offset from the point in badge radii (UV, y up;
## map_badge.gdshader scales them to pixels). kind "port" draws an anchor, anything
## else a plane. Colours are the badge's own.
static func build_badges(points: PackedVector2Array, kind: String, rim: Color, body: Color) -> ArrayMesh:
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for p in points:
		_disc(verts, colors, uvs, indices, p, 1.16, rim)
		_disc(verts, colors, uvs, indices, p, 1.0, body)
		for seg: Array in glyph(kind):
			_bar(verts, colors, uvs, indices, p, seg[0], seg[1], rim)
	if indices.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


const DISC_SEGMENTS := 14
const BAR_HALF := 0.11


static func _disc(verts: PackedVector2Array, colors: PackedColorArray, uvs: PackedVector2Array,
		indices: PackedInt32Array, at: Vector2, radius: float, color: Color) -> void:
	var base := verts.size()
	verts.append(at)
	colors.append(color)
	uvs.append(Vector2.ZERO)
	for i in DISC_SEGMENTS:
		verts.append(at)
		colors.append(color)
		uvs.append(Vector2.from_angle(TAU * float(i) / DISC_SEGMENTS) * radius)
	for i in DISC_SEGMENTS:
		indices.append_array([base, base + 1 + i, base + 1 + (i + 1) % DISC_SEGMENTS])


## A line from `a` to `b` (badge radii) as a quad BAR_HALF each side.
static func _bar(verts: PackedVector2Array, colors: PackedColorArray, uvs: PackedVector2Array,
		indices: PackedInt32Array, at: Vector2, a: Vector2, b: Vector2, color: Color) -> void:
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x) * BAR_HALF
	var base := verts.size()
	for corner in [a - n, a + n, b + n, b - n]:
		verts.append(at)
		colors.append(color)
		uvs.append(corner)
	indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


## y up: the stem, the bar across it near the top, and a cup below.
static func _anchor() -> Array:
	var out: Array = [
		[Vector2(0, 0.55), Vector2(0, -0.5)],
		[Vector2(-0.35, 0.25), Vector2(0.35, 0.25)],
	]
	var prev := Vector2(0.45, -0.05)
	for i in range(1, 7):
		var a := PI * float(i) / 6.0
		var next := Vector2(cos(a), -sin(a)) * 0.45 + Vector2(0, -0.05)
		out.append([prev, next])
		prev = next
	return out


## A badge's glyph as segments in badge radii, y up: the port's anchor, else the plane.
static func glyph(kind: String) -> Array:
	return _anchor() if kind == "port" else _plane()


## y up: a plane, nose up and right at 45 degrees, wings swept back and a small tail
## (a straight cross read as a medical plus, or the capital's circle-X turned).
static func _plane() -> Array:
	var out: Array = []
	for seg: Array in [
		[Vector2(0, 0.62), Vector2(0, -0.5)],
		[Vector2(0, 0.12), Vector2(-0.58, -0.28)],
		[Vector2(0, 0.12), Vector2(0.58, -0.28)],
		[Vector2(0, -0.38), Vector2(-0.24, -0.6)],
		[Vector2(0, -0.38), Vector2(0.24, -0.6)],
	]:
		out.append([_turn(seg[0]), _turn(seg[1])])
	return out


## Clockwise by 45 degrees (y up): the nose from up to up-right.
static func _turn(v: Vector2) -> Vector2:
	return Vector2(v.x + v.y, v.y - v.x) * 0.70710678
