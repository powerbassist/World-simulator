extends HBoxContainer

## The term-start offer -- V5.3-0 (b), docs/design/v5.3-0-readability.md
## 3.3. The first screen a new player meets was the heaviest in the game: every
## programme's blurb printed on the list, 28 rows and 1 470 words of authored text
## (3.2's inventory). The Legislature's shape (law_list.gd, 0b's "Au clic, jamais
## coupés") now applies here: one row per entry, its name and what lets the player
## shortlist before reading -- the clock, the blocs that welcome it -- and the
## selected entry's text WHOLE in the detail beside the list, with its Choose.
##
## Rework 2 S3: the Agenda tab retired and this is the body of the term's programme file on the
## Folder (programme_file.gd, the parent's pick B at the picture step: a card per entry put 28
## summaries on the page, 3.5 screens at 1.0). Choose calls the Callable it is built with --
## main.gd performs the command -- and the reads it prints are its own.

const PanelKit = preload("res://src/ui/panel_kit.gd")
const ProgrammeDistance = preload("res://src/ui/programme_distance.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Strings = preload("res://src/ui/strings.gd")
const Labels = preload("res://src/ui/labels.gd")
const ActsOn = preload("res://src/ui/acts_on.gd")
const ProgrammeK = preload("res://src/sim/programme_constants.gd")
const Programme = preload("res://src/sim/programme.gd")
const Num = preload("res://src/ui/num.gd")
const Budget = preload("res://src/sim/budget.gd")
const Legislature = preload("res://src/sim/legislature.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")

## The `immediate` channels that move the books, applied by the sim's own applier with no loader (none of the three
## reads one).
const MONEY_CHANNELS := ["spending_pct_gdp", "tax_rates_pct", "other_revenue_pct_gdp"]

## An entry's name never squeezes below this (px at 100 %); past it the name clips
## and its tooltip carries it whole. The chip columns: the clock, the blocs.
const NAME_WIDTH := 200.0
const COLUMNS := [64.0, 150.0]
## The blocs named on a row before "+N". (At the former 130 % the chip named one bloc, for the detail's room
## on the Folder's page; that size is gone.)
const BLOCS_NAMED := 2
## The list's share of the picker: about 510 px of the Folder's page, the detail the rest.
const LIST_RATIO := 0.62

var _choose: Callable
var _rows: VBoxContainer
var _detail: VBoxContainer
var _shown: Array = []
var _selected := ""
var _state
## The selected entry's Choose (the page's fold answer).
var _primary: Control = null
## What the list was last filled from (the offer's ids, the text size, the language, the term, and the books its prices
## are read from): an equal fill keeps the rows, so the Folder's rebuild on every day tick costs no list.
var _filled := ""


## `choose` is called with the entry id Choose was pressed on.
func _init(choose: Callable) -> void:
	_choose = choose
	name = "Offer"  # i18n: ok
	add_theme_constant_override("separation", 20)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows = _column(LIST_RATIO)
	_rows.add_theme_constant_override("separation", 2)
	_detail = _column(1.0 - LIST_RATIO)
	_detail.add_theme_constant_override("separation", 8)


func _column(ratio: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = ratio
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	return box


func selected_id() -> String:
	return _selected


func primary() -> Control:
	return _primary


## The list column's minimum width: what it takes of the page before the detail gets the rest.
func list_min_width() -> float:
	return _rows.get_combined_minimum_size().x


## Sections per group, in the constants' own order, each by authored weight (the
## sweep in tests/test_programme.gd pins one on every entry). A group with nothing
## offered draws nothing.
func fill(state, offer: Array) -> void:
	_state = state
	var ns = state.player()
	# GDP and deficit at the grain the chip and the detail print them: a budget committed mid-month moves the prices.
	var filled := "%s|%s|%s|%d|%s|%s" % [",".join(offer.map(func(t): return String(t["id"]))), UiTheme.text_scale(),
		Strings.language(), int(ns.terms_served), snappedf(ns.gdp_eur_bn, 0.1), snappedf(ns.deficit_pct_gdp, 0.01)]
	if filled == _filled:
		select(_selected)  # pass 2 T11: the rows stay, the detail's read follows the state
		return
	_filled = filled
	_primary = null  # T12: the detail below is freed with the Choose it carried
	for box in [_rows, _detail]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_shown = []
	var by_group := {}
	for terms in offer:
		var group := String(terms.get("group", ""))
		if not by_group.has(group):
			by_group[group] = []
		(by_group[group] as Array).append(terms)
	_header()
	var section_of := {}
	for group in ProgrammeK.GROUPS:
		if not by_group.has(group):
			continue
		var entries: Array = by_group[group]
		entries.sort_custom(func(a, b): return float(a.get("weight", 0.0)) > float(b.get("weight", 0.0)))
		section_of[group] = PanelKit.section(_rows, Labels.programme_group(String(group)))
		_shown.append_array(entries)
	if _shown.is_empty():
		return
	if not _shown.any(func(t): return String(t["id"]) == _selected):
		_selected = String(_shown[0]["id"])
	for terms in _shown:
		section_of[String(terms.get("group", ""))].add_child(_row(terms))
	select(_selected)


## Opens an entry's detail; the selection survives the panel's refreshes.
func select(entry_id: String) -> void:
	_selected = entry_id
	for pick in _picks():
		pick.set_pressed_no_signal(String(pick.get_meta("entry")) == entry_id)
		pick.flat = not pick.button_pressed
	for child in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	for terms in _shown:
		if String(terms["id"]) == entry_id:
			_build_detail(terms)


func _picks() -> Array:
	var out: Array = []
	for section in _rows.get_children():
		for node in section.find_children("*", "Button", true, false):  # i18n: ok a class name
			if node.has_meta("entry"):
				out.append(node)
	return out


func _row(terms: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var pick := Button.new()
	pick.text = Strings.row_name("programme", terms)
	pick.tooltip_text = pick.text
	pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
	PanelKit.toggle(pick)
	pick.flat = true
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.clip_text = true
	pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pick.custom_minimum_size.x = NAME_WIDTH * UiTheme.text_scale()
	pick.set_meta("entry", String(terms["id"]))
	pick.pressed.connect(select.bind(String(terms["id"])))
	# RF3: a Go on an entry finds its row whether or not it is the one selected
	# (the selected one's Choose carries the entry and the offer).
	ActsOn.tag(pick, [String(terms["id"])])
	row.add_child(pick)
	var price := price_text(_state, terms)
	if not price.is_empty():
		_price_chip(pick, price)
	row.add_child(_cell(_clock_chip(terms), COLUMNS[0]))
	var liked := liked_by(terms)
	var chip := _cell(_blocs_chip(liked), float(COLUMNS[1]))
	chip.tooltip_text = ", ".join(liked.map(func(b): return Labels.bloc(String(b))))
	chip.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(chip)
	return row


## The columns' names, once above the list, so a row's "term" and its blocs read
## without a legend.
func _header() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.custom_minimum_size.x = NAME_WIDTH * UiTheme.text_scale()
	row.add_child(spacer)
	row.add_child(_chip(tr("Deadline"), COLUMNS[0]))
	row.add_child(_chip(tr("Welcomed by"), float(COLUMNS[1])))
	_rows.add_child(row)


func _chip(text: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = UiTheme.CAPTION
	label.custom_minimum_size.x = width * UiTheme.text_scale()
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label


## A row's deadline and blocs, at the body size in the dim tone (the author's pick B: at the caption size the list was
## unreadable at 0.75).
func _cell(text: String, width: float) -> Label:
	var label := _chip(text, width)
	label.theme_type_variation = UiTheme.BODY_DIM
	return label


## The price a year rides inside the name's button, just past the words (the author's pick B); the name keeps its
## room, so a long one widens the column rather than running under the chip.
func _price_chip(pick: Button, price: String) -> void:
	var plate := PanelContainer.new()
	plate.theme_type_variation = UiTheme.CHIP
	PanelKit.figure_unit(plate, price)
	for node in [plate] + plate.find_children("*", "Control", true, false):  # i18n: ok a class name
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pick.add_child(plate)
	var place := func() -> void:
		var pad := pick.get_theme_stylebox("normal").get_margin(SIDE_LEFT)
		var words := pick.get_theme_font("font").get_string_size(pick.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			pick.get_theme_font_size("font_size")).x
		plate.size = plate.get_combined_minimum_size()
		plate.position = Vector2(pad + words + 8.0, floorf((pick.size.y - plate.size.y) / 2.0))
		pick.custom_minimum_size.x = maxf(NAME_WIDTH * UiTheme.text_scale(), plate.position.x + plate.size.x + pad)
	pick.ready.connect(place)
	pick.resized.connect(place)
	plate.minimum_size_changed.connect(place)


## The clock as a chip: its months, or the term's end for a goal without one.
func _clock_chip(terms: Dictionary) -> String:
	var timeout := int(terms.get("timeout_months", 0))
	return tr("%d mo") % timeout if timeout > 0 else tr("term")


func _blocs_chip(liked: Array) -> String:
	if liked.is_empty():
		return ""
	var named := BLOCS_NAMED
	var names: Array = liked.slice(0, named).map(func(b): return Labels.bloc(String(b)))
	if liked.size() > named:
		return tr("%s +%d") % [", ".join(names), liked.size() - named]
	return ", ".join(names)


## The blocs an entry welcomes: a positive offset on choosing it or on delivering
## it, the larger first -- the authored numbers the sim books (programme.gd).
static func liked_by(terms: Dictionary) -> Array:
	var best := {}
	for key in ["immediate", "on_complete"]:
		var offsets: Dictionary = (terms.get(key, {}) as Dictionary).get("bloc_offset", {})
		for bloc in offsets:
			if float(offsets[bloc]) > 0.0:
				best[bloc] = maxf(float(best.get(bloc, 0.0)), float(offsets[bloc]))
	var out: Array = best.keys()
	out.sort_custom(func(a, b): return float(best[a]) > float(best[b]) or (best[a] == best[b] and String(a) < String(b)))
	return out


## The selected entry: its name, its text whole, the read and the clock, who
## welcomes it, and Choose.
func _build_detail(terms: Dictionary) -> void:
	var block := _detail
	PanelKit.heading(block, Strings.row_name("programme", terms))
	PanelKit.rich(block, Strings.row_summary("programme", terms))
	# Each on its own line: the figures with their units wrap mid-phrase beside the clock in this column.
	PanelKit.line(block, read_text(_state, terms), PanelKit.Tone.DIM)
	var clock := clock_text(terms)
	if not clock.is_empty():
		PanelKit.line(block, clock.left(1).to_upper() + clock.substr(1), PanelKit.Tone.DIM)
	var money := money_line(_state, terms)
	if not money.is_empty():
		PanelKit.line(block, money, PanelKit.Tone.DIM)
	var liked := liked_by(terms)
	if not liked.is_empty():
		PanelKit.line(block, tr("Welcomed by: %s") % ", ".join(liked.map(func(b): return Labels.bloc(String(b)))), PanelKit.Tone.DIM)
	var button := PanelKit.sized(Button.new())
	button.text = tr("Choose")
	var entry_id := String(terms["id"])
	# The picker names what was chosen and main.gd performs the command: it never writes GameState.
	button.pressed.connect(func(): _choose.call(entry_id))
	# V5.3-0 RF3: Choose acts on the entry and on the offer the briefing holds a line for.
	ActsOn.tag(button, [entry_id, "offer"])
	PanelKit.buttons(block).add_child(button)
	_primary = button


## The derived pair, printed beside the clock so the number cannot disagree with where the figure stands.
static func read_text(state, terms: Dictionary) -> String:
	return ProgrammeDistance.of(state, terms)


## The row's price: what choosing it adds to or takes from the books a year, signed ("+1.7 bn €/yr"), "" when it
## moves none.
static func price_text(state, terms: Dictionary) -> String:
	var books := _books(state, terms)
	return "" if books.is_empty() else Strings.t("%s/yr") % EffectsStrip.sum_text(books["gain"])


## What choosing it does to the books, "" when it moves none: the sum a year, today's deficit as the Books show it and
## that deficit with the programme's own move. The move is the sim's, on a copy -- no formula of this panel's own, and
## no write to the state; both ends of it are recomputed, so a one-month-lagged bill is not counted as the programme's.
static func money_line(state, terms: Dictionary) -> String:
	var books := _books(state, terms)
	if books.is_empty():
		return ""
	var gain: float = books["gain"]
	var seen := ProgrammeDistance.split({"goal_value": 0.0, "progressbar": "down", "unit": "pct_gdp",
		"current_value": ProgrammeDistance.DEFICIT_FIELD}, NAN, 0.0)
	var sum := Strings.t("Costs %s a year.") if gain < 0.0 else Strings.t("Brings in %s a year.")
	var now: float = state.player().deficit_pct_gdp
	var deficit := Strings.t("Deficit: %s now, %s with it.") % [ProgrammeDistance.figure(seen, now),
		ProgrammeDistance.figure(seen, now + books["deficit_move"])]
	return sum % EffectsStrip.size_text(gain) + "\n" + deficit


## {} when choosing moves no money; else {gain: bn a year, deficit_move: points of GDP}.
static func _books(state, terms: Dictionary) -> Dictionary:
	var immediate: Dictionary = terms.get("immediate", {})
	var moved := {}
	for channel in MONEY_CHANNELS:
		if immediate.has(channel):
			moved[channel] = immediate[channel]
	if moved.is_empty():
		return {}
	# A copy of the player's nation alone (effect_tags.booked's road): the applier and recompute read the state and
	# write the nation, and copying the whole state cost 45 ms a read.
	var ns = state.player().duplicate_state()
	Budget.recompute(state, ns)
	var before := {"deficit_pct_gdp": ns.deficit_pct_gdp, "gdp_eur_bn": ns.gdp_eur_bn}
	Legislature.apply_effects(state, ns, moved, null, "programme")
	# apply_effects recomputes for spending and rates but not for other revenue; a second pass would price the debt
	# off the new deficit, which the choice itself does not.
	if not moved.has("spending_pct_gdp") and not moved.has("tax_rates_pct"):
		Budget.recompute(state, ns)
	var after := {"deficit_pct_gdp": ns.deficit_pct_gdp, "gdp_eur_bn": ns.gdp_eur_bn}
	var gain := EffectsStrip.balance_bn(before, after)
	if absf(gain) < EffectsStrip.SUM_ZERO_BN:
		return {}
	return {"gain": gain, "deficit_move": after["deficit_pct_gdp"] - before["deficit_pct_gdp"]}


## The deadline as offered (the register's months-live counter is the Presidency page's lane now). 0 means
## the entry stands until it lands: the author's rule (2026-10-23, Systems' #97), judged when the term ends.
static func clock_text(terms: Dictionary) -> String:
	var timeout := int(terms.get("timeout_months", 0))
	if timeout <= 0:
		return Strings.t("judged at the end of the term")
	return Strings.tn("%d month on the clock", "%d months on the clock", timeout) % timeout
