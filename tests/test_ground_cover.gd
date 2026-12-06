extends SceneTree

## Headless test: godot --headless --script res://tests/test_ground_cover.gd
## Non-zero exit on any failure.
##
## V5.4b, the land-cover wash ("V1 Quiet wash", the author's pick). What the suite can pin:
## the wash stays a wash (Diane's bounds, in OKLab, on the ground's own tones), the class map
## sits on the ground's grid, the CPU and the shader agree on every uniform's name, the wash
## OFF leaves the ground exactly as it was (a multiplier of 1 and an amount of 0, reset every
## frame so a stale 1 never survives), and the wash is OFF by default, so no player sees it
## before its legend switch and credit exist. The pixels are screenshot.gd's (--cover-on).

const GroundCover = preload("res://src/ui/ground_cover.gd")
const MapGround = preload("res://src/ui/map_ground.gd")
const GroundPyramid = preload("res://src/ui/ground_pyramid.gd")

## A mid hillshaded ground and the bare paper tone: the two ends the wash multiplies.
const MID_GROUND := Color(0.525, 0.494, 0.427)

var _failures: Array[String] = []


func _init() -> void:
	# First: the class map's decode is a static that, once started, stays started.
	_check_no_decode_while_off()
	_check_wash_bounds()
	_check_palette()
	_check_shader_names()
	_check_grid()
	_check_off_is_todays_ground()
	_check_off_by_default()
	_check_cpu_mirror_of_the_shader()
	_check_screenshot_waits_for_the_decode()
	_finish()


func _lin(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)


## Rec. 709 colour to OKLab (Ottosson), the space Diane's bounds are written in.
func _oklab(c: Color) -> Vector3:
	var r := _lin(c.r)
	var g := _lin(c.g)
	var b := _lin(c.b)
	var l := pow(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b, 1.0 / 3.0)
	var m := pow(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b, 1.0 / 3.0)
	var s := pow(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b, 1.0 / 3.0)
	return Vector3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


## Diane's V1 bounds: colour added at most 0.03 chroma and lightness moved by at most 0.06,
## on the ground's mid tone; V2 (0.05 and 0.10) is the next pick up and must stay out of it.
func _check_wash_bounds() -> void:
	var base := _oklab(MID_GROUND)
	for row: Dictionary in GroundCover.CLASSES:
		var m: Vector3 = row["mul"]
		var washed := _oklab(Color(MID_GROUND.r * m.x, MID_GROUND.g * m.y, MID_GROUND.b * m.z))
		var added := Vector2(washed.y - base.y, washed.z - base.z).length()
		if added > 0.03:
			_failures.append("%s adds %.3f chroma, the quiet wash allows 0.03" % [row["label"], added])
		if absf(washed.x - base.x) > 0.06:
			_failures.append("%s moves lightness by %.3f, the quiet wash allows 0.06" % [row["label"], washed.x - base.x])


func _check_palette() -> void:
	var pal := GroundCover.palette()
	if pal.size() != 6:
		_failures.append("the shader's palette has %d rows, want 6 (not tinted and five classes)" % pal.size())
		return
	if pal[0] != Vector4(1.0, 1.0, 1.0, 1.0):
		_failures.append("class 0 (not tinted) does not multiply by exactly 1: %s" % [pal[0]])
	var labels := {}
	for row: Dictionary in GroundCover.CLASSES:
		labels[row["label"]] = true
	if labels.size() != GroundCover.CLASSES.size() or GroundCover.CLASSES.size() != 5:
		_failures.append("the five classes do not have five distinct labels")


## Every parameter the CPU sets is a uniform the shader declares: a renamed uniform makes
## set_shader_parameter() a silent no-op and the wash simply never shows.
func _check_shader_names() -> void:
	var names := {}
	for u: Dictionary in MapGround.SHADER.get_shader_uniform_list():
		names[String(u["name"])] = true
	for n in ["cover", "cover_origin", "cover_span", "cover_texels", "tint_amount", "tint_mul", "flat_amount", "paper"]:
		if not names.has(n):
			_failures.append("map_ground.gdshader declares no uniform %s" % n)


## The class map is on the ground's grid: the same extent, the 128 px/deg level's own density.
func _check_grid() -> void:
	var tex := GroundCover.finish_now()
	if tex == null:
		_failures.append("the class map did not decode")
		return
	var side: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GroundCover.SIDECAR_PATH))
	var ground := MapGround.bounds()
	var extent := Rect2(float(side["lon_min"]), float(side["lat_min"]),
		float(side["lon_max"]) - float(side["lon_min"]), float(side["lat_max"]) - float(side["lat_min"]))
	if extent != ground:
		_failures.append("the class map's extent %s is not the ground's %s" % [extent, ground])
	var pyr = GroundPyramid.load_index()
	var level128: Dictionary = pyr.levels[0]
	if int(side["px_per_deg"]) != int(level128["px_per_deg"]) or tex.get_width() != int(level128["width"]) or tex.get_height() != int(level128["height"]):
		_failures.append("the class map is %dx%d at %s px/deg, the 128 level is %sx%s" % [tex.get_width(), tex.get_height(), side["px_per_deg"], level128["width"], level128["height"]])
	var img := tex.get_image()
	var top := 0
	for step in 400:
		var v := int(round(img.get_pixel((step * 977) % img.get_width(), (step * 541) % img.get_height()).r * 255.0))
		top = maxi(top, v)
	if top > 5:
		_failures.append("a class value of %d is past the five classes" % top)
	if GroundCover.credit().find("ESA WorldCover") < 0 or GroundCover.credit().find("Copernicus Sentinel") < 0:
		_failures.append("the credit line is not the licence's: %s" % GroundCover.credit())


## With the wash off the ground is today's: the amount is 0 (the shader multiplies by
## mix(1, m, 0), exactly 1) and a stale 1 from a frame with the wash on is reset by the next
## frame's apply(), so switching it off or losing the class map never leaves it showing.
func _check_off_is_todays_ground() -> void:
	var mat := MapGround.material()
	var was := GroundCover.on
	GroundCover.on = true
	GroundCover.apply(mat, Vector2(10, 20), Vector2(110, 70))
	if mat.get_shader_parameter("tint_amount") != 1.0:
		_failures.append("the wash is on, the class map is loaded and tint_amount is %s" % mat.get_shader_parameter("tint_amount"))
	if mat.get_shader_parameter("cover_origin") != Vector2(10, 20) or mat.get_shader_parameter("cover_span") != Vector2(100, 50):
		_failures.append("the class map's place on screen is not the ground rect")
	GroundCover.on = false
	GroundCover.apply(mat, Vector2(10, 20), Vector2(110, 70))
	if mat.get_shader_parameter("tint_amount") != 0.0:
		_failures.append("the wash is off and tint_amount is still %s" % mat.get_shader_parameter("tint_amount"))
	GroundCover.on = was


## Off by default: the credit its licence asks for waits with the switch (the author, 2026-12-06).
func _check_off_by_default() -> void:
	if GroundCover.on:
		_failures.append("the land-cover wash is on by default; it stays off until its legend switch and credit land")


## QA's m5: nothing starts the 600 ms class-map decode while the wash is off (the shipped default),
## and it starts the frame the wash is asked for. Goes through MapGround.wash(), the draw's own step.
func _check_no_decode_while_off() -> void:
	var mat := MapGround.material()
	var was := GroundCover.on
	GroundCover.on = false
	MapGround.wash(mat, Vector2.ZERO, Vector2(10, 10))
	if GroundCover.started():
		_failures.append("the wash is off and the draw still started the class map's decode")
	GroundCover.on = true
	MapGround.wash(mat, Vector2.ZERO, Vector2(10, 10))
	if not GroundCover.started():
		_failures.append("the wash is on and the draw did not start the class map's decode")
	GroundCover.on = was


## The shader's lookup, mirrored in GDScript (GroundCover.wash_at): at the centre of a texel the
## wash is exactly that texel's class colour, on known places so a flipped latitude, a dropped
## half texel or a palette slip fails here. The classes at these places were read off the baked map.
func _check_cpu_mirror_of_the_shader() -> void:
	var tex := GroundCover.finish_now()
	if tex == null:
		return
	var img := tex.get_image()
	var side: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GroundCover.SIDECAR_PATH))
	var lon_min := float(side["lon_min"])
	var lat_max := float(side["lat_max"])
	var ppd := float(side["px_per_deg"])
	var k := 10.0  # screen pixels per degree, an arbitrary scale
	var span := Vector2(img.get_width(), img.get_height()) / ppd * k
	var pal := GroundCover.palette()
	for place: Array in [["Beauce", 2.0, 48.3, 2], ["Paris", 2.35, 48.86, 3], ["Lapland", 27.0, 67.5, 1],
			["Mont Blanc", 6.86, 45.83, 5], ["the Mediterranean", 5.0, 40.0, 0]]:
		var x := int((float(place[1]) - lon_min) * ppd)
		var y := int((lat_max - float(place[2])) * ppd)
		var cls := int(round(img.get_pixel(x, y).r * 255.0))
		if cls != int(place[3]):
			_failures.append("the class map reads %d at %s, expected %d: the grid's orientation moved" % [cls, place[0], place[3]])
			continue
		var centre := Vector2((float(x) + 0.5) / ppd * k, (float(y) + 0.5) / ppd * k)
		var got := GroundCover.wash_at(img, centre, Vector2.ZERO, span)
		var want := Vector3(pal[cls].x, pal[cls].y, pal[cls].z)
		if got.distance_to(want) > 0.001:
			_failures.append("the wash at %s is %s, the class %d colour is %s" % [place[0], got, cls, want])
	# A texel whose right-hand neighbour is another class: a lookup that drops the half texel blends them.
	for y in range(2000, 2400):
		var found := false
		for x in range(3000, 3600):
			var a := int(round(img.get_pixel(x, y).r * 255.0))
			var b := int(round(img.get_pixel(x + 1, y).r * 255.0))
			var below := int(round(img.get_pixel(x, y + 1).r * 255.0))
			if a != b and a == below:
				var got := GroundCover.wash_at(img, Vector2(float(x) + 0.5, float(y) + 0.5) / ppd * k, Vector2.ZERO, span)
				var want := Vector3(pal[a].x, pal[a].y, pal[a].z)
				if got.distance_to(want) > 0.001:
					_failures.append("at a class edge the wash is not the texel's own colour (the half texel is dropped?)")
				found = true
				break
		if found:
			break


## QA's m8: screenshot.gd's --cover-on forces the wash and WAITS for the class map. Without the
## wait the capture is taken before the 600 ms decode lands and shows today's ground (found by
## Diane's gate on 35166d8a: 0 differing pixels against the wash off). A text guard, since the
## tool needs a window.
func _check_screenshot_waits_for_the_decode() -> void:
	var text := FileAccess.get_file_as_string("res://tools/screenshot.gd")
	if text.find("\"--cover-on\"") < 0:
		_failures.append("tools/screenshot.gd does not parse --cover-on")
	var on_at := text.find("if _cover_on:")
	var wait_at := text.find("GroundCover.finish_now()", on_at)
	var set_at := text.find("GroundCover.on = true", on_at)
	if on_at < 0 or set_at < 0 or wait_at < set_at or wait_at - on_at > 400:
		_failures.append("the --cover-on branch must set GroundCover.on and then call GroundCover.finish_now()")


func _finish() -> void:
	if _failures.is_empty():
		print("test_ground_cover: OK")
		quit(0)
	else:
		for f in _failures:
			print("FAIL: ", f)
		quit(1)
