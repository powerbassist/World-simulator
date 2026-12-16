extends VBoxContainer

## The row editor of the Finances page -- V5.3 screen 4, direction A slice 2: what one row of the books becomes
## when the player opens it. A slider and a box that takes the exact figure (LedgerBox), its unit, the money the
## move books a year (the strip's own figure, signed and toned), who it is for, and what one step would do. It
## replaces the Budget tab's lever and the Tax Code tab's, and it is the same component for a spending line and
## a tax kind.
##
## It writes the page's ONE draft (finance_draft.gd) on the player's input and nowhere else: opening a row, a
## refresh or a re-sync never drafts it, so an off-grid rate (0.6545) stays in the register. The slider's grid
## is the sim's (TaxLibrary.step_pct); a spending line keeps the Budget's tenth of a point and its five-point
## reach either side of today (LEVER_SPAN, the author's d1b3): the TRACK is the line's whole range, so the knob
## reads as the level (d1b3's own reason), a drag or a typed figure past the reach stops at it, and the reach is
## what the caption beside the box says. The income
## tax carries a second lever, its brackets (the brief's call 4: a setting of that row, not a seventeenth tax).

signal moved
## A verb that changes what the page lists (put in force taken back, a tax abolished or kept): the page rebuilds.
## `keyed`: the verb was pressed from the keyboard (its place lands on the rebuilt editor), not by the mouse.
signal structure_changed(keyed: bool)

const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const FinanceRead = preload("res://src/sim/finance_read.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceUnits = preload("res://src/ui/finance_units.gd")
const FinanceSectors = preload("res://src/ui/finance_sectors.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const LedgerBox = preload("res://src/ui/ledger_box.gd")
const FineSlider = preload("res://src/ui/fine_slider.gd")
const FinanceSlider = preload("res://src/ui/finance_slider.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Strings = preload("res://src/ui/strings.gd")
const Labels = preload("res://src/ui/labels.gd")
const Num = preload("res://src/ui/num.gd")
const TaxLibrary = preload("res://src/core/tax_library.gd")
const TaxK = preload("res://src/sim/tax_constants.gd")

## A spending line's step, ceiling and reach either side of its value today, in points of GDP.
const LINE_STEP := 0.1
const LINE_MAX := 30.0
const LINE_SPAN := 5.0
## From this erosion (data/taxes/) the rate's hover says that part of a rise is lost.
const AVOIDED := 0.5

var channel := ""
var key := ""
## The autumn bill is open (FinanceBill.autumn_open, read by the page): an in-force kind may be abolished.
var autumn := false
## The row's own bar (finance_lever.gd), handed in by the page before setup(): the editor's lever when it can be dragged.
var row_lever: HSlider = null
## In the fixed sheet: the row's hue, handed in before setup(). The rate then stands large at the head's right
## (take_head), the lever is the sheet's own with a step button at each end, and the row's money is said beside who pays.
var hue := Color.TRANSPARENT
## The rate and its unit, until the sheet's head takes them.
var _rate: HBoxContainer
## In the fixed sheet, its wider gaps (finance_fixed.gd `airy`), handed in before setup().
var airy := false
var _one_step := ""
var _state
var _loader
var _draft
var _price
var _slider: HSlider
var _box: LineEdit
var _effect: Label
var _brackets: HSlider
var _brackets_box: LineEdit
## The editor's verb (Abolish, Keep it, Take it back): focus_lever's landing when there is no slider.
var _last_verb: Button
## The draft's value the lever last showed (follow).
var _synced := NAN
var _lo := 0.0
var _hi := 0.0
## A spending line's sectors (slice 5), drawn from the draft again whenever the slider moves.
var _tile: FinanceSectors
## Who the row is for, and the direction it was last said for (null before the first).
var _who: VBoxContainer
var _who_down: Variant = null


func setup(state, loader, draft, price, row_channel: String, row_key: String) -> void:
	_state = state
	_loader = loader
	_draft = draft
	_price = price
	channel = row_channel
	key = row_key
	var ns = state.player()
	add_theme_constant_override("separation", (16 if airy else 9) if in_sheet() else 6)
	var about := Strings.row_about("taxes", key, ns.tax_library[key]) if channel == FinanceDraft.TAX else Strings.row_about("domains", key, loader.domains.get(key, {}))
	if about != "":
		var told := PanelKit.plain_line(self, about, PanelKit.Tone.PLAIN)
		told.name = "About"  # i18n: ok a node name, found by tests
		if airy:
			told.add_theme_constant_override("line_spacing", 5)
	var reach := span(ns, _draft, channel, key)
	var step := float(reach["step"])
	var decimals := int(reach["decimals"])
	_lo = float(reach["lo"])
	_hi = float(reach["hi"])
	var code := String(ns.tax_library[key]["unit"]) if channel == FinanceDraft.TAX else ""
	var unit := FinanceUnits.suffix(code) if channel == FinanceDraft.TAX else Strings.t("% of GDP")
	var in_force: bool = channel != FinanceDraft.TAX or ns.tax_rates_pct.has(key)
	if channel == FinanceDraft.TAX and in_force and autumn and _draft.is_abolished(key):
		# An abolished kind has no rate to set: the editor says so and offers the way back.
		PanelKit.plain_line(self, Strings.t("Abolished in the bill: it leaves the books."), PanelKit.Tone.BAD)
		_verb(Strings.t("Keep it"), "KeepTax", func() -> void: _draft.toggle_abolish(key))  # i18n: ok a node name
		return
	var now := PanelKit.plain_line(self, Strings.t("Now %s") % (FinanceUnits.rate(LedgerBox.text(_draft.live(channel, key), decimals), code) if code == "index" else LedgerBox.text(_draft.live(channel, key), decimals) + unit) if in_force else Strings.t("Not in force yet"), PanelKit.Tone.DIM)
	now.name = "Now"  # i18n: ok a node name, found by tests
	now.visible = channel == FinanceDraft.TAX and not in_force  # the row's lever text says "now" (G3 S4 gate T3)
	var meaning := _meaning(ns)
	now.tooltip_text = meaning
	now.mouse_filter = Control.MOUSE_FILTER_PASS
	var made := _lever(self, step, float(reach["track_lo"]), float(reach["track_hi"]), decimals, "Box", _lo, _hi)  # i18n: ok a node name, found by tests
	_slider = made[0]
	if in_sheet():
		meaning = (meaning + "\n" + _reach_text(_lo, _hi, decimals)).strip_edges()
		_rate = HBoxContainer.new()
		_rate.add_theme_constant_override("separation", 4)
		add_child(_rate)
		made[1].reparent(_rate, false)
		_rate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var field: LineEdit = made[1]
		field.theme_type_variation = ControlStyle.RATE_BOX
		field.custom_minimum_size.x = 0.0
		field.expand_to_text_length = true
		field.mouse_entered.connect(func() -> void: field.theme_type_variation = ControlStyle.RATE_BOX_OVER)
		field.mouse_exited.connect(func() -> void: field.theme_type_variation = ControlStyle.RATE_BOX)
		field.text_submitted.connect(func(_typed: String) -> void: field.theme_type_variation = ControlStyle.RATE_BOX)  # under a resting pointer too
		for word in [Strings.t("index %s") % "" if code == "index" else "", unit]:
			if String(word).strip_edges() != "":
				var said := PanelKit.plain_line(_rate, String(word).strip_edges(), PanelKit.Tone.DIM)
				said.theme_type_variation = ControlStyle.RATE_UNIT
				said.autowrap_mode = TextServer.AUTOWRAP_OFF
				# On the figure's baseline: the boxes centre, so the smaller face goes down by half what the two differ.
				var seat := MarginContainer.new()
				seat.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				said.reparent(seat, false)
				_rate.add_child(seat)
				seat.sort_children.connect(func() -> void: _seat(seat, said, field))
				if code == "index":
					_rate.move_child(seat, 0)
	_box = made[1]
	_box.tooltip_text = meaning
	if _slider != row_lever:  # the row's bar says how it is dragged
		_slider.tooltip_text = meaning
	if channel == FinanceDraft.TAX and key == _income_key(ns):
		PanelKit.plain_line(self, Strings.t("Income brackets"), PanelKit.Tone.DIM)
		var brackets := _lever(self, 0.01, 0.0, float(TaxK.PROGRESSIVITY_MAX), 2, "BracketsBox", 0.0, float(TaxK.PROGRESSIVITY_MAX), FinanceDraft.BRACKETS, "")  # i18n: ok a node name, found by tests
		_brackets = brackets[0]
		_brackets_box = brackets[1]
	var beside := HBoxContainer.new()
	beside.add_theme_constant_override("separation", 12)
	if channel == FinanceDraft.TAX:
		var yields: Dictionary = FinanceRead.step_yields(ns).get(key, {})
		if yields.has("up_bn"):
			_one_step = Strings.t("+%s: %s a year.") % [FinanceUnits.step(LedgerBox.text(float(yields["step"]), decimals), float(yields["step"]), code), EffectsStrip.sum_text(float(yields["up_bn"]))]
	_effect = PanelKit.plain_line(beside if in_sheet() else self, "", PanelKit.Tone.PLAIN)
	_effect.name = "Effect"  # i18n: ok a node name, found by tests
	# The balance is the row's Balance cell and the rail's (gate T3 on #443: each number once). Kept, unshown, for the
	# brackets, which have no row of their own: the rail's change carries their money.
	_effect.visible = in_sheet()
	_who = VBoxContainer.new()
	_who.add_theme_constant_override("separation", 6)
	add_child(beside)
	beside.add_child(_who)
	beside.move_child(_who, 0)
	_who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if in_sheet():
		_effect.autowrap_mode = TextServer.AUTOWRAP_OFF
		_effect.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_say_who()
	if channel == FinanceDraft.TAX and not in_force and _draft.is_created(key):
		_verb(Strings.t("Take it back"), "TakeBack", func() -> void: _draft.clear_create(key))  # i18n: ok a node name
	elif channel == FinanceDraft.TAX and autumn and in_force and ns.tax_library[key].has("rate_range_pct"):
		_verb(Strings.t("Abolish this tax"), "AbolishTax", func() -> void: _draft.toggle_abolish(key))  # i18n: ok a node name
	if channel == FinanceDraft.SPENDING and FinanceSectors.has_sectors(loader, key):
		_tile = FinanceSectors.new()
		add_child(_tile)
		_tile.setup(state, loader, draft, key, func(target: float) -> void: _write(channel, key, target), _hi, LINE_STEP)
		_tile.changed.connect(moved.emit)
	if _one_step != "" and not in_sheet():
		PanelKit.plain_line(self, _one_step, PanelKit.Tone.DIM).name = "OneStep"  # i18n: ok a node name, found by tests
	_sync()


## `said` on the baseline of `field`'s figure, both centred on one line.
static func _seat(seat: MarginContainer, said: Label, field: LineEdit) -> void:
	var lift := func(control: Control) -> float:
		var px := control.get_theme_font_size("font_size")
		return (control.get_theme_font("font").get_ascent(px) - control.get_theme_font("font").get_descent(px)) * 0.5
	var down := maxi(2 * roundi(lift.call(field) - lift.call(said)), 0)
	if not seat.has_theme_constant_override("margin_top") or seat.get_theme_constant("margin_top") != down:
		seat.add_theme_constant_override("margin_top", down)


func in_sheet() -> bool:
	return hue.a > 0.0


## The sheet's head takes the rate: large, at the right of the row's name.
func take_head(head: Control) -> void:
	if _rate != null:
		_rate.reparent(head, false)


static func _reach_text(lo: float, hi: float, decimals: int) -> String:
	return Strings.t("%s to %s") % [Num.f(lo, decimals), Num.f(hi, decimals)]


## What the rate is a rate OF (the data's own words), and that part of a rise is lost where the kind is one people
## avoid: the hover on the rate, never a sentence on the page (the author, 2026-12-15). "" for a spending line.
func _meaning(ns) -> String:
	if channel != FinanceDraft.TAX:
		return ""
	var tax: Dictionary = ns.tax_library[key]
	var said := Strings.row("taxes", key, "rate_meaning", String(tax.get("rate_meaning", "")))
	if float(tax.get("erosion", 0.0)) >= AVOIDED:
		said += ("\n" if said != "" else "") + Strings.t("Part of a rise is lost to avoidance.")
	return said


## A verb of the autumn bill under the row's figures: it changes the draft, and the page rebuilds.
func _verb(text: String, node_name: String, change: Callable) -> void:
	var button := PanelKit.sized(Button.new())
	button.name = node_name
	button.text = text
	button.flat = true
	# gui_input comes before the button's own handling: the press that fires is the last event it saw.
	button.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton or event is InputEventKey or event is InputEventJoypadButton:
			button.set_meta(&"keyed", not event is InputEventMouseButton))
	button.pressed.connect(func() -> void:
		change.call()
		structure_changed.emit(bool(button.get_meta(&"keyed", false))))
	_last_verb = button
	add_child(button)


## One lever on a line: the slider, then the box that takes the exact figure.
func _lever(parent: Control, step: float, lo: float, hi: float, decimals: int, box_name: String, reach_lo: float, reach_hi: float,
		lever_channel := "", lever_key := "") -> Array:
	if lever_channel == "":
		lever_channel = channel
		lever_key = key
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	# G3 S4: the row's own bar is the lever (finance_lever.gd); the editor keeps the exact box. The row writes the draft
	# on a drag, so here the bar only brings the box and the effect line along.
	if lever_channel == channel and lever_key == key and row_lever != null and row_lever.can_drag():
		row_lever.value_changed.connect(func(_value: float) -> void:
			_sync()
			if _tile != null:
				_tile.refresh())
		var held := LedgerBox.attach(line, reach_lo, reach_hi, func(value: float) -> void: _write(lever_channel, lever_key, value))
		held.name = box_name
		_let_go_on_enter(held, row_lever)
		_caption(line, reach_lo, reach_hi, decimals)
		parent.add_child(line)
		return [row_lever, held]
	var slider: FineSlider = FinanceSlider.new() if in_sheet() else FineSlider.new()  # the same drag as the row's bar
	if in_sheet():
		slider.hue = hue
		slider.live = _draft.live(lever_channel, lever_key)
	slider.scrollable = false  # the wheel scrolls the books, never the rate (QA's TAKE on #443, as the row's bar)
	slider.min_value = lo
	slider.max_value = hi if hi > lo else lo + step
	slider.step = step
	# A tax with no bar (in force at 0 %, or being created) still has money, so it is paced by it (QA on #507: the
	# wealth tax's 10 px was 2 % of GDP). The brackets have none; a spending line's step is already the rule's.
	if lever_channel == FinanceDraft.TAX:
		slider.pace(step, _bn_per_unit(lever_key, step), float(_state.player().gdp_eur_bn))
	slider.custom_minimum_size.x = 150
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.set_block_signals(true)
	slider.value = _draft.value(lever_channel, lever_key)
	slider.set_block_signals(false)
	slider.value_changed.connect(func(value: float) -> void: _write(lever_channel, lever_key, value))
	line.add_child(slider)
	var box := LedgerBox.attach(line, reach_lo, reach_hi, func(value: float) -> void: _write(lever_channel, lever_key, value))
	box.name = box_name
	_let_go_on_enter(box, slider)
	parent.add_child(line)
	if not in_sheet():
		_caption(line, reach_lo, reach_hi, decimals)
	elif lever_channel == channel:
		for end in [[-1.0, "\u2212", "StepDown", 0], [1.0, "+", "StepUp", 2]]:  # i18n: ok node names and signs
			var press := Button.new()
			press.name = end[2]
			press.text = end[1]
			press.custom_minimum_size = Vector2(PanelKit.BTN_H, PanelKit.BTN_H) * UiTheme.text_scale()
			press.pressed.connect(func() -> void: _write(channel, key, snappedf(_draft.value(channel, key) + float(end[0]) * slider.step, slider.step)))
			line.add_child(press)
			line.move_child(press, end[3])
	else:
		slider.tooltip_text = _reach_text(reach_lo, reach_hi, decimals)
	return [slider, box]


## A hand at work in the editor, which the page must not rebuild under: a drag, a figure half typed, a button held down
## (rebuilt, it never hears its click), a share being dragged or its sector menu open. A focus left behind is none of these.
func busy() -> bool:
	for box: LineEdit in [_box, _brackets_box]:
		if is_instance_valid(box) and box.has_focus() and box.text != String(box.get_meta(LedgerBox.SHOWN_META, "")):
			return true
	for bar: HSlider in [_slider, _brackets]:
		if is_instance_valid(bar) and bar.has_method("is_dragging") and bar.is_dragging():
			return true
	var held := find_children("*", "BaseButton", true, false).any(func(b) -> bool: return not b.toggle_mode and b.is_pressed())
	return held or (is_instance_valid(_tile) and _tile.busy())


## Enter has written the figure (LedgerBox, connected first), so the field lets the keyboard go: to nothing when a
## click put it there (a mouse hand is done), to its lever when the keyboard did, or Tab would have no place to start.
func _let_go_on_enter(box: LineEdit, lever: Control) -> void:
	box.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			box.set_meta(&"clicked", true))
	box.focus_exited.connect(func() -> void: box.set_meta(&"clicked", false))
	box.text_submitted.connect(func(_typed: String) -> void:
		if not box.has_focus():
			return
		box.text = String(box.get_meta(LedgerBox.SHOWN_META, ""))  # or leaving it would write it a second time
		if box.get_meta(&"clicked", false):
			box.release_focus()
		else:
			lever.grab_focus())


## A tax's money a year per unit of its rate, from what one sim step books: in force, FinanceRead's; a birth, priced
## as a bill of its one row.
func _bn_per_unit(kind: String, step: float) -> float:
	var ns = _state.player()
	if ns.tax_rates_pct.has(kind):
		var yields: Dictionary = FinanceRead.step_yields(ns).get(kind, {})
		return absf(float(yields.get("up_bn", yields.get("down_bn", 0.0)))) / step
	return absf(_price.bill_balance_bn({FinanceBill.CREATE: {kind: step}})) / step


func _caption(line: Control, reach_lo: float, reach_hi: float, decimals: int) -> void:
	var caption := Label.new()
	caption.text = _reach_text(reach_lo, reach_hi, decimals)
	caption.theme_type_variation = UiTheme.CAPTION
	line.add_child(caption)


## A row's reach: where a write is clamped (lo, hi), the track a lever spans (track_lo, track_hi), its step and decimals.
## A tax moves inside its range; a spending line LINE_SPAN either side of today, on a 0 to LINE_MAX track. The row's
## bar (finance_rows.gd) and this editor read the same reach.
static func span(ns, draft, row_channel: String, row_key: String) -> Dictionary:
	if row_channel == FinanceDraft.TAX:
		var range_pct: Array = ns.tax_library[row_key].get("rate_range_pct", [0.0, 0.0])
		return {"lo": float(range_pct[0]), "hi": float(range_pct[1]), "track_lo": float(range_pct[0]), "track_hi": float(range_pct[1]),
			"step": TaxLibrary.step_pct(ns, row_key), "decimals": TaxLibrary.step_decimals(ns, row_key)}
	var at: float = draft.live(row_channel, row_key)
	return {"lo": maxf(0.0, at - LINE_SPAN), "hi": minf(LINE_MAX, at + LINE_SPAN), "track_lo": 0.0, "track_hi": LINE_MAX, "step": LINE_STEP, "decimals": 1}


## The player's input: into the draft, never from a refresh.
func _write(lever_channel: String, lever_key: String, value: float) -> void:
	if lever_channel == FinanceDraft.BRACKETS:
		_draft.set_brackets(value)
	else:
		_draft.set_value(lever_channel, lever_key, clampf(value, _lo, _hi))
	_sync()
	if _tile != null:
		_tile.refresh()
	moved.emit()


## Who the row is for, said again when a line's draft crosses today's figure (a cut and a rise are read apart).
## [glyph, its tone, the words, the names]: the glyph carries the tone, the words are dim and the names plain (gate T10
## on #443, as Sectors' answer rows), so a whole sentence is never red.
func _say_who() -> void:
	var down: bool = channel == FinanceDraft.SPENDING and _draft.value(channel, key) < _draft.live(channel, key) - LINE_STEP * 0.5
	if _who == null or _who_down == down:
		return
	_who_down = down
	for child in _who.get_children():
		_who.remove_child(child)
		child.queue_free()
	for line in _who_lines(_state, _loader, down):
		var said := HBoxContainer.new()
		said.add_theme_constant_override("separation", 4)
		_who.add_child(said)
		if String(line[0]) != "":
			var glyph := PanelKit.plain_line(said, String(line[0]), PanelKit.Tone.PLAIN)
			glyph.theme_type_variation = String(line[1])
			glyph.autowrap_mode = TextServer.AUTOWRAP_OFF  # a wrapping glyph has no width and sat on its words
		PanelKit.plain_line(said, String(line[2]), PanelKit.Tone.DIM).autowrap_mode = TextServer.AUTOWRAP_OFF
		var names := PanelKit.plain_line(said, String(line[3]), PanelKit.Tone.PLAIN)
		names.autowrap_mode = TextServer.AUTOWRAP_WORD
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## The draft moved from outside (the row's own bar, beside the fixed sheet): the lever and the sectors follow. A move of
## this editor's own is already on it, and a tile redrawn for nothing would drop the press on it.
func follow() -> void:
	if _slider == null or is_equal_approx(_synced, _draft.value(channel, key)):
		return
	_sync()
	if _tile != null:
		_tile.refresh()


## Slider, box and effect line from the draft (a refresh from outside lands here too, and writes nothing).
func _sync() -> void:
	_say_who()
	if _slider == null:
		return
	var ns = _state.player()
	var places := TaxLibrary.step_decimals(ns, key) if channel == FinanceDraft.TAX else 1
	var value: float = _draft.value(channel, key)
	_synced = value
	_slider.set_block_signals(true)
	_slider.value = value
	_slider.set_block_signals(false)
	LedgerBox.show(_box, LedgerBox.text(value, places))
	if _brackets != null:
		var level: float = _draft.value(FinanceDraft.BRACKETS, "")
		_brackets.set_block_signals(true)
		_brackets.value = level
		_brackets.set_block_signals(false)
		LedgerBox.show(_brackets_box, LedgerBox.text(level, 2))
	var own := _own_pending()
	var born: bool = channel == FinanceDraft.TAX and _draft.is_created(key)
	if own.is_empty() and not born:
		_effect.text = _one_step if in_sheet() else ""
		_effect.theme_type_variation = UiTheme.CAPTION if in_sheet() else ""
		return
	# A kind put in force is priced as a bill of its one row: Budget.preview refuses a rate on a kind not in force.
	var gain: float = _price.bill_balance_bn({FinanceBill.CREATE: {key: value}}) if born else _price.balance_bn(own)
	_effect.text = (Strings.t("%s a year") if in_sheet() else Strings.t("Balance: %s a year.")) % EffectsStrip.sum_text(gain).replace("-", "\u2212")
	_effect.theme_type_variation = ControlStyle.DRAFTED if in_sheet() else EffectsStrip.cell_variation(EffectsStrip.money_tone(gain))


## The pending of this editor's own rows alone (the row, and the brackets for the income tax).
func _own_pending() -> Dictionary:
	var all: Dictionary = _draft.pending()
	var own := {}
	if all.has(channel) and (all[channel] as Dictionary).has(key):
		own[channel] = {key: all[channel][key]}
	if _brackets != null and all.has(FinanceDraft.BRACKETS):
		own[FinanceDraft.BRACKETS] = all[FinanceDraft.BRACKETS]
	return own


func _income_key(ns) -> String:
	# The brackets shape the income tax's base: the kind whose library row says so.
	return "income" if ns.tax_library.has("income") else ""


## Who the row is for: a tax's payers (the data); a spending line's blocs (what Opinion weighs for its issue) and
## what one step of it does to each (the net, in words: at a game's start a rise angers nearly every bloc, because
## the deficit it adds is counted). One FinanceRead.line_blocs call when the row opens (~30 ms).
func _who_lines(state, loader, cut: bool) -> Array:
	if channel == FinanceDraft.TAX:
		var paid: Array = state.player().tax_library[key].get("who_pays", [])
		return [["", "", Strings.t("Paid by:"), ", ".join(paid.map(func(b) -> String: return Labels.bloc(String(b))))]]
	# A step of the line in the draft's direction (up while untouched), bloc by bloc (gate T3 on #443): two glyph
	# lines, the tone never alone.
	var read: Dictionary = FinanceRead.line_blocs(state, loader, key, cut)
	var up := []
	var down := []
	for pair in read["gains"] + read["loses"]:
		if float(pair[1]) > 0.0:
			up.append(Labels.bloc(String(pair[0])))
		elif float(pair[1]) < 0.0:
			down.append(Labels.bloc(String(pair[0])))
	var out := []
	if not up.is_empty():
		out.append(["▲", UiTheme.GOOD_SMALL, Strings.t("A step down pleases") if cut else Strings.t("A step up pleases"), ", ".join(up)])
	if not down.is_empty():
		out.append(["▼", UiTheme.BAD_SMALL, Strings.t("A step down angers") if cut else Strings.t("A step up angers"), ", ".join(down)])
	return out


## The slider the player's cursor goes to (the goal panel's Go lands here).
func focus_lever() -> void:
	if _slider != null:
		_slider.grab_focus()
		return
	# An abolished kind has no slider: its way back takes the keyboard.
	if _last_verb != null:
		_last_verb.grab_focus()
