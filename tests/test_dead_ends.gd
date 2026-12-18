extends SceneTree

## Headless test: godot --headless --script res://tests/test_dead_ends.gd
## Non-zero exit on any failure.
##
## V5.1-d1b, QA's pre-gate C items (qa-report.md, "PRE-GATE playthrough"):
##   - after "Call it off" the Legislature's header still read "PUT TO THE
##     COUNTRY": the verdict reads the referendum's own outcome once it is gone;
##   - the strip cut the programme's name ("THE THREE PER ..."): the reading is
##     captioned PROGRAMME, the name in its tip;
##   - the programme plate said "Your value: —" on day 1: a dash says nothing,
##     so the line is left out;
##   - "Re-elected on 25.1 % of the vote": the executive is the first-round
##     leader, and the sentence says so rather than reading like a majority;
##   - the Health lever moved 5.3 % of GDP in 38 px: a lever spans five points
##     either side of the committed value, re-centred at each commit;
##   - the Overview printed "-0.00" in red: a service delivery that rounds to
##     nothing is not a line.

const Num = preload("res://src/ui/num.gd")
const LawVerdict = preload("res://src/ui/law_verdict.gd")
const ProposalNote = preload("res://src/ui/proposal_note.gd")
const ResultTone = preload("res://src/ui/result_tone.gd")
const StripReadings = preload("res://src/ui/strip_readings.gd")
const GlossaryLive = preload("res://src/ui/glossary_live.gd")
const SocietyK = preload("res://src/sim/society_constants.gd")
const Elections = preload("res://src/sim/elections.gd")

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
	_check_called_off_is_not_put_to_the_country()
	_check_lapsed_referendum_is_not_a_refusal()
	_check_programme_caption()
	_check_no_dash_value()
	_check_executive_wording()
	_check_no_signed_zero_service()
	_finish()
	return true


func _check_called_off_is_not_put_to_the_country() -> void:
	var ns = _main._state.player()
	var result := {"law_id": "single_term_reform", "passed": true, "referendum_called": true}
	ns.last_referendum_result = {"law_id": "single_term_reform", "passed": false, "withdrawn": true}
	var word: String = LawVerdict.word(result, ns)
	if word == "PUT TO THE COUNTRY" or not word.contains("CALLED OFF"):
		_fail("a referendum called off reads '%s'" % word)
	ns.last_referendum_result = {"law_id": "single_term_reform", "passed": true, "withdrawn": false}
	if not LawVerdict.word(result, ns).contains("CARRIED"):
		_fail("a referendum the country carried reads '%s'" % LawVerdict.word(result, ns))
	ns.last_referendum_result = {"law_id": "single_term_reform", "passed": false, "withdrawn": false}
	if not LawVerdict.word(result, ns).contains("REFUSED"):
		_fail("a referendum the country refused reads '%s'" % LawVerdict.word(result, ns))
	# QA on #69: the same law put to the country AGAIN while an older answer is on
	# record is in flight -- the old answer is not this vote's word.
	ns.referendum_pending = {"law_id": "single_term_reform"}
	if LawVerdict.word(result, ns) != "PUT TO THE COUNTRY":
		_fail("a vote still in flight reads its predecessor's outcome: '%s'" % LawVerdict.word(result, ns))
	ns.referendum_pending = {}
	ns.last_referendum_result = {}


## The tier review's B5: a referendum on a law the constitution no longer allows lapses
## (passed=false, lapsed=true, nothing charged). It is not the country's refusal: no
## "REFUSED", no BAD tone, no sting, and the inbox card says the law lapses.
func _check_lapsed_referendum_is_not_a_refusal() -> void:
	var ns = _main._state.player()
	var law := "single_term_reform"
	var result := {"law_id": law, "passed": true, "referendum_called": true}
	ns.last_referendum_result = {"law_id": law, "passed": false, "withdrawn": false, "lapsed": true}
	var word: String = LawVerdict.word(result, ns)
	if not word.contains("LAPSED") or word.contains("REFUSED"):
		_fail("a lapsed referendum reads '%s'" % word)
	if LawVerdict.tone(result, ns) != "":
		_fail("a lapsed referendum wears the tone '%s'" % LawVerdict.tone(result, ns))
	var inbox = _main._hud.inbox
	var before: int = inbox.notes().size()
	var known: Array = inbox.notes().map(func(n): return String(n["id"]))
	ProposalNote.card_referendum(_main, law)
	var notes: Array = inbox.notes()
	if notes.size() != before + 1:
		_fail("a lapsed referendum made %d cards, not one" % (notes.size() - before))
	else:
		var card: Dictionary = {}
		for note in notes:
			if String(note["id"]) not in known:
				card = note
		if String(card.get("body", "")).contains("Refused") or not String(card.get("body", "")).contains("lapses"):
			_fail("a lapsed referendum's card reads '%s'" % card.get("body", ""))
		if String(card.get("tag", "")) != "":
			_fail("a lapsed referendum's card wears the tag '%s'" % card["tag"])
	# Absent `lapsed` reads as before: a refusal.
	ns.last_referendum_result = {"law_id": law, "passed": false, "withdrawn": false}
	if not LawVerdict.word(result, ns).contains("REFUSED") or LawVerdict.tone(result, ns) != ResultTone.BAD:
		_fail("a refused referendum no longer reads as refused")
	ns.last_referendum_result = {}


func _check_programme_caption() -> void:
	var ns = _main._state.player()
	ns.programme.append({
		"entry_id": String(_main._loader.programme[0]["id"]), "chosen_term": int(ns.terms_served), "months_live": 0,
		"status": "active", "concluded_term": -1, "concluded_term_month": -1,
	})
	var r: Dictionary = StripReadings.read("programme", _main._state, _main._loader)
	if r.has("caption"):
		_fail("the programme reading is captioned with its name '%s', which the strip cuts" % r["caption"])
	ns.programme.pop_back()


func _check_no_dash_value() -> void:
	var value: String = GlossaryLive.value("programme_progress", _main._state, _main._loader)
	if value == "—":
		_fail("the programme plate's live value is a dash on a day with no programme")


## Read off the drawn plate (QA on #69: it grepped the source).
func _check_executive_wording() -> void:
	var ns = _main._state.player()
	var result: Dictionary = Elections.resolve_executive(ns, _main._loader.parties.get(ns.id, []), 2027, 5)
	result["incumbent_largest"] = true
	var panel = _main._election_panel
	panel.show_results([result])
	var text := _text_of(panel)
	if not text.contains("first in the vote with"):
		_fail("the executive verdict does not say the share was first in the vote: %s" % text)
	if text.contains("of the vote."):
		_fail("the executive verdict still reads as a share that carried the office")
	panel.hide()


func _check_no_signed_zero_service() -> void:
	var ns = _main._state.player()
	var key: String = SocietyK.QUALITY_KEYS[0]
	ns.service_quality[key] = float(ns.start_service_quality.get(key, 0.0)) - 0.001
	var panel = _main._overview_panel
	_main._windows.open("overview")
	panel.mark_dirty()
	panel._process(0.0)
	if _text_of(panel).replace(Num.MINUS, "-").contains("-0.00"):
		_fail("the Presidency page prints a signed zero: a delivery that rounds to nothing")
	ns.service_quality[key] = float(ns.start_service_quality.get(key, 0.0))
	_main._windows.close_all()


func _text_of(node: Node) -> String:
	var out := ""
	if node is Label:
		out += node.text + "\n"
	elif node is RichTextLabel:
		out += node.get_parsed_text() + "\n"
	for child in node.get_children():
		out += _text_of(child)
	return out


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_dead_ends: all checks passed")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1)
