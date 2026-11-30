extends PanelContainer

## The Society screen, "The record" (V5.3, approval causes option C): two years of polls
## with where the causes pulled, what pulled opinion month by month, the picked
## month's causes with their doors, the voter blocs, and what calms the street.
##
## Reads simulation state and never writes it: a door or a verb asks for a tab. See
## engine-decision.md Rule 2.
##
## Every poll on it is passed through PollNoise first. The live state holds the true
## numbers; the player never sees them. The causes are the exception, by the author's
## call: exact points, and never opinion's own level (approval_record.gd).

const ApprovalRecord = preload("res://src/ui/approval_record.gd")
const ApprovalList = preload("res://src/ui/approval_list.gd")
const ApprovalBlocs = preload("res://src/ui/approval_blocs.gd")
const PollsChart = preload("res://src/ui/approval_polls_chart.gd")
const CausesChart = preload("res://src/ui/approval_causes_chart.gd")
const PollNoise = preload("res://src/ui/poll_noise.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const ActsOn = preload("res://src/ui/acts_on.gd")
const Labels = preload("res://src/ui/labels.gd")
const Trends = preload("res://src/ui/trends.gd")
const K = preload("res://src/sim/opinion_constants.gd")

## The published poll's key, which every other reader of the headline poll uses.
const HEADLINE_KEY := ApprovalRecord.HEADLINE_KEY

## V5.3-0 (2.4): a door or the "what calms it" row asks for a tab (and, for the laws,
## the bloc to filter them by); briefing_driver.gd performs it. This panel stays read-only.
signal calm_requested(tab_id: String, bloc: String)

var _state
var _loader = null
## B3: the chamber this panel's clock counts -- always the ASSEMBLY schedule
## (ns.next_election_*), named off the loader's nation data when one is wired in.
var _chamber := "assembly"
var _headline: RichTextLabel
var _figure: Label
var _election_countdown: Label
var _polls_chart
var _causes_chart
var _causes_head: Label
var _pull_legend: Array = []
var _legend: HFlowContainer
var _list
var _below: VBoxContainer
var _books: Button
var _laws: Button
## A door asked for the street: land on it at the next draw.
var _to_street := false
var _months: Array = []
## The families' names, colours and causes: one copy for the legend, the list and the tiles.
var _looks := {}
## The picked month's poll id; -1 follows today.
var _picked_id := -1
var _dirty := true


func _ready() -> void:
	# Placement is the owner's job (window_manager.gd's register()).
	var root := PanelKit.padded(self, 16, 12)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	root.add_child(head)
	_headline = PanelKit.TermText.new()
	_headline.autowrap_mode = TextServer.AUTOWRAP_OFF
	_headline.theme_type_variation = ControlStyle.RICH_LEAD
	_headline.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_headline)
	_figure = Label.new()
	_figure.theme_type_variation = UiTheme.FIGURE
	head.add_child(_figure)
	var margin := Label.new()
	margin.theme_type_variation = UiTheme.CAPTION
	margin.text = tr("a poll, ±%.0f points") % PollNoise.NOISE_MAX_PCT
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.autowrap_mode = TextServer.AUTOWRAP_WORD  # gives way first when a language runs long
	margin.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(margin)
	_election_countdown = Label.new()
	_election_countdown.theme_type_variation = UiTheme.CAPTION
	_election_countdown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_election_countdown)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 36)
	# The columns take the height the tab has free: the month's list grows into it.
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(columns)
	var charts := VBoxContainer.new()
	charts.add_theme_constant_override("separation", 6)
	charts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(charts)
	var over := HBoxContainer.new()
	over.add_theme_constant_override("separation", 14)
	charts.add_child(over)
	PanelKit.heading(over, tr("The polls"))
	_pull_legend = PollsChart.legend(over)
	_polls_chart = PollsChart.new()
	charts.add_child(_polls_chart)
	_causes_head = PanelKit.heading(charts, tr("What pulls opinion, from %.0f") % K.APPROVAL_NEUTRAL)
	_causes_chart = CausesChart.new()
	charts.add_child(_causes_chart)
	_legend = HFlowContainer.new()
	_legend.add_theme_constant_override("h_separation", 16)
	charts.add_child(_legend)
	for chart in [_polls_chart, _causes_chart]:
		chart.picked.connect(pick_month)

	_list = ApprovalList.new()
	_list.door_pressed.connect(_on_door)
	columns.add_child(_list)

	root.add_child(ApprovalList.rule())
	_below = VBoxContainer.new()
	_below.add_theme_constant_override("separation", 12)
	root.add_child(_below)


## `loader` is optional so every registered panel takes the same two arguments,
## which is what lets main.gd's load path re-setup() them off WindowManager.panels()
## instead of a hand-written list. B3 (playtest 2026-09-16): the loader names the
## chamber when given, so this countdown and the top bar's executive one stop
## reading as a contradiction. The families' table is the loader's: without one there
## is no record to draw, only the tiles and the street.
func setup(state, loader = null) -> void:
	_state = state
	_loader = loader
	_chamber = "assembly"
	if loader != null and loader.nations.has(state.player().id):
		_chamber = String(loader.nations[state.player().id].chamber_name)
	_picked_id = -1  # another game's month
	_months = []
	_to_street = false
	_dirty = true


## Coalesce to at most one refresh per frame, the same shape the budget panel
## uses. Cheaper here — there is no projection to run — but the owner marks this
## dirty on every simulated month either way.
func _process(_delta: float) -> void:
	if not _dirty or not is_visible_in_tree() or _state == null:
		return
	_dirty = false
	_refresh()
	if _to_street:
		_to_street = false
		_land_on_street()


func mark_dirty() -> void:
	_dirty = true


## The picked month's place in the term, today's when none is picked.
func picked() -> int:
	for i in _months.size():
		if _months[i]["id"] == _picked_id:
			return i
	return _months.size() - 1


## The one door to the picked month: both charts' clicks and keys, and the capture tool.
func pick_month(index: int) -> void:
	if index < 0 or index >= _months.size():
		return
	_picked_id = -1 if index == _months.size() - 1 else int(_months[index]["id"])
	_show_picked()


func _refresh() -> void:
	var ns = _state.player()
	if ns == null:
		return
	_headline.set_marked(tr("[g=approval]Approval[/g]"))
	_figure.text = "%.0f%%" % PollNoise.displayed(PollNoise.poll_id(_state.year, _state.month), HEADLINE_KEY, ns.overall_approval_pct)
	_election_countdown.text = tr("Next %s election: %s") % [_chamber, _months_until_text(ns)]
	var families: Dictionary = {} if _loader == null else _loader.cause_families
	if _loader != null:
		_months = ApprovalRecord.months(_state, families)
	_looks = ApprovalRecord.family_looks(families, _months)
	if _loader != null:  # the families' table is the loader's: no record without it
		var recorded := _months.any(func(m: Dictionary) -> bool: return m["recorded"])
		for part in [_causes_head, _causes_chart, _legend] + _pull_legend:
			part.visible = recorded  # no axis over nothing: the list says why there is none
		_causes_chart.set_looks(_looks)
		_build_legend()
		_show_picked()

	var focus := get_viewport().gui_get_focus_owner()
	var held := [_books, _laws].find(focus) if focus != null else -1
	for child in _below.get_children():
		_below.remove_child(child)
		child.queue_free()
	var tiles := ApprovalRecord.blocs(_state, families)
	ApprovalBlocs.build(_below, tiles, _looks)
	_build_calm(ns, tiles)
	if held >= 0:
		[_books, _laws][held].grab_focus()


func _show_picked() -> void:
	var i := picked()
	_polls_chart.show_months(_months, i)
	_causes_chart.show_months(_months, i)
	var month: Dictionary = _months[i]
	_list.show_month(month, ApprovalRecord.blocks(month, _loader.cause_families),
		_looks, month["id"] == PollNoise.poll_id(_state.year, _state.month))


## What each family holds, on its swatch and name.
func _build_legend() -> void:
	for child in _legend.get_children():
		_legend.remove_child(child)
		child.queue_free()
	for look in _looks.values():
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		item.tooltip_text = look["holds"]  # i18n: row-ok worded by family_looks()
		item.mouse_filter = Control.MOUSE_FILTER_STOP
		item.add_child(ApprovalList.swatch(look["color"]))
		var label := Label.new()
		label.theme_type_variation = UiTheme.CAPTION
		label.text = look["shown"]  # i18n: row-ok worded by family_looks()
		item.add_child(label)
		_legend.add_child(item)


## A door of the list. The street is on this screen; every other one is a tab.
func _on_door(window_id: String) -> void:
	if window_id == "street":
		show_street()
	else:
		calm_requested.emit(window_id, "")


## Lands on "What calms the street", its first verb focused and in view: the list's
## door, the approval card's and the briefing's unrest Go (briefing_driver.gd). The
## caller opens the tab first: if that was refused, nothing waits for the next visit.
func show_street() -> void:
	if not is_visible_in_tree():
		return
	_to_street = true
	_dirty = true


func _land_on_street() -> void:
	await get_tree().process_frame  # the rebuilt rows take their places
	if not is_instance_valid(_books) or not _books.is_visible_in_tree():
		return
	_books.grab_focus()
	var above := get_parent()
	while above != null and not above is ScrollContainer:
		above = above.get_parent()
	if above != null:
		(above as ScrollContainer).ensure_control_visible(_books)


## V5.3-0 (2.4): the unrest reading and what calms it -- the briefing's unrest Go
## lands here, and a Go must land on a verb. Spending (the budget) or a law the
## least happy bloc likes, as the polls show it (the tiles' own figures).
func _build_calm(ns, tiles: Array) -> void:
	var box := PanelKit.section(_below, tr("What calms the street"))
	var row := PanelKit.buttons(box)
	var unrest := PanelKit.rich(row, tr("[g=unrest]Unrest[/g]: %.0f%%") % float(ns.unrest_pct), PanelKit.Tone.PLAIN)
	unrest.autowrap_mode = TextServer.AUTOWRAP_OFF
	unrest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var weakest: Dictionary = tiles[0]
	for tile in tiles:
		if tile["now"] < weakest["now"]:
			weakest = tile
	_books = PanelKit.sized(Button.new())
	_books.text = tr("Books")
	_books.pressed.connect(func() -> void: calm_requested.emit("finances", ""))
	row.add_child(ActsOn.tag(_books, ["unrest"]))
	_laws = PanelKit.sized(Button.new())
	_laws.text = tr("Laws %s like") % Labels.bloc(weakest["id"])
	_laws.pressed.connect(func() -> void: calm_requested.emit("legislature", String(weakest["id"])))
	row.add_child(ActsOn.tag(_laws, ["unrest"]))


## B3: one shared query -- Trends.months_text carries the plural and the clamp,
## so this panel and the top bar cannot print two grammars for one kind of
## countdown. This still counts the ASSEMBLY clock (ns.next_election_*) directly;
## vote_date() would switch to the executive schedule where one exists.
func _months_until_text(ns) -> String:
	var months: int = (int(ns.next_election_year) - _state.year) * 12 + (int(ns.next_election_month) - _state.month)
	return Trends.months_text(months)
