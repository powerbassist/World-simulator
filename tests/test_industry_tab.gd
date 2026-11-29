extends SceneTree

## Headless test: godot --headless --script res://tests/test_industry_tab.gd
## Non-zero exit on any failure.
##
## V5.3 a + b step 2, docs/design/v5.3-ab.md 3.2, as G3 S3 left it: a firm's verbs, on its
## sector tab's firm sheet, each its name and its money line, and the full three-line strip
## only for the verb that has focus (a click or the keyboard, never hover); a running
## process on the overview's timeline and side sheet, its ask, counter, Stop and endings.
##
## Band A5 (spec section 9): a verb whose condition fails is greyed AND its failing
## line is on screen beside it -- never only in a tooltip, never first after a
## press. Staged with a live process on one firm, which refuses that firm's other
## ownership verbs with Processes.BUSY.
##
## Driven through the real controls (pressed, grab_focus), a frame apart, because a
## Control that is built but not shown is the silent failure AGENTS.md names.

const Companies = preload("res://src/sim/companies.gd")
const Processes = preload("res://src/sim/processes.gd")
const CompanyVerb = preload("res://src/ui/company_verb.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const Strings = preload("res://src/ui/strings.gd")
const Asks = preload("res://src/sim/process_asks.gd")
const Pending = preload("res://src/ui/pending.gd")

const ResultTone = preload("res://src/ui/result_tone.gd")
const DateText = preload("res://src/ui/date_text.gd")
const Negotiation = preload("res://src/sim/negotiation.gd")

var _failures: Array[String] = []
var _main
var _panel
var _frame := 0
var _acted := 0
var _major
var _sector := ""
## The counter picked and made at frame 16 (a #280 answer id, negotiate_N).
var _counter_made := ""
## The sector tab, and where the meta helpers look (the overview, or the tab for its verbs).
var _tab
var _root


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		2:
			_panel = _main._companies_panel
			_root = _panel
			_panel.acted.connect(func(_b, _l): _acted += 1)
			var ns = _main._state.player()
			_major = Companies.majors_of(_main._loader, ns.id)[0]
			_sector = String(_major.sector)
			_main._windows.open("companies")
		4:
			_check_closed()
			# G3 S3: a firm's verbs are its sector tab's firm sheet (the overview's card is gone).
			_tab = _main._sector_panels[_sector]
			_main._windows.open("sector_%s" % _sector)
			_tab._select(String(_major.id))
		6:
			_root = _tab
			_check_verbs()
			_focus_first_live_verb()
		8:
			_check_focused()
			_tab.mark_dirty()
		10:
			_check_open_state_survives()
			_root = _panel
			_main._windows.open("companies")
		11:
			_press(_button_with_meta("ledger", "ledger"))
		12:
			_check_folds()
			_start_process()
		14:
			_check_in_progress()
			_main._windows.open("sector_%s" % _sector)
			_tab.mark_dirty()
		15:
			_root = _tab
			_check_a5()
			_root = _panel
			_main._windows.open("companies")
			_post_ask()
		16:
			_check_ask()
			_press(_button_with_meta("answer_id", "accept"))
		18:
			_check_answered()
			_press(_button_with_meta("process_id", _live_pid()))
		20:
			_check_stopped()
			# A second stake for the counter's leg: an answered counter cannot be stopped
			# (#280), so it runs after the Stop's.
			_start_process()
		22:
			_post_ask()
		24:
			_make_a_counter()
		26:
			_check_countered()
			_finish()
	return false


## Day one: no firm card, no Act and no verb on screen; no In progress strip while
## nothing runs (the overview's shape is test_sectors_overview.gd's).
func _check_closed() -> void:
	if not _visible_with_meta("sector").is_empty():
		_fail("closed: a sector card is on the overview without a route to it")
	if not _visible_with_meta("company_id").is_empty():
		_fail("closed: an Act button is on screen before any card was opened")
	if not _visible_with_meta("action_id").is_empty():
		_fail("closed: a verb is on screen before any firm was opened")
	if not _visible_with_meta("timeline_pick").is_empty():
		_fail("closed: the timeline draws a row with nothing running")


## An opened card: one Act per major of its sector, and no verb yet.
## The public account opens on a press: its first row.
func _check_folds() -> void:
	var text := _text_under(_panel)
	if not text.contains(_panel.tr("Subsidy bill")):
		_fail("public account pressed: its rows are not on screen")
	# A fold wears a chevron that turns (the #441 RECORD; g3-spec "Borderless toggle"): open is not closed.
	var fold = _button_with_meta("ledger", "ledger")
	if fold == null or fold.icon == null:
		_fail("the public account fold has no chevron")
	else:
		var open_icon: Texture2D = fold.icon
		fold.button_pressed = false
		fold.toggled.emit(false)
		# A new texture every time: compare the pixels, or a fold that never turns still passes.
		if fold.icon.get_image().get_data() == open_icon.get_image().get_data():
			_fail("the fold's chevron did not turn when it closed")
		fold.button_pressed = true
		fold.toggled.emit(true)
		if fold.icon.get_image().get_data() != open_icon.get_image().get_data():
			_fail("the fold's open chevron is not the one it showed open")


## Act opened: one selector per verb on offer, each with its money line; no strip
## until a verb has focus.
func _check_verbs() -> void:
	var ns = _main._state.player()
	var offered: Array = Companies.available(_main._state, ns, _main._loader.company_actions, String(_major.id), _main._loader)
	var selectors := _visible_with_meta("action_id")
	if selectors.size() != offered.size():
		_fail("firm open: %d verbs on screen, %d on offer" % [selectors.size(), offered.size()])
	for button in selectors:
		var money: Label = button.get_meta("money_label")
		if money == null or not money.is_visible_in_tree() or money.text == "":
			_fail("firm open: the verb '%s' has no money line" % button.text)
	if not _visible_strips().is_empty():
		_fail("firm open: a strip shows before any verb has focus")


func _focus_first_live_verb() -> void:
	for button in _visible_with_meta("action_id"):
		if not button.disabled:
			(button as Button).grab_focus()
			return
	_fail("firm open: no verb can be focused")


## One verb focused: exactly one strip, at most three lines, and its money line is
## the sim's own figure for that verb (a process: Processes.estimate's range).
func _check_focused() -> void:
	var strips := _visible_strips()
	if strips.size() != 1:
		_fail("focused: %d strips on screen, expected 1" % strips.size())
		return
	var strip = strips[0]
	var lines := 0
	for child in strip.get_children():
		if (child as Control).is_visible_in_tree():
			lines += 1
	if lines > 3:
		_fail("focused: the strip shows %d lines, the most is 3" % lines)
	var action_id := String(_tab._focus_verb)
	var action = _action(action_id)
	var ns = _main._state.player()
	if Processes.is_process(action):
		var est: Dictionary = Processes.estimate(_main._state, ns, _main._loader, action, String(_major.id))
		var want := EffectsStrip.range_text(-maxf(float(est["price_lo"]), float(est["price_hi"])),
			-minf(float(est["price_lo"]), float(est["price_hi"])))
		if strip.money_label.text != want:
			_fail("focused %s: the strip's money reads '%s', the estimate prints '%s'" % [action_id, strip.money_label.text, want])
	var go = _go_button()
	if go == null or not go.is_visible_in_tree():
		_fail("focused %s: no Go under the strip" % action_id)


## A month's sweep rebuilds the body; the card, the firm and the focus stay.
func _check_open_state_survives() -> void:
	if _visible_with_meta("action_id").is_empty():
		_fail("after a refresh the opened firm closed")
	if _visible_strips().size() != 1:
		_fail("after a refresh the focused verb's strip is gone")


func _start_process() -> void:
	var ns = _main._state.player()
	var stake = _action("minority_stake")
	var result: Dictionary = Processes.start(_main._state, ns, _main._loader, stake, String(_major.id))
	if not bool(result.get("applied", false)):
		_fail("could not stage a minority stake on %s: %s" % [_major.company_name, result])
	_panel.mark_dirty()


## The running stake: a row naming the firm, a Stop, and Stop's money line is what
## stopping costs now.
func _check_in_progress() -> void:
	var ns = _main._state.player()
	var rows := Processes.rows(ns)
	if rows.size() != 1:
		_fail("in progress: %d rows in the register, expected 1" % rows.size())
		return
	if _visible_with_meta("timeline_pick").size() != 1:
		_fail("in progress: the timeline does not draw the one running process")
		return
	# The decision sheet itself names the firm, not the routed card beside it.
	var sheet = null
	for node in _panel._side.find_children("*", "", true, false):
		if node.has_meta("decision") and String(node.get_meta("decision")) == "process|%s" % String(rows[0]["id"]):
			sheet = node
	if sheet == null or not _text_under(sheet).contains(String(_major.company_name)):
		_fail("in progress: the side sheet does not show the stake on %s" % _major.company_name)
	var stop = _button_with_meta("process_id", String(rows[0]["id"]))
	if stop == null:
		_fail("in progress: no Stop on the running stake")
		return
	var price: Dictionary = Processes.stop_price(_main._state, ns, _main._loader, String(rows[0]["id"]))
	var money: Label = stop.get_meta("money_label")
	if money == null or money.text != EffectsStrip.cost_text(-float(price["debt_eur_bn"])):
		_fail("in progress: Stop's money reads '%s', stopping costs %s" % [
			money.text if money != null else "<none>", EffectsStrip.cost_text(-float(price["debt_eur_bn"]))])


## A5: every verb the live process refuses is greyed and its line is on screen.
func _check_a5() -> void:
	var ns = _main._state.player()
	var refused := 0
	for button in _visible_with_meta("action_id"):
		var action = _action(String(button.get_meta("action_id")))
		var why := CompanyVerb.refusal(_main._state, _main._loader, ns, _major, action)
		if why == "":
			continue
		refused += 1
		if not button.disabled:
			_fail("A5: '%s' is refused (%s) but not greyed" % [button.text, why])
		var line: Label = button.get_meta("refusal_label")
		if line == null or not line.is_visible_in_tree() or not line.text.contains(Strings.t(why)):
			_fail("A5: '%s' is greyed with no visible line saying why (%s)" % [button.text, why])
	if refused == 0:
		_fail("A5: the live stake refused no verb on its firm; the fixture proves nothing")


## #248: the stake's negotiation asks its final price, as the stage's last month does.
func _post_ask() -> void:
	var ns = _main._state.player()
	for row in ns.processes:
		if String(row["status"]) == Processes.OPEN:
			Asks.post(ns, row, _action(String(row["action_id"])), _main._state.year * 12 + _main._state.month, _major)
	_panel.mark_dirty()


## The ask on its row: the question, each answer with the money it books, no Stop
## beside it, the tab marked as waiting and the card saying so.
func _check_ask() -> void:
	var ns = _main._state.player()
	var asks := Processes.asks(ns)
	if asks.size() != 1:
		_fail("ask: %d asks in the register, expected 1" % asks.size())
		return
	# Before any press, the strip is the first counter's (QA's optional on #281).
	for option in asks[0]["ask"]["answers"]:
		if option.has("counter"):
			_read_counter_strip(option)
			break
	for option in asks[0]["ask"]["answers"]:
		# #280's counters: one row of chips, the picked chip's figures in the strip.
		if option.has("counter"):
			_check_counter(option)
			continue
		var button = _button_with_meta("answer_id", String(option["id"]))
		if button == null:
			_fail("ask: no '%s' answer on screen" % option["id"])
			continue
		var money: Label = button.get_meta("money_label")
		if money.text != EffectsStrip.cost_text(-float(option["debt_eur_bn"])):
			_fail("ask: '%s' reads '%s', it books %s" % [option["id"], money.text, EffectsStrip.cost_text(-float(option["debt_eur_bn"]))])
	if not asks[0]["ask"]["answers"].any(func(o): return (o as Dictionary).has("counter")):
		_fail("premise: the stake's price ask carries no counter (#280)")
	for b in _visible_with_meta("process_id"):
		if not b.has_meta("answer_id"):
			_fail("ask: a Stop stands beside the question (walking away is an answer)")
	if not Pending.window_ids(_main._state, _main._loader).has("companies"):
		_fail("ask: the Industry tab is not marked as waiting")
	# G3 S3: the sector's door carries the amber "N wait" chip.
	if not _panel.find_children("*", "", true, false).any(func(n): return String(n.get_meta("decision_chip", "")) == _sector and (n as Control).is_visible_in_tree()):
		_fail("ask: the %s door does not say a decision waits" % _sector)


## A counter's chip, pressed: the strip under the row reads its price, its shown
## odds range (never the drawn odds) and its walk-away risk; one button makes it.
func _check_counter(option: Dictionary) -> void:
	var counter := roundi(100.0 * float(option["counter"]))
	var chip = _button_with_meta("counter_id", String(option["id"]))
	if chip == null or (chip as Button).text != Strings.t("%d %%") % counter:
		_fail("counter: no '%d %%' chip (%s)" % [counter, chip.text if chip != null else "<none>"])
		return
	(chip as Button).pressed.emit()
	_read_counter_strip(option)
	_check_counter_row(option)
	if _button_with_meta("answer_id", "counter") == null:
		_fail("counter: no button makes the picked counter")


## T13 on #441: the counter is an answer like the others. Its button is the first cell of an answer
## row, its figures the row's slots (the chips, the cost in the costs' column, the glyph lines, the
## chance track), and its cost sits under the other answers' costs.
func _check_counter_row(option: Dictionary) -> void:
	var counter := roundi(100.0 * float(option["counter"]))
	var go = _button_with_meta("answer_id", "counter")
	if go == null:
		return
	var row: Node = go.get_parent().get_parent()
	if not row.has_meta("answer_row") or row.get_child(0) != go.get_parent():
		_fail("counter %d %%: its button is not the first cell of an answer row" % counter)
		return
	for need in ["counter_id", "counter_strip", "counter_chance"]:
		if not row.find_children("*", "", true, false).any(func(n): return n.has_meta(need)):
			_fail("counter %d %%: its row has no %s" % [counter, need])
	var bloc: Dictionary = option["bloc_offset"]
	var ups := bloc.values().any(func(v): return float(v) > 0.0)
	var downs := bloc.values().any(func(v): return float(v) < 0.0)
	var who := row.find_children("*", "", true, false).filter(func(n): return n.has_meta("who") and (n as Control).is_visible_in_tree())
	if who.size() != int(ups) + int(downs):
		_fail("counter %d %%: %d who lines in its row, wanted %d (glyph and word each)" % [counter, who.size(), int(ups) + int(downs)])
	var strip: Control = row.find_children("*", "", true, false).filter(func(n): return n.has_meta("counter_strip"))[0]
	if _text_under(strip).contains(_panel.tr("Pleases")):
		_fail("counter %d %%: the strip still prints pleases and angers as one plain line" % counter)
	var plain = _button_with_meta("answer_id", String(_first_plain_id()))
	if plain != null:
		var cost: Label = plain.get_meta("money_label")
		if absf(strip.money_label.get_global_rect().position.x - cost.get_global_rect().position.x) > 0.5:
			_fail("counter %d %%: its cost is at x %.0f, the answers' costs at %.0f" % [counter, strip.money_label.get_global_rect().position.x, cost.get_global_rect().position.x])


func _first_plain_id() -> String:
	for option in Processes.asks(_main._state.player())[0]["ask"]["answers"]:
		if not option.has("counter"):
			return String(option["id"])
	return ""


func _read_counter_strip(option: Dictionary) -> void:
	var counter := roundi(100.0 * float(option["counter"]))
	var strip = null
	for node in _panel._side.find_children("*", "", true, false):
		if node.has_meta("counter_strip"):
			strip = node
	if strip == null:
		_fail("counter: no strip under the chips")
		return
	var text := _text_under(strip.get_parent())  # what follows is its own line in the row's slots (T13)
	# The odds are the chance track's (Design's T8 on #441), not the strip's words.
	var chart = null
	for node in _panel.find_children("*", "", true, false):
		if node.has_meta("counter_chance") and (node as Control).is_visible_in_tree():
			chart = node.get_meta("chart")
	if chart == null or roundi(chart._lo) != roundi(100.0 * float(option["odds_lo"])) or roundi(chart._hi) != roundi(100.0 * float(option["odds_hi"])):
		_fail("counter %d %%: the chance track does not show its odds range" % counter)
	var range_text := ""
	var walk := "%d %% of refusals" % roundi(100.0 * float(option["walk"]))
	if strip.money_label.text != EffectsStrip.cost_text(-float(option["debt_eur_bn"])) or not text.contains(walk):
		_fail("counter %d %%: the strip reads '%s', expected its price, %s and %s" % [counter, text, range_text, walk])


## QA's TAKE 1 (a) on #281: the counter the strip priced is the one booked. A chip
## other than the first is picked, then "Make the counter" pressed.
func _make_a_counter() -> void:
	var chips := _visible_with_meta("counter_id")
	if chips.size() < 2:
		_fail("premise: %d counter chips, a non-first pick needs two" % chips.size())
		return
	_counter_made = String(chips[-1].get_meta("counter_id"))
	_press(chips[-1])
	_press(_button_with_meta("answer_id", "counter"))


func _check_answered() -> void:
	var ns = _main._state.player()
	if not Processes.asks(ns).is_empty():
		_fail("answered: the ask still waits")
	if not _text_under(_panel._side).contains(_panel.tr("Answered: %s.") % _panel.tr("Accept")):
		_fail("answered: the row does not say what was answered")
	if _acted < 1:
		_fail("answered: the panel emitted no acted")


## The counter's leg (QA's TAKE 1 on #281): the counter the strip priced is the one
## booked and said; each drawn outcome is said on the row (staged as the draw writes
## it: "back", and "accepted", which a nationalisation's transition keeps open).
func _check_countered() -> void:
	var ns = _main._state.player()
	if not Processes.asks(ns).is_empty():
		_fail("counter: the ask still waits after 'Make the counter'")
	var booked := ""
	for row in ns.processes:
		if String(row["status"]) == Processes.OPEN:
			booked = String(row.get("answer", ""))
	if booked != _counter_made:
		_fail("counter: '%s' was picked and made, the row booked '%s'" % [_counter_made, booked])
	var said: String = _panel.tr("Answered: %s.") % (_panel.tr("Counter %d %%") % int(_counter_made.trim_prefix("negotiate_")))
	if not _text_under(_panel._side).contains(said):
		_fail("counter: the row does not say '%s'" % said)
	var lines := {"back": _panel.tr("Your counter was refused: the old price is asked again."),
		"accepted": _panel.tr("Your counter was accepted.")}
	for outcome in lines:
		for row in ns.processes:
			if String(row["status"]) == Processes.OPEN:
				row["negotiation"] = {"answer": _counter_made, "outcome": outcome, "month": 0}
		_panel._refresh()
		var found := false
		for node in _panel._side.find_children("*", "Label", true, false):
			if String(node.get_meta("negotiation", "")) == outcome and node.text == lines[outcome]:
				found = true
		if not found:
			_fail("negotiation: a counter's '%s' outcome is not said on its row" % outcome)
	for row in ns.processes:
		row.erase("negotiation")
	_check_closed_lines()


## The parent's ruling on #281: a process closed by the month end just crossed gets ONE
## toned line that month (ProcessAsks.closed_last_month). A walk is BAD and names the
## last month of its hold (hold_ends is the first free one); done is GOOD; the next
## month it is gone. An open row's outcome stays on its row, not a second line.
func _check_closed_lines() -> void:
	var ns = _main._state.player()
	var row: Dictionary = {}
	for r in ns.processes:
		if String(r["status"]) == Processes.OPEN:
			row = r
	var now: int = _main._state.year * 12 + _main._state.month
	# The stake stopped this month has its own line: moved a month back, it is out.
	for r in ns.processes:
		if r != row:
			r["closed"] = now - 1
	var accepted :={"answer": _counter_made, "outcome": "accepted", "month": now}
	for case in [["walked", {}, "walked", ResultTone.BAD], ["done", {}, "landed", ResultTone.GOOD],
			["done", accepted, "accepted", ResultTone.GOOD], ["stopped", {}, "stopped", ""]]:
		row["status"] = case[0]
		row["closed"] = now
		row["negotiation"] = case[1]
		_panel._refresh()
		var lines := _closed_lines()
		if lines.size() != 1 or String(lines[0].get_meta("closed_outcome")) != case[2]:
			_fail("closed line: %s should say '%s' once, found %d" % [case[0], case[2], lines.size()])
			continue
		# ResultTone.tint() writes a colour override and nothing else (QA's W4 on #281).
		var colour: Variant = lines[0].get_theme_color("font_color") if lines[0].has_theme_color_override("font_color") else null
		if colour != ResultTone.TINT.get(case[3]):
			_fail("closed line: '%s' wears %s, its tone is '%s'" % [case[2], colour, case[3]])
		if case[2] == "walked":
			_check_walk_words(row, now, lines[0])
	row["closed"] = now - 1
	_panel._refresh()
	if not _closed_lines().is_empty():
		_fail("closed line: still said the month after")
	row["status"] = Processes.OPEN
	row["closed"] = -1
	row["negotiation"] = {"answer": _counter_made, "outcome": "back", "month": now}
	_panel._refresh()
	if not _closed_lines().is_empty():
		_fail("closed line: an open row's outcome is said twice")
	row.erase("negotiation")


## A walk's whole line, by side (QA's W2 on #281): a purchase's seller, a sale's buyers.
func _check_walk_words(row: Dictionary, now: int, line: Label) -> void:
	var last: int = now + Negotiation.K.NEGOTIATE_WALK_COOLDOWN_MONTHS - 1
	var until := DateText.month_long_year((last - 1) % 12 + 1, floori((last - 1) / 12.0))
	var firm: String = _main._loader.firm_name(_main._state.player().id, String(row["company_id"]))
	var stake := "%s, %s" % [Strings.row_name("company-actions", _action("minority_stake")), firm]
	var seller := Strings.t("%s: the seller walked away, no talks until %s.") % [stake, until]
	if line.text != seller:
		_fail("closed line: a seller's walk reads '%s', not '%s'" % [line.text, seller])
	var held := String(row["action_id"])
	row["action_id"] = "privatisation"
	if Negotiation.side_of("privatisation") != "buyers":
		_fail("premise: a privatisation's walk is not the buyers' side")
	_panel._refresh()
	var sale := "%s, %s" % [Strings.row_name("company-actions", _action("privatisation")), firm]
	var buyers := Strings.t("%s: the buyers walked away, no bids until %s.") % [sale, until]
	var lines := _closed_lines()
	if lines.size() != 1 or (lines[0] as Label).text != buyers:
		_fail("closed line: a sale's walk reads '%s', not '%s'" % [(lines[0] as Label).text if not lines.is_empty() else "<none>", buyers])
	row["action_id"] = held


func _closed_lines() -> Array:
	var out := []
	for node in _panel.find_children("*", "Label", true, false):
		# _refresh() queues the old box: its labels are not themselves queued.
		var gone := false
		var up: Node = node
		while up != null and not gone:
			gone = up.is_queued_for_deletion()
			up = up.get_parent()
		if node.has_meta("closed_outcome") and not gone:
			out.append(node)
	return out


func _check_stopped() -> void:
	if not Processes.rows(_main._state.player()).is_empty():
		_fail("Stop pressed: the process still runs")
	if _acted < 2:
		_fail("Stop pressed: the panel emitted no acted")


# -- helpers --

func _action(id: String):
	for a in _main._loader.company_actions:
		if String(a.id) == id:
			return a
	return null


func _live_pid() -> String:
	var rows := Processes.rows(_main._state.player())
	return String(rows[0]["id"]) if not rows.is_empty() else ""


func _press(button) -> void:
	if button == null:
		_fail("frame %d: the control to press is not on screen" % _frame)
		return
	(button as Button).pressed.emit()


func _button_with_meta(key: String, value: String):
	for b in _visible_with_meta(key):
		if String(b.get_meta(key)) == value:
			return b
	return null


func _visible_with_meta(key: String) -> Array:
	var out := []
	for b in _root.find_children("*", "Button", true, false):
		if b.has_meta(key) and (b as Control).is_visible_in_tree():
			out.append(b)
	return out


func _visible_strips() -> Array:
	var out := []
	for node in _root.find_children("*", "", true, false):
		if node.get_script() == EffectsStrip and (node as Control).is_visible_in_tree():
			out.append(node)
	return out


func _go_button():
	for b in _root.find_children("*", "Button", true, false):
		if b.has_meta("go") and (b as Control).is_visible_in_tree():
			return b
	return null


func _text_under(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		out += (label as Label).text + " "
	return out


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_industry_tab: all checks passed")
		quit(0)
	else:
		for f in _failures:
			printerr(f)
		quit(1)
