extends PanelContainer

## V5.4d build sheet step 1: the "New power station" sheet, in the inbox's place while a
## station is placed. Same grammar as line_sheet.gd. It shows what station_mode.gd hands it
## and asks for everything else; no figure of its own.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Inbox = preload("res://src/ui/inbox.gd")
const Strings = preload("res://src/ui/strings.gd")
const Labels = preload("res://src/ui/labels.gd")
const ResultTone = preload("res://src/ui/result_tone.gd")
const Num = preload("res://src/ui/num.gd")
const StationTint = preload("res://src/ui/station_tint.gd")
const DateText = preload("res://src/ui/date_text.gd")
const Trends = preload("res://src/ui/trends.gd")

signal kind_picked(action_id: String)
signal order_pressed
signal cancel_pressed

## The orders on offer, the one picked and its energy source; station_mode.gd sets them.
var offered: Array = []
var action
var source
## What the pin's place costs (station_mode.place()), {} before the first click.
var place: Dictionary = {}
## region id -> connection multiplier, what the map is tinted by (station_tint.gd); empty, no legend.
var prices: Dictionary = {}
## The sim's refusal of the last order, shown under the buttons until the next change.
var refusal := ""

var _loader
var _state
var _body: VBoxContainer


func setup(loader, state) -> void:
	_loader = loader
	_state = state


func _ready() -> void:
	name = "StationSheet"  # i18n: ok a node name, found by tests
	theme_type_variation = UiTheme.PLATE
	custom_minimum_size.x = Inbox.WIDTH
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", PanelKit.SECTION_SEPARATION)
	add_child(_body)


func refresh() -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var head := HBoxContainer.new()
	_body.add_child(head)
	var title := PanelKit.heading(head, tr("New power station"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cross := PanelKit.icon_button("close", tr("Cancel"))  # i18n: ok an icon name
	cross.pressed.connect(func() -> void: cancel_pressed.emit())
	head.add_child(cross)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", PanelKit.SECTION_SEPARATION)
	if action == null:
		PanelKit.plain_line(_body, tr("Nothing can be ordered: the deficit precondition is not met."), PanelKit.Tone.PLAIN)
	else:
		_kinds()
		var prompt := tr("Click the map in %s to place the station.") % _loader.nation_name(_state.player_nation_id)
		if not place.is_empty():
			prompt = tr("Click elsewhere to move it. The price follows the place.")
		PanelKit.plain_line(_body, prompt, PanelKit.Tone.PLAIN)
		if not prices.is_empty():
			StationTint.legend(_body, prices)
		_cost(middle)
		_place_block(middle)
		_opening(middle)
	_body.add_child(scroll)
	scroll.add_child(middle)
	_foot()


func _kinds() -> void:
	var flow := PanelKit.buttons(_body)
	for offer in offered:
		var kind = _loader.energy_sources[String(offer.effects["energy"]["source_id"])]
		var b := PanelKit.toggle(PanelKit.button(Strings.row_name("energy-sources", kind), PanelKit.Size.S))
		b.set_pressed_no_signal(offer == action)
		var id := String(offer.id)
		b.set_meta("kind", id)
		b.pressed.connect(func() -> void: kind_picked.emit(id))
		flow.add_child(b)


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


func _opening(into: VBoxContainer) -> void:
	PanelKit.heading(into, tr("Opening"))
	var vote := Trends.vote_date(_state.player())
	var month := int(_state.year) * 12 + int(_state.month) - 1 + int(source.build_months)
	var when := DateText.month_long_year(month % 12 + 1, month / 12)
	var text := tr("Opens in %s, before the election.") if month < vote.x * 12 + vote.y - 1 else tr("Opens in %s, after the election.")
	PanelKit.plain_line(into, text % when, PanelKit.Tone.PLAIN).set_meta("opening", true)


func _foot() -> void:
	var buttons := PanelKit.buttons(_body)
	if action != null:
		var order := PanelKit.button(Strings.row_name("energy-actions", action), PanelKit.Size.L, PanelKit.BTN_H_MAIN)
		order.theme_type_variation = UiTheme.PRIMARY
		order.tooltip_text = Strings.row_summary("energy-actions", action)
		order.disabled = place.is_empty()
		order.set_meta("order", true)
		order.pressed.connect(func() -> void: order_pressed.emit())
		buttons.add_child(order)
	var cancel := PanelKit.button(tr("Cancel"), PanelKit.Size.L, PanelKit.BTN_H_MAIN)
	cancel.pressed.connect(func() -> void: cancel_pressed.emit())
	buttons.add_child(cancel)
	if refusal != "":
		var line := PanelKit.plain_line(_body, refusal, PanelKit.Tone.PLAIN)
		line.set_meta("refusal", true)
		ResultTone.tint(line, ResultTone.BLOCKED)


## The place's price on the grid, for the sheet and the pointer's tag.
static func connection_words(multiplier: float) -> String:
	if StationTint.is_standard(multiplier):
		return Strings.t("Grid connection: the standard price.")
	return Strings.t("Grid connection: %s%% on the build cost.") % StationTint.signed(multiplier)


## The local price, in the points the sim charges each bloc the order names.
static func opposition_words(points: float, order) -> String:
	if points < 0.005:
		return Strings.t("Little local opposition.")
	var blocs := PackedStringArray()
	for bloc in order.effects.get("bloc_offset", {}):
		blocs.append(Labels.bloc(String(bloc)))
	return Strings.t("Local opposition: %s on the approval price of %s.") % [Num.fs(-points, 2).replace("-", StationTint.MINUS), ", ".join(blocs)]
