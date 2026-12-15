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
const TipOn = preload("res://src/ui/tip_on.gd")
const ElectionK = preload("res://src/sim/election_constants.gd")
const GrowthBlock = preload("res://src/ui/growth_block.gd")
const EconomySheets = preload("res://src/ui/economy_sheets.gd")
const EconomyDoor = preload("res://src/ui/economy_door.gd")
const EconomyVote = preload("res://src/ui/economy_vote.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

enum { ECONOMY, SEATS }

## The tallest a chart sheet's plot gets, at text size 100 %: past it a fan reads as a wall (Design's fix list on #577, F1).
const PLOT_CAP := 240.0

var _panel: Control
var _kind := ECONOMY
var _signature := ""
## What _cap() measures, kept here so its deferred call captures nothing that can be freed under it.
var _capped: Array = []
## The growth block's picked span, kept across its rebuilds.
var _span := "month"


func _init(panel: Control, kind: int) -> void:
	_panel = panel
	_kind = kind
	add_theme_constant_override("separation", UiTheme.GAP_PANE)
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
	var held := EconomyDoor.held(self)  # a door the keyboard stood on is rebuilt with its sheet
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_build(state)
	EconomyDoor.hold(self, held)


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
	var forecast = _panel.get("_forecast")  # the Economy page's; the header's state and the fans redraw as it lands
	var landed := "" if forecast == null else "/%s%s" % [forecast.mark(), _panel.get("_bill")]  # the bill: line and button
	return game + "%d/%d%s" % [state.history.size(), int(ns.months_in_term), landed]


func _build(state) -> void:
	match _kind:
		ECONOMY:
			var top := HBoxContainer.new()
			top.add_theme_constant_override("separation", UiTheme.GAP_PANE)
			top.size_flags_vertical = Control.SIZE_EXPAND_FILL  # the page's spare height is the lines' (economy_panel.gd)
			add_child(top)
			var to_door := func(id: String) -> void: _panel.emit_signal("tab_requested", id)
			var forecast = _panel.get("_forecast")
			var vote := {} if forecast == null else EconomyVote.read(state)
			if forecast != null:
				_panel.show_vote(vote)
			var first: VBoxContainer = null
			for spec in EconomySheets.SHEETS:
				var key := String(spec["key"])
				var extra := {}
				var ref := EconomySheets.level(state.player(), key)
				if not ref.is_empty():
					extra["ref"] = ref
				var fan := {} if forecast == null else EconomyVote.fan(vote, forecast, state.player(), key, _panel.get("_bill"))
				if not fan.is_empty():
					extra["fan"] = fan
				var sheet := EconomySheets.sheet(top, state, spec, extra)
				first = sheet if first == null else first
			var block := GrowthBlock.new()
			block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			add_child(block)
			block.setup(state.history, int(state.player().months_in_term), _span,
				func(id: String) -> void: _span = id, to_door)
			# The spare height is shared equally by the chart row and the growth sheet's chart; with no chart there yet,
			# the page ends under its last row.
			if block.filled:
				block.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_cap(top, first.get_meta("chart"), block)
		SEATS:
			var ns = state.player()
			var seated := _seat_parts(ns, _panel.get("_loader"))
			TipOn.put(ChartKit.hemicycle(self, Strings.t("Seats by party"), seated[0],
				{"marker": 0.5, "unit": Strings.t(" seats"), "places": 0, "colors": seated[1]}), Strings.t("The line is a majority."))


## Holds every plot under PLOT_CAP, the growth sheet's columns too. A maximum size only clamps the node it is on
## (Control.custom_maximum_size, 4.7), so it goes on the chart row, on the growth sheet and on this whole block, which
## then ends over the map. The sizes follow the sheets' own minimums, so a title that wraps is counted.
func _cap(row: Control, chart: Control, block: GrowthBlock) -> void:
	custom_maximum_size = Vector2(-1, -1)
	_capped = [row, chart, block]
	# Every sheet's, not the row's alone: the growth stub rewraps too.
	for child in get_children():
		if not (child as Control).minimum_size_changed.is_connected(_apply_cap):
			(child as Control).minimum_size_changed.connect(_apply_cap)
	_apply_cap.call_deferred()


func _apply_cap() -> void:
	# The sheets may be gone by a deferred call: a rebuild, a tooltip's chart drawn and freed the same frame.
	if not (is_instance_valid(_capped[0]) and is_instance_valid(_capped[1]) and is_instance_valid(_capped[2])):
		return
	var row: Control = _capped[0]
	var chart: Control = _capped[1]
	var block: GrowthBlock = _capped[2]
	var spare: float = PLOT_CAP * UiTheme.text_scale() + chart.margins_height() - chart.custom_minimum_size.y
	_cap_height(row, row.get_combined_minimum_size().y + spare)
	if block.filled:
		# The columns share their row with the table: what the row can still grow by is over the taller of the two.
		var more: float = maxf(PLOT_CAP * UiTheme.text_scale() + block.columns.margins_height()
			- (block.columns.get_parent() as Control).get_combined_minimum_size().y, 0.0)
		_cap_height(block, block.get_combined_minimum_size().y + more)
		spare += more
	_cap_height(self, get_combined_minimum_size().y + spare)


static func _cap_height(node: Control, height: float) -> void:
	if not is_equal_approx(node.custom_maximum_size.y, height):
		node.custom_maximum_size = Vector2(-1, height)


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
