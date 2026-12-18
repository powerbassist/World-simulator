extends RefCounted

## The ground at depth -- V4.10a. A paper-and-hillshade texture baked once by
## tools/ground_generate.py from NOAA ETOPO 2022 relief and the repo's own
## geometry; provenance in docs/data-sources.md.
##
## It RETIRES the satellite at depth rather than scaling it. V3.1 refused
## per-tile raster LOD with a measured reason (the raster is one quad; fill rate
## never moved), and nothing here overturns that: the photograph keeps globe
## view, where its 15 texels per degree are honest, and hands off to this one
## quad as the zoom outruns them. The minimap is globe view by definition and
## keeps the photograph.
##
## Read as bytes and never through the import system, for map_raster.gd's
## reason in full: the editor's imported copy lives in .godot/, which a fresh
## clone does not have while tools/run_tests.sh runs headless straight from the
## repo. The committed `.webp.import` is `importer="keep"` for the same reason
## the Blue Marble's is.
##
## The bounds come from the sidecar the generator wrote beside the image, so the
## rect the ground is drawn into is the rect it was baked for and is authored
## nowhere else. Mipmapped on decode: at the band's low edge the 60 texel/deg
## image lands on 15 screen px/deg, a 4:1 minification that shimmers without
## them.

const PATH := "res://assets/map/ground_europe.webp"
const SIDECAR_PATH := "res://assets/map/ground_europe.json"

## The satellite's texel density: 5400 px across 360 degrees (map_raster.gd's
## asset). The band is derived from it, not chosen: the photograph is drawn 1:1
## at zoom SAT_TEXELS_PER_DEG / BASE_SCALE (1.25 with map_view's 12 px/deg) and
## the ground starts fading in there; tests/test_map_ground.gd re-derives this
## number from the decoded raster so a new photograph cannot silently move the
## band.
const SAT_TEXELS_PER_DEG := 15.0

## The upscale at which the photograph has gone visibly soft and the ground has
## fully taken over: 2x, zoom 2.5. The opening fit (2.08) therefore lands most of
## the way to the ground -- the author signed that off at the V4.10a plan gate.
const BAND_UPSCALE_END := 2.0

## V5.4b. The ground is a 60 px per degree hillshade: stretched 1.6 times at zoom 8
## and 6.4 at 32, where it reads as a smear. So past 8 the shading fades to plain
## paper, complete at 16, and the network is the content (Diane's "How deep can the
## map zoom?"). THE ONE PLACE the fade lives: a finer ground later changes
## FLAT_FROM / FLAT_TO and nothing else (map_ground.gdshader holds the mixing).
const FLAT_FROM := 8.0
const FLAT_TO := 16.0
## With the tile pyramid the relief is real to zoom 40 (the 240 px/deg level, 2x-stretched
## by the same softness rule), past MAX_ZOOM 32: the fade to paper only waits there, as a
## guard if MAX_ZOOM is ever raised, and is 0 across the whole range the player can reach.
const FLAT_DEEP_FROM := 40.0
const FLAT_DEEP_TO := 64.0
## ground_generate.py's PAPER, the flat tone the hillshade multiplies.
const PAPER := Vector3(0.70, 0.66, 0.57)

static var _cached: ImageTexture = null
static var _sidecar: Dictionary = {}
static var _attempted := false
## V5.4b. The finer levels, or null (the base ground then fades to paper from FLAT_FROM).
static var _pyramid: RefCounted = null
## The probe's switch (tools/frame_probe.gd): the finer tiles on or off in one run, to price them.
static var tiles_on := true


## Returns null if the asset is missing or undecodable, and the map then draws
## exactly as it did before V4.10a: the satellite at every zoom. A missing ground
## makes depth plainer, never makes the game fail to start.
static func texture() -> ImageTexture:
	_load_once()
	return _cached


## The sidecar as written by the generator, or {} if absent.
static func sidecar() -> Dictionary:
	_load_once()
	return _sidecar


## The ground's lon/lat rect, origin at (lon_min, lat_min). Rect2() if absent.
static func bounds() -> Rect2:
	_load_once()
	if _sidecar.is_empty():
		return Rect2()
	var lon_min := float(_sidecar["lon_min"])
	var lat_min := float(_sidecar["lat_min"])
	return Rect2(lon_min, lat_min,
		float(_sidecar["lon_max"]) - lon_min, float(_sidecar["lat_max"]) - lat_min)


## 0 while the photograph is at or under 1:1, 1 once it is upscaled 2x, a
## smoothstep between. Pure: the zoom and map_view's base scale are passed in so
## this file does not depend on map_view (data -> sim -> ui holds inside ui too).
static func band_alpha(zoom: float, base_scale: float) -> float:
	var z0 := SAT_TEXELS_PER_DEG / base_scale
	return smoothstep(z0, z0 * BAND_UPSCALE_END, zoom)


const SHADER = preload("res://src/ui/map_ground.gdshader")
const GroundPyramid = preload("res://src/ui/ground_pyramid.gd")
const GroundCover = preload("res://src/ui/ground_cover.gd")


## The ground layer's material: the flatten shader, its paper tone set.
static func material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("paper", PAPER)
	return m


## The hillshade over the photograph: the whole base ground first, then the finer tiles the
## zoom asks for on top of it, its flatten and its land-cover wash set EVERY frame (the
## material is shared by nothing else, but a stale value would show on the next frame the
## ground comes back). `view` is the visible lon/lat rect. Asks the canvas to draw again
## while tiles or the class map are still on their way, one decode a frame.
static func draw(canvas: CanvasItem, ground: Texture2D, mat: ShaderMaterial, bounds: Rect2,
		zoom: float, alpha: float, to_screen: Callable, view: Rect2) -> void:
	mat.set_shader_parameter("flat_amount", flat_amount(zoom))
	if alpha <= 0.0:
		return
	var tl: Vector2 = to_screen.call(bounds.position.x, bounds.end.y)
	var br: Vector2 = to_screen.call(bounds.end.x, bounds.position.y)
	var more := wash(mat, tl, br)
	canvas.draw_texture_rect(ground, Rect2(tl, br - tl), false, Color(1.0, 1.0, 1.0, alpha))
	if _pyramid != null and tiles_on:
		# One degree of longitude on screen is the density the level is picked for, read off
		# the view's own projection so this file never learns map_view's base scale.
		var ppd: float = (to_screen.call(1.0, 0.0) as Vector2).x - (to_screen.call(0.0, 0.0) as Vector2).x
		var want := GroundPyramid.level_for(ppd, _pyramid.ppds(), BAND_UPSCALE_END)
		more = _pyramid.draw(canvas, view, want, alpha, to_screen) or more
	if more:
		canvas.queue_redraw()


## The wash's frame: starts the class map's decode only while the wash is wanted, collects it
## when it lands, sets the shader. True while the decode is still running.
static func wash(mat: ShaderMaterial, tl: Vector2, br: Vector2) -> bool:
	if GroundCover.on:
		GroundCover.start()
	var more := GroundCover.pending()
	GroundCover.apply(mat, tl, br)
	return more


## 0 up to zoom 8, 1 from 16, a smoothstep between: how far the shading has gone WITHOUT the
## tile pyramid. The fallback; flat_amount() is what the draw uses.
static func flat_alpha(zoom: float) -> float:
	return smoothstep(FLAT_FROM, FLAT_TO, zoom)


## The fade the draw sets: the base ground's own from zoom 8 when there is no pyramid, the
## guard's from 40 when there is.
static func flat_amount(zoom: float) -> float:
	return flat_for(zoom, _pyramid != null and tiles_on)


static func flat_for(zoom: float, has_pyramid: bool) -> float:
	if not has_pyramid:
		return flat_alpha(zoom)
	return smoothstep(FLAT_DEEP_FROM, FLAT_DEEP_TO, zoom)


## The tile pyramid, or null if the index is absent. Loaded with the ground.
static func pyramid() -> RefCounted:
	_load_once()
	return _pyramid


static func _load_once() -> void:
	if _attempted:
		return
	_attempted = true

	var side_text := FileAccess.get_file_as_string(SIDECAR_PATH)
	var parsed = JSON.parse_string(side_text) if side_text != "" else null
	if not parsed is Dictionary:
		push_warning("ground sidecar not found at %s; the satellite stays at depth" % SIDECAR_PATH)
		return

	var bytes := FileAccess.get_file_as_bytes(PATH)
	if bytes.is_empty():
		push_warning("ground not found at %s; the satellite stays at depth" % PATH)
		return
	var image := Image.new()
	if image.load_webp_from_buffer(bytes) != OK:
		push_warning("ground at %s could not be decoded" % PATH)
		return
	image.generate_mipmaps()
	_sidecar = parsed
	_cached = ImageTexture.create_from_image(image)
	_pyramid = GroundPyramid.load_index()
