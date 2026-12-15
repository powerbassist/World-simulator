extends "res://src/ui/build_sheet.gd"

## V5.4 build model step 4: "Build here" for a hospital or a school, the station sheet's
## grammar. It shows what unit_build_mode.gd hands it: the sim's own quote and figures.

const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const ChartKit = preload("res://src/ui/chart_kit.gd")
const FigurePlate = preload("res://src/ui/figure_plate.gd")
const FigureRow = preload("res://src/ui/figure_row.gd")
const FigureUnit = preload("res://src/ui/figure_unit.gd")
const RegisterLines = preload("res://src/ui/register_lines.gd")
const UK = preload("res://src/sim/units_constants.gd")
const RegisterPanel = preload("res://src/ui/register_panel.gd")
const NeedLens = preload("res://src/ui/need_lens.gd")

signal count_stepped(by: int)
signal leave_pressed

## Set by unit_build_mode.gd. `types` are [{id, name}] with stock in the region.
var types: Array = []
var type_id := ""
var region_id := ""
var region_name := ""
var count := 1
## Units.need(): the region's figure today and once the bill's units here and this order's are
## open, then the nation's figure and what the figure counts.
var now := 0.0
var after := 0.0
var nation := 0.0
## Each figure's share behind the nation: + is worse, whichever way the figure reads.
var gap := 0.0
var gap_after := 0.0
## False when the sim gives no read for the region: no figure rows, never a zero.
var has_need := true
## Units of this type the tabled finance bill already holds for this region.
var in_bill := 0
var unit_text := ""
var quote: Dictionary = {}
## The units the quote prices when it is the whole order here (the bill's units and this order's),
## 0 when it prices this order alone.
var priced := 0
## The month the region warning came, -1 without one.
var warning_month := -1
## Why the sim would refuse the order now, "" when it would table it.
var why := ""


func _ready() -> void:
	super()
	name = "UnitBuildSheet"  # i18n: ok a node name, found by tests


func refresh() -> void:
	_head(tr("New building"))
	var scroll := _middle()
	var middle: VBoxContainer = scroll.get_child(0)
	if type_id != "":
		_kinds(types, type_id)
		PanelKit.plain_line(_body, tr("Click another region of %s to move it.") % _loader.nation_name(_state.player_nation_id),
			PanelKit.Tone.PLAIN)
		PanelKit.plain_line(_body, NeedLens.legend_words(), PanelKit.Tone.DIM).set_meta("legend", true)
		if warning_month >= 0:
			PanelKit.plain_line(_body, tr("Opened from the warning of %s: among the regions furthest behind.") % DateText.month_long(warning_month),
				PanelKit.Tone.DIM)
			_leave_button()
		_place_block(middle)
		if not quote.is_empty():
			_cost(middle)
			_risks(middle)
			_opening(middle, int(quote["build_months"]))
	_body.add_child(scroll)
	_foot(tr("Add to the finance bill") if type_id != "" else "", "", why != "")


## The warning's other answer, the register bar's own: the card goes, nothing is spent.
func _leave_button() -> void:
	var b := PanelKit.button(tr("Leave it"), PanelKit.Size.S)
	b.tooltip_text = tr("Nothing is spent; the region stays behind.")
	b.set_meta("leave", true)
	b.pressed.connect(func() -> void: leave_pressed.emit())
	PanelKit.buttons(_body).add_child(b)


func _programme() -> Dictionary:
	return {"type": type_id, "op": UK.OP_BUILD, "rows": [{"region": region_id, "units": priced if priced > 0 else count}]}


func _place_block(into: VBoxContainer) -> void:
	PanelKit.heading(into, region_name).set_meta("place", true)
	var stepper := HBoxContainer.new()
	stepper.add_theme_constant_override("separation", 8)
	into.add_child(stepper)
	_step_button(stepper, "−", tr("One unit fewer"), -1, count <= 1)
	var units := PanelKit.figure_unit(stepper, tr_n("%d unit", "%d units", count) % count)
	units.set_meta("count", true)
	units.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_step_button(stepper, "+", tr("One unit more"), 1, count >= RegisterPanel.COUNT_MAX)
	if in_bill > 0:
		var said := tr_n("Already in the finance bill: %d unit here.", "Already in the finance bill: %d units here.", in_bill) % in_bill
		if why == "":
			said = "%s %s" % [said, tr("This order adds to them.")]
		PanelKit.plain_line(into, said, PanelKit.Tone.PLAIN).set_meta("in_bill", true)
	if has_need:
		PanelKit.plain_line(into, tr("%s, the nation %s") % [unit_text, Num.f(nation, 2)], PanelKit.Tone.DIM)
		_row(into, tr("Here today"), Num.f(now, 2), NeedLens.gap_words(gap)).set_meta("now", true)
		_row(into, tr("Once it opens"), Num.f(after, 2), NeedLens.gap_words(gap_after)).set_meta("after", true)
	RegisterLines.blocs(into, _state.player(), _loader, _programme())


func _step_button(into: Control, glyph: String, tip: String, by: int, off: bool) -> void:
	var b := PanelKit.button(glyph, PanelKit.Size.S)  # i18n: ok a sign, its words are the tooltip
	b.tooltip_text = tip  # i18n: row-ok already shown text
	b.accessibility_name = tip  # i18n: row-ok the same words, read out
	b.disabled = off
	b.set_meta("step", by)
	b.pressed.connect(func() -> void: count_stepped.emit(by))
	into.add_child(b)


## A list figure (H1, look B): name, the reference it is read against, figure.
func _row(into: Control, label: String, value: String, words := "") -> Control:
	var line := FigureRow.new()
	into.add_child(line)
	var name_label := Label.new()
	name_label.text = label  # i18n: row-ok the caller passes shown text
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	var reference: Label = null
	if words != "":
		reference = PanelKit.plain_line(line, words)
		reference.autowrap_mode = TextServer.AUTOWRAP_OFF
	var figure := FigureUnit.new()
	figure.setup(value)
	line.setup(name_label, reference, null, figure, null)
	return line


func _cost(into: VBoxContainer) -> void:
	PanelKit.heading(into, tr("Cost"))
	if priced > 0:
		PanelKit.plain_line(into, tr("The price is for all %d units here, the bill's included.") % priced,
			PanelKit.Tone.DIM).set_meta("covers", true)
	var estimate := float(quote["estimate_eur_m"]) / 1000.0
	var running := float(quote["running_eur_m_year"]) / 1000.0
	# One money unit for the sheet's sums, the smallest one's, so one school never reads "0.00 bn";
	# a sum of zero sets none.
	var small := estimate
	for sum in [running, RegisterLines.union_bn(_state, _state.player(), _loader, _programme(), quote)]:
		if sum > 0.0 and (small <= 0.0 or sum < small):
			small = sum
	var plate := FigurePlate.new()
	plate.setup(tr("Estimate"), "", EffectsStrip.size_in(estimate, small, small, 2), {}, PackedFloat64Array())
	plate.set_meta("estimate", true)
	into.add_child(plate)
	var lo := float(quote["lo_eur_m"]) / 1000.0
	var hi := float(quote["hi_eur_m"]) / 1000.0
	ChartKit.range_bar(into, tr("Price range"), lo, estimate, hi, {"text": EffectsStrip.size_in.bind(small, small, 2)}).set_meta("range", true)
	var months := int(quote["build_months"])
	_row(into, tr("Build time"), tr_n("%d month", "%d months", months) % months)
	_row(into, tr("Running cost, a year"), EffectsStrip.size_in(running, small, small, 2))
	RegisterLines.union(into, _state, _state.player(), _loader, _programme(), quote, small)


## Under Cost: the overrun chance, and the surcharge when many units fall on one region.
func _risks(into: VBoxContainer) -> void:
	PanelKit.chip(into, tr("%s%% chance of one overrun ask during the build") % Num.f(100.0 * float(quote["odds"]), 0),
		UiTheme.CHIP).set_meta("odds", true)
	var surcharge := float((quote.get("surcharge", {}) as Dictionary).get(region_id, 0.0))
	if roundi(100.0 * surcharge) >= 1:
		PanelKit.chip(into, tr("+%s%% on the price in %s: many units there within a year") % [Num.f(100.0 * surcharge, 0), region_name])
