extends "res://src/ui/build_sheet.gd"

## V5.4d build sheet step 1: the "New power station" sheet, in the inbox's place while a
## station is placed. Same grammar as line_sheet.gd, its shared parts in build_sheet.gd. It
## shows what station_mode.gd hands it and asks for everything else; no figure of its own.

const Strings = preload("res://src/ui/strings.gd")
const Labels = preload("res://src/ui/labels.gd")
const Num = preload("res://src/ui/num.gd")
const StationTint = preload("res://src/ui/station_tint.gd")
const OpinionK = preload("res://src/sim/opinion_constants.gd")
const HintOnce = preload("res://src/ui/hint_once.gd")

## The orders on offer, the one picked and its energy source; station_mode.gd sets them.
var offered: Array = []
var action
var source
## What the pin's place costs (station_mode.place()), {} before the first click.
var place: Dictionary = {}
## region id -> connection multiplier, what the map is tinted by (station_tint.gd); empty, no legend.
var prices: Dictionary = {}


func _ready() -> void:
	super()
	name = "StationSheet"  # i18n: ok a node name, found by tests


func refresh() -> void:
	_head(tr("New power station"))
	var scroll := _middle()
	var middle: VBoxContainer = scroll.get_child(0)
	if action == null:
		PanelKit.plain_line(_body, tr("Nothing can be ordered: the deficit precondition is not met."), PanelKit.Tone.PLAIN)
	else:
		var kinds: Array = []
		for offer in offered:
			var kind = _loader.energy_sources[String(offer.effects["energy"]["source_id"])]
			kinds.append({"id": String(offer.id), "name": Strings.row_name("energy-sources", kind)})
		_kinds(kinds, String(action.id))
		# Told once, until the first place is picked (station_mode.gd marks it).
		if place.is_empty() and not HintOnce.seen("place_on_map"):
			PanelKit.plain_line(_body, tr("Click the map to place it."), PanelKit.Tone.PLAIN)
		if not prices.is_empty():
			StationTint.legend(_body, prices)
		_cost(middle)
		_place_block(middle)
		_opening(middle, int(source.build_months))
	_body.add_child(scroll)
	if action == null:
		_foot("", "", true)
	else:
		_foot(Strings.row_name("energy-actions", action), Strings.row_summary("energy-actions", action), place.is_empty())


func _place_block(into: VBoxContainer) -> void:
	if place.is_empty():
		return
	PanelKit.heading(into, String(place["region"])).set_meta("place", true)
	PanelKit.plain_line(into, connection_words(place["connection"]), PanelKit.Tone.PLAIN).set_meta("connection", true)
	PanelKit.plain_line(into, opposition_words(place["opposition"], action), PanelKit.Tone.PLAIN).set_meta("opposition", true)


func _cost(into: VBoxContainer) -> void:
	PanelKit.heading(into, tr("Cost"))
	# Before the click the source's own cost; after it the sim's quote for the place.
	var build: float = place.get("build", source.build_cost_pct_gdp)
	var figure := PanelKit.plain_line(into, tr("%s%% of GDP a year") % Num.f(build, 3), PanelKit.Tone.PLAIN)
	figure.theme_type_variation = UiTheme.FIGURE
	figure.set_meta("build", true)
	var while_built := tr("While it is built (%d months), before the grid connection.")
	if not place.is_empty():
		while_built = tr("While it is built (%d months), grid connection included.")
	PanelKit.plain_line(into, while_built % source.build_months, PanelKit.Tone.DIM)
	PanelKit.plain_line(into, tr("Then %s%% of GDP a year to run.") % Num.f(source.run_cost_pct_gdp, 3), PanelKit.Tone.DIM)


## The place's price on the grid, for the sheet and the pointer's tag.
static func connection_words(multiplier: float) -> String:
	if StationTint.is_standard(multiplier):
		return Strings.t("Grid connection: the standard price.")
	return Strings.t("Grid connection: %s%% on the build cost.") % StationTint.signed(multiplier)


## The local price, in whole approval points off each bloc the order names (the sim's charge is a bloc offset).
static func opposition_words(points: float, order) -> String:
	var approval := roundi(points * OpinionK.APPROVAL_SPAN)
	if approval == 0:
		return Strings.t("Little local opposition.")
	var blocs := PackedStringArray()
	for bloc in order.effects.get("bloc_offset", {}):
		blocs.append(Labels.bloc(String(bloc)))
	return Strings.t("Against it locally: %s (%s approval in each group).") % [", ".join(blocs), Num.f(-approval, 0)]
