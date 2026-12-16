extends PanelContainer

## The finance bill's DOCUMENT -- the whole bill before it is tabled, one centred plate on the screen stack
## (finances_driver.gd puts it at SCENE and holds the clock while it is open), so nothing of the page can draw over it.
## Design's option C, the author's pick, in the order of the decision: the month and the day the Assembly divides; what
## the bill does to the balance, four bars under one scale (finance_steps.gd, chart_balance.gd); then what causes it,
## two lists, spending and revenue (finance_change_list.gd), beside whether it passes, the vote and the verbs
## (finance_sheet_foot.gd). It hugs: a draft too long for the screen scrolls each list in place. It follows the draft;
## the page closes it when nothing is left.
##
## It computes nothing of its own: the balance and each row's money are FinancePrice's (the rail's figures), the
## division is FinanceRead.draft's.
##
## Handed the bill before the Assembly (finance_at_vote.gd) instead of a draft, it shows that bill: no mark takes a row
## out, nothing is tabled or forced, and Withdraw and Close are its verbs.
##
## It is read-only over the game. A press is a signal: the page owns the commands.

signal table_pressed(force: bool)
signal withdraw_pressed
signal discard_pressed
signal close_pressed
## A change's remove mark: (channel, key) as FinanceDraft.drop takes them.
signal drop_pressed(channel: String, key: String)

const FinanceBillLaw = preload("res://src/sim/finance_bill_law.gd")
const FinanceQueue = preload("res://src/ui/finance_queue.gd")
const FinanceRead = preload("res://src/sim/finance_read.gd")
const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const FinanceAtVote = preload("res://src/ui/finance_at_vote.gd")
const FinanceSteps = preload("res://src/ui/finance_steps.gd")
const FinanceChangeList = preload("res://src/ui/finance_change_list.gd")
const FinanceSheetFoot = preload("res://src/ui/finance_sheet_foot.gd")
const FinanceWho = preload("res://src/ui/finance_who.gd")
const Calendar = preload("res://src/sim/calendar.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Strings = preload("res://src/ui/strings.gd")
const DateText = preload("res://src/ui/date_text.gd")

const HOURGLASS := "res://assets/icons/ui/hourglass.svg"
## The width at text 100, and the vote tile's in it.
const WIDTH := 1080.0
const VOTE_W := 320.0
## The room it leaves the window: at each side, and above and below.
const SIDE := 24.0
const EDGE := 40.0

var _state
var _loader
var _draft
var _price
var _body: VBoxContainer
var _columns: HBoxContainer
## The spending list and the revenue list, in that order; each keeps its fold open across a rebuild.
var _lists: Array = []
var _foot: FinanceSheetFoot
var _stamp := ""
## The index of the change a remove mark took out, -1 for none: the keyboard goes to the mark now in its place.
var _dropped_at := -1
var _who := FinanceWho.new()


func _ready() -> void:
	name = "Sheet"  # i18n: ok a node name, found by tests
	theme_type_variation = UiTheme.PLATE
	visible = false
	var margin := MarginContainer.new()
	# With the plate's own content margins: 22 above, 24 at the sides, 20 below.
	for side in [["top", 14], ["left", 14], ["right", 14], ["bottom", 12]]:
		margin.add_theme_constant_override("margin_%s" % side[0], side[1])
	add_child(margin)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10)
	margin.add_child(_body)


func setup(state, loader, draft, price) -> void:
	_state = state
	_loader = loader
	_draft = draft
	_price = price
	_stamp = ""
	_dropped_at = -1
	_lists = []


## Written from the draft; called on every paint while open, and a rebuild is made only when something it reads
## changed (the draft, the slot, the day, the text size, the language). The force box is NOT in that stamp: ticking it
## redraws the vote's lines and verbs and leaves the box (and the keyboard's focus on it) where it is.
func refresh() -> void:
	if not visible or _state == null:
		_dropped_at = -1
		return
	# The whole bill, births and abolitions with the priced rows: hashing pending() alone left an autumn row
	# drafted with the document open off it, and Table tabled what the player had not been shown.
	var stamp := "%s|%d|%d|%d|%s|%s|%s|%d" % [var_to_str(_draft.bill()), _state.year, _state.month, _state.day,
		str([_state.player().tabled_bill, _state.player().bill_queue]), UiTheme.text_scale(), Strings.language(), _draft.moves().size()]
	if stamp == _stamp:
		return
	_stamp = stamp
	# A rebuild frees the control the keyboard is on: it comes back to the act (or the way out) rather than vanish.
	var held := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var had_focus: bool = held != null and is_ancestor_of(held)
	_build()
	var marks := _marks()
	if _dropped_at >= 0 and not marks.is_empty():
		(marks[mini(_dropped_at, marks.size() - 1)] as Control).grab_focus()
	elif had_focus:
		focus_primary()
	_dropped_at = -1


## The keyboard lands on the act when the document opens, or on the way out when the act is refused.
func focus_primary() -> void:
	var table := find_child("SheetTable", true, false) as Button
	if table != null and not table.disabled:
		table.grab_focus()
	else:
		(find_child("SheetClose", true, false) as Button).grab_focus()


## The width and the lists' heights follow the window: a label's height is known only once its width is, so both are
## read every frame it is open and set only when they differ.
func _process(_delta: float) -> void:
	if not visible or _columns == null:
		return
	var view := get_viewport_rect().size
	var width := minf(WIDTH * UiTheme.text_scale(), view.x - 2.0 * SIDE)
	if not is_equal_approx(custom_minimum_size.x, width):
		custom_minimum_size.x = width
	# What the window leaves the columns once the rest of the document is counted.
	var room := view.y - 2.0 * EDGE - (get_combined_minimum_size().y - _columns.get_combined_minimum_size().y)
	for list in _lists:
		list.cap(room)


func _build() -> void:
	var ticked := _foot != null and is_instance_valid(_foot) and _foot.force_ticked()
	var open: Array = _lists.map(func(l) -> bool: return is_instance_valid(l) and l.unfolded)
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var ns = _state.player()
	var at_vote := _draft is FinanceAtVote
	var read: Dictionary = _draft.read() if at_vote else FinanceRead.draft(_state, _loader, _draft.bill())
	var refused := String(read["refusal"]) != ""
	_head(ns, FinanceQueue.verb(_state, _loader, String(read["refusal"]), _draft.bill()))
	var whole: Dictionary = _price.whole(_loader, _draft, refused)
	var drafted: Array = _draft.rows()
	var sides := [true, false].map(func(spending: bool) -> Dictionary:
		var rows: Array = drafted.filter(func(r: Dictionary) -> bool: return (String(r["channel"]) == FinanceDraft.SPENDING) == spending)
		return {"spending": spending, "rows": rows, "gains": rows.map(func(r: Dictionary) -> float: return float(r["bn"]) if r.has("bn") else _price.row_balance_bn(r)),
			"bn": -float(whole["spending_bn"]) if spending else float(whole["revenue_bn"])})
	var amendment: bool = FinanceBillLaw.tabled(ns) != null and not refused and not at_vote
	_balance(ns, sides, whole, amendment)
	# The bill already before the Assembly, priced alone: its part of each side is a line of that side's list.
	var alone: Dictionary = _price.tabled(_loader) if amendment else {"spending_bn": 0.0, "revenue_bn": 0.0}
	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 12)
	_body.add_child(_columns)
	_lists = []
	for i in sides.size():
		var side: Dictionary = sides[i]
		var spending: bool = side["spending"]
		# Only a rate row reads in % of GDP; a project's row is euros alone.
		var shares: bool = spending and side["rows"].any(func(r: Dictionary) -> bool: return not r.has("name"))
		var list := FinanceChangeList.new()
		list.name = "SheetSpending" if spending else "SheetRevenue"  # i18n: ok a node name, found by tests
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.unfolded = i < open.size() and open[i]
		list.top_inset = PanelKit.TILE_PAD
		list.marks = not at_vote
		_columns.add_child(list)
		list.build(_state, _loader, _who, Strings.t("Spending") if spending else Strings.t("Revenue"),
			Strings.t(", % of GDP") if shares else "", side["rows"], side["gains"], side["bn"],
			-float(alone["spending_bn"]) if spending else float(alone["revenue_bn"]))
		list.drop_pressed.connect(_dropped)
		_lists.append(list)
	var tile := PanelKit.padded_tile()
	tile.name = "SheetVote"  # i18n: ok a node name, found by tests
	tile.custom_minimum_size.x = VOTE_W * UiTheme.text_scale()
	tile.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_columns.add_child(tile)
	_foot = FinanceSheetFoot.new()
	PanelKit.tile_body(tile).add_child(_foot)
	_foot.build(_state, _loader, _draft, read, ticked)
	_foot.table_pressed.connect(table_pressed.emit)
	_foot.discard_pressed.connect(discard_pressed.emit)
	_foot.withdraw_pressed.connect(withdraw_pressed.emit)
	_foot.close_pressed.connect(close_pressed.emit)
	_foot.refilled.connect(_pin_the_keyboard)  # the force box writes new verbs
	_foot.refilled.connect(_level_heads)  # and new lines over them
	_pin_the_keyboard()
	_level_heads()


## What the bill does to the balance: each side's bar is cut from its drafted rows where they add up to it
## (chart_balance.gd's rule).
func _balance(ns, sides: Array, whole: Dictionary, amendment: bool) -> void:
	var drawn := sides.map(func(side: Dictionary) -> Dictionary:
		var parts: Array = range((side["rows"] as Array).size()).map(func(i: int) -> Dictionary:
			return {"name": FinanceRows.change_label(ns, side["rows"][i]), "value": side["gains"][i]})
		return {"spending": side["spending"], "bn": side["bn"], "parts": parts})
	var tile := PanelKit.padded_tile()
	_body.add_child(tile)
	FinanceSteps.balance(PanelKit.tile_body(tile), _price, whole, drawn, amendment).name = "SheetBalance"  # i18n: ok a node name


## The three heads under the balance and their sums stand on one baseline (the author on #478): each is as tall as the
## tallest letters among them and its own below the line, its words at the foot.
func _level_heads() -> void:
	var heads: Array = []
	for part in ["SheetCount", "SheetUnit", "SideSum", "SheetVoteHead"]:  # i18n: ok node names
		heads.append_array(find_children(part, "Label", true, false))  # i18n: ok a class name
	var rise := 0.0
	for head: Label in heads:
		rise = maxf(rise, head.get_theme_font("font").get_ascent(head.get_theme_font_size("font_size")))
	for head: Label in heads:
		head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		head.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		head.custom_minimum_size.y = ceilf(rise + head.get_theme_font("font").get_descent(head.get_theme_font_size("font_size")))


## How far under its middle a one-line label's baseline stands, twice over.
static func _drop(label: Label) -> float:
	var font := label.get_theme_font("font")
	var px := label.get_theme_font_size("font_size")
	return font.get_ascent(px) - font.get_descent(px)


func _dropped(channel: String, key: String, mark: BaseButton) -> void:
	_dropped_at = _marks().find(mark)
	drop_pressed.emit(channel, key)


## Tab and the arrows walk the document's controls in reading order and come round: left unpinned, Godot gives an
## arrow to the closest control in that direction, which may be one under the dim. A shut fold's controls stand in
## the ring and the engine steps over them.
func _pin_the_keyboard() -> void:
	var ring: Array = find_children("*", "Control", true, false).filter(  # i18n: ok a class name
		func(c) -> bool: return c.focus_mode == Control.FOCUS_ALL)
	for i in ring.size():
		var at: Control = ring[i]
		var back: NodePath = at.get_path_to(ring[i - 1])
		var on: NodePath = at.get_path_to(ring[(i + 1) % ring.size()])
		at.focus_previous = back
		at.focus_next = on
		for side in [SIDE_LEFT, SIDE_TOP]:
			at.set_focus_neighbor(side, back)
		for side in [SIDE_RIGHT, SIDE_BOTTOM]:
			at.set_focus_neighbor(side, on)


## The title row, and under it what the player must know before the figures.
func _head(ns, queue: Dictionary) -> void:
	var tabled := FinanceBillLaw.tabled(ns) != null
	# G2: a draft the footer would queue is dated by the month it lands in; a tabled bill by its own vote day.
	var day := int(queue.get("day", Calendar.days_in_month(int(_state.year), int(_state.month))))
	var month := int(queue.get("month", _state.month))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	_body.add_child(line)
	var title := PanelKit.plain_line(line, Strings.t("Finance bill · %s") % DateText.month_long(month))
	title.name = "SheetTitle"  # i18n: ok a node name, found by tests
	title.theme_type_variation = UiTheme.LEAD
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if tabled:
		day = int(ns.tabled_bill.get("vote_day", day))
		month = int(ns.tabled_bill.get("vote_month", month))
	var lift := MarginContainer.new()
	lift.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(lift)
	var date := PanelKit.chip(lift, Strings.t("vote %s") % DateText.day_mon(day, month), UiTheme.CHIP_WARN, HOURGLASS)
	date.name = "SheetDate"  # i18n: ok a node name, found by tests
	date.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var words := date.get_child(0).get_child(-1) as Label
	words.autowrap_mode = TextServer.AUTOWRAP_OFF  # a date is one line
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# The chip's smaller words, centred on the row, would stand over the title's baseline: they come down to it.
	lift.add_theme_constant_override("margin_top", roundi(_drop(title) - _drop(words)))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(spacer)
	var cross := PanelKit.icon_button("close", Strings.t("Close"))  # i18n: ok a glyph name
	cross.name = "SheetCross"  # i18n: ok a node name, found by tests
	cross.pressed.connect(close_pressed.emit)
	line.add_child(cross)
	# Table books the drafted share moves at once, whatever the vote (slice 5): said here, as the rail does.
	var moves: int = _draft.moves().size()
	if moves > 0:
		PanelKit.plain_line(_body, Strings.tn("%d share move applies now; the rest is voted on %s.", "%d share moves apply now; the rest is voted on %s.", moves) % [
			moves, DateText.day_long(day, month)]).name = "SheetMoves"  # i18n: ok a node name
	if tabled and not _draft is FinanceAtVote:
		PanelKit.plain_line(_body, Strings.t("An amendment to the bill before the Assembly: the figures are the whole bill's.")).name = "SheetAmendment"  # i18n: ok a node name


## The remove marks the player can reach, in reading order: a shut fold's are not.
func _marks() -> Array:
	return find_children("*", "BaseButton", true, false).filter(  # i18n: ok a class name
		func(b) -> bool: return b.has_meta("drop") and not b.is_queued_for_deletion() and b.is_visible_in_tree())
