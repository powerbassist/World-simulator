extends HSlider

## A budget slider drags RELATIVE and fine. The engine's own slider (and this page's bar until the closing gate)
## sets the value under the pointer, so a press jumped and 10 px moved a line by points of GDP. Here a press
## grabs the value where it stands and each pixel of travel adds per_px(): a fifth of a step, and never more
## money than GDP_PER_PX of GDP -- about 0.1 % of GDP for a few pixels. The box beside it takes any figure; the
## arrows are the engine's, one step. A press that does not travel changes nothing.

## A press that travelled was let go (the page reads at_today() then, pass 2 T9 on #443).
signal released

const PX_PER_STEP := 5.0
const GDP_PER_PX := 0.0002

## The most one pixel adds, in the slider's own unit, where the row's money is known (GDP_PER_PX of GDP).
var most_per_px := INF
var _dragging := false
var _travelled := false
var _from := 0.0
var _from_x := 0.0


func per_px() -> float:
	return minf(step / PX_PER_STEP, most_per_px)


## A press is being dragged (the page does not rebuild under it).
func is_dragging() -> bool:
	return _dragging


func _gui_input(event: InputEvent) -> void:
	if not editable:
		return
	# The engine calls this before the slider's own (Control::_call_gui_input): accepted here, its absolute press never runs.
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		var was := _dragging
		_dragging = button.pressed
		if button.pressed:
			_travelled = false
			_from = value
			_from_x = button.global_position.x
		accept_event()
		if was and not button.pressed:
			_let_go()
			if _travelled:
				released.emit()
		return
	var motion := event as InputEventMouseMotion
	if motion != null and _dragging:
		_travelled = true
		value = _from + (motion.global_position.x - _from_x) * per_px()
		accept_event()


## For a subclass: the button came up.
func _let_go() -> void:
	pass
