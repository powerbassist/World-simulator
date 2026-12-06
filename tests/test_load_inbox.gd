extends SceneTree

## Headless test: godot --headless --script res://tests/test_load_inbox.gd
## Non-zero exit on any failure.
##
## The 2026-12-05 blind replay, blocker 5: saved on 12 Feb, played a month, loaded -- the date,
## the clock and the figures came back, but the finance bill's verdict, "Your term" and six of
## seven news items were gone. And the clock audit's lapse guard: the desk's cards came back but
## the unseen set stayed empty, so a quiet decision could be decided for the player with no stop.
##
## A load now gives back the inbox the save held: every note (its group count, its fold opened,
## read or not, its tag, where it stands -- the verdict above the decisions, the countdown kept),
## and every unanswered desk entry counts as unseen again, so the guard holds the clock for it.
## Driven through main.gd's real save and load handlers and its own month, a frame at a time.
## The notes lane is full at the save (pass 2 T1: the cap evicted a saved note when a head or
## kept row was pushed back through it), and a "Your term" the player cleared stays cleared (T2).

const ResultTone = preload("res://src/ui/result_tone.gd")
const ProposalNote = preload("res://src/ui/proposal_note.gd")
const EffectsLedger = preload("res://src/ui/effects_ledger.gd")
const DevConsole = preload("res://src/ui/dev_console.gd")

const SLOT := "__test_load_inbox__"
const CONSOLE_SLOT := "__test_load_inbox_console__"
const LONG := "The first sentence of a long dispatch sets the scene. The second sentence carries the detail the player opened the note for. The third goes on past any fold, so More has something to show."

var _failures: Array[String] = []
var _main
var _frame := 0
var _saved: Array = []
## The two quiet desk entries: one in its last month at the save, one a month before it.
var _last := ""
var _next := ""
var _term_body := ""
var _interrupt := ""
## A third quiet entry the quiet-month call brought (never_holds), in its last month: it never holds.
var _called := ""
var _console_saved: Array = []
var _waiting := ""
## A step to call once the frame count reaches _then_frame (a fresh main's first frames after a load).
var _then := ""
var _then_frame := 0


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _waiting != "":
		if _main._month_runner.running():
			return false
		var step := _waiting
		_waiting = ""
		call(step)
		return false
	if _then != "" and _frame >= _then_frame:
		var then := _then
		_then = ""
		call(then)
		return false
	match _frame:
		3:
			_stage_and_save()
		5:
			_play_a_month_after_the_save()
		10:
			_main = _main._on_load_requested(SLOT)
		14:
			_check_the_inbox_came_back()
			_check_the_guard_sees_the_desk()
			_month(_main)
			_waiting = "_check_a_month_after_the_load"
		400:
			_fail("timed out")
			_finish()
	return false


func _stage_and_save() -> void:
	var inbox = _main._hud.inbox
	var ns = _main._state.player()
	if _main._term_card_id == "" or inbox.lane_of(_main._term_card_id) == "":
		_fail("premise: a new game has no 'Your term' card")
	# Two quiet questions on the desk, as a quiet arrival leaves them: in the queue, no hold.
	var Events := load("res://src/sim/events.gd")
	ns.event_queue.clear()
	var now: int = Events._absolute_month(int(_main._state.year), int(_main._state.month))
	for ev in _main._loader.events:
		if bool(ev.interrupt) or ev.choices.is_empty():
			continue
		Events.announce(ns, ev, now, Events.region_names(ns, _main._loader))
		var entry: Dictionary = ns.event_queue.filter(func(e): return String(e["event_id"]) == String(ev.id))[0]  # the queue sorts by severity
		if _last == "":
			_last = String(entry["event_id"])
			entry["months_left"] = 1
		elif _next == "":
			_next = String(entry["event_id"])
			entry["months_left"] = 2
		else:
			_called = String(entry["event_id"])
			entry["months_left"] = 1
			entry["never_holds"] = true
			break
	# An interrupt beside them: it holds through its own path (main._enforce_interrupt), so a load
	# leaves it out of the unseen set, as no played arrival's quiet entry stands for it (pass 2 T7).
	for ev in _main._loader.events:
		if bool(ev.interrupt) and not ev.choices.is_empty():
			Events.announce(ns, ev, now, Events.region_names(ns, _main._loader))
			_interrupt = String(ev.id)
			for entry in ns.event_queue:
				if String(entry["event_id"]) == _interrupt:
					entry["months_left"] = 3
			break
	if _interrupt == "":
		_fail("premise: no interrupt event with choices in the content")
	# The lane at its cap: older news the items below push down to the bottom.
	for i in inbox.NOTES_MAX:
		inbox.push("Older dispatch %d" % i, "An older item, %d." % i)
	# Seven news items: four read in the Folder, then three more; one landed twice, one tagged,
	# one long and opened.
	for i in 4:
		inbox.push("Dispatch %d" % i, "Item %d of the morning's news." % i)
	inbox.push("Dispatch 0", "Item 0 of the morning's news.")  # its twin: one row, x2
	inbox.news_seen()
	var long_id: String = inbox.push("Long dispatch", LONG)
	inbox._toggle(long_id)  # More, pressed
	ResultTone.push(inbox, "Tagged dispatch", "A result that went your way.", ResultTone.GOOD)
	# The latest consequence card, which a load also re-derives from the register (C6): it must
	# come back once, not grouped with itself.
	_main._state.recent_effects.clear()
	_main._state.recent_effects.append({"label": "The saved decision", "year": 2026, "month": 1,
		"movements": [{"label": "Approval", "change": -2.0, "unit": "pp", "severity": -0.4}]})
	EffectsLedger.restore_card(_main._state, inbox)
	# The finance bill's verdict, standing at the top as the division leaves it.
	var verdict: String = ResultTone.push(inbox, "Finance bill", "Carried 301 to 270. The deficit narrows.", ResultTone.GOOD)
	ProposalNote._stand(_main, verdict)
	# After the verdict, which stood out of the lane and left it one short of the cap.
	inbox.push("Late dispatch", "The last item, unread.")
	_term_body = _row_body(inbox, _main._term_card_id)
	_saved = _describe(_main)
	if _saved.size() < 10:
		_fail("premise: %d notes staged, not 10: %s" % [_saved.size(), str(_saved)])
	if inbox._rows[inbox.NOTES].get_child_count() != inbox.NOTES_MAX:
		_fail("premise: the notes lane holds %d at the save, not NOTES_MAX" % inbox._rows[inbox.NOTES].get_child_count())
	_main._on_save_requested(SLOT)


## After the save the game moves on: notes taken away, a new one, the countdown card closed,
## a month run. None of it may come back with the load.
func _play_a_month_after_the_save() -> void:
	var inbox = _main._hud.inbox
	inbox.clear_notes()
	inbox.push("After the save", "Nothing of this belongs to the saved game.")
	_month(_main)


func _check_the_inbox_came_back() -> void:
	var now := _describe(_main)
	if str(now) != str(_saved):
		_fail("the loaded inbox is not the saved one:\n saved %s\n loaded %s" % [str(_saved), str(now)])
	var terms := now.filter(func(row): return String(row[1]) == "YOUR TERM")
	if terms.size() != 1 or _row_body(_main._hud.inbox, _main._term_card_id) == "":
		_fail("the load does not give back one 'Your term' card, linked: %s" % str(terms))


func _check_the_guard_sees_the_desk() -> void:
	var unseen: Dictionary = _main._unseen_events
	# In its last month at the save: the guard holds the clock for it at the load, before the
	# first tick would decide it for the player.
	if not bool(unseen.get(_last, false)):
		_fail("the decision in its last month is not held after the load: %s" % str(unseen))
	if not _main._holds.holds("decision"):
		_fail("the load does not hold the clock for the decision in its last month")
	if unseen.has(_interrupt):
		_fail("the loaded interrupt entered the unseen set: %s" % str(unseen))
	# What the quiet-month call brought waits and lapses to a note: no unseen mark, so nothing holds
	# the clock for it, even in its last month (QA's mutant d).
	if _called == "" or unseen.has(_called):
		_fail("the loaded never_holds decision '%s' entered the unseen set: %s" % [_called, str(unseen)])
	# A month before: unseen, quiet, so the guard catches it when its last month comes.
	if not unseen.has(_next) or bool(unseen[_next]):
		_fail("the other decision is not unseen and quiet after the load: %s" % str(unseen))


func _check_a_month_after_the_load() -> void:
	var inbox = _main._hud.inbox
	if not bool(_main._unseen_events.get(_next, false)):
		_fail("a month after the load the guard did not hold for the decision now in its last month: %s" % str(_main._unseen_events))
	for row in _describe(_main):
		if String(row[2]).contains("×"):
			_fail("a restored note grouped with a re-pushed twin: %s" % str(row))
	# The countdown is the game's card again: the month moved it.
	if _main._term_card_id == "" or _row_body(inbox, _main._term_card_id) == _term_body:
		_fail("'Your term' did not count down after the load: '%s'" % _row_body(inbox, _main._term_card_id))
	# The verdict stood one month and went back among the notes, read.
	for row in _describe(_main):
		if String(row[1]) == "FINANCE BILL" and (String(row[0]) != "notes" or not bool(row[6])):
			_fail("the finance verdict did not settle among the notes, read: %s" % str(row))
	# The player clears "Your term" (its X), saves and loads: it does not come back.
	inbox.dismiss(_main._term_card_id)
	_main._on_save_requested(SLOT)
	_main = _main._on_load_requested(SLOT)
	_then = "_check_the_cleared_term_stays_cleared"
	_then_frame = _frame + 4


func _check_the_cleared_term_stays_cleared() -> void:
	_check_no_term_card("after the load")
	_month(_main)
	_waiting = "_check_no_term_card_a_month_on"


func _check_no_term_card_a_month_on() -> void:
	_check_no_term_card("a month after the load")
	_check_bad_rows_are_skipped()
	# The dev console's save, the one QA saves through, writes the block too (QA's mutant i).
	_main._hud.front_page.dismiss()  # a front page up at the save comes back as its note: settle it first
	_console_saved = _describe(_main)
	var error: String = DevConsole.MainHost.new(_main, null).save_game(CONSOLE_SLOT)
	if error != "":
		_fail("the console's save refused: %s" % error)
	_main = _main._on_load_requested(CONSOLE_SLOT)
	_then = "_check_the_console_save_came_back"
	_then_frame = _frame + 4


func _check_the_console_save_came_back() -> void:
	var now := _describe(_main)
	if _console_saved.is_empty() or str(now) != str(_console_saved):
		_fail("a console save does not bring the inbox back:\n saved %s\n loaded %s" % [str(_console_saved), str(now)])
	_finish()


## The block is the file's (pass 2 T3): a hand-edited or cut one skips what does not read, and the
## rows that do still land. Rows go in bottom up, so the good row, first, lands after every bad one.
func _check_bad_rows_are_skipped() -> void:
	var GameReload := load("res://src/ui/game_reload.gd")
	GameReload._restore_inbox(_main, {"notes": "not a list"})
	GameReload._restore_inbox(_main, {"notes": [{"title": "Good row", "body": "It reads."}, "not a row",
		{"title": 7, "body": "a number for a title"}, {"title": "No body"},
		# A field of the wrong type (QA's R1 on #517): the row lands with that field's default.
		{"title": "Bad count", "body": "count", "count": []}, {"title": "Bad open", "body": "open", "open": [1]},
		{"title": "Bad whole", "body": "whole", "whole": [1]}, {"title": "Bad read", "body": "read", "read": "yes"},
		{"title": "Bad term", "body": "term", "term": {}}, {"title": "Bad place", "body": "place", "place": 5},
		{"title": "Bad tag", "body": "tag", "tag": {}}, {"title": "Bad variation", "body": "variation", "tag": "Good", "tag_variation": [1]}]})
	var titles := _describe(_main).map(func(row): return String(row[1]))
	if not titles.has("GOOD ROW") or titles.has("NO BODY") or titles.has("7"):
		_fail("a bad inbox block row was not skipped, or a good one was lost with it: %s" % str(titles))
	for title in ["BAD COUNT", "BAD OPEN", "BAD WHOLE", "BAD READ", "BAD TERM", "BAD PLACE", "BAD TAG", "BAD VARIATION"]:
		if not titles.has(title):
			_fail("a row with a field of the wrong type did not land: %s missing from %s" % [title, str(titles)])
	if not _main._hud.inbox.cap_notes:
		_fail("a hand-edited inbox block left the notes lane uncapped")


func _check_no_term_card(when: String) -> void:
	if _main._term_card_id != "" or _describe(_main).any(func(row): return String(row[1]) == "YOUR TERM"):
		_fail("a 'Your term' the player cleared came back %s: '%s'" % [when, _main._term_card_id])


## The inbox's notes as the player meets them, top to bottom: where each stands, its title as
## shown, its body, its count, whether it is opened, kept whole, read, and its tag.
func _describe(main) -> Array:
	var inbox = main._hud.inbox
	var out := []
	for place in [["head", inbox._head], ["kept", inbox._kept], ["notes", inbox._rows[inbox.NOTES]]]:
		for card in (place[1] as Node).get_children():
			var id: String = inbox._id_of(card)
			if not inbox._notes.has(id):
				continue
			var note: Dictionary = inbox._notes[id]
			var tag: Label = card.get_child(0).get_node_or_null("ResultTone")
			out.append([place[0], String((note["head"] as Label).text), String(note["body"]), int(note["count"]),
				bool(note["open"]), bool(note.get("whole", false)), inbox._read.has(id), tag.text if tag != null else ""])
	return out


func _row_body(inbox, id: String) -> String:
	return String(inbox._notes[id]["body"]) if inbox._notes.has(id) else ""


func _month(main) -> void:
	var next: int = int(main._state.year) * 12 + int(main._state.month) + 1
	var year := floori((next - 1) / 12.0)
	main._on_month_elapsed(year, next - year * 12)


func _fail(msg: String) -> void:
	_failures.append(msg)


func _finish() -> void:
	DirAccess.remove_absolute("user://saves/%s.json" % SLOT)
	DirAccess.remove_absolute("user://saves/%s.json" % CONSOLE_SLOT)
	if _failures.is_empty():
		print("test_load_inbox: all checks passed")
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1 if not _failures.is_empty() else 0)
