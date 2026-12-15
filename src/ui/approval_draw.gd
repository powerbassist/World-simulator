extends RefCounted

## The approval card's two drawn marks and its legend's swatches: the poll track (the poll,
## its margin and where the causes pull, on one axis) and a cause's last year as a line.
## Their quiet ink is UiTheme.CHART_QUIET; every value is also under the pointer.

const ApprovalReading = preload("res://src/ui/approval_reading.gd")
const ChartLine = preload("res://src/ui/chart_line.gd")
const DateText = preload("res://src/ui/date_text.gd")
const Num = preload("res://src/ui/num.gd")
const Strings = preload("res://src/ui/strings.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")


## One axis in points: the band is the poll's margin, the dot the poll, the hollow triangle
## above the axis where the causes pull.
class Track extends Control:
	const HEIGHT := 44.0
	const INSET := 8.0
	const AXIS_Y := 20.0
	## The triangle's top and point, and half its width.
	const MARK_TOP := 3.0
	const MARK_TIP := 13.0
	const MARK_HALF := 6.0

	var poll := 0.0
	var pull := NAN
	var margin := 0.0
	var domain := Vector2(0.0, 100.0)

	## The axis: from the ten below the lowest mark, 20 points wide or as many tens more as the
	## marks need, never past 0 or 100. `pull` is NAN with no causes to show.
	static func domain_for(poll_value: float, pull_to: float, band: float) -> Vector2:
		var low := poll_value - band
		var high := poll_value + band
		if not is_nan(pull_to):
			low = minf(low, pull_to)
			high = maxf(high, pull_to)
		var lo := clampf(10.0 * floorf((low - 2.0) / 10.0), 0.0, 80.0)
		var hi := lo + 20.0
		while high > hi and hi < 100.0:
			hi += 10.0
		return Vector2(lo, hi)

	func setup(poll_value: float, pull_to: float, band: float) -> void:
		poll = poll_value
		pull = pull_to
		margin = band
		domain = domain_for(poll, pull, margin)
		custom_minimum_size = Vector2(0.0, HEIGHT * UiTheme.text_scale())
		mouse_filter = Control.MOUSE_FILTER_PASS
		queue_redraw()

	func x_of(value: float) -> float:
		var inset := INSET * UiTheme.text_scale()
		return inset + (size.x - inset * 2.0) * (clampf(value, domain.x, domain.y) - domain.x) / (domain.y - domain.x)

	func _draw() -> void:
		var s := UiTheme.text_scale()
		var y := AXIS_Y * s
		draw_line(Vector2(x_of(domain.x), y), Vector2(x_of(domain.y), y), UiTheme.CHART_QUIET, 2.0)
		var step := 5.0 if domain.y - domain.x <= 30.0 else (10.0 if domain.y - domain.x <= 60.0 else 20.0)
		var font := get_theme_default_font()
		var fs := roundi(UiTheme.SIZE_MICRO * s)
		var at := domain.x
		while at <= domain.y + 0.01:
			var x := x_of(at)
			draw_line(Vector2(x, y - 3.0 * s), Vector2(x, y + 3.0 * s), UiTheme.CHART_QUIET, -1.0)
			var text := "%d" % roundi(at)
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(font, Vector2(clampf(x - width * 0.5, 0.0, size.x - width), 40.0 * s), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)
			at += step
		var band := StyleBoxFlat.new()
		band.bg_color = UiTheme.CHART_QUIET
		band.set_corner_radius_all(roundi(5.0 * s))
		draw_style_box(band, Rect2(x_of(poll - margin), y - 5.0 * s, x_of(poll + margin) - x_of(poll - margin), 10.0 * s))
		draw_circle(Vector2(x_of(poll), y), 7.0 * s, UiTheme.SHEET, true, -1.0, true)
		draw_circle(Vector2(x_of(poll), y), 5.0 * s, UiTheme.TEXT, true, -1.0, true)
		if not is_nan(pull):
			var x := x_of(pull)
			var a := Vector2(x - MARK_HALF * s, MARK_TOP * s)
			draw_polyline(PackedVector2Array([a, Vector2(x + MARK_HALF * s, MARK_TOP * s), Vector2(x, MARK_TIP * s), a]),
				UiTheme.TEXT, 1.5, true)

	func _get_tooltip(at: Vector2) -> String:
		if not is_nan(pull) and at.y <= (MARK_TIP + 2.0) * UiTheme.text_scale() and absf(at.x - x_of(pull)) <= (MARK_HALF + 3.0) * UiTheme.text_scale():
			return Strings.t("Where the causes pull: %s") % Num.f(pull, 1)
		if at.x >= x_of(poll - margin) and at.x <= x_of(poll + margin):
			return Strings.t("The poll says %s%%. Opinion is somewhere from %s to %s") % [Num.f(poll, 0),
				Num.f(maxf(poll - margin, 0.0), 0), Num.f(minf(poll + margin, 100.0), 0)]
		return ""


## A cause's months as a line against zero, its last value a dot in the sign's tone. The rows
## of one card share a scale, so a bigger cause draws bigger.
class Trace extends Control:
	const SIZE := Vector2(96.0, 26.0)
	const DOT := 3.5
	const PAD := 0.2

	var values := PackedFloat64Array()
	var months: Array = []
	var domain := Vector2(-1.0, 1.0)

	## The scale `rows` share: their values and a little room, widened to hold zero.
	static func domain_of(rows: Array) -> Vector2:
		var lo := 0.0
		var hi := 0.0
		for row in rows:
			for v in (row["trace"] as PackedFloat64Array):
				lo = minf(lo, v - PAD)
				hi = maxf(hi, v + PAD)
		return Vector2(lo, maxf(hi, lo + PAD))

	func setup(points: PackedFloat64Array, point_months: Array, scale_range: Vector2) -> void:
		values = points
		months = point_months
		domain = scale_range
		custom_minimum_size = SIZE * UiTheme.text_scale()
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_PASS
		queue_redraw()

	func _draw() -> void:
		var plot := Rect2(DOT, DOT, size.x - DOT * 2.0, size.y - DOT * 2.0)
		var span := domain.y - domain.x
		var zero := plot.position.y + plot.size.y * (1.0 - clampf(-domain.x / span, 0.0, 1.0))
		draw_dashed_line(Vector2(plot.position.x, zero), Vector2(plot.end.x, zero), UiTheme.CHART_QUIET, -1.0, 3.0)
		if values.is_empty():
			return
		var inside := PackedFloat64Array()
		for v in values:
			inside.append(clampf(v, domain.x, domain.y))
		var line := ChartLine.points(inside, plot, domain)
		var last := line[-1]
		if line.size() >= 2:
			draw_polyline(line, UiTheme.CHART_QUIET, 2.0, true)
		else:
			last.x = plot.end.x
		var tone := UiTheme.TEXT_DIM
		if absf(values[-1]) >= ApprovalReading.LEAST:
			tone = UiTheme.GOOD if values[-1] > 0.0 else UiTheme.BAD
		draw_circle(last, DOT, tone, true, -1.0, true)

	## The month under the pointer: the width cut into one slice a month.
	func _get_tooltip(at: Vector2) -> String:
		var n := mini(values.size(), months.size())
		if n == 0:
			return ""
		var i := clampi(floori(at.x / maxf(size.x, 1.0) * n), 0, n - 1)
		return "%s · %s" % [DateText.mon_year(int(months[i][1]), int(months[i][0])), ApprovalReading.points_text(values[i])]


## A legend swatch: the margin's band, or the pull's triangle, hollow as the track draws it.
class Swatch extends Control:
	var band := true

	func setup(is_band: bool) -> void:
		band = is_band
		custom_minimum_size = (Vector2(18.0, 8.0) if band else Vector2(12.0, 9.0)) * UiTheme.text_scale()
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if band:
			var box := StyleBoxFlat.new()
			box.bg_color = UiTheme.CHART_QUIET
			box.set_corner_radius_all(roundi(size.y * 0.5))
			draw_style_box(box, Rect2(Vector2.ZERO, size))
		else:
			# In by half the stroke, so the outline is not cut at the control's edge.
			var a := Vector2(0.75, 0.75)
			draw_polyline(PackedVector2Array([a, Vector2(size.x - a.x, a.y), Vector2(size.x * 0.5, size.y - a.y), a]),
				UiTheme.TEXT, 1.5, true)
