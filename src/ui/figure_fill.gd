extends "res://src/ui/chart_line.gd"

## The sparkline with the ground under it filled, for a head figure's plate (H1, look C).


func _draw_spark() -> void:
	var values: PackedFloat64Array = _series[0]["values"]
	var pts := points(values, plot_rect(), _range)
	var foot := size.y
	pts.append(Vector2(pts[-1].x, foot))
	pts.append(Vector2(pts[0].x, foot))
	draw_colored_polygon(pts, Color(UiTheme.TEXT, 0.12))
	super()
