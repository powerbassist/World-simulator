extends VBoxContainer

## The vote tile of the finance bill's document (finance_sheet.gd; Design's option C), one column in the order of the
## decision: the verdict first -- how the Assembly would divide on the draft now, its seats under it, or the censure a
## forced passage would meet, or why it cannot be tabled -- then the force box; then the verbs: the ONE filled verb the
## tile's width, and Discard all (Withdraw the bill while one is at vote) and Close under it. The states and their
## tones are Design's table (c-build.md sections 3, 4): a refusal is red when nothing can be pressed and amber when a
## verb is still live, and wears the warning glyph; the queue's note is red, and said first, only when it is a cause.
##
## It computes nothing of its own: the division is FinanceRead.draft's, the censure Government.resolve_censure's (the
## Government window's own tally), and whether a passage can be forced is the very rule tabling meets
## (FinanceBill.refusal with the force flag), never a nation id.

signal table_pressed(force: bool)
signal discard_pressed
signal withdraw_pressed
signal close_pressed
## The lines and the verbs were written again: the document pins the keyboard anew.
signal refilled

const FinanceBill = preload("res://src/sim/finance_bill.gd")
const FinanceBillLaw = preload("res://src/sim/finance_bill_law.gd")
const FinanceAtVote = preload("res://src/ui/finance_at_vote.gd")
const FinanceQueue = preload("res://src/ui/finance_queue.gd")
const FinanceRefusal = preload("res://src/ui/finance_refusal.gd")
const Government = preload("res://src/sim/government.gd")
const SeatStrip = preload("res://src/ui/seat_strip.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Icon = preload("res://src/ui/icon.gd")
const Strings = preload("res://src/ui/strings.gd")

const WARNING := "res://assets/icons/material/warning.svg"

var _state
var _loader
var _draft
var _read := {}
var _lines: VBoxContainer
var _verbs: VBoxContainer
var _force: CheckBox


## Call once, after add_child(): `ticked` is the force box as the rebuilt document left it.
func build(state, loader, draft, read: Dictionary, ticked: bool) -> void:
	_state = state
	_loader = loader
	_draft = draft
	_read = read
	add_theme_constant_override("separation", 8)
	_lines = VBoxContainer.new()
	_lines.add_theme_constant_override("separation", 4)
	add_child(_lines)
	# A bill at vote was forced or not when it was tabled; only a draft still chooses.
	var at_vote := draft is FinanceAtVote
	# The very rule tabling meets: a refusal for another reason says so, and a system with no forced passage says "forced".
	var can_force: bool = not at_vote and String(read["refusal"]) == "" and not FinanceBill.refusal(state, loader, draft.bill(), true).has("forced")
	if can_force:
		_force = CheckBox.new()
		_force.name = "Force"  # i18n: ok a node name, found by tests
		_force.text = Strings.t("Force it through (49.3)")
		_force.theme_type_variation = UiTheme.OPTION_CHECK
		_force.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_force.set_pressed_no_signal(ticked)
		_force.toggled.connect(_fill)
		add_child(_force)
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gap)  # the verbs stand apart from what they decide on
	_verbs = VBoxContainer.new()
	_verbs.add_theme_constant_override("separation", PanelKit.BUTTON_SEPARATION)
	add_child(_verbs)
	_fill(draft.forced() if at_vote else ticked and can_force)


func force_ticked() -> bool:
	return _force != null and _force.button_pressed


## The part the force box changes: the division (or the censure) and the verbs.
func _fill(forced: bool) -> void:
	for box in [_lines, _verbs]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	var refusal := String(_read["refusal"])
	var queue: Dictionary = FinanceQueue.verb(_state, _loader, refusal, _draft.bill())
	var live := bool(queue.get("enabled", false))
	if refusal != "":
		var held := _refusal_line(FinanceRefusal.reason(refusal), not live)
		if queue.has("cause"):
			_lines.move_child(_refusal_line(String(queue["note"]), true), held.get_index())
		elif queue.has("note"):
			_small(_lines, String(queue["note"]))
	elif forced:
		_censure(_state.player())
	else:
		_assembly(_read["vote"])
	_fill_verbs(refusal, forced, queue, live)
	refilled.emit()


## A refusal said with its glyph: red when nothing can be pressed, amber beside a live verb.
func _refusal_line(text: String, bad: bool) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	line.set_meta("refusal", "bad" if bad else "warn")
	var px := roundi(UiTheme.SIZE_SMALL * UiTheme.text_scale())
	var glyph := TextureRect.new()
	glyph.texture = Icon.load_icon(WARNING, UiTheme.BAD if bad else UiTheme.WARN, px)
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	glyph.custom_minimum_size = Vector2(px, px)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.add_child(glyph)
	var words := PanelKit.plain_line(line, text)
	words.theme_type_variation = UiTheme.BAD_SMALL if bad else UiTheme.WARN_TEXT
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lines.add_child(line)
	return line


## The verdict's small plain cut (the type scale's 13, untoned).
func _small(box: Control, text: String) -> Label:
	var label := PanelKit.plain_line(box, text)
	label.theme_type_variation = UiTheme.CHIP_TEXT
	return label


func _toned(box: Control, text: String, good: bool) -> Label:
	var label := PanelKit.plain_line(box, text)
	label.theme_type_variation = UiTheme.GOOD_SMALL if good else UiTheme.BAD_SMALL
	return label


func _censure(ns) -> void:
	var censure: Dictionary = Government.resolve_censure(ns, _loader.parties.get(ns.id, []), true)
	_small(_lines, Strings.t("Adopted without a vote. A censure motion follows: %d seats would move against the government, %d are needed.") % [
		int(censure["for_seats"]), Government.censure_seats(ns)])
	var survives := not bool(censure["carried"])
	_toned(_lines, Strings.t("It survives: the bill is adopted.") if survives else Strings.t("It falls: the government goes and the bill with it."), survives)
	PanelKit.plain_line(_lines, Strings.t("Forcing costs standing with every bloc and with your own majority.")).theme_type_variation = UiTheme.CAPTION


## The division as the sim's own rule reads it now: its result, its count, its seats against the mark the green must
## reach to carry (the same rule: never "It carries" short of it) and the player's own members who would break ranks.
func _assembly(vote: Dictionary) -> void:
	var asked := PanelKit.plain_line(_lines, Strings.t("If the assembly voted today").to_upper())
	asked.name = "SheetVoteHead"  # i18n: ok a node name, found by tests
	asked.theme_type_variation = UiTheme.MICRO
	var passed := bool(vote["passed"])
	var verdict := PanelKit.plain_line(_lines, "✓ " + Strings.t("It carries") if passed else "✗ " + Strings.t("It falls"))
	verdict.name = "SheetVerdict"  # i18n: ok a node name, found by tests
	verdict.theme_type_variation = ControlStyle.VERDICT_GOOD if passed else ControlStyle.VERDICT_BAD
	var yes := int(vote["yes_seats"])
	var no := int(vote["no_seats"])
	var unsure := int(vote["abstain_seats"])
	var counts := Strings.t("%d for · %d against") % [yes, no]
	if unsure > 0:
		counts = Strings.tn("%d for · %d against · %d undecided", "%d for · %d against · %d undecided", unsure) % [yes, no, unsure]
	var counted := PanelKit.plain_line(_lines, counts)
	counted.name = "SheetCounts"  # i18n: ok a node name, found by tests
	counted.theme_type_variation = UiTheme.CAPTION
	var seats := int(vote["seats_total"])
	var need := int(vote["yes_needed"])
	var strip := SeatStrip.new()
	strip.name = "SheetSeats"  # i18n: ok a node name, found by tests
	_lines.add_child(strip)
	strip.setup([{"value": yes, "color": UiTheme.GOOD}, {"value": no, "color": UiTheme.BAD}, {"value": unsure, "color": UiTheme.NEUTRAL_BAR}],
		seats, need, 0, 0)
	strip.line_label = str(need) if need <= seats else ""  # past the house: no count of seats would carry it
	var rebels := 0
	for party in vote.get("party_rebels", {}):
		rebels += int(vote["party_rebels"][party])
	if rebels > 0:
		_small(_lines, Strings.t("%d of your seats rebel.") % rebels)


func _fill_verbs(refusal: String, forced: bool, queue: Dictionary, live: bool) -> void:
	var tabled := FinanceBillLaw.tabled(_state.player()) != null
	if not _draft is FinanceAtVote:
		_fill_table(refusal, forced, queue, live, tabled)
	var under := HBoxContainer.new()
	under.add_theme_constant_override("separation", PanelKit.BUTTON_SEPARATION)
	under.alignment = BoxContainer.ALIGNMENT_CENTER
	_verbs.add_child(under)
	if tabled:
		_ghost(under, "SheetWithdraw", Strings.t("Withdraw the bill"), withdraw_pressed)
	else:
		_ghost(under, "SheetDiscard", Strings.t("Discard all"), discard_pressed)
	_ghost(under, "SheetClose", Strings.t("Close"), close_pressed)


func _fill_table(refusal: String, forced: bool, queue: Dictionary, live: bool, tabled: bool) -> void:
	var label := Strings.t("Table and force it") if forced else (Strings.t("Add to the bill") if tabled else Strings.t("Table the bill"))
	if String(queue.get("text", "")) != "":
		label = String(queue["text"])
	var table := PanelKit.button(label, PanelKit.Size.L)
	table.name = "SheetTable"  # i18n: ok a node name, found by tests
	table.theme_type_variation = UiTheme.PRIMARY
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.disabled = refusal != "" and not live
	table.pressed.connect(func() -> void: table_pressed.emit(forced))
	_verbs.add_child(table)


func _ghost(box: Control, node_name: String, label: String, signal_out: Signal) -> void:
	var button := PanelKit.button(label, PanelKit.Size.S)
	button.name = node_name  # i18n: ok a node name, found by tests
	button.theme_type_variation = UiTheme.GHOST
	button.pressed.connect(signal_out.emit)
	box.add_child(button)
