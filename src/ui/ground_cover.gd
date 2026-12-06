extends RefCounted

## The land-cover wash on the ground -- V5.4b, the author's pick "V1 Quiet wash" (Diane's
## pages, 2026-12-06). A class map (ESA WorldCover 2021, CC BY 4.0, baked by
## tools/worldcover_generate.py onto the ground's own 128 px/deg grid) is read by the
## ground shader and multiplies the hillshade a little toward sage (trees), wheat (open),
## warm grey (built-up), tan (bare) and cool grey (snow and ice). It rides the ground's
## own quad and so can never touch the satellite photograph, which is the ground's alpha
## at work, and it sits under the network, the marks and the chrome.
##
## Two files, two licences: the hillshade is ETOPO (public domain) and the class map is
## WorldCover (attribution), so the wash is a SECOND texture multiplied at draw time and
## never baked into the ground (the data gate's one-source-per-file rule).
##
## The class map decodes on a worker thread. A PNG of 10 496 x 6 400 takes ~600 ms (measured
## headless, 2026-12-06), a hitch the boot would feel; the call that runs there is the
## engine's own Image method through a native Callable, so no GDScript runs on the worker
## (src/core/parallel.gd rule 5 is about GDScript's operator cache). The wash simply
## arrives when the decode does; until then the ground is today's. Nothing starts the decode
## while the wash is off.

const PATH := "res://assets/map/worldcover_classes.gpack"
const SIDECAR_PATH := "res://assets/map/worldcover_classes.json"

## The wash, one row per class value (the class map's pixel value, 1 to 5; 0 is "not
## tinted" and multiplies by 1). `mul` is what the shader multiplies the ground by and
## `swatch` the legend's chip: Diane's measured ground colours for V1, whose chroma stays
## under 0.03 OKLab and lightness under 0.06 (tests/test_ground_cover.gd re-checks it).
## Hues keep clear of the status tones: trees ~130 (GOOD ~160), open ~100 (WARN ~75).
const CLASSES := [
	{"label": "Trees", "mul": Vector3(0.933, 1.040, 0.972), "swatch": Color8(125, 131, 106)},  # i18n: msgid
	{"label": "Open land", "mul": Vector3(1.030, 1.111, 1.046), "swatch": Color8(138, 140, 114)},  # i18n: msgid
	{"label": "Built-up", "mul": Vector3(0.970, 1.000, 1.028), "swatch": Color8(130, 126, 112)},  # i18n: msgid
	{"label": "Bare ground", "mul": Vector3(0.896, 0.952, 0.972), "swatch": Color8(120, 120, 106)},  # i18n: msgid
	{"label": "Snow and ice", "mul": Vector3(0.918, 1.016, 1.138), "swatch": Color8(123, 128, 124)},  # i18n: msgid
]

## Whether the wash shows. OFF by default: no player sees it yet, because its legend switch and
## the credit its licence asks for (CC BY) land with the legend's redesign (the author, 2026-12-06).
## Held here, read by the draw every frame, so the map view needs no field of its own (it sits at
## its size ceiling); the screenshot tool's --cover-on and the probes set it.
static var on := false

static var _tex: ImageTexture = null
static var _side: Dictionary = {}
static var _task := -1
static var _image: Image = null
static var _attempted := false


## The palette the shader indexes: row 0 is "not tinted".
static func palette() -> PackedVector4Array:
	var out := PackedVector4Array([Vector4(1.0, 1.0, 1.0, 1.0)])
	for row: Dictionary in CLASSES:
		var m: Vector3 = row["mul"]
		out.append(Vector4(m.x, m.y, m.z, 1.0))
	return out


## The class map's texture once it has decoded, else null.
static func texture() -> ImageTexture:
	return _tex


## The credit line ESA asks for, from the sidecar the baker wrote; "" without the sidecar.
static func credit() -> String:
	_read_sidecar()
	return String(_side.get("credit", ""))


## True once a decode has been asked for (tests: nothing starts one while the wash is off).
static func started() -> bool:
	return _attempted


## Starts the decode, once. Called by the ground's draw when the wash is wanted.
static func start() -> void:
	if _attempted:
		return
	_attempted = true
	_read_sidecar()
	var bytes := FileAccess.get_file_as_bytes(PATH)
	if _side.is_empty() or bytes.is_empty():
		push_warning("land cover not found at %s; the ground stays untinted" % PATH)
		return
	_image = Image.new()
	_task = WorkerThreadPool.add_task(Callable(_image, "load_png_from_buffer").bind(bytes))


## True while the decode is still running, so the ground asks to be drawn again. Collects
## the texture on the frame the worker finishes.
static func pending() -> bool:
	if _task < 0:
		return false
	if not WorkerThreadPool.is_task_completed(_task):
		return true
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	var img := _image
	_image = null
	if img == null or img.get_width() != int(_side.get("width", -1)) or img.get_height() != int(_side.get("height", -1)):
		push_warning("land cover decoded at the wrong size; the ground stays untinted")
		return false
	_tex = ImageTexture.create_from_image(img)
	return false


## Waits for the decode and returns the texture: tests and the screenshot tool only, which
## have no later frame to collect it on.
static func finish_now() -> ImageTexture:
	start()
	while pending():
		OS.delay_msec(5)
	return _tex


## Sets the shader's wash for this frame: the grid's screen rect and whether it shows.
static func apply(mat: ShaderMaterial, grid_tl: Vector2, grid_br: Vector2) -> void:
	var show := on and _tex != null
	mat.set_shader_parameter("tint_amount", 1.0 if show else 0.0)
	if not show:
		return
	mat.set_shader_parameter("cover", _tex)
	mat.set_shader_parameter("cover_origin", grid_tl)
	mat.set_shader_parameter("cover_span", grid_br - grid_tl)
	mat.set_shader_parameter("cover_texels", Vector2(_tex.get_width(), _tex.get_height()))
	mat.set_shader_parameter("tint_mul", palette())


## The shader's wash at one screen point, in GDScript, over a class map image: the same texel
## centre (- 0.5), clamp and bilinear blend in colour as map_ground.gdshader, so a flipped
## latitude, a dropped half texel or a palette slip fails a headless test (the suite has no
## renderer to read the shader's pixels).
static func wash_at(img: Image, vpos: Vector2, origin: Vector2, span: Vector2) -> Vector3:
	var texels := Vector2(img.get_width(), img.get_height())
	var t := (vpos - origin) / span * texels - Vector2(0.5, 0.5)
	var i := Vector2i(floori(t.x), floori(t.y))
	var f := Vector2(t.x - floorf(t.x), t.y - floorf(t.y))
	var pal := palette()
	var hi := Vector2i(img.get_width() - 1, img.get_height() - 1)
	var mul := func(p: Vector2i) -> Vector3:
		var q := Vector2i(clampi(p.x, 0, hi.x), clampi(p.y, 0, hi.y))
		var c := clampi(int(round(img.get_pixel(q.x, q.y).r * 255.0)), 0, 5)
		return Vector3(pal[c].x, pal[c].y, pal[c].z)
	var top: Vector3 = (mul.call(i) as Vector3).lerp(mul.call(i + Vector2i(1, 0)), f.x)
	var bottom: Vector3 = (mul.call(i + Vector2i(0, 1)) as Vector3).lerp(mul.call(i + Vector2i(1, 1)), f.x)
	return top.lerp(bottom, f.y)


static func _read_sidecar() -> void:
	if not _side.is_empty():
		return
	var text := FileAccess.get_file_as_string(SIDECAR_PATH)
	var parsed = JSON.parse_string(text) if text != "" else null
	if parsed is Dictionary:
		_side = parsed
