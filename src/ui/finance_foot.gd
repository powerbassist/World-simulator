extends PanelContainer

## The finance bill's RAIL -- G3 S4, Finances in C ("the bill is the page", the author's pick). One sheet at the
## workspace's right that stays on every Finances tab (Books, Public works, Register, Building: window_manager's
## aside for the domain), because Register and Building feed the same bill and the player should not have to come
## back to Books to see it. On Books, where the workspace is wide enough, it is also the fixed sheet that holds the picked
## row (finance_fixed.gd). It replaces the tray docked under Books (the rework pass's C), and keeps its rules:
##
## - The bill's head: the month, and the day the Assembly divides, in the attention tone (a date that waits on you).
## - The deficit as a WATERFALL (ChartKit.waterfall): today, each change a signed step, the bill. Each change's money
##   a year is the row's own price (FinancePrice.row_balance_bn); the end is the whole bill's (FinancePrice.whole),
##   so a residual the rows alone do not explain (a kind put in force, an interaction) is its own step, never hidden.
## - The changes, each with who it is for (a line's blocs) or who pays (a tax's), its money and its remove mark.
## - How the Assembly would divide now; ONE loud button ("Table the bill"; "Add to the bill" on an amendment; "Apply
##   the moves" for share moves alone); Discard all and Review the bill are links. A bill already before the Assembly
##   with nothing drafted is said, with Open the bill and its withdrawal.
## - ONE filled button a screen (the parent's ruling, 2026-11-22): the filled button is the screen's next step. A tab
##   that shows its own PRIMARY (Register's "Put it in the finance bill") has it; the rail's verb is then plain.
##
## It reads the state and the one draft; it writes nothing (its verbs are signals the Books page answers). While Books
## is shown the page repaints it on every draft move; on another tab it repaints itself when the day or the bill moves.

signal table_pressed
signal discard_pressed
signal open_pressed
signal review_pressed
signal withdraw_pressed
## The folded line's chevron: the shell puts the inbox away (finances_driver.gd), and the rail opens.
signal unfold_pressed
## A change's remove mark: (channel, key) as FinanceDraft.drop takes them.
signal drop_pressed(channel: String, key: String)

const FinanceRead = preload("res://src/sim/finance_read.gd")
const FinanceBillLaw = preload("res://src/sim/finance_bill_law.gd")
const Calendar = preload("res://src/sim/calendar.gd")
const ChartKit = preload("res://src/ui/chart_kit.gd")
const ChartWaterfall = preload("res://src/ui/chart_waterfall.gd")
const FinanceSteps = preload("res://src/ui/finance_steps.gd")
const RowSnap = preload("res://src/ui/row_snap.gd")
const RingScroll = preload("res://src/ui/ring_scroll.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Strings = preload("res://src/ui/strings.gd")
const DateText = preload("res://src/ui/date_text.gd")
const Num = preload("res://src/ui/num.gd")
const FinanceRefusal = preload("res://src/ui/finance_refusal.gd")
const FinanceQueue = preload("res://src/ui/finance_queue.gd")
const FinanceStrip = preload("res://src/ui/finance_strip.gd")
const FinancePages = preload("res://src/ui/finance_pages.gd")
const FinanceLanding = preload("res://src/ui/finance_landing.gd")
const FinanceFixed = preload("res://src/ui/finance_fixed.gd")
const FinanceChanges = preload("res://src/ui/finance_changes.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const Icon = preload("res://src/ui/icon.gd")
const HOURGLASS := "res://assets/icons/ui/hourglass.svg"

## The rail's width at text 100: the waterfall's name column (a change and its figures, "Health, 11.0 → 12.5"), a bar
## that still reads at its shortest step, and its figure; with the sheet's margins.
const WIDTH := 470.0
## The fixed sheet's own margins: its sides; its top and foot, close and with room (finance_fixed.gd `airy`).
const INSET := 20
const INSET_HIGH := [8, 18]

var _title: Label
var _date: PanelContainer
var _text: Label
var _empty: Label
var _table: Button
var _discard: Button
var _open: Button
var _review: Button
var _withdraw: Button
var _changes := FinanceChanges.new()
var _count: Label
var _groups: VBoxContainer
var _fall: VBoxContainer
var _chart: ChartWaterfall
var _pct: Label
var _vote_box: VBoxContainer
var _vote_key := ""
var _state
var _loader
var _draft
var _price
var _stamp := ""
var _folded := false
## Frames until the next look at whether the page beside the rail shows its own filled button.
var _lead_wait := 0
var _open_seen: Array = []
## Open: the column. Folded (the inbox shows): one line under the header (finance_strip.gd), the date tag and the verbs
## docked into it.
var _col: VBoxContainer
## The sheet the rail draws: as tall as the workspace, or in the fixed sheet as what it holds.
var _plate := PanelContainer.new()
var _pad := MarginContainer.new()
var _head: HBoxContainer
var _verbs: Container
var _strip: FinanceStrip
var _verdict: Label
var _scroll: RowSnap
var _listed: VBoxContainer
## [what the middle asked for beside its scroll bar, the room it had] when the bar was last tried away.
var _tried := Vector2.ZERO
## The verdict, the day of the vote and the verbs: one line in the fixed sheet where they fit, stacked elsewhere.
var _foot_row: BoxContainer
var _when: Label
var _short := false
var _landing: FinanceLanding  # where the page's programme would land (Register): a dashed place
## What Books adds to the rail where the workspace is wide enough: the picked row, the books, the forecast.
var fixed := FinanceFixed.new()
## The frame the chevron was pressed: an unfold that follows within a few frames is the chevron's, and the keyboard
## follows it; a later one (the inbox closed some other way) leaves the focus where it is (pass 1 on #447).
var _unfold_frame := -100


func _ready() -> void:
	theme_type_variation = UiTheme.BARE
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # under a sheet that hugs, the map is the map's
	_plate.theme_type_variation = UiTheme.PLATE
	add_child(_plate)
	custom_minimum_size.x = WIDTH * UiTheme.text_scale()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_plate.add_child(_pad)
	_pad.add_child(col)
	_col = col
	_strip = FinanceStrip.new()
	_plate.add_child(_strip)
	_strip.unfold_pressed.connect(func() -> void: _unfold_frame = Engine.get_process_frames(); unfold_pressed.emit())
	_strip.hide()
	var head := HBoxContainer.new()
	_head = head
	col.add_child(head)
	_title = Label.new()
	_title.theme_type_variation = UiTheme.LEAD
	head.add_child(_title)
	_empty = PanelKit.plain_line(head, "", PanelKit.Tone.DIM)
	_empty.size_flags_vertical = Control.SIZE_SHRINK_END
	_empty.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_theme_constant_override("separation", 8)
	_date = PanelKit.chip(head, "", UiTheme.CHIP_WARN)
	_date.size_flags_horizontal = Control.SIZE_SHRINK_END | Control.SIZE_EXPAND
	_date.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_date_words().autowrap_mode = TextServer.AUTOWRAP_OFF  # a date is one line; a wrapping chip squeezed it to a letter a line
	# A deadline tag wears the hourglass (gate T8 on #443), as the time bar's do.
	var glass := TextureRect.new()
	var px := roundi(UiTheme.SIZE_SMALL * UiTheme.text_scale())
	glass.texture = Icon.load_icon(HOURGLASS, UiTheme.WARN, px)
	glass.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	glass.custom_minimum_size = Vector2(px, px)
	_date.get_child(0).add_child(glass)
	_date.get_child(0).move_child(glass, 0)
	# The waterfall and the changes scroll between the bill's head and its verdict and verbs: a long draft keeps "Table the
	# bill" on screen (pass 2 T3 on #443). It takes the room the spacer took, so the verbs stay at the rail's foot.
	var scroll := RowSnap.new()  # at rest it ends between two rows; its focus follows a remove to an x in it
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	_scroll = scroll
	var listed := VBoxContainer.new()
	listed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	listed.add_theme_constant_override("separation", 10)
	scroll.hold(listed)
	_listed = listed
	listed.add_child(fixed)
	_fall = VBoxContainer.new()
	listed.add_child(_fall)
	var box := ChartKit.waterfall(_fall, Strings.t("The balance, a year").to_upper(), {"label": "", "value": 0.0}, [], {"label": "", "value": 0.0})
	_chart = box.get_meta("chart")
	_chart.set_meta("rail", "waterfall")
	_pct = PanelKit.plain_line(_fall, "", PanelKit.Tone.DIM)
	listed.add_child(_changes)
	_changes.drop_pressed.connect(drop_pressed.emit)
	_count = _changes.count
	_groups = _changes.groups
	scroll.between(_groups)
	scroll.between(fixed.standing.ahead)
	_landing = FinanceLanding.new()
	listed.add_child(_landing)

	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD
	col.add_child(_text)
	_vote_box = VBoxContainer.new()
	col.add_child(_vote_box)
	# The Assembly's result in words under its bar, with its check or its cross (gate T9 on #443).
	_foot_row = BoxContainer.new()
	_foot_row.vertical = true
	_foot_row.add_theme_constant_override("separation", 10)
	col.add_child(_foot_row)
	var result := HBoxContainer.new()
	result.add_theme_constant_override("separation", 12)
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_foot_row.add_child(result)
	_verdict = Label.new()
	_verdict.mouse_filter = Control.MOUSE_FILTER_PASS
	_verdict.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	result.add_child(_verdict)
	_when = PanelKit.plain_line(result, "", PanelKit.Tone.DIM)
	_when.autowrap_mode = TextServer.AUTOWRAP_OFF
	_when.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var verbs := PanelKit.buttons(_foot_row)
	_verbs = verbs
	_table = _button(verbs, "Table", Strings.t("Table the bill"), table_pressed, UiTheme.PRIMARY)  # i18n: ok a node name
	_open = _button(verbs, "OpenBill", Strings.t("Open the bill"), open_pressed)
	# Two looks for a click: a button or a ghost (gate T7 on #443). The links are ghosts; the rail's verb stays the loud one.
	_discard = _button(verbs, "Discard", Strings.t("Discard all"), discard_pressed, UiTheme.GHOST)  # i18n: ok a node name
	_review = _button(verbs, "Review", Strings.t("Review the bill"), review_pressed, UiTheme.GHOST)  # i18n: ok a node name
	_withdraw = _button(verbs, "Withdraw", Strings.t("Withdraw the bill"), withdraw_pressed, UiTheme.GHOST)  # i18n: ok a node name


func _button(parent: Control, node_name: String, label: String, signal_out: Signal, variation := "") -> Button:
	var button := PanelKit.sized(Button.new())
	button.theme_type_variation = variation
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.name = node_name  # i18n: ok a node name, found by tests
	button.text = label
	button.pressed.connect(signal_out.emit)
	parent.add_child(button)
	return button


func _date_words() -> Label:
	return _date.get_child(0).get_child(-1) as Label


## Folds the rail to one line under the header (window_manager, while the inbox shows) or opens it again: the date tag
## and the verbs move with it, so each stays one control. True when it changed. Where Books has room for the fixed sheet
## beside its list, inbox or not, it stays open (the page cut to the folded line is the narrow screen's).
func set_folded(folded: bool) -> bool:
	var refitted := fixed.fit((get_parent() as Control).size, [_col])
	folded = folded and not fixed.on()
	if refitted:
		custom_minimum_size.x = _width()
		_plate.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if fixed.on() else Control.SIZE_FILL
		for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
			_pad.add_theme_constant_override(side, (INSET_HIGH[int(fixed.airy)] if side in ["margin_top", "margin_bottom"] else INSET) if fixed.on() else 0)
		_col.add_theme_constant_override("separation", 20 if fixed.on() and fixed.airy else 10)
		_listed.add_theme_constant_override("separation", 22 if fixed.on() and fixed.airy else 10)
		_changes.airy = fixed.on() and fixed.airy
		_verbs.alignment = FlowContainer.ALIGNMENT_END if fixed.on() else FlowContainer.ALIGNMENT_BEGIN
		_order_verbs()
		_discard.theme_type_variation = "" if fixed.on() else UiTheme.GHOST
		_stamp = ""
	if folded == _folded:
		return false
	_folded = folded
	_col.visible = not folded
	_strip.visible = folded
	if folded:
		_strip.dock([_date] + _verbs.get_children())
	else:
		_date.reparent(_head, false)
		for verb in [_table, _open, _discard, _review, _withdraw]:
			verb.reparent(_verbs, false)
		_order_verbs()
		var first := _verbs.get_children().filter(func(v) -> bool: return v.visible and not v.disabled)
		if Engine.get_process_frames() - _unfold_frame <= 3 and not first.is_empty():
			(first[0] as Control).call_deferred("grab_focus")
	custom_minimum_size.x = _width()
	_stamp = ""
	if _state != null and _state.player() != null:
		refresh(_state, _loader, _draft, _price)
	return true


## The sheet's main verb is its last, at the right; the rail's is its first.
func _order_verbs() -> void:
	for verb in [_table, _open, _discard, _review, _withdraw]:
		verb.get_parent().move_child(verb, 0 if fixed.on() else -1)


func is_folded() -> bool:
	return _folded


## What the rail repaints itself from on a tab that is not Books (where the page repaints it on every move).
func setup(state, loader, draft, price) -> void:
	_state = state
	_loader = loader
	_draft = draft
	_price = price
	_stamp = ""


func mark_dirty() -> void:
	_stamp = ""


func _process(_delta: float) -> void:
	if _state == null or not is_visible_in_tree() or _state.player() == null:
		return
	_settle()
	var ns = _state.player()
	var stamp := FinanceQueue.stamp(_state, ns, _draft)
	if not is_equal_approx(custom_minimum_size.x, _width()):
		stamp = ""
	if stamp != _stamp:
		refresh(_state, _loader, _draft, _price)
	# A tab switched beside the rail is looked at at once.
	var manager = get_tree().get_first_node_in_group("window_manager")
	var shown: Array = manager.open_ids() if manager != null else []
	if shown != _open_seen:
		_open_seen = shown
		_lead_wait = 0
	_lead_wait -= 1
	if _lead_wait <= 0:
		_lead_wait = 15  # a quarter of a second: a placed unit lights Register's button, nothing faster needs it
		_quiet_if_the_page_leads()


## The fixed sheet is as tall as what it holds, up to the workspace, where its middle scrolls; its last line takes the
## verdict, the day and the verbs side by side where they fit. The rail fills the height and stacks them.
## Asked every frame: a property is written only when it changes, or the sheet would be laid out again on each.
func _settle() -> void:
	var verbs := -8.0
	var beside := false
	if fixed.on() and _short:
		for verb in _verbs.get_children():
			verbs += verb.get_combined_minimum_size().x + 8.0 if verb.visible else 0.0
		var wide := fixed.wide - _plate.get_theme_stylebox("panel").get_minimum_size().x - 2.0 * INSET
		beside = (_verdict.get_parent() as Control).get_combined_minimum_size().x + 16.0 + verbs <= wide
	if _foot_row.vertical == beside:
		_foot_row.vertical = not beside
	_hold(_verbs, Vector2(verbs if beside else 0.0, 0.0))
	var tall := 0.0
	var bar := ScrollContainer.SCROLL_MODE_AUTO
	if fixed.on():
		# What the workspace leaves the middle once the rest of the sheet is counted, the middle's own floor with it.
		var rest := get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y + _scroll.get_minimum_size().y
		var room := maxf((get_parent() as Control).size.y - rest, 0.0)
		var need := _listed.get_combined_minimum_size().y + 2.0 * RingScroll.ROOM
		tall = minf(need, room)
		# Settled here, once a frame. On auto the bar narrows the text, which can wrap shorter and hide it, which widens the
		# text again, in one frame and without end: the engine crashed on it (the income tax, pseudolocalized at 1080).
		# So where it fits beside its bar, the bar goes once; back over the same middle and room, it stays.
		var shown := _scroll.scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_RESERVE
		var goes := need <= room and not (shown and _tried.is_equal_approx(Vector2(need, room)))
		if shown and goes:
			_tried = Vector2(need, room)
		bar = ScrollContainer.SCROLL_MODE_SHOW_NEVER if goes else ScrollContainer.SCROLL_MODE_RESERVE
	_scroll.scroll.vertical_scroll_mode = bar
	_hold(_scroll, Vector2(0.0, tall))


static func _hold(part: Control, least: Vector2) -> void:
	if not part.custom_minimum_size.is_equal_approx(least):
		part.custom_minimum_size = least


## Written from the draft and the books; called on every draft move and every redraw, so it reads only.
func refresh(state, loader, draft, price) -> void:
	var ns = state.player()
	var tabled = FinanceBillLaw.tabled(ns)
	var drafted: bool = not draft.is_empty()
	var moves: int = draft.moves().size()
	_stamp = FinanceQueue.stamp(state, ns, draft)
	custom_minimum_size.x = _width()  # the text size may have moved
	_lead_wait = 0
	var due := Vector2i(Calendar.days_in_month(int(state.year), int(state.month)), int(state.month))  # day, month
	var waiting: Dictionary = FinanceQueue.waiting(state) if not drafted and tabled == null else {}
	_text.visible = true
	_verdict.visible = false
	_when.visible = false
	_short = false
	_verdict.tooltip_text = ""  # the undecided seats are the short verdict's hover alone
	_head.visible = not fixed.on()
	_discard.text = Strings.t("Discard") if fixed.on() else Strings.t("Discard all")
	_review.text = Strings.t("Review") if fixed.on() else Strings.t("Review the bill")
	_table.visible = drafted or moves > 0
	_discard.visible = drafted or moves > 0
	_review.visible = drafted
	_open.visible = not drafted and (tabled != null or not waiting.is_empty())
	_withdraw.visible = tabled != null
	_foot_row.visible = drafted or moves > 0 or _open.visible or _withdraw.visible
	_changes.visible = drafted
	_fall.visible = drafted and not fixed.on()  # the sheet's deficit and its list of changes say it
	_vote_box.visible = false
	_empty.visible = not drafted and moves == 0 and tabled == null and waiting.is_empty()
	_date.visible = drafted or tabled != null or not waiting.is_empty()
	_head.custom_minimum_size.y = _date.get_combined_minimum_size().y  # kept while the tag is hidden: the first change drops nothing under the hand
	if tabled != null:
		due = Vector2i(int(ns.tabled_bill.get("vote_day", 1)), int(ns.tabled_bill.get("vote_month", 1)))
	due = _head_for(state, waiting, due)
	_empty.text = Strings.t("No change yet.")
	if not drafted and _changes.dropped_at >= 0:
		# The changes went with the last one: the focus goes to a verb still here (Discard all while share moves remain,
		# pass 2 T8 on #443), never nowhere; a stale index would pull the next draft's focus onto an x.
		_changes.dropped_at = -1
		var next: Control = _discard if _discard.visible else (_open if _open.visible else null)
		if next != null:
			next.grab_focus()
	var before_vote := String(waiting.get("text", ""))
	if tabled != null:
		before_vote = Strings.t("A finance bill is before the Assembly: it divides on %s.") % DateText.day_long(due.x, due.y)
	if not drafted and moves > 0:
		_table.text = Strings.t("Apply the moves")
		_table.disabled = false
		var now := Strings.tn("%d share move takes effect now, with no vote.", "%d share moves take effect now, with no vote.", moves) % moves
		_text.text = now + ("\n" + before_vote if before_vote != "" else "")
		# The folded line does not clip: a second sentence there pushed the verbs off the bar.
		_strip.say(_title.text, now, before_vote, false, false)
		return
	if not drafted:
		_text.text = before_vote
		_text.visible = before_vote != ""
		_strip.say(_title.text, before_vote if before_vote != "" else _empty.text, "", false, false)
		return
	var read: Dictionary = FinanceRead.draft(state, loader, draft.bill())
	var refusal := String(read["refusal"])
	# G2: another bill holds the slot, so the verb queues the draft and the bar is dated by the month it lands in.
	var queue: Dictionary = FinanceQueue.verb(state, loader, refusal, draft.bill())
	var can_queue := bool(queue.get("enabled", false))
	due = _head_for(state, queue, due)
	# The same pricing as the document (FinancePrice.whole): the bill the vote decides. On an amendment the money is the
	# whole bill's, and the sentence says so.
	var whole: Dictionary = price.whole(loader, draft, refusal != "")
	_changes.refresh(state, loader, draft, price, fixed.on(), _table)
	# Sizes under the document's caption for which side each stands on (pass 2 T7 on #468), today to the bill
	# throughout, the way the caption's arrow reads.
	_pct.text = _no_break(Strings.t("%s: %s; %s → %s%% of GDP.") % [FinanceSteps.year_caption(whole), FinanceSteps.sizes_bn(whole),
		Num.f(absf(float(price.now().get("deficit_pct_gdp", 0.0))), 2), Num.f(absf(float(whole["deficit_after_pct"])), 2)])
	if not fixed.on():
		FinanceSteps.setup(_chart, state, loader, draft, price, whole, refusal != "")
	var text := ""
	if tabled != null:
		text = Strings.t("An amendment to the bill before the Assembly: the figures are the whole bill's.")
	var autumn: Array = []
	for kind in draft.births():
		autumn.append(Strings.t("creation of %s") % Strings.row_name("taxes", ns.tax_library[kind]))
	for kind in draft.abolitions():
		autumn.append(Strings.t("abolition of %s") % Strings.row_name("taxes", ns.tax_library[kind]))
	if not autumn.is_empty() and not fixed.on():  # the sheet's changes name them
		text += ("\n" if text != "" else "") + Strings.t("The autumn bill: %s.") % ", ".join(autumn)
	var verb := Strings.t("Add to the bill") if tabled != null else Strings.t("Table the bill")
	_table.text = verb if String(queue.get("text", "")) == "" else String(queue["text"])
	_table.disabled = refusal != "" and not can_queue
	if moves > 0:
		text += ("\n" if text != "" else "") + Strings.tn("%d share move applies now; the rest is voted on %s.", "%d share moves apply now; the rest is voted on %s.", moves) % [
			moves, DateText.day_long(due.x, due.y)]
	var said := "" if refusal == "" else FinanceQueue.said(queue, FinanceRefusal.reason(refusal))
	_text.text = text
	_text.visible = text != ""
	var vote: Dictionary = read["vote"]
	var verdict := said if refusal != "" else FinanceRefusal.carries_text(vote)
	var passed := refusal == "" and bool(vote.get("passed", false))
	if refusal == "" and fixed.on():
		_short = true
		verdict = FinanceRefusal.short_text(vote)
		_when.text = Strings.t("vote %s") % DateText.day_long(due.x, due.y)
		_when.visible = true
		_verdict.tooltip_text = Strings.tn("%d undecided", "%d undecided", int(vote["abstain_seats"])) % int(vote["abstain_seats"])
	elif refusal == "":
		_vote(vote)  # the seats are the bar's (its legend prints each count); the verdict says the result in words
	# A refusal sits where the result would and wears the folded bar's tone (Design R3 on #468): amber beside a verb
	# that still queues, red under a greyed one.
	_verdict.text = verdict
	_verdict.autowrap_mode = TextServer.AUTOWRAP_OFF if _short else TextServer.AUTOWRAP_WORD
	_verdict.size_flags_horizontal = Control.SIZE_FILL if _short else Control.SIZE_EXPAND_FILL
	_verdict.theme_type_variation = ControlStyle.STRONG if _short else (UiTheme.GOOD_SMALL if passed else (UiTheme.WARN_TEXT if can_queue else UiTheme.BAD_SMALL))
	_verdict.visible = verdict != ""
	_strip.say(_title.text, Strings.tn("%d change", "%d changes", draft.count()) % draft.count() + " · " + \
		Strings.t("%s: %s") % [FinanceSteps.year_caption(whole), FinanceSteps.sizes_bn(whole)],
		verdict, passed, not passed, can_queue)


## The title and the date tag: this month's bill, or the month a queued one (`lands`: {month, day}) divides in.
## Returns the vote's (day, month): the tag writes it short, a sentence in full.
func _head_for(state, lands: Dictionary, due: Vector2i) -> Vector2i:
	if lands.has("month"):
		due = Vector2i(int(lands["day"]), int(lands["month"]))
	_title.text = Strings.t("Finance bill · %s") % DateText.month_long(int(lands.get("month", state.month)))
	_date_words().text = Strings.t("vote %s") % DateText.day_mon(due.x, due.y)
	return due


func _width() -> float:
	return 0.0 if _folded else maxf(fixed.wide, WIDTH * UiTheme.text_scale())


## No figure parts from what follows it at a line's end: its unit, or the arrow to the next figure (Design R1 on #468).
static func _no_break(text: String) -> String:
	return RegEx.create_from_string("(?<=\\d) (?=\\D)").sub(text, "\u00a0", true)


## How the Assembly would divide on the draft now, as the sheet draws it; redrawn only when the seats move.
func _vote(vote: Dictionary) -> void:
	_vote_box.visible = true
	var key := "%d|%d|%d" % [int(vote["yes_seats"]), int(vote["no_seats"]), int(vote["abstain_seats"])]
	if key == _vote_key and _vote_box.get_child_count() > 0:
		return
	_vote_key = key
	for child in _vote_box.get_children():
		child.queue_free()
	FinanceRefusal.division_bar(_vote_box, Strings.t("If the assembly voted today").to_upper(), vote)


## The parent's ruling (2026-11-22): one filled button a screen, the screen's next step. A tab that shows a PRIMARY
## of its own (Register's "Put it in the finance bill") leads; the rail's verb is then plain, and filled again on a tab
## that feeds the bill nothing (Building) or on Books, whose next step is the rail's.
func _quiet_if_the_page_leads() -> void:
	_landing.show_for(FinancePages.landing(self))
	var leads := FinancePages.leads(self)
	var want := "" if leads else UiTheme.PRIMARY
	if _table.theme_type_variation != want:
		_table.theme_type_variation = want


## The control the page exists to let the player press: the draft's verb, else the bill's sheet.
func primary_action() -> Control:
	if _table.visible:
		return _table
	return _open if _open.visible else null
