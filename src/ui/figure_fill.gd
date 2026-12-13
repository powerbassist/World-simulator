extends "res://src/ui/chart_line.gd"

## The sparkline with the ground between it and its zero line filled, for a head figure's plate (H1, look C).


func _draw_spark() -> void:
	var values: PackedFloat64Array = _series[0]["values"]
	var pts := points(values, plot_rect(), _range)
	var zy := zero_y()
	for i in pts.size() - 1:
		for piece in under(pts[i], pts[i + 1], zy if zy >= 0.0 else size.y):
			draw_colored_polygon(piece, Color(UiTheme.TEXT, 0.12))
	super()


## The ground between one stretch of the curve and `base` (the zero line, so a deficit reads as a hollow under it and a
## surplus as a mound over it): one shape, two where the stretch crosses, none where it lies on it. A corner within half a
## pixel of the line is left off, since a shape with no area logs an error on every redraw.
static func under(a: Vector2, b: Vector2, base: float) -> Array[PackedVector2Array]:
	var ends := PackedVector2Array([a, b])
	if (a.y - base) * (b.y - base) < 0.0:
		ends.insert(1, a.lerp(b, (base - a.y) / (b.y - a.y)))
	var out: Array[PackedVector2Array] = []
	for i in ends.size() - 1:
		var shape := PackedVector2Array([ends[i], ends[i + 1]])
		for end in [ends[i + 1], ends[i]]:
			if absf(end.y - base) > 0.5:
				shape.append(Vector2(end.x, base))
		if shape.size() > 2:
			out.append(shape)
	return out
