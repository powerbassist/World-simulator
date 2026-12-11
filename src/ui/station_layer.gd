extends "res://src/ui/line_layer.gd"

## V5.4d build sheet step 1: the pin of the station being placed. The pointer, its tag and
## the pan are the line layer's: only the points to grab and what is drawn differ.

## Vector2 lonlat, null before the first click.
var pin = null


func _ready() -> void:
	super()
	name = "StationLayer"  # i18n: ok a node name


func set_pin(at) -> void:
	pin = at
	queue_redraw()


func point_under(_at: Vector2) -> int:
	return -1


func _draw() -> void:
	if pin != null:
		draw_mark(self, _screen(pin), "stop", "", get_theme_default_font())
