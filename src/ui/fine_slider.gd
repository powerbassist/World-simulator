extends HSlider

## A budget slider drags RELATIVE and fine. The engine's own slider (and this page's bar until the closing gate)
## sets the value under the pointer, so a press jumped and 10 px moved a line by points of GDP. Here a press
## grabs the value where it stands and each pixel of travel adds per_px(): a fifth of a step, and never more
## money than GDP_PER_PX of GDP -- about 0.1 % of GDP for a few pixels. The box beside it takes any figure; the
## arrows are the engine's, one step. A press that moves nothing changes nothing.

## A drag that moved the value was let go (the page reads at_today() then, pass 2 T9 on #443).
signal released
## A press let go that moved nothing (the Books page opens the row: the box is the way to any figure).
signal clicked

const PX_PER_STEP := 5.0
const GDP_PER_PX := 0.0002
## What one step is meant to be worth, of GDP: approximate, since step_for takes the round step nearest it.
const GDP_PER_STEP := 0.001

## The most one pixel adds, in the slider's own unit, where the row's money is known (GDP_PER_PX of GDP).
var most_per_px := INF
var _dragging := false
var _travelled := false
var _from := 0.0
var _from_x := 0.0


## The step the player drags and arrows by: `sim_step`, or finer where that is worth more than GDP_PER_STEP of GDP
## (France's income tax: 5 points were 2.5 % of it) -- then the 1, 2 or 5 nearest it on a log scale, as the sim rounds
## its own, among those that divide the sim's step (so the sim's grid stays on the slider's). `per_unit` bn a year
## per unit of the value; no money, or no GDP, keeps the sim's.
static func step_for(sim_step: float, per_unit: float, gdp_bn: float) -> float:
	if per_unit <= 0.0 or gdp_bn <= 0.0 or not is_finite(gdp_bn):
		return sim_step
	var most := gdp_bn * GDP_PER_STEP / per_unit
	if most >= sim_step:
		return sim_step
	var power := pow(10.0, floorf(log(most) / log(10.0)))
	var best := power  # a power of ten under the sim's 1, 2 or 5 always divides it
	for m in [0.5, 2.0, 5.0, 10.0]:
		var step: float = m * power
		if absf(sim_step / step - roundf(sim_step / step)) < 1e-6 and absf(log(step / most)) < absf(log(best / most)):
			best = step
	return minf(best, sim_step)


## The row's money paces it: its step (step_for) and the most a pixel adds. Before the value is set.
func pace(sim_step: float, per_unit: float, gdp_bn: float) -> void:
	step = step_for(sim_step, per_unit, gdp_bn)
	if per_unit > 0.0 and gdp_bn > 0.0:
		most_per_px = gdp_bn * GDP_PER_PX / per_unit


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
		accept_event()
		if button.pressed:
			_dragging = true
			_travelled = false
			_from = value
			_from_x = button.global_position.x
		elif _dragging:
			_end()
			if not _travelled:
				clicked.emit()
		return
	var motion := event as InputEventMouseMotion
	if motion != null and _dragging:
		# The release never reached us (a grab lost to another window): this is a hover, not a drag.
		if motion.button_mask & MOUSE_BUTTON_MASK_LEFT == 0:
			_end()
			return
		var before := value
		value = _from + (motion.global_position.x - _from_x) * per_px()
		# Travelled once the rate moved: a touch too small to move it must not read as a release near today.
		_travelled = _travelled or value != before
		accept_event()


## A drag never outlives the slider's sight or focus: the page holds its rebuild while one is on.
func _notification(what: int) -> void:
	if _dragging and (what == NOTIFICATION_FOCUS_EXIT or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree())):
		_end()


func _end() -> void:
	_dragging = false
	_let_go()
	if _travelled:
		released.emit()


## For a subclass: the drag is over.
func _let_go() -> void:
	pass
