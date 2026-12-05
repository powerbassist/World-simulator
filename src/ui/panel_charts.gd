extends VBoxContainer

## The charts a panel carries -- V5.2-0a. One node per panel, added once in the
## panel's _ready with the panel itself and a kind; it reads the panel's `_state`
## and `_loader` and rebuilds only when what it draws changed (a new month of
## history, a committed budget, a new assembly), so a panel gains its charts in one
## line and its own refresh is untouched. The panel's rows stay below as the
## charts' table twin: every drawn value is still there in figures.
##
## What each kind draws, all from GameState.history (chart_series.gd) or the
## current state, never a series computed here:
##   ECONOMY   what drives growth (growth_block.gd, the author's pick C) beside
##             unemployment and debt over the last ten years of history; then revenue
##             against spending over the term (V5.2 b+, moved from the Budget tab with
##             it at Finances slice 5);
##   SEATS     the assembly by party, with the majority marked;
## V5.2 b+ added the last three at the author's gate b: the charts "sont plus
## digestes que des chiffres bruts seul, et pourrai s'etendre a d'autres panneaux".

const ChartKit = preload("res://src/ui/chart_kit.gd")
const ChartSeries = preload("res://src/ui/chart_series.gd")
const ChartStyle = preload("res://src/ui/chart_style.gd")
const PartyChip = preload("res://src/ui/party_chip.gd")
const Strings = preload("res://src/ui/strings.gd")
const ElectionK = preload("res://src/sim/election_constants.gd")
const GrowthBlock = preload("res://src/ui/growth_block.gd")

enum { ECONOMY, SEATS }

## Ten years: a decade of monthly history is as far back as a reader compares.
const ECONOMY_MONTHS := 120

var _panel: Control
var _kind := ECONOMY
var _signature := ""
## The growth block's picked span, kept across its rebuilds.
var _span := "month"


func _init(panel: Control, kind: int) -> void:
	_panel = panel
	_kind = kind
	add_theme_constant_override("separation", 10)
	name = "Charts"  # i18n: ok


## The drawing now, for a caller that shows it outside the tree (a tooltip is built, shown and freed).
func draw_now() -> void:
	_build(_panel.get("_state"))


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var state = _panel.get("_state")
	if state == null or state.player() == null:
		return
	var sig := _signature_of(state)
	if sig == _signature:
		return
	_signature = sig
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_build(state)


## What the drawing depends on, cheap to take every visible frame. The game itself
## leads it: a load swaps the panel's state for another game (main.gd keeps the
## panels), and a save of the same length at the same date would otherwise keep the
## discarded game's lines up until a month passed (QA on #93).
func _signature_of(state) -> String:
	var ns = state.player()
	var game := "%d/" % state.get_instance_id()
	match _kind:
		SEATS:
			return game + str(ns.seats_by_party)
	return game + "%d/%d" % [state.history.size(), int(ns.months_in_term)]


func _build(state) -> void:
	match _kind:
		ECONOMY:
			var years := ChartSeries.last(state, ECONOMY_MONTHS)
			var top := HBoxContainer.new()
			top.add_theme_constant_override("separation", 24)
			add_child(top)
			var block := GrowthBlock.new()
			block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			block.size_flags_stretch_ratio = 2.0
			block.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			top.add_child(block)
			block.setup(state.history, int(state.player().months_in_term), _span,
				func(id: String) -> void: _span = id,
				func(id: String) -> void: _panel.emit_signal("tab_requested", id))
			var side := VBoxContainer.new()
			side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			side.add_theme_constant_override("separation", 10)
			top.add_child(side)
			_line(side, Strings.t("Unemployment"), ChartSeries.values(years, "unemployment_pct"), years, {"unit": "%"})
			_line(side, Strings.t("Debt"), ChartSeries.values(years, "debt_to_gdp_pct"), years, {"unit": Strings.t("% of GDP")})
			# The gap between the two lines is the deficit, month by month: the one
			# figure the strip prints, drawn as what makes it.
			var term := ChartSeries.term_window(state)
			var box := ChartKit.line(self, Strings.t("Revenue and spending, % of GDP"), [
				{"label": Strings.t("Revenue"), "values": ChartSeries.values(term, "total_revenue_pct_gdp")},
				{"label": Strings.t("Spending"), "values": ChartSeries.values(term, "total_spending_pct_gdp")}],
				ChartSeries.months(term), {"unit": "%"})
			box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		SEATS:
			var ns = state.player()
			var seated := _seat_parts(ns, _panel.get("_loader"))
			ChartKit.hemicycle(self, Strings.t("By party; the line is a majority"), seated[0],
				{"marker": 0.5, "unit": Strings.t(" seats"), "places": 0, "colors": seated[1]})


func _line(parent: Control, title: String, values: PackedFloat64Array, entries: Array, opts: Dictionary) -> void:
	var box := ChartKit.line(parent, title, [{"label": title, "values": values}], ChartSeries.months(entries), opts)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## Parties in the data's order, a party without seats included, so a party keeps
## its colour whatever its seats (a segment of zero keeps its slot).
## [parts, colours]: seated left to right as an assembly sits (V5.2 b+ R6) -- the
## economic axis plus half the social one, so a nationalist right sits right of the
## centre right -- each party in its own colour slot (its order in the data).
func _seat_parts(ns, loader) -> Array:
	var parties: Array = loader.parties.get(ns.id, [])
	var order := range(parties.size())
	order.sort_custom(func(a: int, b: int) -> bool: return _seat_x(parties[a]) < _seat_x(parties[b]) or (_seat_x(parties[a]) == _seat_x(parties[b]) and a < b))
	var parts: Array = []
	var colors: Array = []
	for i in order:
		parts.append({"label": String(parties[i].party_name), "value": float(ns.seats_by_party.get(parties[i].id, 0))})
		colors.append(PartyChip.colour_at(i))  # one rule with the people's party chip
	return [parts, colors]


static func _seat_x(party) -> float:
	var pos: Dictionary = ElectionK.SLOT_POSITION.get(String(party.ideology_slot), {"economic": 0.0, "social": 0.0})
	return float(pos["economic"]) + float(pos["social"]) / 2.0
