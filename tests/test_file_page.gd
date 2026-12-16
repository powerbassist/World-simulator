extends SceneTree

## Headless test: godot --headless --script res://tests/test_file_page.gd
## Non-zero exit on any failure.
##
## V5.3 screen 3, the file page (the author picked the month's folder and the docked card).
## What can fail silently:
##   - an effect key an event carries that effect_tags.gd does not word: the choice would show
##     bloc tags alone while its real cost is corruption or a sector burden (the whole point
##     of the page is that the cost is on the card);
##   - the door: a gone row or a disabled answer must be refused, an enabled one must be the
##     card's own button, and a note must not be a file;
##   - the page's facts: the deadline is the last day of the last month the answer is taken
##     (now + months_left - 1), the default is marked exactly once, the buttons number the
##     choices (so the press index IS the choice index main.gd answers);
##   - a file that is gone reads as such, never as a stale page;
##   - a request still waiting never reads "Answered." because its card was put up again (G5, blind play 11-28);
##   - a choice that moves money with no amount on it (G11): the figure is what answering books, on the card's
##     tags and on the page button's hover, never folded into "+N"; a choice with no money shows none;
##   - an event answered blind (the author's pick B, 2026-12-05): its inbox card carries no answer, names what
##     silence does and only opens the file;
##   - the figures by voter group (the pick's second half): six a choice, the sim query's own, never the UI's
##     arithmetic; two choices whose words read alike read apart; after the answer the file stays as "Decided"
##     with the figures booked, what happens next in dated rows, and what was not chosen;
##   - the `short` label: optional, at most SHORT_MAX characters, absent reads as no short.

const GameEvent = preload("res://src/core/event.gd")
const EconomyK = preload("res://src/sim/economy_constants.gd")
# The tax kinds an event may name are the library's since V5.3 e (#334 removed EconomyK.TAX_KEYS).
const TaxesLoader = preload("res://src/core/loaders/taxes_loader.gd")
const OpinionK = preload("res://src/sim/opinion_constants.gd")
const DeskCards = preload("res://src/ui/desk_cards.gd")
const EffectTags = preload("res://src/ui/effect_tags.gd")
const FileRead = preload("res://src/ui/file_read.gd")
const FileView = preload("res://src/ui/file_view.gd")
const FilesDriver = preload("res://src/ui/files_driver.gd")
const InboxFiles = preload("res://src/ui/inbox_files.gd")
const AudienceDriver = preload("res://src/ui/audience_driver.gd")
const Audiences = preload("res://src/sim/audiences.gd")
const Strings = preload("res://src/ui/strings.gd")
const Events = preload("res://src/sim/events.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const Labels = preload("res://src/ui/labels.gd")
const EventPoints = preload("res://src/sim/event_points.gd")
const LK = preload("res://src/sim/legislature_constants.gd")
const ChartDiverge = preload("res://src/ui/chart_diverge.gd")
const Num = preload("res://src/ui/num.gd")
const DateText = preload("res://src/ui/date_text.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const GrowthCauses = preload("res://src/ui/growth_causes.gd")
const EventDecided = preload("res://src/ui/event_decided.gd")

var _failures: Array[String] = []
var _main
var _frame := 0


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 3:
		return false
	_check_every_effect_key_is_worded()
	_check_short_label()
	_check_the_door()
	_check_an_event_file()
	_check_request_titles()
	_check_a_gone_file()
	_check_a_re_put_request_keeps_its_page()
	_check_every_option_keeps_its_title()
	_check_the_crossing_says_its_cost()
	_check_every_money_choice_says_it()
	_check_the_chart_and_the_decided_file()
	_check_the_folder_and_the_other_rows()
	_finish()
	return true


## Each button names its file as the folder's list does, and a press goes where the card's own click
## goes (main.gd's card_activated route): the programme card to the Agenda, a file to this page.
func _check_desk_buttons(view, listed: Array, open_files: Array) -> void:
	var saw_request := false
	var saw_programme := false
	for i in open_files.size():
		var file: Dictionary = open_files[i]
		var button: Button = listed[i]
		var want := FileRead.list_title(_main, file)
		saw_request = saw_request or want != String(file["title"])
		if button.text != want:
			_fail("the desk lists '%s' as '%s', not '%s'" % [file["id"], button.text, want])
		_main._windows.close_all()
		button.pressed.emit()
		if String(file["id"]) == String(_main._programme_card_id):
			saw_programme = true
			if not _main._windows.is_open("events") or _main._events_panel.selected() != preload("res://src/ui/programme_file.gd").KEY:
				_fail("the programme card on the desk did not open its file on the Folder (open: %s)" % [_main._windows.open_ids()])
		elif view.file_id() != String(file["id"]):
			_fail("pressing a listed file opened '%s', not '%s'" % [view.file_id(), file["id"]])
		view.show_file("card_gone")
		view._rebuild()
		listed = view.find_children("*", "Button", true, false).filter(
				func(b) -> bool: return not (b as Node).is_queued_for_deletion())
	if not saw_request:
		_fail("premise: no request on the desk whose list title differs from its card's")
	if not saw_programme:
		_fail("premise: the term's programme card is not on the desk")


func _check_every_effect_key_is_worded() -> void:
	var seen := 0
	for ev in _main._loader.events:
		for choice in ev.choices:
			var effects: Dictionary = choice["effects"]
			for key in effects:
				if not EffectTags.WORDED.has(key):
					_fail("%s.%s carries effect '%s', which effect_tags.gd does not word" % [ev.id, choice["id"], key])
					continue
				var worded: Array = EffectTags.WORDED[key]
				if worded.is_empty() or not (effects[key] is Dictionary):
					continue
				for sub in effects[key]:
					if not worded.has(sub):
						_fail("%s.%s carries '%s.%s', which effect_tags.gd does not word" % [ev.id, choice["id"], key, sub])
			var tags := EffectTags.of(choice)
			seen += 1
			if tags.is_empty() or tags.size() > EffectTags.TAG_MAX:
				_fail("%s.%s has %d tags, outside 1..%d" % [ev.id, choice["id"], tags.size(), EffectTags.TAG_MAX])
			for tag in tags:
				if String(tag["text"]) == Strings.t("Other effects"):
					_fail("%s.%s fell through to 'Other effects'" % [ev.id, choice["id"]])
	if seen < 300:
		_fail("only %d choices were swept: the content did not load" % seen)
	# A corruption cost and a sector burden are tags, not silence, and they outrank the third bloc.
	var tags := EffectTags.of({"effects": {"bloc_offset": {"rural": 0.06, "urban": -0.05, "business": -0.01},
		"society": {"corruption": 0.04}, "company": {"sector": "agriculture", "burden": 0.04}}})
	var text := " | ".join(tags.map(func(t): return String(t["text"])))
	if not text.contains(Strings.t("Looser on corruption")):
		_fail("a corruption cost or a sector burden is not on the choice's tags: %s" % text)
	if tags.size() != EffectTags.TAG_MAX:
		_fail("four effects and three blocs make %d tags, not the cap %d" % [tags.size(), EffectTags.TAG_MAX])


func _check_short_label() -> void:
	var raw := {"id": "x", "name": "X", "summary": "s", "likelihood": 0.05, "category": "scandal", "respond_months": 2, "choices": [
		{"id": "a", "label": "A long label for a button", "summary": "do a", "short": "Carry it",
			"effects": {"bloc_offset": {"business": 0.01}}, "default": true},
		{"id": "b", "label": "B", "summary": "do b", "effects": {"bloc_offset": {"workers": 0.01}}}]}
	var errs: Array[String] = []
	var ev = GameEvent.from_dict(raw.duplicate(true), "x.json", errs, TaxesLoader.FIRST, EconomyK.SPENDING_KEYS, OpinionK.BLOC_KEYS,
		EconomyK.SECTOR_TREND.keys())
	if not errs.is_empty():
		_fail("a valid `short` was refused: %s" % [errs])
		return
	if Strings.choice_short(ev.id, ev.choices[0]) != "Carry it":
		_fail("the choice's short label did not come through")
	if Strings.choice_short(ev.id, ev.choices[1]) != "":
		_fail("a choice with no short reads '%s', not '' (the page falls back to the label itself)" % Strings.choice_short(ev.id, ev.choices[1]))
	var long_raw := raw.duplicate(true)
	long_raw["choices"][0]["short"] = "x".repeat(GameEvent.SHORT_MAX + 1)
	var errs2: Array[String] = []
	GameEvent.from_dict(long_raw, "x.json", errs2, TaxesLoader.FIRST, EconomyK.SPENDING_KEYS, OpinionK.BLOC_KEYS, EconomyK.SECTOR_TREND.keys())
	if errs2.is_empty():
		_fail("a `short` past SHORT_MAX (%d) was accepted: it would not fit the 180 px button" % GameEvent.SHORT_MAX)


func _check_the_door() -> void:
	var inbox = _main._hud.inbox
	var pressed: Array = []
	inbox.card_action.connect(func(id: String, index: int) -> void: pressed.append([id, index]))
	var asked: String = inbox.push("A question", "Body", [{"label": "No", "disabled": true, "tooltip": "why not"}, {"label": "Yes"}])
	var note: String = inbox.push("News", "Nothing asked")
	if InboxFiles.of(inbox, asked).is_empty():
		_fail("a card with answers is not a file")
	if not InboxFiles.of(inbox, note).is_empty():
		_fail("a plain note is a file")
	if InboxFiles.press(inbox, asked, 0) or not pressed.is_empty():
		_fail("a disabled answer was pressed through the door")
	if not InboxFiles.press(inbox, asked, 1) or pressed != [[asked, 1]]:
		_fail("an enabled answer did not go through the card's own signal: %s" % [pressed])
	if InboxFiles.press(inbox, asked, 2) or InboxFiles.press(inbox, asked, -1):
		_fail("an answer index outside the card's was pressed")
	# QA #333 T2: a body rewritten in place (a council vote moving on, a bill) is what the page reads.
	inbox.set_body(asked, "A newer body")
	if String(InboxFiles.of(inbox, asked).get("body", "")) != "A newer body":
		_fail("the file page still reads the body the card was pushed with, not the one it shows now")
	inbox.dismiss(asked)
	if InboxFiles.press(inbox, asked, 1) or not InboxFiles.of(inbox, asked).is_empty():
		_fail("a gone card is still a file, or can still be pressed")
	# THE LANE TRAP: a row in DECISIONS is a file for as long as it stands, and listing it does
	# not change what it is (a decision is never evicted; a note can be).
	var held: String = inbox.push("Held", "A protected row", [], null, true)
	if InboxFiles.of(inbox, held).is_empty() or inbox.lane_of(held) != inbox.DECISIONS:
		_fail("a protected decision row is not a file in the Decisions lane")
	inbox.dismiss(held)
	inbox.dismiss(note)


func _desk(ns, index: int, months_left: int) -> void:
	var ev = _main._loader.events[index]
	var entry := {"event_id": String(ev.id), "event_name": ev.event_name, "months_left": months_left, "severity": 1,
		"category": ev.category, "interrupt": false}
	ns.event_queue.append(entry)
	DeskCards.push(_main, ev, entry)


func _check_an_event_file() -> void:
	var ns = _main._state.player()
	var inbox = _main._hud.inbox
	ns.event_queue.clear()
	_desk(ns, 0, 3)
	var ev = _main._loader.events[0]
	var card := ""
	for id in _main._event_cards:
		if String(_main._event_cards[id]) == String(ev.id):
			card = String(id)
	var file := InboxFiles.of(inbox, card)
	if file.is_empty():
		_fail("the desk's event card is not a file")
		return
	var page := FileRead.describe(_main, file)
	if String(page.get("kind", "")) != "event":
		_fail("an event's file reads as '%s'" % page.get("kind", ""))
		return
	var choices: Array = page["choices"]
	if choices.size() != ev.choices.size():
		_fail("the page has %d choices for an event with %d" % [choices.size(), ev.choices.size()])
	var defaults := 0
	for i in choices.size():
		if bool(choices[i]["default"]):
			defaults += 1
			if not bool(ev.choices[i]["is_default"]):
				_fail("choice %d is marked as the default and is not" % i)
		if (choices[i]["tags"] as Array).is_empty():
			_fail("choice %d carries no tag: the page would not say what it costs" % i)
	if defaults != 1:
		_fail("%d choices are marked as the default; exactly one is" % defaults)
	var now := int(_main._state.year) * 12 + int(_main._state.month)
	var last := now + 3 - 1
	if int(page["by_month"]) != last:
		_fail("the deadline's month is %d, not now + months_left - 1 (%d)" % [int(page["by_month"]), last])
	var year := floori((last - 1) / 12.0)
	var month := (last - 1) % 12 + 1
	if String(page["by_text"]) != preload("res://src/ui/date_text.gd").date_long(_days(month, year), month, year):
		_fail("the deadline reads '%s', not the last day of %d/%d" % [page["by_text"], month, year])
	# A December deadline stays in its own year (QA on #470).
	if FileRead._by(2027 * 12 + 12) != "31 December 2027":
		_fail("a December 2027 deadline reads '%s'" % FileRead._by(2027 * 12 + 12))
	_check_the_card_only_opens(ns, ev, card)
	# The docked panel shows it, and the button's index IS the choice's index.
	var view = FilesDriver.view_of(_main)
	if view == null or view.file_id() != card or not _main._windows.is_open("file"):
		_fail("the card's Open did not open the event's file")
		return
	view._rebuild()
	var buttons: Array[Button] = []
	_buttons(view, buttons)
	if buttons.size() != choices.size():
		_fail("the docked page has %d buttons for %d choices" % [buttons.size(), choices.size()])
		return
	var before: int = ns.event_queue.size()
	buttons[1].pressed.emit()
	if ns.event_queue.size() != before - 1:
		_fail("pressing the page's second button did not answer the event (the desk went %d -> %d)" % [before, ns.event_queue.size()])
	if ns.event_queue.any(func(e): return String(e["event_id"]) == String(ev.id)):
		_fail("the answered event is still on the desk")
	var answered: Array = ns.event_history.filter(func(r): return String(r["event_id"]) == String(ev.id))
	if answered.is_empty() or String(answered[0]["choice_id"]) != String(ev.choices[1]["id"]):
		_fail("the page's second button booked %s, not its own choice '%s'" % [answered.slice(0, 1), ev.choices[1]["id"]])
	# A click on a plain note keeps the Dispatches window.
	var note: String = inbox.push("A note", "Just news")
	FilesDriver.activated(_main, note)
	if not _main._windows.is_open("events"):
		_fail("a click on a note no longer opens Dispatches")
	inbox.dismiss(note)


## Every button a card shows except its own X.
func _card_buttons(card: String) -> Array:
	return (_main._hud.inbox._cards[card] as Control).find_children("*", "Button", true, false).filter(
			func(b: Button) -> bool: return b.text != "X")


## The author's pick B (2026-12-05): no answer from the inbox. The card names what silence does and opens the file.
func _check_the_card_only_opens(ns, ev, card: String) -> void:
	var buttons := _card_buttons(card)
	if buttons.map(func(b: Button) -> String: return b.text) != ["Open"]:
		_fail("the event's card shows %s, not one 'Open'" % [buttons.map(func(b: Button) -> String: return b.text)])
		return
	var default_choice: Dictionary = ev.choices.filter(func(c): return bool(c.get("is_default", false)))[0]
	var silence := "If you say nothing: %s." % Strings.choice_label(ev.id, default_choice)
	# The month's refresh rewrites the body; the line is not the body's to lose.
	DeskCards.refresh_bodies(_main, ns)
	if not (_main._hud.inbox._cards[card] as Control).find_children("*", "Label", true, false).any(
			func(l: Label) -> bool: return l.text == silence):
		_fail("the card does not say '%s'" % silence)
	if not preload("res://src/ui/acts_on.gd").acts_on(buttons[0], String(ev.id)):
		_fail("the briefing's Go cannot find the card's Open")
	var desk: int = ns.event_queue.size()
	_main._windows.close_all()
	(buttons[0] as Button).pressed.emit()
	if ns.event_queue.size() != desk or _main._hud.inbox.lane_of(card) == "" or not _main._event_cards.has(card):
		_fail("Open answered the event or took its card away")


## The card's money tags: the ones with the euro sign.
func _money_tags(choice: Dictionary) -> Array:
	return (choice["tags"] as Array).map(func(t): return String(t["text"])).filter(func(t: String) -> bool: return t.contains("€"))


## G11, the closing gate's own event: "Staff your side of the crossing" says what it will book a year, read here from
## what answering it really books, on the page and on the inbox button's hover; "Make it a summit item" says no sum.
func _check_the_crossing_says_its_cost() -> void:
	var ns = _main._state.player()
	var ev = Events.event_by_id(_main._loader, "for_neighbour_checks")
	var entry := {"event_id": String(ev.id), "event_name": ev.event_name, "months_left": 3, "severity": 1,
		"category": ev.category, "interrupt": false}
	var answered = _main._state.duplicate_state()
	answered.player().event_queue.assign([entry.duplicate()])
	var line_before: float = answered.player().spending_pct_gdp["infrastructure"]
	Events.answer(answered, _main._loader, String(ev.id), "staff_the_crossing")
	var booked: float = (float(answered.player().spending_pct_gdp["infrastructure"]) - line_before) * answered.player().gdp_eur_bn / 100.0
	if booked <= 0.0:
		_fail("premise: staffing the crossing books %f bn" % booked)
	var want: String = "%s spending %s a year" % [Labels.portfolio("infrastructure"), EffectsStrip.sum_text(booked)]
	ns.event_queue.assign([entry])
	var held: float = ns.spending_pct_gdp["infrastructure"]
	var card: String = ""
	DeskCards.push(_main, ev, entry)
	for id in _main._event_cards:
		if String(_main._event_cards[id]) == String(ev.id):
			card = String(id)
	var page := FileRead.describe(_main, InboxFiles.of(_main._hud.inbox, card))
	var staff: Dictionary = page["choices"][0]
	var summit: Dictionary = page["choices"][1]
	if _money_tags(staff) != [want]:
		_fail("the crossing's staffing choice shows %s, not '%s'" % [_money_tags(staff), want])
	if String(staff["tip"]) != want:
		_fail("the page button's hover reads '%s', not '%s'" % [staff["tip"], want])
	if not _money_tags(summit).is_empty() or String(summit["tip"]) != "":
		_fail("a choice with no money shows one: %s, hover '%s'" % [_money_tags(summit), summit["tip"]])
	if float(ns.spending_pct_gdp["infrastructure"]) != held:
		_fail("pricing a choice moved the player's own budget")
	# Months later the sum has moved: the tags and the hover are priced when read, never at the card's arrival.
	ns.gdp_eur_bn *= 1.5
	var later: Dictionary = FileRead.describe(_main, InboxFiles.of(_main._hud.inbox, card))["choices"][0]
	ns.gdp_eur_bn /= 1.5
	if _money_tags(later) == [want] or [String(later["tip"])] != _money_tags(later):
		_fail("after the GDP moved, the tag reads %s, the page hover '%s'" % [_money_tags(later), later["tip"]])
	_main._hud.inbox.dismiss(card)
	ns.event_queue.clear()


const CROSSING := "for_neighbour_checks"


func _ask_the_crossing() -> String:
	var ns = _main._state.player()
	var ev = Events.event_by_id(_main._loader, CROSSING)
	var entry := {"event_id": CROSSING, "event_name": ev.event_name, "months_left": 3, "severity": 1,
		"category": ev.category, "interrupt": false}
	ns.event_queue.assign([entry])
	DeskCards.push(_main, ev, entry)
	for id in _main._event_cards:
		if String(_main._event_cards[id]) == CROSSING:
			return String(id)
	return ""


## The group charts drawn under `node`, each as {blocs: [bar values], text: every word of it}.
func _charts(node: Node) -> Array:
	return node.find_children("*", "", true, false).filter(func(n: Node) -> bool:
		return n.has_meta("event_chart") and not n.is_queued_for_deletion()).map(func(chart: Node) -> Dictionary:
			var said := PackedStringArray()
			_texts(chart, said)
			return {"bars": chart.find_children("*", "", true, false).filter(func(n: Node) -> bool:
				return n.get_script() == ChartDiverge).map(func(n) -> float: return n.value), "text": " | ".join(said)})


## The chart says, group by group in the sim's order, what the query says for `effect`.
func _check_a_chart(chart: Dictionary, effect: Dictionary, what: String) -> void:
	var bars: Array = chart["bars"]
	if bars.size() != OpinionK.BLOC_KEYS.size():
		_fail("%s draws %d groups, not %d" % [what, bars.size(), OpinionK.BLOC_KEYS.size()])
		return
	for i in bars.size():
		var bloc: String = OpinionK.BLOC_KEYS[i]
		var points := float(effect["blocs"].get(bloc, 0.0))
		var want := 0.0 if absf(points) < 0.05 else points
		if not is_equal_approx(float(bars[i]), want):
			_fail("%s draws %f for %s, the query says %f" % [what, bars[i], bloc, points])
		var row := "%s | %d %% | %s" % [Labels.bloc(bloc), roundi(100.0 * float(OpinionK.BLOC_SIZE[bloc])),
			Num.f(0.0, 1) if want == 0.0 else Num.fs(want, 1)]
		if not String(chart["text"]).contains(row):
			_fail("%s has no row '%s': %s" % [what, row, chart["text"]])
	var total := float(effect["total"])
	if not String(chart["text"]).contains("%s pt" % (Num.f(0.0, 1) if absf(total) < 0.05 else Num.fs(total, 1))):
		_fail("%s does not give the weighted total %f: %s" % [what, effect["total"], chart["text"]])


func _said(node: Node) -> String:
	var out := PackedStringArray()
	_texts(node, out)
	return "\n".join(out).to_lower()  # headings are drawn upper case


func _check_says(node: Node, wanted: Array, what: String) -> void:
	var said := _said(node)
	for want in wanted:
		if not said.contains(String(want).to_lower()):
			_fail("%s does not say '%s': %s" % [what, want, said])


func _live_button(node: Node, text: String) -> Button:
	for b in node.find_children("*", "Button", true, false):
		if (b as Button).text == text and not b.is_queued_for_deletion():
			return b
	return null


func _by_month(months: int) -> String:
	var last := int(_main._state.year) * 12 + int(_main._state.month) - 1 + months
	var year := floori(last / 12.0)
	var month := last % 12 + 1
	return "By %s" % (DateText.month_long(month) if year == int(_main._state.year) else DateText.month_long_year(month, year))


func _check_the_chart_and_the_decided_file() -> void:
	var ev = Events.event_by_id(_main._loader, CROSSING)
	var card := _ask_the_crossing()
	var asked := EventPoints.of(_main._state, _main._loader, CROSSING)
	FilesDriver.activated(_main, card)
	var view = FilesDriver.view_of(_main)
	view._rebuild()
	var charts := _charts(view)
	if charts.size() != ev.choices.size():
		_fail("the crossing's file draws %d charts for %d choices" % [charts.size(), ev.choices.size()])
		return
	for i in charts.size():
		_check_a_chart(charts[i], asked["choices"][ev.choices[i]["id"]], "the crossing's choice %d" % i)
	if charts[1]["bars"] == charts[2]["bars"]:
		_fail("'%s' and '%s' read alike: %s" % [ev.choices[1]["id"], ev.choices[2]["id"], charts[1]["bars"]])
	_check_says(view, ["What each group thinks of you", "All voters, weighted", "No money, no sector touched."], "the crossing's file")
	_main._hud.inbox.push("Another file", "Body", [{"label": "Yes"}])  # something still waits after the answer
	var buttons: Array[Button] = []
	_buttons(view, buttons)
	buttons[1].pressed.emit()
	view._rebuild()
	var chosen := String(ev.choices[1]["id"])
	var today: String = DateText.date_long(int(_main._state.day), int(_main._state.month), int(_main._state.year))
	_check_says(view, ["Decided · %s" % today, "Your answer", Strings.choice_label(ev.id, ev.choices[1]), "What happens next", "Now",
		"Booked on what each group thinks of you: %s" % Labels.bloc("rural"), _by_month(int(asked["half_months"])),
		"More than half", "Money, sectors", "Nothing: this answer moves opinion only.", "Not chosen",
		Strings.choice_label(ev.id, ev.choices[0]) + ":", Strings.choice_label(ev.id, ev.choices[2]) + ":"], "the answered file")
	if not _hover_says(view, "It does not wear off."):
		_fail("the answered file's 'By' line has no reachable tooltip saying the opinion does not wear off")
	_check_says(view, ["Still on your desk"], "the answered file")
	_check_the_prose_is_capped(view)
	# The figures the Decided file shows are the ones the answer booked (the history row's "booked").
	var kept: Dictionary = (_main._state.player().event_history[0] as Dictionary).get("booked", {})
	if String(_main._state.player().event_history[0].get("event_id", "")) != CROSSING or kept != asked["choices"][chosen]["blocs"]:
		_fail("the Decided figures %s are not the history row's booked %s" % [asked["choices"][chosen]["blocs"], kept])
	if _live_button(view, "Another file") == null:
		_fail("the answered file does not open what still waits")
	var after := _charts(view)
	if after.size() != 1:
		_fail("the answered file draws %d charts, not the chosen choice's one" % after.size())
	else:
		# The figures asked before the answer: asked again now they would be another month's.
		_check_a_chart(after[0], asked["choices"][chosen], "the answered file")
	var door := _live_button(view, "Opinion ›")
	if door == null:
		_fail("the answered file has no door to Opinion")
	else:
		_main._windows.close_all()
		door.pressed.emit()
		if not _main._windows.is_open("society"):
			_fail("'Opinion ›' opened %s" % [_main._windows.open_ids()])
	_main._windows.open("file")
	view._rebuild()
	var close := _live_button(view, "Close")
	if close == null:
		_fail("the answered file has no Close")
		return
	close.pressed.emit()
	if _main._windows.is_open("file"):
		_fail("Close left the answered file open")
	_main._windows.open("file")
	view._rebuild()
	if _said(view).contains("what happens next"):
		_fail("a closed file came back as the answer")


## The Folder answers a desk entry with no card the same way; a money answer says what the Books take, a sector
## answer names the growth line.
func _check_the_folder_and_the_other_rows() -> void:
	var ns = _main._state.player()
	var ev = Events.event_by_id(_main._loader, CROSSING)
	ns.event_queue.assign([{"event_id": CROSSING, "event_name": ev.event_name, "months_left": 3, "severity": 1,
		"category": ev.category, "interrupt": false}])
	var asked := EventPoints.of(_main._state, _main._loader, CROSSING)
	var folder = _main._events_panel
	_main._windows.open("events")
	folder.select("desk:" + CROSSING)
	var buttons: Array[Button] = []
	_buttons(folder._page, buttons)
	if buttons.size() != ev.choices.size():
		_fail("premise: the Folder's desk page has %d buttons" % buttons.size())
		return
	buttons[0].pressed.emit()
	folder._process(0.0)
	var bn := float(asked["choices"]["staff_the_crossing"]["money"]["spending_pct_gdp"]["infrastructure"])
	_check_says(folder._page, ["Decided ·", "What happens next", "Books: %s spending %s a year, from this month, with no vote."
		% [Labels.portfolio("infrastructure"), EffectsStrip.sum_text(bn)]], "the Folder after a money answer")
	if _said(folder._page).contains("nothing: this answer moves opinion only."):
		_fail("a money answer reads 'opinion only'")
	var close := _live_button(folder._page, "Close")
	if close == null:
		_fail("the Folder's answered page has no Close")
	else:
		close.pressed.emit()
		folder._process(0.0)
		if _said(folder._page).contains("what happens next"):
			_fail("the Folder's Close left the answered page")
	# A sector answer: relief and burden each name the line Economy draws it under.
	var swept := {}
	for other in _main._loader.events:
		for i in other.choices.size():
			var burden := float((other.choices[i]["effects"].get("company", {}) as Dictionary).get("burden", 0.0))
			if burden == 0.0 or swept.has(signf(burden)):
				continue
			ns.event_queue.assign([{"event_id": String(other.id), "months_left": 2}])
			folder.select("desk:" + String(other.id))
			buttons = []
			_buttons(folder._page, buttons)
			if i >= buttons.size() or buttons[i].disabled:
				continue
			var sector := String(other.choices[i]["effects"]["company"]["sector"])
			var moved: float = EventPoints.of(_main._state, _main._loader, String(other.id))["choices"][other.choices[i]["id"]]["sectors"][sector]
			if is_zero_approx(moved):
				continue
			swept[signf(burden)] = true
			buttons[i].pressed.emit()
			folder._process(0.0)
			var words := "%s’s burden grew: it costs growth." if moved > 0.0 \
				else "%s’s burden eased: it helps growth."
			_check_says(folder._page, [words % Labels.sector(sector)],
				"%s.%s answered" % [other.id, other.choices[i]["id"]])
	if swept.size() != 2:
		_fail("premise: a relief and a burden were not both answered (%s)" % [swept.keys()])
	ns.event_queue.clear()
	_check_a_carded_file_in_the_folder()
	_check_a_card_whose_event_has_no_choices()
	_check_the_folder_forgets_a_decided_page()
	_check_the_revenue_rows()
	_check_the_points_are_asked_once_a_month()


## A carded event on the Folder is answered through the card's own door and main's handler, not _on_choose.
func _check_a_carded_file_in_the_folder() -> void:
	var card := _ask_the_crossing()
	var folder = _main._events_panel
	_main._windows.open("events")
	folder.select("file:" + card)
	var buttons: Array[Button] = []
	_buttons(folder._page, buttons)
	if buttons.size() != 3:
		_fail("premise: the Folder's file page has %d buttons" % buttons.size())
		return
	buttons[1].pressed.emit()
	folder._process(0.0)
	if _main._event_cards.has(card):
		_fail("the Folder's file button did not answer the card")
	_check_says(folder._page, ["Decided ·", "Your answer", "What happens next", "Not chosen"], "the Folder's carded file, answered")
	# Another file answered next must not bring the event back as its answer.
	var other: String = _main._hud.inbox.push("A treaty", "Body", [{"label": "Sign"}])
	folder.select("file:" + other)
	folder.press(0)
	_main._hud.inbox.dismiss(other)
	folder._dirty = true
	folder._process(0.0)
	if folder.selected() != "file:" + other:
		_fail("answering another file shows the last event's answer: %s" % folder.selected())


## A desk entry whose event the content lost its choices of (a load, a hand-edited file) still gets a card, and no
## button to hang "If you say nothing" on: DeskCards.push must not index the first action of an empty list.
func _check_a_card_whose_event_has_no_choices() -> void:
	var crossing = Events.event_by_id(_main._loader, CROSSING)
	var bare := GameEvent.new()
	bare.id = "bare_event"
	bare.event_name = "A bare event"
	bare.category = crossing.category
	var entry := {"event_id": bare.id, "event_name": bare.event_name, "months_left": 2, "severity": 1,
		"category": bare.category, "interrupt": false}
	DeskCards.push(_main, bare, entry)
	var cards: Array = _main._event_cards.keys().filter(func(id) -> bool: return String(_main._event_cards[id]) == bare.id)
	if cards.size() != 1:
		_fail("an event with no choices got %d cards" % cards.size())
	for id in cards:
		_main._hud.inbox.dismiss(String(id))
		_main._event_cards.erase(id)


## The Folder shows an answered file's Decided page only while it stays on that file: choosing a row again (select) drops
## it, and the record's own page is what shows then.
func _check_the_folder_forgets_a_decided_page() -> void:
	var card := _ask_the_crossing()
	var folder = _main._events_panel
	_main._windows.open("events")
	folder.select("file:" + card)
	folder._process(0.0)
	folder.press(1)
	folder._process(0.0)
	if folder._decided.is_empty():
		_fail("premise: answering the file left no Decided page in the Folder")
		return
	_check_says(folder._page, ["Decided ·", "What happens next"], "the Folder right after the answer")
	folder.select(folder.selected())
	folder._process(0.0)
	if not folder._decided.is_empty() or _said(folder._page).contains("what happens next"):
		_fail("choosing the record again kept the Decided page: %s" % _said(folder._page))
	_main._windows.close("events")
	_main._state.player().event_queue.clear()


## The Decided page fills the window once the inbox has left: its sentences stop at a reading width, the charts stay wide.
func _check_the_prose_is_capped(view: Node) -> void:
	var capped := 0
	for label in view.find_children("*", "Label", true, false):
		var text := (label as Label).text
		if text.begins_with("Booked on") or text.begins_with("The partner has put patrols") or text.begins_with("More than half"):
			var node: Control = label
			var width := -1.0
			while node != view and width <= 0.0:
				width = node.custom_maximum_size.x
				node = node.get_parent()
			if width <= 0.0 or width > 700.0 * UiTheme.text_scale():
				_fail("the sentence '%s...' runs at %s px, uncapped" % [text.left(30), width])
			capped += 1
	if capped < 3:
		_fail("premise: only %d of the three sentences were found" % capped)


## EventPoints.of is 5 to 18 ms and the page is read on every redraw (QA #514 R2): one answer a month and event.
func _check_the_points_are_asked_once_a_month() -> void:
	var event_id: String = _main._loader.events[0].id
	var first: Dictionary = FileRead._booked(_main, event_id)
	first["probe"] = true
	if not FileRead._booked(_main, event_id).has("probe"):
		_fail("the points of an event were worked out again within the month")
	_main._state.month = _main._state.month % 12 + 1
	if FileRead._booked(_main, event_id).has("probe"):
		_fail("last month's points answered the next month")
	_main._state.month = (_main._state.month + 10) % 12 + 1  # back to this month
	_check_the_points_follow_what_they_clamp_against(event_id)
	_check_the_page_follows_the_month(event_id)


## EventPoints clamps an answer against the bloc's TOTAL offset, whatever wrote it, and reads the sectors' burden: a
## cached page must notice either move (QA #518 take 1), not only another answer's events offsets.
func _check_the_points_follow_what_they_clamp_against(event_id: String) -> void:
	var ns = _main._state.player()
	var offsets: Dictionary = ns.bloc_offset.duplicate(true)
	var by_source: Dictionary = ns.offset_by_source.duplicate(true)
	var burden: Dictionary = ns.regulation_burden.duplicate(true)
	FileRead._booked(_main, event_id)["probe"] = true
	ns.add_bloc_offset("pensioners", 5.0, "laws", LK.BLOC_OFFSET_MIN, LK.BLOC_OFFSET_MAX)
	if FileRead._booked(_main, event_id).has("probe"):
		_fail("a bloc saturated by a law left the page on the points asked before it")
	FileRead._booked(_main, event_id)["probe"] = true
	ns.regulation_burden["industry"] = float(ns.regulation_burden.get("industry", 0.0)) + 0.5
	if FileRead._booked(_main, event_id).has("probe"):
		_fail("a sector's burden moved and the page kept the points asked before it")
	ns.bloc_offset = offsets
	ns.offset_by_source = by_source
	ns.regulation_burden = burden


## One month, a lever moved and another answer given: the page's figures follow, the money as the tags price it.
func _check_the_page_follows_the_month(_unused: String) -> void:
	var ns = _main._state.player()
	var card := _ask_the_crossing()
	var read := func() -> Dictionary:
		return FileRead.describe(_main, InboxFiles.of(_main._hud.inbox, card))["choices"][0]["effect"]
	var before: Dictionary = (read.call() as Dictionary).duplicate(true)
	ns.gdp_eur_bn *= 2.0  # the books move: money is a year's euros
	var fresh: Dictionary = EventPoints.of(_main._state, _main._loader, CROSSING)["choices"][String(Events.event_by_id(_main._loader, CROSSING).choices[0]["id"])]
	var after: Dictionary = read.call()
	if after["money"] == before["money"] or str(after["money"]) != str(fresh["money"]):
		_fail("the page's money is %s after the books moved, it was %s and EventPoints says %s" % [after["money"], before["money"], fresh["money"]])
	var offsets: Dictionary = ns.offset_by_source.get("events", {})
	offsets["rural"] = float(offsets.get("rural", 0.0)) + 0.05  # an answer given elsewhere in the month
	ns.offset_by_source["events"] = offsets
	var then: Dictionary = EventPoints.of(_main._state, _main._loader, CROSSING)["choices"][String(Events.event_by_id(_main._loader, CROSSING).choices[0]["id"])]
	if str(read.call()["blocs"]) != str(then["blocs"]):
		_fail("the page's groups are %s after another answer, EventPoints says %s" % [read.call()["blocs"], then["blocs"]])
	ns.gdp_eur_bn /= 2.0


## A tax and the other revenue say their own sentence (no event is needed: the rows read the query's money alone).
func _check_the_revenue_rows() -> void:
	var raised: Array = [Labels.tax("vat"), EffectsStrip.sum_text(2.0)]
	var lowered: Array = [Labels.tax("vat"), EffectsStrip.sum_text(-2.0)]
	for case in [[{"tax_rates_pct": {"vat": 2.0}}, "Books: %s up, revenue %s a year, from this month, with no vote." % raised],
			[{"tax_rates_pct": {"vat": -2.0}}, "Books: %s down, revenue %s a year, from this month, with no vote." % lowered],
			[{"other_revenue_pct_gdp": {"": 1.5}}, "Books: other revenue %s a year, from this month, with no vote." % EffectsStrip.sum_text(1.5)]]:
		var rows: Array = EventDecided._money_rows({"money": case[0], "sectors": {}}, [])
		if rows != [case[1]]:
			_fail("%s reads %s, not '%s'" % [case[0], rows, case[1]])


## Every choice of data/events that moves a spending line, a tax or the other revenue says one sum per thing it
## moves: other revenue alone (the applier does not recompute for it), and three cuts at once (nothing folds them away).
func _check_every_money_choice_says_it() -> void:
	var ns = _main._state.player()
	var desk: Array = ns.event_queue.duplicate()
	var live := JSON.stringify(_main._state.to_dict())
	var swept := 0
	for ev in _main._loader.events:
		var moved: Array = ev.choices.map(func(c: Dictionary) -> int:
			var e: Dictionary = c.get("effects", {})
			return (e.get("spending_pct_gdp", {}) as Dictionary).size() + (e.get("tax_rates_pct", {}) as Dictionary).size() + int(e.has("other_revenue_pct_gdp")))
		if moved.max() == 0:
			continue
		ns.event_queue.assign([{"event_id": String(ev.id), "months_left": 2}])
		var page := FileRead.desk_entry(_main, String(ev.id))
		for i in moved.size():
			var shown := _money_tags(page["choices"][i])
			if shown.size() != int(moved[i]):
				_fail("%s.%s moves %d money lines and shows %s" % [ev.id, ev.choices[i]["id"], moved[i], shown])
			swept += int(moved[i] > 0)
	ns.event_queue.assign(desk)
	if swept == 0:
		_fail("premise: no choice of data/events moves money")
	# The pricing reads the live state and writes a copy of the nation: not one saved figure may move.
	if JSON.stringify(_main._state.to_dict()) != live:
		_fail("reading every event's money changed the game's state")
	# Three money lines past two blocs: none is folded away, whatever data/events holds.
	var three := {"effects": {"bloc_offset": {"rural": 0.02, "urban": -0.02},
		"spending_pct_gdp": {"health": -0.1, "education": -0.1, "infrastructure": -0.1}}}
	var told := EffectTags.of(three, EffectTags.booked(_main._state, _main._loader, three))
	if told.filter(func(t: Dictionary) -> bool: return t.has("money")).size() != 3:
		_fail("three cuts beside two blocs read %s" % [told])


## QA #333 T1: a request's headline is its ask in words, never a raw id and never "none". Swept over every want
## of every person of the played nation, and the one the screenshot flags stage (a want with no target).
func _check_request_titles() -> void:
	var ns = _main._state.player()
	var loader = _main._loader
	var swept := 0
	for person in loader.people[String(ns.id)]:
		for want in person.wants:
			var request := {"object": String(want["object"]), "stance": String(want["stance"])}
			for key in want:
				request[key] = want[key]
			var title := FileRead.ask_title(loader, ns, request)
			swept += 1
			for bad in ["none", "prog_", "office:", ":", "_"]:
				if title.to_lower().contains(bad):
					_fail("%s's ask '%s' reads '%s': it shows a raw id or 'none'" % [person.id, want["object"], title])
			if title == "" or title.left(1) != title.left(1).to_upper():
				_fail("%s's ask reads '%s': empty or not capitalised" % [person.id, title])
	if swept < 20:
		_fail("only %d wants were swept" % swept)
	if FileRead.ask_title(loader, ns, {"object": "programme:none", "stance": "sponsor"}) != Strings.t("Asks to see you"):
		_fail("a want with no target does not read as the plain ask")
	if FileRead.ask_title(loader, ns, {"object": "programme:nothing_like_it", "stance": "oppose"}) != Strings.t("Asks to see you"):
		_fail("a programme the register cannot name shows its raw id")


## G5: a phone call spends the month's call, so the lane puts the request's card up again under a new id. Both pages
## that showed the old card go on showing the request.
func _check_a_re_put_request_keeps_its_page() -> void:
	var ns = _main._state.player()
	for person in _main._loader.people.get(String(ns.id), []):
		if not person.wants.is_empty() and String(person.id) != String(ns.head_of_state_person_id):
			Audiences._arrive(ns, person, person.wants[0], int(_main._state.year) * 12 + int(_main._state.month), [])
			break
	AudienceDriver.refresh(_main)
	var lane = AudienceDriver.lane_of(_main)
	if lane.request_ids().is_empty():
		_fail("premise: no request card for the re-put check")
		return
	var request_id := String(lane.request_ids()[0])
	var old: String = lane.card_of(request_id)
	var folder = _main._events_panel
	_main._windows.open("events")
	folder.select("file:" + old)
	var view = FilesDriver.view_of(_main)
	view.show_file(old)
	ns.phone_calls[String(Audiences.request(ns, request_id)["person_id"])] = int(_main._state.year) * 12 + int(_main._state.month)
	AudienceDriver.refresh(_main)
	if lane.card_of(request_id) == old:
		_fail("premise: a spent call did not put the card up again")
		return
	folder._dirty = true
	folder._process(0.0)
	var said := PackedStringArray()
	_texts(folder._page, said)
	if " ".join(said).contains(Strings.t("Answered.")):
		_fail("the folder says a waiting request is answered: %s" % [said])
	if folder.selected() != "file:" + lane.card_of(request_id):
		_fail("the folder does not follow the request's new card: %s" % folder.selected())
	_main._windows.open("file")
	view._rebuild()
	said = PackedStringArray()
	_texts(view, said)
	if " ".join(said).contains(Strings.t("Answered.")):
		_fail("the docked page says a waiting request is answered: %s" % [said])


func _check_a_gone_file() -> void:
	# A request on the desk beside the term's programme card (#400 pass 2, T4 and T9): its button reads
	# the person's name, as the folder's list does, and the programme card opens the Agenda.
	var ns = _main._state.player()
	for person in _main._loader.people.get(String(ns.id), []):
		if not person.wants.is_empty() and String(person.id) != String(ns.head_of_state_person_id):
			Audiences._arrive(ns, person, person.wants[0], int(_main._state.year) * 12 + int(_main._state.month), [])
			break
	AudienceDriver.refresh(_main)
	var view = FilesDriver.view_of(_main)
	_main._windows.open("file")
	view.show_file("card_gone")
	view._rebuild()
	var texts := PackedStringArray()
	_texts(view, texts)
	if not " ".join(texts).contains(Strings.t("Answered.")):
		_fail("a file that is gone does not say so: %s" % [texts])
	# The void pass (c), the author's pick "Encore sur ton bureau": after an answer the page lists
	# what is still on the desk, one button per open file, and a press opens it here.
	var open_files: Array = InboxFiles.list(_main._hud.inbox)
	if open_files.is_empty():
		_fail("premise: no open file on the desk to list")
	elif not " ".join(texts).to_lower().contains(Strings.t("Still on your desk").to_lower()):
		_fail("an answered page does not say what is still on the desk: %s" % [texts])
	else:
		var listed: Array = view.find_children("*", "Button", true, false).filter(
				func(b) -> bool: return not (b as Node).is_queued_for_deletion())
		if listed.size() != open_files.size():
			_fail("an answered page lists %d files, the desk holds %d" % [listed.size(), open_files.size()])
		else:
			_check_desk_buttons(view, listed, open_files)
	view.show_file("card_gone")
	_main._hud.inbox.clear()
	view._rebuild()
	texts = PackedStringArray()
	_texts(view, texts)
	if not " ".join(texts).contains(Strings.t("Nothing else waits on your signature.")):
		_fail("an answered page with an empty desk does not say so: %s" % [texts])
	# A load rebinds every panel with setup(state, loader): the file the discarded game showed is gone with it
	# (test_audience_load and eight more suites broke on a different signature, which this pins by name).
	view.show_file("card_gone")
	view.setup(_main._state, _main._loader)
	if view.file_id() != "":
		_fail("a load left the docked page on the discarded game's file '%s'" % view.file_id())

	# A page built for {} directly: the empty state is one line, no buttons.
	var holder := Control.new()
	FileView.build(holder, {}, func(_i: int) -> void: pass)
	var buttons: Array[Button] = []
	_buttons(holder, buttons)
	if not buttons.is_empty():
		_fail("an empty page has buttons")


## G20 (blind play 11-28): beside cards headed by their label, the one with no `short` had no title at all.
func _check_every_option_keeps_its_title() -> void:
	var choice := func(words: String, short: String) -> Dictionary:
		return {"words": words, "short": short, "default": false, "tags": [], "note": "", "disabled": false, "tip": ""}
	for case in [[[choice.call("Open talks at once", "Talk"), choice.call("Clear the halls", "")], 1], [[choice.call("Yes", ""), choice.call("No", "")], 0]]:
		var holder := Control.new()
		FileView.build(holder, {"who": {}, "micro": "", "by_text": "", "title": "A matter", "situation": "", "choices": case[0]}, func(_i: int) -> void: pass)
		var texts := PackedStringArray()
		_texts(holder, texts)
		for option in case[0]:
			# A page where no option has a short label stays buttons alone: a head would only say the button twice.
			if texts.count(String(option["words"])) != case[1]:
				_fail("the option '%s' heads %d cards, expected %d: %s" % [option["words"], texts.count(String(option["words"])), case[1], texts])
		holder.free()


func _days(month: int, year: int) -> int:
	return preload("res://src/ui/date_text.gd").days_in(month, year)


func _buttons(node: Node, out: Array[Button]) -> void:
	if node is Button and (node as Button).get_parent() != null and not String((node as Button).text).is_empty() \
			and (node as Button).custom_minimum_size.x == FileView.BUTTON_WIDTH:
		out.append(node)
	for child in node.get_children():
		_buttons(child, out)


## A tooltip with these words on a control the pointer can reach (not one that ignores it).
func _hover_says(node: Node, words: String) -> bool:
	for c in node.find_children("*", "Control", true, false):
		if (c as Control).tooltip_text.contains(words) and (c as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			return true
	return false


func _texts(node: Node, out: PackedStringArray) -> void:
	if node is Label:
		out.append((node as Label).text)
	elif node is RichTextLabel:
		out.append((node as RichTextLabel).get_parsed_text())
	for child in node.get_children():
		_texts(child, out)


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_file_page: all checks passed")
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL: " + failure)
	quit(1)
