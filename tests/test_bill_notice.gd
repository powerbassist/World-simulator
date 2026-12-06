extends SceneTree

## Headless test: godot --headless --script res://tests/test_bill_notice.gd
## Non-zero exit on any failure.
##
## V5.3 closing gate, pain 10: the finance bill passed and the player only found out by
## opening Parliament -- its verdict was a plain note, folded into the inbox's "News: N"
## line. The month it divides, passed or defeated, the verdict stands inside the inbox's
## view, above a full inbox, with the deficit before and after; a month with no division
## gives none; the next close sends it back among the notes.
##
## A defeated bill also takes the projects tabled into it (their own cards left the inbox when
## they were tabled), so its verdict names them: four at most, else three and a count of two or
## more. A programme over three or more regions says how many. Withdrawing the bill names them too.

const FinanceBill = preload("res://src/sim/finance_bill.gd")
const BillQueue = preload("res://src/sim/bill_queue.gd")
const Bills = preload("res://src/sim/bills.gd")
const Legislature = preload("res://src/sim/legislature.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const Budget = preload("res://src/sim/budget.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const Strings = preload("res://src/ui/strings.gd")
const ProposalNote = preload("res://src/ui/proposal_note.gd")
const Investment = preload("res://src/sim/investment.gd")
const RegionFunds = preload("res://src/sim/region_funds.gd")

var _failures: Array[String] = []
var _main
var _frame := 0
## The books either side of the last Division step.
var _seen := ["", ""]
var _seats := {}
## The names of the two projects tabled into the bill that falls.
var _projects: Array = []
## The bill those projects ride, as it was tabled (a queued entry carries the same shape).
var _projects_bill := {}
var _cards_before := 0


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


## One step every few frames, so the inbox has laid out before its rects are read.
func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		3:
			# A full inbox: what a played month carries above its notes.
			for i in range(24):
				_main._hud.inbox.push("Decision %d" % i, "A question that waits.", [], null, true)
			_month()
		6:
			if not _notices().is_empty():
				_failures.append("a month with no division put up a finance card")
			if _main._hud.inbox._head.visible:
				_failures.append("the empty top slot takes a gap above the decisions")
			_table()
			_month()
		9:
			_check("a passed bill", true, ["Carried", "%s → %s" % [_seen[0], _seen[1]]])
			_check_listed()
			_check_words()
			_month()
		12:
			if not _notices().is_empty():
				_failures.append("the verdict still stands a month after its division")
			_check_fall_words()
			_defeat_next()
			_table()
			_table_projects()
			_month()
			_main._state.player().seats_by_party = _seats
		15:
			_check("a defeated bill", false, ["Defeated", "stays at %s" % _seen[1], "Fell with the bill: %s; %s." % _projects])
			# The queued path: its tabling card exists, and the verdict is set on it in place.
			BillQueue.add(_main._state, {"finance": {"tax_rates_pct": {"vat": 0.5}}})
			_month()
			_month()
		18:
			_check("a queued bill", true, ["Carried", "%s → %s" % [_seen[0], _seen[1]]])
			_withdraw()
		21:
			_check_withdrawn()
			_unqueue()
		24:
			_check_unqueued()
			_unqueue_a_law()
		27:
			_check_a_law_left_no_card()
			for failure in _failures:
				printerr("FAIL: " + failure)
			if _failures.is_empty():
				print("test_bill_notice: all checks passed")
			quit(1 if not _failures.is_empty() else 0)
			return true
	return false


## The standing verdict is still news: the Folder lists it, the line counts it, Clear all offers it.
func _check_listed() -> void:
	var inbox = _main._hud.inbox
	var listed: Array = inbox.notes().filter(func(n): return String(n["title"]) == Strings.t("Finance bill"))
	if listed.size() != 1:
		_failures.append("the Folder lists the standing verdict %d times" % listed.size())
		return
	var before: int = inbox.news_count()
	inbox.news_seen()
	if before == 0 or inbox.news_count() != 0:
		_failures.append("the news count does not follow the standing verdict (%d, then %d)" % [before, inbox.news_count()])
	var card: String = inbox.push("Only note", "x")
	inbox.dismiss(card)
	inbox._show_clear()
	if not inbox._clear_notes.visible:
		_failures.append("Clear all hides while the verdict stands")


## A balanced book is neither a deficit nor a surplus of nothing.
func _check_words() -> void:
	for before in [2.0, -2.0, 0.0]:
		var said := ProposalNote.deficit_words(before, 0.0)
		if said != "The budget is balanced.":
			_failures.append("from %s to nothing reads '%s'" % [before, said])


func _defeat_next() -> void:
	var ns = _main._state.player()
	_seats = ns.seats_by_party.duplicate()
	# Only the government's own seats go, so the next bill falls.
	for party in ns.seats_by_party:
		if ns.coalition_party_ids.has(party):
			ns.seats_by_party[party] = 0


func _check(what: String, passed: bool, wanted: Array) -> void:
	var result: Dictionary = _main._state.player().last_law_result
	if not bool(result.get("finance", false)) or bool(result.get("passed", false)) != passed:
		_failures.append("%s: premise, the division read %s" % [what, result])
		return
	if passed and _seen[0] == _seen[1]:
		_failures.append("%s: premise, the bill left the deficit at %s" % [what, _seen[0]])
	var cards := _notices()
	if cards.size() != 1:
		_failures.append("%s: %d finance cards stand in view, expected 1" % [what, cards.size()])
		return
	var text := ""
	for label in (cards[0] as Control).find_children("*", "RichTextLabel", true, false):
		text += (label as RichTextLabel).get_parsed_text()
	for part in wanted:
		if not text.contains(part):
			_failures.append("%s: the card reads '%s', without '%s'" % [what, text, part])


func _table() -> void:
	var tabling: Dictionary = FinanceBill.table(_main._state, _main._loader, {"spending_pct_gdp": {"infrastructure": 0.4}}, false)
	if not bool(tabling.get("tabled", false)):
		_failures.append("premise: the bill was not tabled (%s)" % [tabling])


## Two projects tabled into the bill: a sector programme and a regional fund, the first of each the game allows.
func _table_projects() -> void:
	var state = _main._state
	var ns = state.player()
	var action = Investment.available(state, ns, _main._loader.investment_actions)[0]
	var limits: Dictionary = RegionFunds.limits(_main._loader)
	var share := float(limits["share_pct"][0])
	var years := int(limits["years"][0])
	var region = null
	for r in _main._loader.regions[ns.id]:
		if region == null and RegionFunds.refusal(state, ns, _main._loader, String(r.id), share, years) == "":
			region = r
	_projects_bill = {
		"programmes": {String(action.effects["investment"]["sector"]): String(action.id)},
		"funds": {"start": [{"region_id": String(region.id), "share_pct": share, "years": years}]}}
	var tabling: Dictionary = FinanceBill.table(state, _main._loader, _projects_bill, false)
	if not bool(tabling.get("tabled", false)):
		_failures.append("premise: the projects were not tabled (%s)" % [tabling])
	_projects = [Strings.row_name("investment-actions", action), "Regional fund, %s" % region.region_name]


## Withdrawn by the footer's own button, the bill names the projects that go with it.
func _withdraw() -> void:
	_table_projects()
	_main._windows.open("finances")
	var page = _main._windows.frame("finances")._content
	page._stamp = ""
	page._dirty = true
	page._process(0.0)
	page._foot.find_child("Withdraw", true, false).pressed.emit()


## Its card stands whole in view, the last verdict back among the notes: folded into "News" it is silent.
func _check_withdrawn() -> void:
	var wanted := "Withdrawn with the bill: %s; %s." % _projects
	var cards := _notices()
	var text := ""
	for card in cards:
		for label in (card as Control).find_children("*", "RichTextLabel", true, false):
			text += (label as RichTextLabel).get_parsed_text()
	if cards.size() != 1 or not text.contains(wanted):
		_failures.append("the withdrawal: %d finance cards in view reading '%s', without '%s'" % [cards.size(), text, wanted])


## The same bill queued, then taken out of the queue from the order paper: nothing is voted on it and the projects
## that rode it go with it, so the card says so.
func _unqueue() -> void:
	var ns = _main._state.player()
	if not ns.tabled_bill.is_empty():
		_failures.append("premise: the slot still holds %s" % [ns.tabled_bill])
	if not bool(BillQueue.add(_main._state, {"finance": _projects_bill.duplicate(true)}).get("queued", false)):
		_failures.append("premise: the bill was not queued")
	_main._windows.open("legislature")
	var panel = _main._law_panel
	panel.mark_dirty()
	panel._process(0.0)
	panel._paper._menu(0)
	var press: Button = null
	for button in panel._paper.find_children("*", "Button", true, false):
		if (button as Button).text == Strings.t("Take out of the queue"):
			press = button
	if press == null:
		_failures.append("premise: the paper offers no Take out of the queue")
		return
	press.pressed.emit()


func _check_unqueued() -> void:
	var cards := _notices()
	var text := ""
	for card in cards:
		for label in (card as Control).find_children("*", "RichTextLabel", true, false):
			text += (label as RichTextLabel).get_parsed_text()
		for label in (card as Control).find_children("*", "Label", true, false):
			text += " " + (label as Label).text
	var wanted := "Withdrawn with the bill: %s; %s." % _projects
	if _main._state.player().bill_queue.size() != 0:
		_failures.append("the queued bill is still queued")
	if cards.size() != 1 or not text.contains(wanted) or not text.to_lower().contains("taken out of the queue"):
		_failures.append("taking the bill out of the queue: %d finance cards reading '%s', without '%s'" % [cards.size(), text, wanted])


## A queued law carries no projects: taking it out adds no finance card.
func _unqueue_a_law() -> void:
	var state = _main._state
	var ns = state.player()
	_cards_before = _notices().size() + _main._hud.inbox.news_count() * 100
	var laws: Array = Legislature.available(ns, Bills.open(state, ns, _main._loader))
	if laws.is_empty() or not bool(BillQueue.add(state, {"law_id": String(laws[0].id)}).get("queued", false)):
		_failures.append("premise: no law could be queued")
		return
	var panel = _main._law_panel
	panel.mark_dirty()
	panel._process(0.0)
	panel._paper._menu(0)
	for button in panel._paper.find_children("*", "Button", true, false):
		if (button as Button).text == Strings.t("Take out of the queue"):
			button.pressed.emit()
			return
	_failures.append("premise: the paper offers no Take out of the queue for a law")


func _check_a_law_left_no_card() -> void:
	if not _main._state.player().bill_queue.is_empty():
		_failures.append("the queued law is still queued")
	var now: int = _notices().size() + _main._hud.inbox.news_count() * 100  # a standing card or a new note either way
	if now != _cards_before:
		_failures.append("taking a law out of the queue put up a card (%d, then %d)" % [_cards_before, now])


## Every kind of row is named for what did not happen, and a bill of rates alone says nothing.
func _check_fall_words() -> void:
	var ns = _main._state.player()
	var regions: Array = _main._loader.regions[ns.id]
	var a := String(regions[0].region_name)
	var b := String(regions[1].region_name)
	var rows := [{"region": String(regions[0].id), "units": 1}, {"region": String(regions[1].id), "units": 2}]
	var unit := Strings.row_name("units", preload("res://src/sim/units.gd").row(_main._loader, "hospital"))
	ns.region_funds.append({"id": "held_fund", "region_id": String(regions[0].id), "status": RegionFunds.OPEN})
	var third := {"region": String(regions[2].id), "units": 1}
	var cases := [
		[{"tax_rates_pct": {"vat": 0.5}}, ""],
		[{"units": [{"type": "hospital", "op": "build", "rows": rows}]}, "Fell with the bill: %s, %s, %s." % [unit, a, b]],
		[{"units": [{"type": "hospital", "op": "build", "rows": rows + [third]}]}, "Fell with the bill: %s, 3 regions." % unit],
		[{"units": [{"type": "hospital", "op": "demolish", "rows": rows + [third]}]},
			"Fell with the bill: Closure: %s, 3 regions." % unit],
		[{"units": [{"type": "hospital", "op": "demolish", "rows": rows.slice(0, 1)}]},
			"Fell with the bill: Closure: %s, %s." % [unit, a]],
		[{"funds": {"stop": ["held_fund"]}}, "Fell with the bill: End of the regional fund, %s." % a],
	]
	var one := {"units": [{"type": "hospital", "op": "build", "rows": rows.slice(0, 1)}], "funds": {"start": [], "stop": []}}
	for i in range(3):
		one["funds"]["start"].append({"region_id": String(regions[i].id)})
	var funded := "Regional fund, %s; Regional fund, %s" % [a, b]
	var c := String(regions[2].region_name)
	cases.append([one.duplicate(true),
		"Fell with the bill: %s, %s; %s; Regional fund, %s." % [unit, a, funded, c]])
	one["funds"]["start"].append({"region_id": String(regions[3].id)})
	cases.append([one, "Fell with the bill: %s, %s; %s; and 2 more." % [unit, a, funded]])
	for case in cases:
		var said := ProposalNote.fell(_main._state, _main._loader, case[0])
		if said != String(case[1]):
			_failures.append("the fallen projects of %s read '%s', not '%s'" % [case[0], said, case[1]])
	ns.region_funds.pop_back()


## The month as the game ticks it, main's own hooks before and after each step.
func _month() -> void:
	var state = _main._state
	var hook: Callable = _main._on_month_step.bind(state.year, state.month)
	WorldMonth.tick_month(state, _main._loader, func(step: String, after: bool, report: Dictionary) -> void:
		# Read before main's own hook on the way in and out: the books the division met and left.
		if step == "Division":
			_seen[1 if after else 0] = _deficit_text()
		hook.call(step, after, report))


## The deficit as the books write it.
func _deficit_text() -> String:
	var now := Budget.preview(_main._state, {})
	return EffectsStrip.whole_text(float(now["deficit_pct_gdp"]) / 100.0 * float(now["gdp_eur_bn"]))


## The finance bill cards wholly inside what the inbox shows without scrolling.
func _notices() -> Array:
	var out: Array = []
	var title := Strings.t("Finance bill").to_upper()
	for label in _main._hud.inbox.find_children("*", "Label", true, false):
		if not (label as Label).text.begins_with(title):
			continue
		var node: Node = label
		while node != null and not node is PanelContainer:
			node = node.get_parent()
		var view: Node = node
		while view != null and not view is ScrollContainer:
			view = view.get_parent()
		var card := node as Control
		if view != null and card.is_visible_in_tree() and (view as Control).get_global_rect().encloses(card.get_global_rect()) and not out.has(card):
			out.append(card)
	return out
