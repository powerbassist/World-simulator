extends SceneTree

## The deal's two missing objects (docs/audiences-model.md section 14): a chief who comes
## about a closing plant, and a regional figure who wants a development fund.
##
##   - A CLOSURE BRINGS ITS CHIEF, in a place of their own: never counted against the
##     domestic lane, with no money on the table, and only with days the plant will still
##     be there for.
##   - A REQUEST THE EVENTS OVERTOOK IS NOT A REFUSAL. The plant landed, or the player
##     answered it on the Industry tab: the request closes unpriced, its day given back.
##   - GRANT IS THE RESCUE, THE SMALLER GRANT THE BUYER. Neither writes a word, so "promise
##     a date" is not on offer, and no minister can answer for either.
##   - region:<id> IS SERVED WHILE A FUND IS OPEN THERE: a discrete holding, charged once
##     when it turns, and asked as a dated word.

const DataLoader = preload("res://src/core/data_loader.gd")
const AudienceView = preload("res://src/ui/audience_view.gd")
const GameState = preload("res://src/core/game_state.gd")
const Person = preload("res://src/core/person.gd")
const PeopleLoader = preload("res://src/core/loaders/people_loader.gd")
const Audiences = preload("res://src/sim/audiences.gd")
const AudienceLane = preload("res://src/sim/audience_lane.gd")
const AK = preload("res://src/sim/audience_constants.gd")
const Calendar = preload("res://src/sim/calendar.gd")
const CalK = preload("res://src/sim/calendar_constants.gd")
const Characters = preload("res://src/sim/characters.gd")
const CK = preload("res://src/sim/character_act_constants.gd")
const Closures = preload("res://src/sim/closures.gd")
const CloK = preload("res://src/sim/closures_constants.gd")
const Companies = preload("res://src/sim/companies.gd")
const Cycle = preload("res://src/sim/cycle.gd")
const Deal = preload("res://src/sim/deal.gd")
const Delegation = preload("res://src/sim/delegation.gd")
const LeverOdds = preload("res://src/sim/lever_odds.gd")
const Levers = preload("res://src/sim/levers.gd")
const LK = preload("res://src/sim/lever_constants.gd")
const Offers = preload("res://src/sim/offers.gd")
const AudienceTriggers = preload("res://src/sim/audience_triggers.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const WantTerms = preload("res://src/sim/want_terms.gd")
const President = preload("res://src/sim/president.gd")
const RegionFunds = preload("res://src/sim/region_funds.gd")
const PersonCard = preload("res://src/ui/person_card.gd")
const LeverWords = preload("res://src/ui/lever_words.gd")

const PLAYER := "FRA"
const METERS := {"press_freedom": 50.0, "judicial_independence": 50.0, "grievance": 30.0}
const REGION := "FR1"

var _failures: Array[String] = []
var _loader


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty():
		_fail("data did not load cleanly: %s" % [_loader.errors])
		_finish()
		return

	_check_a_closure_brings_its_chief_once()
	_check_a_chief_is_outside_the_domestic_lane()
	_check_a_chief_is_offered_only_days_before_the_plant_lands()
	_check_only_a_chief_loses_the_deadline_month()
	_check_a_closure_that_lands_closes_the_request_unpriced()
	_check_a_closure_answered_elsewhere_closes_the_request_and_frees_its_day()
	_check_a_chief_refused_is_priced_as_a_refusal()
	_check_a_ministers_word_on_a_plant_is_judged_on_the_plant()
	_check_a_chief_brings_no_money_even_when_the_draw_would()
	_check_no_minister_can_answer_for_a_firm_or_a_region()
	_check_a_meter_want_reads_in_words()
	_check_grant_is_the_rescue_and_writes_no_word()
	_check_a_bargain_won_is_the_buyer_and_writes_no_word()
	_check_a_promise_is_not_an_approach_on_a_firm()
	_check_grant_is_closed_once_the_plant_is_past_answering()
	_check_a_bargain_on_a_plant_answered_since_writes_nothing()

	_check_the_region_grammar()
	_check_the_loader_resolves_a_region()
	_check_a_region_is_served_while_a_fund_is_open()
	_check_a_region_denied_is_charged_once()
	_check_a_region_ask_is_a_dated_word_judged_on_the_fund()
	_check_a_want_served_while_its_request_waits_closes_it_unpriced()
	_check_a_holding_refused_asks_again_only_after_it_turns()
	_check_a_held_audience_walked_out_of_stays_a_no_show()
	_check_a_standing_want_refused_still_asks()
	_check_a_refusal_of_no_held_want_leaves_no_mark()
	_check_the_card_names_both_objects()
	_finish()


# --- The chief --------------------------------------------------------------------------

func _check_a_closure_brings_its_chief_once() -> void:
	var f := _announced()
	var arrived := _tick_audiences(f)
	var row := _chief_row(f)
	if row.is_empty():
		_fail("a closure announced brought no request from %s, arrived %s" % [f["chief"], arrived])
		return
	if String(row["object"]) != "firm:%s" % f["company_id"] or String(row["stance"]) != "want":
		_fail("the chief asks about the wrong thing: %s" % [row])
	if not AudienceTriggers.chiefs(f["ns"], _loader, _now(f) + 1).is_empty():
		_fail("a closure announced last month still invites its chief")
	if int(row["deadline_month"]) != int(f["closure"]["due"]):
		_fail("the request's window (%d) is not the closure's due month (%d)" % [int(row["deadline_month"]), int(f["closure"]["due"])])
	if not (row["offer"] as Dictionary).is_empty():
		_fail("a chief's plea carried money: %s" % [row["offer"]])
	_month(f)
	_tick_audiences(f)
	if _chief_rows(f) != 1:
		_fail("the chief asked %d times about one closure" % _chief_rows(f))


func _check_a_chief_is_outside_the_domestic_lane() -> void:
	var f := _announced()
	_tick_audiences(f)
	var ns = f["ns"]
	if _chief_row(f).is_empty():
		_fail("no chief's request to read the lane against")
		return
	var domestic := 0
	for row in ns.audience_requests:
		if AK.OPEN.has(String(row["status"])) and not String(row["object"]).begins_with("firm:"):
			domestic += 1
	if AudienceLane.open_count(ns, true) != domestic:
		_fail("the domestic lane reads %d, its own requests are %d" % [AudienceLane.open_count(ns, true), domestic])


func _check_a_chief_is_offered_only_days_before_the_plant_lands() -> void:
	var f := _announced()
	_tick_audiences(f)
	var due := int(f["closure"]["due"])
	var dates: Array = Audiences.offered_dates(f["state"], f["ns"], String(_chief_row(f).get("id", "")))
	if dates.is_empty():
		_fail("the chief offered no day at all")
	for d in dates:
		if int(d["year"]) * 12 + int(d["month"]) >= due:
			_fail("a day offered after the plant lands: %s, due %d" % [d, due])


## Any free day to the deadline month books ("Fin du mois limite", 2026-11-20), so an ordinary
## request reaches it on every seed; the seed loop is kept from when the days were drawn.
func _check_only_a_chief_loses_the_deadline_month() -> void:
	var state = _state()
	var ns = state.player()
	var leader := String(_loader.nations[PLAYER].leader_person_id)
	var asked := {}
	for person in _loader.people.get(PLAYER, []):
		if String(person.id) != leader and not person.wants.is_empty():
			asked = Audiences.invite(state, ns, _loader, String(person.id), String(person.wants[0]["object"]), String(person.wants[0]["stance"]))
			break
	if not bool(asked.get("ok", false)):
		_fail("no ordinary request to read: %s" % [asked])
		return
	var deadline := int(asked["request"]["deadline_month"])
	# Any free day to the deadline month's end (#431): the window draws nothing, so one read
	# answers it (#431 R12: it looped 199 seeds).
	var reached := false
	for d in Audiences.offered_dates(state, ns, String(asked["request"]["id"])):
		reached = reached or int(d["year"]) * 12 + int(d["month"]) == deadline
	if not reached:
		_fail("an ordinary request is never offered a day in its deadline month")


func _check_a_closure_that_lands_closes_the_request_unpriced() -> void:
	# Read off the tick itself: in the other order the request lapses, priced, as the plant lands.
	if WorldMonth.STEPS.find("Closures") >= WorldMonth.STEPS.find("Audiences"):
		_fail("the month runs Audiences before Closures")
	var f := _announced()
	_tick_audiences(f)
	var before := _prices(f)
	_month(f)
	_month(f)
	Closures.tick_month(f["state"], _loader)
	if String(f["closure"]["status"]) == "announced":
		_fail("the closure did not land at its due month, so this check reads nothing")
	var out: Dictionary = Audiences.tick_month(f["state"], _loader, METERS)
	var row := _chief_row(f)
	if String(row.get("status", "")) != AK.STATUS_OVERTAKEN:
		_fail("a request the plant's landing overtook reads '%s'" % row.get("status", ""))
	for lapsed in out["lapsed"]:
		if String(lapsed["person_id"]) == f["chief"]:
			_fail("an overtaken request was reported as lapsed")
	if _prices(f) != before:
		_fail("an overtaken request was priced: %s to %s" % [before, _prices(f)])


func _check_a_closure_answered_elsewhere_closes_the_request_and_frees_its_day() -> void:
	var f := _announced()
	_tick_audiences(f)
	var row := _booked(f)
	if row.is_empty():
		return
	var before := _prices(f)
	var answered: Dictionary = Closures.answer(f["state"], f["ns"], _loader, String(f["closure"]["id"]), "rescue")
	if not bool(answered["ok"]):
		_fail("the rescue was refused: %s" % [answered])
	_tick_audiences(f)
	if String(row["status"]) != AK.STATUS_OVERTAKEN:
		_fail("answered on the Industry tab, the request reads '%s'" % row["status"])
	for entry in Calendar.booked(f["state"]):
		if String(entry.get("kind", "")) == CalK.KIND_AUDIENCE and String(entry.get("action_id", "")) == String(row["id"]):
			_fail("the overtaken audience kept its day in the diary")
	if _prices(f) != before:
		_fail("a request overtaken by the player's own answer was priced")


func _check_a_chief_refused_is_priced_as_a_refusal() -> void:
	var f := _announced()
	_tick_audiences(f)
	var before := _prices(f)
	var refused: Dictionary = Audiences.decline(f["state"], f["ns"], _loader, String(_chief_row(f)["id"]))
	if not bool(refused.get("ok", false)) or String(_chief_row(f)["status"]) != AK.STATUS_DECLINED:
		_fail("the chief could not be refused: %s" % [refused])
	if float(_prices(f)["grudge"]) <= float(before["grudge"]):
		_fail("refusing a chief to their face cost nothing")


## The hint says a minister cannot answer for a plant, so the word is worth the plant: a word
## judged void would make Delegate the cheap way to be rid of a chief.
func _check_a_ministers_word_on_a_plant_is_judged_on_the_plant() -> void:
	# What became of the plant, and the verdict: kept only if it was rescued or sold. A buyer
	# still being looked for at the date has saved nothing yet.
	for pair in [["close", "broken"], ["rescue", "kept"], ["buyer", "broken"], ["sold", "kept"]]:
		var f := _announced()
		_tick_audiences(f)
		var delegated: Dictionary = Audiences.delegate(f["state"], f["ns"], _loader, String(_chief_row(f)["id"]))
		if not bool(delegated.get("ok", false)):
			_fail("the chief's request could not be delegated: %s" % [delegated])
			continue
		Closures.answer(f["state"], f["ns"], _loader, String(f["closure"]["id"]), "buyer" if pair[0] == "sold" else String(pair[0]))
		if pair[0] == "sold":
			f["closure"]["status"] = "sold"
		var due := int(President.commitments_with(f["ns"], f["chief"])[0]["due_month"])
		f["state"].year = floori((due - 1) / 12.0)
		f["state"].month = due - int(f["state"].year) * 12
		var judged: Dictionary = Levers.tick_month(f["state"], _loader, METERS)
		if (judged[pair[1]] as Array).size() != 1:
			_fail("a minister's word on a plant answered '%s' should be %s: %s" % [pair[0], pair[1], judged])


func _check_a_chief_brings_no_money_even_when_the_draw_would() -> void:
	var f := _announced()
	var person = _loader.person_by_id[f["chief"]]
	var tempted := false
	for s in range(1, 2000):
		f["ns"].draw_seed = s
		if not Offers.offer_for(f["ns"], person, _now(f)).is_empty():
			tempted = true
			break
	if not tempted:
		_fail("no seed tempts %s, so this check reads nothing" % f["chief"])
		return
	_tick_audiences(f)
	if not (_chief_row(f).get("offer", {}) as Dictionary).is_empty():
		_fail("a chief's plea carried money: %s" % [_chief_row(f)["offer"]])


func _check_no_minister_can_answer_for_a_firm_or_a_region() -> void:
	for object in ["firm:FRA_x", "region:%s" % REGION]:
		if Delegation.impossible(object, "want") == "":
			_fail("a minister can deliver %s" % object)
		if LeverWords.delegate_hint({"why": Delegation.impossible(object, "want"), "chance": 0.0}).begins_with("A minister gives"):
			_fail("the card has no reason for %s" % object)


func _check_grant_is_the_rescue_and_writes_no_word() -> void:
	var f := _held_chief()
	if f.is_empty():
		return
	var ask: Dictionary = f["session"]["ask"]
	if String(ask["kind"]) != "firm" or String(ask["closure_id"]) != String(f["closure"]["id"]):
		_fail("the chief's ask is not the plant: %s" % [ask])
	if float((ask.get("rescue", {}) as Dictionary).get("total_eur_bn", 0.0)) <= 0.0 or not ask.has("buyer"):
		_fail("the ask does not carry the two prices the card shows: %s" % [ask])
	var card: Dictionary = Deal.answers(f["state"], f["ns"], _loader, f["session"])
	if not bool(card["grant"]["ok"]):
		_fail("Grant is closed on an open closure: %s" % [card["grant"]])
	var done: Dictionary = Deal.grant(f["state"], f["ns"], _loader, f["session"])
	if not bool(done.get("ok", false)):
		_fail("Grant failed: %s" % [done])
		return
	if String(f["closure"]["status"]) != "rescuing":
		_fail("Grant did not rescue the plant, status '%s'" % f["closure"]["status"])
	if not President.commitments(f["ns"]).is_empty():
		_fail("a rescue paid now wrote a word: %s" % [President.commitments(f["ns"])])
	if not President.keeps_silent(f["ns"], f["chief"]):
		_fail("the chief, with no party, gives silence for it")


func _check_a_bargain_won_is_the_buyer_and_writes_no_word() -> void:
	var f := _held_chief()
	if f.is_empty():
		return
	_seed_for(f, "argue", true)
	var done: Dictionary = Deal.bargain(f["state"], f["ns"], _loader, f["session"], "argue")
	if not bool(done.get("success", false)):
		_fail("the staged win did not win: %s" % [done])
		return
	if String(f["closure"]["status"]) != "searching" or String(f["closure"]["answer"]) != "buyer":
		_fail("a bargain won did not start the buyer's search: %s" % [f["closure"]])
	if not President.commitments(f["ns"]).is_empty():
		_fail("the smaller grant wrote a word: %s" % [President.commitments(f["ns"])])


func _check_a_promise_is_not_an_approach_on_a_firm() -> void:
	var f := _held_chief()
	if f.is_empty():
		return
	var offered: Array = Deal.answers(f["state"], f["ns"], _loader, f["session"])["bargain"]["approaches"]
	if offered.is_empty():
		_fail("no approach offered at all")
	for row in offered:
		if String(row["lever"]) == "promise_date":
			_fail("a dated promise is offered on a plant paid for now")
	if bool(Deal.bargain(f["state"], f["ns"], _loader, f["session"], "promise_date", {"month": _now(f) + 6}).get("ok", false)):
		_fail("the command took a dated promise on a plant")


func _check_grant_is_closed_once_the_plant_is_past_answering() -> void:
	var f := _held_chief()
	if f.is_empty():
		return
	Closures.answer(f["state"], f["ns"], _loader, String(f["closure"]["id"]), "close")
	var ask: Dictionary = Deal.ask_of(f["state"], f["ns"], _loader, _chief_row(f))
	if String(ask.get("why_not", "")) == "":
		_fail("the ask has no reason once the plant is closed: %s" % [ask])
	f["session"]["ask"] = ask
	if bool(Deal.grant(f["state"], f["ns"], _loader, f["session"]).get("ok", false)):
		_fail("Grant went through on a closed plant")


## The tier review's B1: the ask is read at the audience's open, and the plant answered from
## the Industry card since (the session's ask left as it was). A won roll used to strike the
## chief's silence for a plant no longer waiting, the player paying nothing; the bargain is
## refused before the roll, as Grant is, and writes nothing.
func _check_a_bargain_on_a_plant_answered_since_writes_nothing() -> void:
	var f := _held_chief()
	if f.is_empty():
		return
	Closures.answer(f["state"], f["ns"], _loader, String(f["closure"]["id"]), "close")
	_seed_for(f, "argue", true)
	var attempts := int(f["session"]["attempts_left"])
	var before := _prices(f)
	var done: Dictionary = Deal.bargain(f["state"], f["ns"], _loader, f["session"], "argue")
	if bool(done.get("ok", false)) or bool(done.get("success", false)):
		_fail("a bargain went through on a plant answered since the audience opened: %s" % [done])
	if int(f["session"]["attempts_left"]) != attempts or _prices(f) != before:
		_fail("a refused bargain spent something: attempts %d -> %d, %s -> %s" % [
			attempts, int(f["session"]["attempts_left"]), before, _prices(f)])
	if President.keeps_silent(f["ns"], f["chief"]) or not President.commitments(f["ns"]).is_empty():
		_fail("a refused bargain struck the chief's silence or a word")
	if String(f["closure"]["answer"]) != "close":
		_fail("a refused bargain re-answered the plant: %s" % [f["closure"]])
	if bool(Deal.grant(f["state"], f["ns"], _loader, f["session"]).get("ok", false)):
		_fail("Grant went through on the open session's stale ask")


# --- The region --------------------------------------------------------------------------

func _check_the_region_grammar() -> void:
	var errors: Array[String] = []
	var p = Person.from_dict({"id": "X_a", "name": "A", "wants": [{"object": "region:%s" % REGION, "stance": "want"}]}, 0, "t.json", errors)
	if not errors.is_empty() or p.wants.size() != 1:
		_fail("a region want did not load: %s" % [errors])
	for stance in ["oppose", "sponsor"]:
		var refused: Array[String] = []
		Person.from_dict({"id": "X_a", "name": "A", "wants": [{"object": "region:%s" % REGION, "stance": stance}]}, 0, "t.json", refused)
		if refused.is_empty():
			_fail("a region want took the stance '%s'" % stance)


func _check_the_loader_resolves_a_region() -> void:
	var before: int = _loader.errors.size()
	PeopleLoader.resolve_want(_loader, {"object": "region:%s" % REGION}, PLAYER, "X_a", {}, {})
	if _loader.errors.size() != before:
		_fail("a real region was refused: %s" % [_loader.errors])
	for bad in ["region:NOWHERE", "region:DE1"]:
		PeopleLoader.resolve_want(_loader, {"object": bad}, PLAYER, "X_a", {}, {})
		if _loader.errors.size() == before:
			_fail("the loader took %s for France" % bad)
		_loader.errors.resize(before)


func _check_a_region_is_served_while_a_fund_is_open() -> void:
	var state = _state()
	var ns = state.player()
	var person = _person_with_region_want()
	var want: Dictionary = person.wants[person.wants.size() - 1]
	if Characters.want_served(ns, person, want, METERS, {}):
		_fail("a region with no fund reads served")
	var id := _open_fund(state, ns)
	if not Characters.want_served(ns, person, want, METERS, {}):
		_fail("a region with an open fund reads unserved")
	RegionFunds.stop(state, ns, id)
	if Characters.want_served(ns, person, want, METERS, {}):
		_fail("a stopped fund still serves the region")
	person.wants.pop_back()


## A fund is a holding, not a level the government keeps up month by month, so a figure
## is charged when it goes, not for every month after: the office want's rule.
func _check_a_region_denied_is_charged_once() -> void:
	var state = _state()
	var ns = state.player()
	var person = _person_with_region_want()
	var id := _open_fund(state, ns)
	Characters._settle_wants(ns, person, METERS, {})
	RegionFunds.stop(state, ns, id)
	var start := float(ns.person_grudges.get(person.id, 0.0))
	Characters._settle_wants(ns, person, METERS, {})
	var after_turn := float(ns.person_grudges.get(person.id, 0.0))
	if after_turn <= start:
		_fail("the fund stopped and nothing was charged")
	Characters._settle_wants(ns, person, METERS, {})
	if not is_equal_approx(float(ns.person_grudges.get(person.id, 0.0)), after_turn):
		_fail("a stopped fund is billed every month")
	person.wants.pop_back()


func _check_a_region_ask_is_a_dated_word_judged_on_the_fund() -> void:
	var state = _state()
	var ns = state.player()
	var person = _person_with_region_want()
	var object := "region:%s" % REGION
	var f := {"state": state}
	var ask: Dictionary = Deal.ask_of(state, ns, _loader, {"object": object, "stance": "want", "person_id": String(person.id)})
	if String(ask["kind"]) != "word" or int(ask["due_month"]) != _now(f) + int(Deal.K.WORD_MONTHS):
		_fail("a region's ask is a dated word, got %s" % [ask])
	if not President.commit(state, ns, _loader, "promise", String(person.id), object, _now(f) + 1):
		_fail("the word was not written")
	_open_fund(state, ns)
	_month(f)
	var judged: Dictionary = Levers.tick_month(state, _loader, METERS)
	if (judged["kept"] as Array).size() != 1:
		_fail("a word on a region with a fund open was not kept: %s" % [judged])
	person.wants.pop_back()


## Gameplay's read of #351, follow-up 2 (the parent's card): a request whose want the player
## served while it waited (the fund opened on the Regions screen, the card left unanswered)
## closes as `overtaken`, unpriced, as a chief's does, and frees its day; one still unserved
## lapses at a decline's price, as before.
func _check_a_want_served_while_its_request_waits_closes_it_unpriced() -> void:
	for served in [true, false]:
		for booked in [false, true]:
			var state = _state()
			var ns = state.player()
			var person = _person_with_region_want()
			var f := {"state": state}
			var arrived := []
			Audiences._arrive(ns, person, person.wants[person.wants.size() - 1], _now(f), arrived)
			var row: Dictionary = ns.audience_requests[ns.audience_requests.size() - 1]
			if booked:
				for d in Audiences.offered_dates(state, ns, String(row["id"])):
					if bool(d["free"]) and bool(Audiences.book(state, ns, _loader, String(row["id"]), d)["ok"]):
						break
				if String(row["status"]) != AK.STATUS_BOOKED:
					_fail("served: the request could not be booked")
			if served:
				_open_fund(state, ns)
			var pid := String(person.id)
			var before := [float(ns.person_grudges.get(pid, 0.0)), float(ns.person_loyalty.get(pid, 0.0)), President.rapport(ns, pid)]
			var out := {"lapsed": []}
			while String(row["status"]) in [AK.STATUS_PENDING, AK.STATUS_BOOKED] and _now(f) < int(row["deadline_month"]) + 3:
				_month(f)
				out = Audiences.tick_month(state, _loader, METERS)
			var after := [float(ns.person_grudges.get(pid, 0.0)), float(ns.person_loyalty.get(pid, 0.0)), President.rapport(ns, pid)]
			var label := "%s, %s" % ["served" if served else "unserved", "booked" if booked else "pending"]
			if served:
				if String(row["status"]) != AK.STATUS_OVERTAKEN:
					_fail("%s: the request reads '%s', not overtaken" % [label, row["status"]])
				# Closed at its lapse, not the month the want was served (QA's M3 on #357).
				var date: Dictionary = row.get("date", {})
				var lapse := int(date.get("year", 0)) * 12 + int(date.get("month", 0)) + 1 if booked else int(row["deadline_month"])
				if int(row["resolved_month"]) < lapse:
					_fail("%s: closed at %d, before its lapse at %d" % [label, int(row["resolved_month"]), lapse])
				if after != before:
					_fail("%s: a request whose want was served was priced: %s to %s" % [label, before, after])
				for entry in Calendar.booked(state):
					if String(entry.get("kind", "")) == CalK.KIND_AUDIENCE and String(entry.get("action_id", "")) == String(row["id"]):
						_fail("%s: the overtaken audience kept its day" % label)
			else:
				if String(row["status"]) != AK.STATUS_LAPSED or float(after[0]) <= float(before[0]):
					_fail("%s: the request reads '%s', grudge %s to %s: an unserved lapse must still cost" % [label, row["status"], before[0], after[0]])
			person.wants.pop_back()


## The author's rule (d) (Gameplay's card A2, 2026-11-14): a HOLDING want (an office, a
## region's fund) asks once; refused -- declined, lapsed, a no-show -- its figure asks no more
## about that object until it turns (served, then no longer). A standing want is untouched.
func _check_a_holding_refused_asks_again_only_after_it_turns() -> void:
	for how in ["decline", "lapse", "noshow"]:
		var state = _state()
		var ns = state.player()
		var person = _person_with_region_want()
		var want: Dictionary = person.wants[person.wants.size() - 1]
		var f := {"state": state}
		var object := String(want["object"])
		if not _asks_about(ns, person, object):
			_fail("%s: premise, the region is not among what the figure would ask" % how)
		Audiences._arrive(ns, person, want, _now(f), [])
		var row: Dictionary = ns.audience_requests[ns.audience_requests.size() - 1]
		if how == "decline":
			Audiences.decline(state, ns, _loader, String(row["id"]))
		elif how == "noshow":
			for d in Audiences.offered_dates(state, ns, String(row["id"])):
				if bool(d["free"]) and bool(Audiences.book(state, ns, _loader, String(row["id"]), d)["ok"]):
					break
			if String(row["status"]) != AK.STATUS_BOOKED:
				_fail("noshow: premise, the request could not be booked")
			while String(row["status"]) == AK.STATUS_BOOKED:
				_month(f)
				Audiences.tick_month(state, _loader, METERS)
		else:
			while String(row["status"]) == AK.STATUS_PENDING:
				_month(f)
				Audiences.tick_month(state, _loader, METERS)
		if not WantTerms.refused(ns, String(person.id), object):
			_fail("%s: a refused region ask left no mark" % how)
		if _asks_about(ns, person, object):
			_fail("%s: the figure would ask about the refused region again" % how)
		# The mark rides the save in the want register; absent (an older save) reads "not refused".
		var loaded = GameState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
		if not WantTerms.refused(loaded.player(), String(person.id), object):
			_fail("%s: the refusal mark did not survive the save" % how)
		# The object turns: the fund opens (served, the mark goes), then ends.
		var id := _open_fund(state, ns)
		Characters._settle_wants(ns, person, METERS, {})
		if WantTerms.refused(ns, String(person.id), object):
			_fail("%s: a region served kept its refusal mark" % how)
		RegionFunds.stop(state, ns, id)
		Characters._settle_wants(ns, person, METERS, {})
		if not _asks_about(ns, person, object):
			_fail("%s: once the fund ended, the figure would still not ask" % how)
		person.wants.pop_back()


func _check_a_standing_want_refused_still_asks() -> void:
	var state = _state()
	var ns = state.player()
	var leader := String(_loader.nations[PLAYER].leader_person_id)
	var person = null
	for p in _loader.people.get(PLAYER, []):
		if String(p.id) != leader:
			person = p
			break
	var want := {"object": "meter:grievance", "stance": "oppose"}
	person.wants.append(want)
	Audiences._arrive(ns, person, want, int(state.year) * 12 + int(state.month), [])
	Audiences.decline(state, ns, _loader, String(ns.audience_requests[ns.audience_requests.size() - 1]["id"]))
	if WantTerms.refused(ns, String(person.id), "meter:grievance"):
		_fail("standing: a refused meter want was marked")
	person.wants.pop_back()


## A refusal of an object the person holds no want for (a chief's plant here) leaves no mark:
## nothing could ever clear it.
func _check_a_refusal_of_no_held_want_leaves_no_mark() -> void:
	var state = _state()
	var ns = state.player()
	var person = _person_with_region_want()
	person.wants.pop_back()
	var object := "firm:%s" % String(Companies.majors_of(_loader, PLAYER)[0].id)
	Audiences._arrive(ns, person, {"object": object, "stance": "want"}, int(state.year) * 12 + int(state.month), [])
	Audiences.decline(state, ns, _loader, String(ns.audience_requests[ns.audience_requests.size() - 1]["id"]))
	if WantTerms.refused(ns, String(person.id), object):
		_fail("a refusal of an object the person holds no want for was marked")


## QA's M1 on #357: an audience the player opened (held) and walked out of stays a priced
## no-show even when its want is served by then; the served close is for a request never
## answered.
func _check_a_held_audience_walked_out_of_stays_a_no_show() -> void:
	var state = _state()
	var ns = state.player()
	var person = _person_with_region_want()
	var f := {"state": state}
	Audiences._arrive(ns, person, person.wants[person.wants.size() - 1], _now(f), [])
	var row: Dictionary = ns.audience_requests[ns.audience_requests.size() - 1]
	for d in Audiences.offered_dates(state, ns, String(row["id"])):
		if bool(d["free"]) and bool(Audiences.book(state, ns, _loader, String(row["id"]), d)["ok"]):
			break
	if not bool(Audiences.hold(state, ns, _loader, String(row["id"])).get("ok", false)):
		_fail("held: premise, the audience could not be held")
		person.wants.pop_back()
		return
	_open_fund(state, ns)
	var pid := String(person.id)
	var before := float(ns.person_grudges.get(pid, 0.0))
	while String(row["status"]) == AK.STATUS_HELD and _now(f) < int(row["deadline_month"]) + 3:
		_month(f)
		Audiences.tick_month(state, _loader, METERS)
	if String(row["status"]) != AK.STATUS_LAPSED or float(ns.person_grudges.get(pid, 0.0)) <= before:
		_fail("held: an audience walked out of reads '%s', grudge %s to %s: it must stay a priced no-show" % [
			row["status"], before, ns.person_grudges.get(pid, 0.0)])
	person.wants.pop_back()


## Whether `object` is among the wants the figure may ask about now: Audiences' own pick, with
## every earlier unserved want of the figure set aside, then the list put back exactly.
func _asks_about(ns, person, object: String) -> bool:
	var original: Array = person.wants.duplicate()
	var found := false
	while true:
		var want: Dictionary = Audiences._unserved(ns, person, METERS, {})
		if want.is_empty():
			break
		if String(want["object"]) == object:
			found = true
			break
		person.wants.erase(want)
	person.wants.clear()
	person.wants.append_array(original)
	return found


func _check_the_card_names_both_objects() -> void:
	var ns = _state().player()
	var company_id := String(Companies.majors_of(_loader, PLAYER)[0].id)
	for object in ["region:%s" % REGION, "firm:%s" % company_id]:
		var text: String = PersonCard.object_text(_loader, ns, object, {})
		# Read in the person's own voice too ("I want ..."), so never "their".
		if text == "" or text.contains(":") or text.contains(REGION) or text.contains(company_id) or text.begins_with("their"):
			_fail("the card shows a raw object for %s: '%s'" % [object, text])


## A meter want in words, at the person's own threshold: a row that carries only their id
## reads the same, and a row with neither never prints a figure it does not have.
func _check_a_meter_want_reads_in_words() -> void:
	var state = _state()
	var ns = state.player()
	var seen := 0
	for pid in _loader.person_by_id:
		for want in _loader.person_by_id[pid].wants:
			var object := String(want["object"])
			if not object.begins_with("meter:"):
				continue
			seen += 1
			var own: String = PersonCard.object_text(_loader, ns, object, want)
			var by_id: String = PersonCard.object_text(_loader, ns, object, {"person_id": pid})
			var bare: String = PersonCard.object_text(_loader, ns, object, {})
			var figure := "%.1f" % absf(float(want.get("below", want.get("above", 0.0))))
			if own != by_id or own.contains("_") or own.contains("grievance") or (figure != "0.0" and not own.contains(figure)) \
					or (figure == "0.0" and own.contains("0.0")):
				_fail("%s: %s reads '%s', by id '%s'" % [pid, object, own, by_id])
			if bare.contains("_") or bare.contains("0"):
				_fail("%s with no threshold prints a figure: '%s'" % [object, bare])
	if seen == 0:
		_fail("no meter want in the data: the check read nothing")
	# Asked for where it stands, each meter says the figure the sim judges (WorldMonth.character_meters), signed for
	# the two that are a distance from the start.
	ns.unrest_pct = 23.4
	ns.press_freedom = 0.06
	ns.judicial_independence = ns.start_judicial_independence - 0.12
	for pair in [["grievance", "(now 23.4%)"], ["press_freedom", "(now +0.06)"], ["judicial_independence", "(now \u22120.12)"]]:
		var text: String = PersonCard.object_text(_loader, ns, "meter:%s" % pair[0], {}, true)
		if not text.ends_with(" " + pair[1]):
			_fail("%s asked for where it stands reads '%s', not '... %s'" % [pair[0], text, pair[1]])
	# A distance that prints as 0.0 is the starting level, from either side.
	var level: String = PersonCard.object_text(_loader, ns, "meter:press_freedom", {"above": 0.0})
	for near in [0.04, -0.04]:
		var read: String = PersonCard.object_text(_loader, ns, "meter:press_freedom", {"above": near})
		if read != level:
			_fail("a distance of %s reads '%s', not '%s'" % [near, read, level])
	# Under the start is a floor to hold: "less than 0.1 below" read as asking for the drop.
	for meter in ["press_freedom", "judicial_independence"]:
		var under: String = PersonCard.object_text(_loader, ns, "meter:%s" % meter, {"above": -0.1})
		var floor_words := "a floor 0.1 under the starting level of %s" % meter.replace("_", " ")
		if under != floor_words:
			_fail("a distance under the start reads '%s', not '%s'" % [under, floor_words])
	# Over the start is a rise to win: "more than 0.2 above" read as if it were there already.
	for meter in ["press_freedom", "judicial_independence"]:
		var over: String = PersonCard.object_text(_loader, ns, "meter:%s" % meter, {"above": 0.2})
		var rise := "a rise of more than 0.2 in %s" % meter.replace("_", " ")
		if over != rise:
			_fail("a distance over the start reads '%s', not '%s'" % [over, rise])
	# The gossip tooltip says the tied face's own level.
	var tips := 0
	for pid in _loader.person_by_id:
		if tips >= 3:
			break
		for line in AudienceView._talk(state, ns, _loader, {"person_id": pid}):
			for face in line["people"]:
				for want in _loader.person_by_id[face["id"]].wants:
					var object := String(want["object"])
					if object.begins_with("meter:") and String(face["tip"]).contains(PersonCard.object_text(_loader, ns, object, {})):
						tips += 1
						if not String(face["tip"]).contains(PersonCard.object_text(_loader, ns, object, want)):
							_fail("%s's tie tooltip names no level: '%s'" % [face["id"], face["tip"]])
	if tips == 0:
		_fail("no gossip tie on a meter: the tooltip check read nothing")


# --- Fixtures ----------------------------------------------------------------------------

func _state():
	var state = GameState.new_game(_loader, PLAYER)
	state.year = 2026
	state.month = 3
	state.day = 1
	return state


## A closure staged on the first major, through the machine's own announcement.
func _announced() -> Dictionary:
	var state = _state()
	var ns = state.player()
	var company = null
	for c in Companies.majors_of(_loader, PLAYER):
		if Companies.share_of_company(ns, c) > 0.0:
			company = c
			break
	var f := {"state": state, "ns": ns, "company_id": String(company.id), "chief": String(company.chief_id)}
	Closures._announce(ns, company, ns.companies[company.id], 0.1, _loader.closure_rule, _now(f))
	f["closure"] = ns.companies[company.id]["closure"]
	return f


func _tick_audiences(f: Dictionary) -> Array:
	return Audiences.tick_month(f["state"], _loader, METERS)["arrived"]


func _chief_row(f: Dictionary) -> Dictionary:
	for row in f["ns"].audience_requests:
		if String(row["person_id"]) == f["chief"]:
			return row
	return {}


func _chief_rows(f: Dictionary) -> int:
	var n := 0
	for row in f["ns"].audience_requests:
		n += 1 if String(row["person_id"]) == f["chief"] else 0
	return n


## The chief's request, booked on a free day it offers.
func _booked(f: Dictionary) -> Dictionary:
	var row := _chief_row(f)
	for d in Audiences.offered_dates(f["state"], f["ns"], String(row.get("id", ""))):
		if bool(d["free"]) and bool(Audiences.book(f["state"], f["ns"], _loader, String(row["id"]), d)["ok"]):
			return row
	_fail("the chief's request could not be booked")
	return {}


## The audience open on its day, the closure still waiting.
func _held_chief() -> Dictionary:
	var f := _announced()
	_tick_audiences(f)
	var row := _booked(f)
	if row.is_empty():
		return {}
	var date: Dictionary = row["date"]
	f["state"].year = int(date["year"])
	f["state"].month = int(date["month"])
	f["state"].day = int(date["day"])
	var session: Dictionary = Deal.open(f["state"], f["ns"], _loader, String(row["id"]))
	if session.is_empty():
		_fail("the chief's booked audience did not open")
		return {}
	f["session"] = session
	f["person_id"] = f["chief"]
	return f


## A loaded person carrying the region want; each check pops it again.
func _person_with_region_want():
	var leader := String(_loader.nations[PLAYER].leader_person_id)
	for person in _loader.people.get(PLAYER, []):
		if String(person.id) != leader:
			person.wants.append({"object": "region:%s" % REGION, "stance": "want"})
			return person
	return null


func _open_fund(state, ns) -> String:
	var rule: Dictionary = _loader.region_fund_rule
	var opened: Dictionary = RegionFunds.start(state, ns, _loader, REGION, float(rule["share_pct"][0]), int(rule["years"][1]))
	if not bool(opened.get("ok", false)):
		_fail("the fund did not open: %s" % [opened])
		return ""
	return String(opened["id"])


func _prices(f: Dictionary) -> Dictionary:
	var pid := String(f["chief"])
	return {"grudge": float(f["ns"].person_grudges.get(pid, 0.0)), "loyalty": float(f["ns"].person_loyalty.get(pid, 0.0)),
		"rapport": President.rapport(f["ns"], pid)}


## A draw seed under which this attempt's roll lands as `want`, read the way Levers rolls it.
func _seed_for(f: Dictionary, lever: String, want: bool) -> void:
	var ns = f["ns"]
	var session: Dictionary = f["session"]
	var p := LeverOdds.odds(_loader.person_by_id[f["person_id"]], lever, Levers.cell(f["state"], ns, _loader, session))
	var index := LK.ATTEMPTS - int(session["attempts_left"])
	for s in range(1, 2000):
		var roll := Cycle.unit_pair(String(session["request_id"]), Cycle.salted("%s:%s:%d" % [LK.SALT_ROLL, lever, index], s), _now(f))
		if (roll < p) == want:
			ns.draw_seed = s
			return
	_fail("no seed lands %s as %s" % [lever, want])


func _month(f: Dictionary) -> void:
	var state = f["state"]
	state.month += 1
	if state.month > 12:
		state.month = 1
		state.year += 1


func _now(f: Dictionary) -> int:
	return int(f["state"].year) * 12 + int(f["state"].month)


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_firm_region_asks: all checks passed")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: %s" % f)
		quit(1)
