extends SceneTree

## The decision-surface count -- what reaches the player, month by month, in a
## France run nobody plays. docs/design/decision-surfaces.md reads this table; it
## is kept because V5.2 adds requests and calls to the same inbox, and the
## interruption budget that note declares has to be re-measured then.
##
## Run isolated (AGENTS.md, "One Godot at a time"):
##   APPDATA="$(mktemp -d)" godot --headless --path . --script res://tools/decision_surfaces_probe.gd -- [--months=24] [--nation=FRA] [--json=PATH]
##
## The month is WorldMonth.tick_month()'s, with this probe's reads in the step
## hook, never a copy of the order (tests/test_world_month.gd fails a copy). No
## event is answered: every decision runs to its default, which is what a player
## who never opens the inbox gets.
##
## What it cannot see is the UI's half: which arrival pauses, which only cards,
## and the lapse guard are main.gd's reads of message_settings.gd. The probe
## records the inputs those reads take (severity, the interrupt flag, the answer
## window), and the note derives the surfaces from them at the default settings.
##
## V5.3-0, `--briefing` (docs/design/v5.3-0-readability.md section 5, bands RF4,
## RF1, RF2, RF9): the monthly briefing's run. Defaults to the four playable
## nations (`--nations=DEU,FRA,GBR,POL`), 120 months, and both regimes
## (`--regime=idle|active|both`):
##   idle    nothing answered, every default taken (the run above);
##   active  at each month's start the player answers every desk entry with its
##           first non-default choice and delegates every waiting request -- a
##           player who acts on everything, with no judgement in it.
## A run stops at a defeat: the game ends there.
##
## The holds are DERIVED here at the default settings, from the same registers
## main.gd reads (it cannot run headless), in the spec's hold order (2.2):
##   election   the month's election results (one panel);
##   briefing   never since G1 (the chief off the clock: his mark and caption do not
##              hold; the read the player opens is outside the budget) -- kept in the
##              table at 0 so a run shows it;
##   programme  Programme.available() at the boundary (the term-start offer);
##   interrupt  each interrupt-flagged arrival;
##   major      each arrival of severity 2 or more (it holds on arrival);
##   minor      each severity-1 entry in its last month (the lapse guard), once.
## A STOP is a boundary with any hold; its DISMISSALS are its holds. RF4 fails
## when fewer than 90 % of stops take at most 2, or when the holds outside the
## briefing break the 4 + 6 a year budget. Stingers (RF9's count) are the
## month's front page, a division's result and an election night.
##
## RF1, RF2 and RF9 read the game's own presentation rules, never a copy: the
## ranking (Priorities.rank, its memory handed back every month, the held set by
## Priorities.held_by_rule), the situation (Priorities.situation) and the music
## band (MusicBand.step, with Trends.months_to_vote for the campaign). Both files
## are Interface's (block 0 a) and are loaded at run time, so this probe parses
## before they exist; until they do those three print NOT MEASURED and do not pass.
##   RF1  every month (G1, "never a filler line"): at most 3 lines of as many kinds, no
##        standing read among real ones -- a quiet month is the vote alone, or none;
##   RF2  over the first 60 months, at most 25 % of months repeat last month's
##        three (kinds and subjects) and a mean overlap of at most 1.5 lines;
##        every month, a held surface holds a line, a dated line inside
##        Priorities' no-damping window is never damped, and no request lapses
##        unshown in its last month while a line was free for it (a line, a
##        "+N more", or the card's "Also due this month" footer, rank()'s
##        `also_due`, counts as shown); over the run, every kind rank() lists
##        as `qualified` appears in a line at least once;
##   RF9  bed changes at most once per 2 months on average, and the crisis bed
##        at the first briefing after a crisis (an interrupt or a severity-3
##        card) arrives.
## The briefing is ranked with main.gd's held set as derived above (passed as
## `held_events`), so RF2 measures the briefing RF4 counts.
## Exit code: 0 when every measured band passes, 1 when one fails.
##
## V5.3 a + b, `--density` (docs/design/v5.3-ab.md section 7, band B7): how often
## the player has something MEANINGFUL to decide. Same nations, months and regimes
## as `--briefing` (the active regime is `_act` unchanged, so the two modes measure
## the same player). At each boundary the probe lists the decisions offered and
## builds each answer's effects strip from the sim's own numbers; the rule (what is
## meaningful, the 3-month repeat, the band) is tools/density_count.gd's, pinned by
## tests/test_density_count.gd. The sources, all that exist on main (the spec's
## process stages, region warnings, polls on any measure, divisions open
## to an address and plant closures are not built yet, and count nothing here):
##   event      a desk entry: its arrival, and its last month (months_left <= 1,
##              the lapse guard); answers = its choices' authored effects;
##   request    an audience request: its arrival, and its last month while still
##              waiting (deadline_month - 1: it lapses in its deadline's tick); answers = book (when a day is free), delegate, decline, each
##              as the feeling bands the person lands in (request_landings.gd over the prices
##              Audiences pays: RECEIVED_RAPPORT, the delegation's snub and grudge
##              share, decline_price());
##   bid        a foreign bid on a major (the bid_month stamp, and the window's last
##              month); answers = let it lapse, and the bid verbs Companies.available
##              offers (block, allow), each as its authored bloc offsets;
##   failing    a major in its rescue window (the failed_month stamp, and the
##              window's last month); answers = let it fail, and the rescue verbs;
##   closure    a plant closure announced (src/sim/closures.gd; the month it is
##              announced, and its deadline month); answers = Closures.answers():
##              let it close (the rule's bloc offsets), seek a buyer (none), and
##              rescue the plant for its term (none) (V5.3 a), and the buyer's three
##              counters (Negotiate PR 2: a buyer search too); a buyer that came back
##              (offered) is asked again the month it returns; the active regime
##              answers an announcement by _closure_pick (the cheapest cost per job
##              kept under a ceiling, else close; a counter is never its pick);
##   process    a process's ask (src/sim/process_asks.gd), the month it is posted;
##              answers = each answer's debt booked once and bloc offsets (V5.3 a);
##   unit       a regional warning of the construction register (src/sim/unit_warnings.gd,
##              the month it is stamped; V5.3 c' slice C): UnitWarnings.answers, leave
##              it or build the type's band_units in that region -- the estimate net
##              of the Union's share as debt booked once, the units' running cost on
##              the type's sector as money a year (EventDraw.money_bn, the stamp's own
##              read), the vote's bloc moves (UnitBuild.blocs). The priority answer is
##              not on the strip (a free move, as a sector warning's share move). The
##              overrun card is not counted: no regime here builds;
##   programme  the term-start offer (Programme.available non-empty after a month
##              without it; the new game's own offer, open before the first tick,
##              in the first month's row); answers = none, and each entry's
##              `immediate` effects.
## A strip's money is the balance move of the choice's fiscal channels, through
## Legislature.apply_effects and Budget.recompute on a copy (the booked figure); its
## approval is APPROVAL_SPAN x the size-weighted bloc offsets (the target's move,
## an estimate); its arrows are DensityCount.arrow over each bloc offset. A firm
## verb's price is not on its strip yet (A3/A4 build it), so a firm window counts
## on its arrows. Subjects for the repeat rule: event|id, request|person (state =
## the want), bid|firm (state = the bidder), failing|firm, closure|id, programme|term.
## In the ACTIVE regime the player answers every announced closure in the month
## after it, the way an engaged player would, by _closure_pick (the parent's call 5
## on #277): the answer that keeps a job for the least expected money (the rescue's
## term per job, a buyer's search and chance-weighted sweetener per job a sale
## keeps) if it is at most CLOSURE_MAX_EUR_PER_JOB, else it lets the plant close (a
## modelled habit, not the game's rule).
## V5.3 a, the parent's call on the asks PR: in `--density` the ACTIVE player also
## opens processes, as an engaged player would -- a modelled habit, not the game's
## rule: at most one a year, only when a reason is on the desk (a foreign bid on a
## major, a major failing, or a plant closure open), and only on a firm where a process verb is available
## (the minority stake first, else the break-up; a failed firm has no process verb,
## so a failing major gives none today). Its asks then take their defaults. B7 is
## reported twice: `band_world`, the world's arrivals alone (every source but
## `process`), and `band`, with the player's own processes' asks.
## V5.3 B7 (docs/design/v5.3-b7-density.md section 8), four sources that already
## existed and were not counted: a council division the player's vote decides (Orgs'
## `player_swings` stamp, at the opening only: the card comes then), a backbench bill
## awaiting the president's stand (endorse at PMB_ENDORSE_PRICE, or not), a treaty
## awaiting the player's assembly (ratified, or it falls), and the Regions arrival (the
## UI's rule, src/ui/region_arrival.gd: the worst region past the ratio, no fund open,
## re-told after the rearm; answered by a fund at the lowest level, its bill and offsets).
## A row also counts what the quiet-month call brought (`called`: a person, an event).
## Output per nation and regime: the band's figures, the counted, dull and repeated
## offers per source, the axes outside the strip that would have counted a dull
## one, and every empty month with what was happening (election, term start, an
## empty desk).
## 0.5.5, the month's stop (same mode): the boundary's holds as `--briefing` derives
## them, plus "month" when none of election, interrupt, major or minor holds and
## MonthStop.pick (src/ui/month_stop.gd, the game's own rule) finds a card due. Printed
## per run: months with a stop, `no_candidate` months (no stop and no card due, each with
## what the sim brought), `unstopped_lapse` (a request lapsed, a desk entry whose answers
## differ decided by default, or a swung council division closed, that no stop ever fronted
## or held for) and stops a year. A headless run has no inbox, so every due card is taken to
## have one up. A
## stop is any hold but the programme offer's, which desk_cards.month_stop does not count
## either; a boundary is one stop however many holds it carries. Its band: no lapse
## unstopped, every in-government month with a card due has a stop, and no "month" hold
## stands with nothing due. An idle player lets requests and events lapse, so an idle run
## that sees no lapse of one of the two fails: the counter is dead, and its 0 unstopped
## says nothing. Exit code: 0 only when B7 AND this band hold in every run.

const DataLoader = preload("res://src/core/data_loader.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const GameState = preload("res://src/core/game_state.gd")
const Events = preload("res://src/sim/events.gd")
const Programme = preload("res://src/sim/programme.gd")
const Audiences = preload("res://src/sim/audiences.gd")
const ElectionVerdict = preload("res://src/ui/election_verdict.gd")
const DensityCount = preload("res://tools/density_count.gd")
const Legislature = preload("res://src/sim/legislature.gd")
const Budget = preload("res://src/sim/budget.gd")
const OpinionK = preload("res://src/sim/opinion_constants.gd")
const Industry = preload("res://src/sim/industry.gd")
const Closures = preload("res://src/sim/closures.gd")
const Sectors = preload("res://src/sim/sectors.gd")
const SectorWarnings = preload("res://src/sim/sector_warnings.gd")
const UnitWarnings = preload("res://src/sim/unit_warnings.gd")
const EventDraw = preload("res://src/sim/event_draw.gd")
const DomainsK = preload("res://src/sim/domains_constants.gd")
const Processes = preload("res://src/sim/processes.gd")
const Companies = preload("res://src/sim/companies.gd")
const RequestLandings = preload("res://src/sim/request_landings.gd")
const Orgs = preload("res://src/sim/orgs.gd")
const CouncilK = preload("res://src/sim/council_constants.gd")
const SK = preload("res://src/sim/statute_constants.gd")
const RegionArrival = preload("res://src/ui/region_arrival.gd")
const RegionFunds = preload("res://src/sim/region_funds.gd")
const MonthStop = preload("res://src/ui/month_stop.gd")

const START_YEAR := 2026
const PLAYABLE := ["DEU", "FRA", "GBR", "POL"]
const Trends = preload("res://src/ui/trends.gd")
const PRIORITIES_PATH := "res://src/ui/priorities.gd"
const MUSIC_BAND_PATH := "res://src/ui/music_band.gd"
## RF2 and RF9's bars (spec section 5).
## RF2's repeat and overlap shares are the spec's 60-month measures; its
## invariants (a held line, no damping, no lapse unshown) are checked every month.
## The no-damping window is read from Priorities' own constants, never copied.
const RF2_MONTHS := 60
const RF2_MAX_REPEAT := 0.25
const RF2_MAX_OVERLAP := 1.5
const RF9_MAX_CHANGE_RATE := 0.5
## RF4's bars (spec section 5; decision-surfaces.md's budget).
const RF4_MAX_DISMISSALS := 2
const RF4_SHARE := 0.90
const BUDGET_MODAL_A_YEAR := 4.0
const BUDGET_CARDS_A_YEAR := 6.0
## The active player's ceiling on a closure answer's expected cost per job kept, in
## EUR (_closure_pick). A probe policy, not a sim number: above the rescue's EUR
## 180,000 a job, so a plant no buyer keeps cheaper is rescued.
const CLOSURE_MAX_EUR_PER_JOB := 250000.0
## The share of a line the active player moves into a warned sector (_act). A probe
## policy, not a sim number.
const ACTIVE_SECTOR_MOVE := 0.02

var _loader
var _priorities = null
## The active regime's closure answers in the current run, by answer id (_act).
var _closure_picks := {}
## The active regime's answers to sector warnings in the current run (_act): a share moved,
## or none where no sector of the line can pay.
var _sector_answers := {"moved": 0, "none": 0}
var _music_band = null
## V5.3 B7, the sources the probe gained (header): the run's memory of a backbench bill
## already offered, and of the month each region's arrival was last told (the UI's own
## rearm, src/ui/region_arrival.gd).
var _bills_seen := {}
var _regions_told := {}


func _init() -> void:
	var months := 24
	var nation_id := "FRA"
	var nations: Array = []
	var regime := "both"
	var briefing := false
	var density := false
	var months_set := false
	var nation_set := false
	var json_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--months="):
			months = int(arg.trim_prefix("--months="))
			months_set = true
		elif arg.begins_with("--nation="):
			nation_id = arg.trim_prefix("--nation=")
			nation_set = true
		elif arg.begins_with("--nations="):
			nations = Array(arg.trim_prefix("--nations=").split(","))
		elif arg.begins_with("--regime="):
			regime = arg.trim_prefix("--regime=")
		elif arg == "--briefing":
			briefing = true
		elif arg == "--density":
			density = true
		elif arg.begins_with("--json="):
			json_path = arg.trim_prefix("--json=")

	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty():
		printerr("data did not load cleanly: %s" % [_loader.errors])
		quit(1)
		return

	if briefing or density:
		if not months_set:
			months = 120
		if nations.is_empty():
			nations = [nation_id] if nation_set else PLAYABLE.duplicate()
		var regimes: Array = ["idle", "active"] if regime == "both" else [regime]
		var out := _density(nations, regimes, months) if density else _briefing(nations, regimes, months)
		if json_path != "":
			_write(json_path, out)
		quit(0 if bool(out["pass"]) else 1)
		return

	var rows := _run(nation_id, months, "idle", false)
	_print(rows)
	if json_path != "":
		_write(json_path, {"nation": nation_id, "months": months, "rows": rows})
	quit(0)


func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "  "))
	file.close()


func _run(nation_id: String, months: int, regime: String, briefing: bool) -> Array:
	var state = GameState.new_game(_loader, nation_id)
	state.year = START_YEAR
	state.month = 1
	var ns = state.player()
	var rows: Array = []
	var year := START_YEAR
	var month := 1
	var minor_held := {}
	var brief := {"memory": {}, "band": {}}
	for i in range(months):
		month += 1
		if month > 12:
			month = 1
			year += 1
		state.year = year
		state.month = month
		if regime == "active":
			_act(state, ns)

		# A Dictionary, not locals: the step hook is a lambda, and a lambda
		# captures a local by value.
		var seen := {"desk_before": {}, "history_before": 0}
		var report: Dictionary = WorldMonth.tick_month(state, _loader, func(step: String, after: bool, _step_report: Dictionary) -> void:
			if step == "Events" and not after:
				seen["desk_before"] = _desk_ids(ns)
				seen["history_before"] = ns.event_history.size()
		)
		var row := _row(state, ns, year, month, seen, report)
		if briefing:
			_holds(state, ns, row, report, minor_held)
			if _priorities != null and not bool(row["defeated"]):
				_brief(state, ns, row, report, brief)
		rows.append(row)
		if briefing and bool(row["defeated"]):
			break
	return rows


## The active regime's month: every desk entry answered with the first
## non-default choice the game accepts (a refused one -- a condition, a cost --
## passes to the next), every waiting request delegated. Ids are snapshotted
## first: an answer removes its entry from the desk.
func _act(state, ns) -> void:
	var ids: Array[String] = []
	for entry in ns.event_queue:
		ids.append(String(entry.get("event_id", "")))
	for event_id in ids:
		var ev = Events.event_by_id(_loader, event_id)
		if ev == null:
			continue
		for c in ev.choices:
			if not bool(c["is_default"]) and not Events.answer(state, _loader, event_id, String(c["id"])).is_empty():
				break
	for request in Audiences.pending(ns):
		Audiences.delegate(state, ns, _loader, String(request["id"]))
	# V5.3 a: an announced closure is answered by _closure_pick (the parent's call 5 on
	# #277: a mixed policy, not always the rescue).
	for row in Closures.open(ns):
		if String(row["status"]) != Closures.ANNOUNCED:
			continue
		var pick := _closure_pick(Closures.answers(state, ns, _loader, String(row["id"])), float(row["jobs"]))
		_closure_picks[pick] = int(_closure_picks.get(pick, 0)) + 1
		Closures.answer(state, ns, _loader, String(row["id"]), pick)
	# V5.3 a + b: a sector warning is answered the month after it arrived, by the free
	# verb: a share of the line moved into the sector from a sector that can pay
	# (DensityCount.donor). Raising the line would change the budget of a run that is
	# measuring the world's arrivals. A line with no such sector goes unanswered, France's,
	# Germany's and Poland's pensions from the first warning, and the tally says how many.
	for row in SectorWarnings.arrivals(ns, _loader, int(state.year) * 12 + int(state.month) - 1):
		var line := String(row["line"])
		var shares := Sectors.shares(ns, _loader, line)
		var warned: Array = shares.keys().filter(func(id) -> bool: return SectorWarnings.warning(ns, _loader, line, String(id)) != "")
		var donor := DensityCount.donor(shares, String(row["id"]), warned, ACTIVE_SECTOR_MOVE, DomainsK.MIN_SHARE)
		var answered := donor != "" and bool(Sectors.move_share(ns, _loader, line, donor, String(row["id"]), ACTIVE_SECTOR_MOVE).get("ok", false))
		_sector_answers["moved" if answered else "none"] += 1


## The active player's answer to a closure (the parent's call 5 on #277): the answer
## that keeps a job for the least expected money, if that is at most
## CLOSURE_MAX_EUR_PER_JOB, else let it close. A rescue's cost per job is its money
## over the term per job; a buyer's is its search plus the sweetener a sale would pay,
## weighted by the sale's chance, per job a sale would keep (chance x jobs). The
## rescue is priced per job (RESCUE_EUR_PER_JOB_YEAR x its term, EUR 180,000 at the
## stand-ins) and always on offer, so a threshold on its cost alone would be a switch
## (always or never): the plant-to-plant difference is the buyer's, and the policy
## takes the buyer where a sale keeps a job for less than a rescue does.
func _closure_pick(answers: Array, jobs: float) -> String:
	var best := "close"
	var best_cost := CLOSURE_MAX_EUR_PER_JOB
	for a in answers:
		var cost := INF
		match String(a["kind"]):
			"rescue":
				cost = 1e9 * float(a["total_eur_bn"]) / maxf(jobs, 1.0)
			"buyer":
				var chance := float(a["chance"])
				if chance > 0.0:
					cost = 1e9 * (float(a["debt_eur_bn"]) + chance * float(a["sweetener_eur_bn"])) / maxf(chance * jobs, 1.0)
		if cost <= best_cost:
			best = String(a["id"])
			best_cost = cost
	return best


func _desk_ids(ns) -> Dictionary:
	var out := {}
	for entry in ns.event_queue:
		out[String(entry.get("event_id", ""))] = true
	return out


func _row(state, ns, year: int, month: int, seen: Dictionary, report: Dictionary) -> Dictionary:
	var row := {
		"year": year, "month": month,
		"interrupt": 0, "major": 0, "minor": 0, "arrivals": [],
		"defaulted": 0, "answered": 0,
		"visits_to_player": 0, "acts_to_player": 0, "acts_between_others": 0,
		"elections": (report.get("election_results", []) as Array).size(),
		"desk_size": ns.event_queue.size(),
	}
	# An arrival is an id on the desk now that was not on it before the Events
	# step. An event that defaults and re-arrives in the same month is on both
	# sides and is missed: rare under today's cooldowns, and the note says so.
	var before: Dictionary = seen["desk_before"]
	for entry in ns.event_queue:
		var event_id := String(entry.get("event_id", ""))
		if before.has(event_id):
			continue
		var kind := "minor"
		if bool(entry.get("interrupt", false)):
			kind = "interrupt"
		elif int(entry.get("severity", 1)) >= 2:
			kind = "major"
		row[kind] = int(row[kind]) + 1
		(row["arrivals"] as Array).append({
			"event_id": event_id, "kind": kind,
			"severity": int(entry.get("severity", 1)),
			"window": int(entry.get("months_left", 0)),
		})
	# Records written this month: the resolutions. An event the probe never
	# answers resolves only by its default, so "answered" stays 0 here, and a
	# non-zero count would mean something else answered it.
	var history: Array = ns.event_history
	for record in history:
		if int(record.get("year", 0)) != year or int(record.get("month", 0)) != month:
			continue
		if bool(record.get("defaulted", false)):
			row["defaulted"] = int(row["defaulted"]) + 1
		else:
			row["answered"] = int(row["answered"]) + 1
	for act in state.foreign_acts:
		if int(act["year"]) != year or int(act["month"]) != month:
			continue
		if String(act["target_id"]) == state.player_nation_id:
			row["acts_to_player"] = int(row["acts_to_player"]) + 1
			if String(act["action_id"]) == "state_visit":
				row["visits_to_player"] = int(row["visits_to_player"]) + 1
		elif String(act["actor_id"]) != state.player_nation_id:
			row["acts_between_others"] = int(row["acts_between_others"]) + 1
	return row


## The boundary's holds, in the spec's order (the header lists the rule for
## each), the defeat that ends the run, and the month's stingers.
func _holds(state, ns, row: Dictionary, report: Dictionary, minor_held: Dictionary) -> void:
	var holds: Array = []
	var results: Array = report.get("election_results", [])
	var defeated := false
	if not results.is_empty():
		holds.append("election")
		defeated = bool(ElectionVerdict.read(results, ns)["defeated"])
	# G1: the month end never holds for the chief (`defeated` still ends the run below).
	var programme := not Programme.available(state, ns, _loader).is_empty()
	if programme:
		holds.append("programme")
	# The ids that hold the clock now -- main.gd's unseen set at the default
	# settings: this month's interrupt and major arrivals, a minor card reaching
	# its last month, and an interrupt still on the desk (it holds until answered).
	var held_ids: Array = []
	for arrival in row["arrivals"]:
		if String(arrival["kind"]) in ["interrupt", "major"]:
			holds.append(String(arrival["kind"]))
			held_ids.append(String(arrival["event_id"]))
	var desk := _desk_ids(ns)
	for entry in ns.event_queue:
		var event_id := String(entry.get("event_id", ""))
		if bool(entry.get("interrupt", false)):
			if not held_ids.has(event_id):
				held_ids.append(event_id)
			continue
		if int(entry.get("severity", 1)) >= 2:
			continue
		# V5.3 B7: an event the quiet-month call brought never holds (the author's
		# call 3); it lapses to its default unheld.
		if int(entry.get("months_left", 0)) <= 1 and not minor_held.has(event_id) \
				and not bool(entry.get("never_holds", false)):
			minor_held[event_id] = true
			holds.append("minor")
			held_ids.append(event_id)
	# An entry gone from the desk may come back later as a new arrival; its
	# lapse guard then fires again.
	for event_id in minor_held.keys():
		if not desk.has(event_id):
			minor_held.erase(event_id)
	row["holds"] = holds
	row["held_ids"] = held_ids
	row["programme_held"] = programme
	row["defeated"] = defeated
	row["stingers"] = {
		"front_page": 0 if (report.get("front_page", {}) as Dictionary).is_empty() else 1,
		"division": 0 if (report.get("division", {}) as Dictionary).is_empty() else 1,
		"election": 1 if not results.is_empty() else 0,
	}


## 0.5.5, the month's stop on top of _holds, as desk_cards.month_stop runs it: only the
## card fronted is marked, and a turn already held marks nothing. `track`
## is the run's own: `stopped`, the game's set; `ever`, the cards a stop fronted or held
## for (new_turn drops a gone card's key from `stopped`, a lapse included, so `stopped`
## cannot answer this); `decides`, the desk cards pick would consider.
func _month_stop(state, ns, now: int, row: Dictionary, report: Dictionary,
		desk_before: Dictionary, track: Dictionary, minor_held: Dictionary) -> void:
	var stopped: Dictionary = track["stopped"]
	var ever: Dictionary = track["ever"]
	var decides: Dictionary = track["decides"]
	var gone: Array[String] = []
	for r in (report.get("audience_requests", {}) as Dictionary).get("lapsed", []):
		gone.append(MonthStop.key_request(String(r["id"])))
	for record in ns.event_history:
		var event_id := String(record.get("event_id", ""))
		# A card whose answers do not differ is never due (pick), so its default is no miss.
		if bool(record.get("defaulted", false)) and desk_before.has(event_id) \
				and decides.has(MonthStop.key_event(event_id)) \
				and int(record.get("year", 0)) * 12 + int(record.get("month", 0)) == now:
			gone.append(MonthStop.key_event(event_id))
	# A swung division that closed with the player's vote still out lapsed too (pick's key). A
	# division is kept while it is pending, voted or not (key -> vote still out), so a vote cast is
	# an answer, not a lapse. shortcut: a vote cast in the month a division closes is not seen,
	# no probe regime votes on one; upgrade when one does.
	var open := {}
	for org_id in ns.orgs:
		var vote: Dictionary = Orgs.pending(state, String(org_id))
		if bool(vote.get("player_swings", false)):
			open["council:%s|%d" % [org_id, int(vote.get("opened_year", 0)) * 12 + int(vote.get("opened_month", 0))]] = \
				String(vote.get("player_vote", Orgs.VOTE_ABSTAIN)) == Orgs.VOTE_ABSTAIN
	for key in track["councils"]:
		if not open.has(key) and bool(track["councils"][key]):
			gone.append(key)
	track["councils"] = open
	row["lapses"] = gone
	row["unstopped_lapse"] = gone.filter(func(key) -> bool: return not ever.has(key))
	# A new card under an old id has not been at any stop.
	for entry in ns.event_queue:
		var key := MonthStop.key_event(String(entry.get("event_id", "")))
		if int(entry.get("arrived", -1)) == now:
			ever.erase(key)
		var ev = Events.event_by_id(_loader, String(entry.get("event_id", "")))
		if ev != null and EventDraw.meaningful(ns, ev):
			decides[key] = true
		else:
			decides.erase(key)

	MonthStop.new_turn(ns, now, stopped)
	var found := MonthStop.pick(state, _loader, now, stopped)
	var due: Array = found.get("due", [])
	var holds: Array = row["holds"]
	var held := ["election", "interrupt", "major", "minor"].any(func(h) -> bool: return holds.has(h))
	if not held and not found.is_empty():
		holds.append("month")
		# Only the fronted card: the others due wait in the inbox behind it, and
		# compete again in their last month.
		row["first"] = String(found["first"])
		stopped[row["first"]] = true
		ever[row["first"]] = true
		# The card the stop fronts is seen (desk_cards._hold_on), so the lapse
		# guard has no second hold for it; the other due cards keep theirs.
		for entry in ns.event_queue:
			var event_id := String(entry.get("event_id", ""))
			if MonthStop.key_event(event_id) == String(found["first"]):
				minor_held[event_id] = true
	for event_id in row["held_ids"]:
		ever[MonthStop.key_event(String(event_id))] = true
	row["due"] = due
	row["in_government"] = bool(ns.in_government)


func _month_summary(rows: Array, regime: String) -> Dictionary:
	var counts := {"election": 0, "programme": 0, "interrupt": 0, "major": 0, "minor": 0, "month": 0}
	var governing := 0
	var with_stop := 0
	var stops := 0
	var no_candidate: Array = []
	var unstopped: Array = []
	var seen := {"request": 0, "event": 0}  # every lapse, stopped or not
	var uncovered: Array = []  # a card due and no stop
	var empty_stops: Array = []  # a "month" hold with nothing due
	for row in rows:
		var date := "%04d-%02d" % [int(row["year"]), int(row["month"])]
		var holds: Array = row["holds"]
		for h in holds:
			counts[h] = int(counts.get(h, 0)) + 1
		var stop := holds.any(func(h) -> bool: return h != "programme")
		stops += int(stop)
		for key in row["lapses"]:
			var kind := String(key).get_slice(":", 0)
			seen[kind] = int(seen.get(kind, 0)) + 1
		for key in row["unstopped_lapse"]:
			unstopped.append("%s %s" % [date, key])
		if not bool(row["in_government"]):
			continue
		governing += 1
		var nothing_due := (row["due"] as Array).is_empty()
		if holds.has("month") and nothing_due:
			empty_stops.append(date)
		if stop:
			with_stop += 1
		elif nothing_due:
			no_candidate.append({"date": date, "counted": row["counted"], "dull": row["dull_subjects"],
				"repeat": row["repeat_subjects"]})
		else:
			uncovered.append(date)
	var years := maxf(rows.size() / 12.0, 1.0 / 12.0)
	return {
		"governing": governing, "with_stop": with_stop, "share": float(with_stop) / maxf(float(governing), 1.0),
		"no_candidate": no_candidate, "unstopped_lapse": unstopped, "stops_a_year": stops / years,
		"counts": counts, "uncovered": uncovered, "empty_stops": empty_stops, "lapses_seen": seen,
		"pass": governing > 0 and unstopped.is_empty() and uncovered.is_empty() and empty_stops.is_empty()
			and (regime != "idle" or (int(seen["request"]) > 0 and int(seen["event"]) > 0)),
	}


## The month's briefing, read as the game reads it: the three lines with the
## memory handed back and main.gd's held set (_holds derived it, the same set RF4
## counts -- not Priorities.held_by_rule, which also holds a major card in its
## last month that the game no longer holds), the situation, the music band's
## step, and the requests that lapsed this month (judged against LAST month's).
func _brief(state, ns, row: Dictionary, report: Dictionary, brief: Dictionary) -> void:
	var out: Dictionary = _priorities.rank(state, _loader, {"memory": brief["memory"],
		"held_events": row["held_ids"], "programme_held": row["programme_held"]})
	brief["memory"] = out["memory"]
	var lines: Array = []
	for l in out["lines"]:
		lines.append({"kind": String(l["kind"]), "subject": String(l["subject"]),
			"held": bool(l["held"]), "standing": bool(l["standing"]), "more": int(l["more"]),
			"deadline_month": int(l["deadline_month"]), "score": float(l["score"]),
			"w": float(l["w"]), "u": float(l["u"]), "m": float(l["m"])})
	row["now"] = int(state.year) * 12 + int(state.month)
	row["lines"] = lines
	# The card's "Also due this month" footer (the parent's call on RF2): every
	# deadline-this-month item crowded out of the three, each with its Go.
	var also_due: Array = []
	for item in out.get("also_due", []):
		also_due.append("%s|%s" % [String(item["kind"]), String(item["subject"])])
	row["also_due"] = also_due
	# The kinds that had a candidate this month, held included (rank()'s own
	# list; absent on an older ranking, and then RF2 reports kinds unGATED).
	if out.has("qualified"):
		row["qualified"] = (out["qualified"] as Array).map(func(k): return String(k))
	row["held_rule"] = not (row["held_ids"] as Array).is_empty() or bool(row["programme_held"])
	var crisis_severity := int(_priorities.K.CRISIS_SEVERITY)
	row["crisis_arrived"] = (row["arrivals"] as Array).any(func(a) -> bool:
		return String(a["kind"]) == "interrupt" or int(a["severity"]) >= crisis_severity)
	row["situation"] = String(_priorities.situation(out["lines"]))
	if _music_band != null:
		var to_vote := int(Trends.months_to_vote(state, ns))
		brief["band"] = _music_band.step(brief["band"], String(row["situation"]), to_vote if to_vote >= 0 else -1)
		row["band"] = String(brief["band"]["band"])
	var lapsed: Array = []
	for r in (report.get("audience_requests", {}) as Dictionary).get("lapsed", []):
		lapsed.append(String(r["id"]))
	row["lapsed"] = lapsed


func _briefing(nations: Array, regimes: Array, months: int) -> Dictionary:
	_priorities = load(PRIORITIES_PATH) if ResourceLoader.exists(PRIORITIES_PATH) else null
	_music_band = load(MUSIC_BAND_PATH) if ResourceLoader.exists(MUSIC_BAND_PATH) else null
	var runs: Array = []
	var all_pass := true
	for nation_id in nations:
		for regime in regimes:
			var rows := _run(String(nation_id), months, String(regime), true)
			var rf4 := _rf4(rows)
			var run := {"nation": nation_id, "regime": regime, "months": rows.size(), "rf4": rf4, "rows": rows}
			all_pass = all_pass and bool(rf4["pass"])
			if _priorities != null:
				run["rf1"] = _rf1(rows)
				run["rf2"] = _rf2(rows)
				all_pass = all_pass and bool(run["rf1"]["pass"]) and bool(run["rf2"]["pass"])
			if _music_band != null:
				run["rf9"] = _rf9(rows)
				all_pass = all_pass and bool(run["rf9"]["pass"])
			runs.append(run)
			_print_run(run)
	if _priorities == null:
		print("RF1 / RF2: NOT MEASURED -- %s is not in the tree yet" % PRIORITIES_PATH)
	if _music_band == null:
		print("RF9: NOT MEASURED -- %s is not in the tree yet" % MUSIC_BAND_PATH)
	var measured := _priorities != null and _music_band != null
	print("BANDS: %s" % ("FAIL" if not all_pass else ("PASS" if measured else "PASS ON WHAT WAS MEASURED")))
	return {"pass": all_pass, "measured": measured, "runs": runs}


func _briefed(rows: Array) -> Array:
	return rows.filter(func(r) -> bool: return r.has("lines"))


func _keys(row: Dictionary) -> Dictionary:
	var out := {}
	for l in row["lines"]:
		out["%s|%s" % [l["kind"], l["subject"]]] = true
	return out


func _rf1(rows: Array) -> Dictionary:
	var briefed := _briefed(rows)
	var bad: Array = []
	for row in briefed:
		var kinds := {}
		for l in row["lines"]:
			kinds[l["kind"]] = true
		var lines: Array = row["lines"]
		var standing := lines.filter(func(l): return bool(l["standing"]))
		if lines.size() > 3 or kinds.size() != lines.size() 				or (not standing.is_empty() and (lines.size() > 1 or int(standing[0]["deadline_month"]) < 0)):
			bad.append("%d-%02d" % [row["year"], row["month"]])
	return {"briefings": briefed.size(), "bad": bad, "pass": not briefed.is_empty() and bad.is_empty()}


func _rf2(rows: Array) -> Dictionary:
	var briefed := _briefed(rows)
	var n := mini(briefed.size(), RF2_MONTHS)
	var repeats := 0
	var overlap := 0
	var held_missed := 0
	var damped := 0
	var lapsed_unshown := 0
	var kinds := {}
	var near := int(_priorities.K.NO_DAMPING_MONTHS)
	for t in range(briefed.size()):
		var row: Dictionary = briefed[t]
		for l in row["lines"]:
			kinds[l["kind"]] = int(kinds.get(l["kind"], 0)) + 1
			# A dated line within the no-damping window is scored without novelty.
			if not bool(l["held"]) and not bool(l["standing"]) and int(l["deadline_month"]) >= 0 \
					and int(l["deadline_month"]) - int(row["now"]) <= near \
					and absf(float(l["score"]) - float(l["w"]) * float(l["u"]) * float(l["m"])) > 1e-6:
				damped += 1
		if bool(row["held_rule"]) and not (row["lines"] as Array).any(func(l) -> bool: return bool(l["held"])):
			held_missed += 1
		if t == 0:
			continue
		var prev: Dictionary = briefed[t - 1]
		# A request that lapsed this month was in last month's briefing -- its own
		# line, folded as "+N more" on the request line, or in the "Also due this
		# month" footer -- or every line of it was held (nothing was free for it).
		var all_held := (prev["lines"] as Array).all(func(l) -> bool: return bool(l["held"]))
		for request_id in row["lapsed"]:
			var shown := (prev["lines"] as Array).any(func(l) -> bool:
				return String(l["kind"]) == "request" and (String(l["subject"]) == String(request_id) or int(l["more"]) > 0)) \
				or (prev["also_due"] as Array).has("request|%s" % String(request_id))
			if not shown and not all_held:
				lapsed_unshown += 1
		if t >= n:
			continue
		var a := _keys(prev)
		var common := 0
		for k in _keys(row):
			if a.has(k):
				common += 1
		overlap += common
		if common == 3:
			repeats += 1
	var pairs := maxf(float(n - 1), 1.0)
	var repeat_share := repeats / pairs
	var mean_overlap := overlap / pairs
	# Every kind that qualifies in the run appears in a line at least once.
	var gated := not briefed.is_empty() and briefed.all(func(r) -> bool: return r.has("qualified"))
	var never_shown: Array = []
	if gated:
		for row in briefed:
			for k in row["qualified"]:
				if not kinds.has(k) and not never_shown.has(k):
					never_shown.append(k)
	return {
		"months": n, "repeat_share": repeat_share, "mean_overlap": mean_overlap,
		"held_missed": held_missed, "damped_near": damped, "lapsed_unshown": lapsed_unshown,
		"kinds_seen": kinds, "kinds_gated": gated, "qualified_never_shown": never_shown,
		"pass": n > 1 and repeat_share <= RF2_MAX_REPEAT and mean_overlap <= RF2_MAX_OVERLAP
			and held_missed == 0 and damped == 0 and lapsed_unshown == 0 and never_shown.is_empty(),
	}


func _rf9(rows: Array) -> Dictionary:
	var briefed := _briefed(rows)
	var changes := 0
	var crisis_late := 0
	var bands := {}
	var prev := ""
	for row in briefed:
		var band := String(row["band"])
		bands[band] = int(bands.get(band, 0)) + 1
		if prev != "" and band != prev:
			changes += 1
		prev = band
		# The first briefing after a crisis arrives plays the crisis bed. Keyed on
		# the ARRIVAL, not on situation(): the band follows situation() at once by
		# construction, so a check on it could not fail.
		if bool(row["crisis_arrived"]) and band != "crisis":
			crisis_late += 1
	var rate := changes / maxf(float(briefed.size() - 1), 1.0)
	return {"changes": changes, "change_rate": rate, "crisis_late": crisis_late, "bands": bands,
		"pass": briefed.size() > 1 and rate <= RF9_MAX_CHANGE_RATE and crisis_late == 0}


## RF4 over one run: the briefing's holds, the others against the budget, the
## stops and the dismissals per stop.
func _rf4(rows: Array) -> Dictionary:
	var counts := {"briefing": 0, "election": 0, "programme": 0, "interrupt": 0, "major": 0, "minor": 0}
	var stops := 0
	var short_stops := 0
	var by_dismissals := {}
	var stingers := {"front_page": 0, "division": 0, "election": 0}
	for row in rows:
		var holds: Array = row["holds"]
		for h in holds:
			counts[h] = int(counts[h]) + 1
		for s in stingers:
			stingers[s] = int(stingers[s]) + int(row["stingers"][s])
		if holds.is_empty():
			continue
		stops += 1
		by_dismissals[holds.size()] = int(by_dismissals.get(holds.size(), 0)) + 1
		if holds.size() <= RF4_MAX_DISMISSALS:
			short_stops += 1
	var years := maxf(rows.size() / 12.0, 1.0 / 12.0)
	var modal := (int(counts["election"]) + int(counts["interrupt"])) / years
	var cards := (int(counts["major"]) + int(counts["minor"])) / years
	var share := float(short_stops) / maxf(float(stops), 1.0)
	return {
		"counts": counts, "stops": stops, "by_dismissals": by_dismissals,
		"share_at_most_2": share, "briefing_a_year": int(counts["briefing"]) / years,
		"modal_a_year": modal, "cards_a_year": cards,
		"programme_a_year": int(counts["programme"]) / years,
		"stingers_a_year": {"front_page": stingers["front_page"] / years,
			"division": stingers["division"] / years, "election": stingers["election"] / years},
		"pass": share >= RF4_SHARE and modal <= BUDGET_MODAL_A_YEAR and cards <= BUDGET_CARDS_A_YEAR,
	}


func _print_run(run: Dictionary) -> void:
	var rf4: Dictionary = run["rf4"]
	print("%s %-6s %3d months  RF4 %s: briefing %.1f/yr, modal %.1f/yr, cards %.1f/yr, programme %.1f/yr; %d stops, %.0f %% take <= %d (by dismissals %s); stingers/yr %s" % [
		run["nation"], run["regime"], int(run["months"]), "PASS" if bool(rf4["pass"]) else "FAIL",
		rf4["briefing_a_year"], rf4["modal_a_year"], rf4["cards_a_year"], rf4["programme_a_year"],
		int(rf4["stops"]), 100.0 * float(rf4["share_at_most_2"]), RF4_MAX_DISMISSALS,
		JSON.stringify(rf4["by_dismissals"]), JSON.stringify(rf4["stingers_a_year"]),
	])
	if run.has("rf1"):
		var rf1: Dictionary = run["rf1"]
		var rf2: Dictionary = run["rf2"]
		print("    RF1 %s: %d months ranked, %d with a filler line %s" % [
			"PASS" if bool(rf1["pass"]) else "FAIL", int(rf1["briefings"]), (rf1["bad"] as Array).size(), JSON.stringify(rf1["bad"])])
		print("    RF2 %s over %d months: repeats %.0f %%, mean overlap %.2f, held missed %d, damped near %d, lapsed unshown %d; qualified never shown %s; kinds %s" % [
			"PASS" if bool(rf2["pass"]) else "FAIL", int(rf2["months"]), 100.0 * float(rf2["repeat_share"]),
			float(rf2["mean_overlap"]), int(rf2["held_missed"]), int(rf2["damped_near"]), int(rf2["lapsed_unshown"]),
			JSON.stringify(rf2["qualified_never_shown"]) if bool(rf2["kinds_gated"]) else "(not gated)",
			JSON.stringify(rf2["kinds_seen"])])
	if run.has("rf9"):
		var rf9: Dictionary = run["rf9"]
		print("    RF9 %s: %d bed changes (%.2f a month), crisis late %d; bands %s" % [
			"PASS" if bool(rf9["pass"]) else "FAIL", int(rf9["changes"]), float(rf9["change_rate"]),
			int(rf9["crisis_late"]), JSON.stringify(rf9["bands"])])


func _print(rows: Array) -> void:
	print("year-mo  int maj min  dflt ans  visits acts_to_me others  elect desk")
	var totals := {}
	for row in rows:
		print("%04d-%02d  %3d %3d %3d  %4d %3d  %6d %10d %6d  %5d %4d" % [
			row["year"], row["month"], row["interrupt"], row["major"], row["minor"],
			row["defaulted"], row["answered"], row["visits_to_player"],
			row["acts_to_player"], row["acts_between_others"], row["elections"], row["desk_size"],
		])
		for key in ["interrupt", "major", "minor", "defaulted", "answered", "visits_to_player", "acts_to_player", "acts_between_others", "elections"]:
			totals[key] = int(totals.get(key, 0)) + int(row[key])
	print("totals: %s" % JSON.stringify(totals))


# --- V5.3 a + b: --density (B7) ---------------------------------------------------

func _density(nations: Array, regimes: Array, months: int) -> Dictionary:
	var runs: Array = []
	var all_pass := true
	var stops_pass := true
	for nation_id in nations:
		for regime in regimes:
			var run := _density_run(String(nation_id), months, String(regime))
			all_pass = all_pass and bool(run["band"]["pass"])
			stops_pass = stops_pass and bool(run["month_stop"]["pass"])
			runs.append(run)
			_print_density(run)
	print("B7: %s" % ("PASS" if all_pass else "FAIL"))
	print("MONTH STOP: %s" % ("PASS" if stops_pass else "FAIL"))
	return {"pass": all_pass and stops_pass, "runs": runs}


## One nation, one regime: the month loop of _run, with this mode's reads after the
## tick (the boundary the player sees) and the active regime's answers before it.
func _density_run(nation_id: String, months: int, regime: String) -> Dictionary:
	var state = GameState.new_game(_loader, nation_id)
	state.year = START_YEAR
	state.month = 1
	var ns = state.player()
	var memory := {}
	var rows: Array = []
	var tally := {"counted": {}, "dull": {}, "repeat": {}, "saved_by": {}}
	var year := START_YEAR
	var month := 1
	var programme_before := false
	var election_before := false
	var opened_at := -1000
	# The new game's programme offer is open before the first tick (months_in_term
	# is 0 only then), so it is counted in the first month's row.
	var opening: Array = Programme.available(state, ns, _loader)
	_closure_picks = {}
	_sector_answers = {"moved": 0, "none": 0}
	_bills_seen = {}
	_regions_told = {}
	var called := {"person": 0, "event": 0}
	var minor_held := {}
	var track := {"stopped": {}, "ever": {}, "decides": {}, "councils": {}}
	for i in range(months):
		month += 1
		if month > 12:
			month = 1
			year += 1
		state.year = year
		state.month = month
		if regime == "active":
			_act(state, ns)
			opened_at = _open_process(state, ns, year * 12 + month, opened_at)
		var seen := {"desk_before": {}}
		var report: Dictionary = WorldMonth.tick_month(state, _loader, func(step: String, after: bool, _step_report: Dictionary) -> void:
			if step == "Events" and not after:
				seen["desk_before"] = _desk_ids(ns)
		)
		var now := year * 12 + month
		var results: Array = report.get("election_results", [])
		var defeated := not results.is_empty() and bool(ElectionVerdict.read(results, ns)["defeated"])
		var programme: Array = Programme.available(state, ns, _loader)
		var candidates: Array = []
		_event_candidates(state, ns, seen["desk_before"], candidates)
		_request_candidates(state, ns, report, now, candidates)
		_firm_candidates(state, ns, now, candidates)
		_closure_candidates(state, ns, now, candidates)
		_sector_candidates(state, ns, now, candidates)
		_unit_candidates(state, ns, now, candidates)
		_process_candidates(state, ns, now, candidates)
		_council_candidates(state, ns, now, candidates)
		_bill_candidates(state, ns, candidates)
		_treaty_candidates(state, ns, candidates)
		_region_candidates(state, ns, now, candidates)
		for r in ns.audience_requests:
			if bool(r.get("called", false)) and int(r.get("arrived_month", -1)) == now:
				called["person"] += 1
		for entry in ns.event_queue:
			if bool(entry.get("never_holds", false)) and int(entry.get("arrived", -1)) == now:
				called["event"] += 1
		if i == 0 and not opening.is_empty():
			candidates.append(_programme_candidate(state, ns, opening))
		if not programme.is_empty() and not programme_before:
			candidates.append(_programme_candidate(state, ns, programme))
		programme_before = not programme.is_empty()
		var out: Dictionary = DensityCount.month(candidates, memory, now)
		var domains: Array = []
		var domains_world: Array = []
		var sources := {}
		for c in out["counted"]:
			if not domains.has(String(c["domain"])):
				domains.append(String(c["domain"]))
			if String(c["source"]) != "process" and not domains_world.has(String(c["domain"])):
				domains_world.append(String(c["domain"]))
			sources[c["source"]] = int(sources.get(c["source"], 0)) + 1
		for kind in ["counted", "dull"]:
			for c in out[kind]:
				tally[kind][c["source"]] = int(tally[kind].get(c["source"], 0)) + 1
		# Repeats by what was offered again: a re-arrival, or a decision's own last
		# month falling inside the repeat window (the idle regime's usual case).
		for c in out["repeat"]:
			var key := "%s %s" % [c["source"], c["due"]]
			tally["repeat"][key] = int(tally["repeat"].get(key, 0)) + 1
		for c in out["dull"]:
			for axis in DensityCount.saved_by(c["answers"]):
				tally["saved_by"][axis] = int(tally["saved_by"].get(axis, 0)) + 1
		var row := {
			"now": now, "year": year, "month": month,
			"count": (out["counted"] as Array).size(), "domains": domains, "sources": sources,
			"world": (out["counted"] as Array).filter(func(c) -> bool: return String(c["source"]) != "process").size(),
			"domains_world": domains_world,
			"dull": (out["dull"] as Array).size(), "repeat": (out["repeat"] as Array).size(),
			"counted": (out["counted"] as Array).map(func(c) -> String: return "%s %s" % [c["due"], c["subject"]]),
			"dull_subjects": (out["dull"] as Array).map(func(c) -> String: return "%s %s" % [c["due"], c["subject"]]),
			"repeat_subjects": (out["repeat"] as Array).map(func(c) -> String: return "%s %s" % [c["due"], c["subject"]]),
		}
		var boundary := _row(state, ns, year, month, seen, report)
		_holds(state, ns, boundary, report, minor_held)
		_month_stop(state, ns, now, boundary, report, seen["desk_before"], track, minor_held)
		for key in ["holds", "due", "lapses", "unstopped_lapse", "in_government"]:
			row[key] = boundary[key]
		row["first"] = boundary.get("first", "")
		if int(row["count"]) == 0:
			var tags: Array = []
			if not results.is_empty():
				tags.append("election")
			if election_before:
				tags.append("after_election")
			if Programme.is_term_start(ns):
				tags.append("term_start")
			if ns.event_queue.is_empty():
				tags.append("desk_empty")
			if Audiences.pending(ns).is_empty():
				tags.append("no_request")
			row["tags"] = tags
		election_before = not results.is_empty()
		rows.append(row)
		if defeated:
			break
	var world_rows: Array = rows.map(func(r) -> Dictionary:
		return {"now": r["now"], "count": r["world"], "domains": r["domains_world"]})
	return {"nation": nation_id, "regime": regime, "band": DensityCount.summary(rows),
		"band_world": DensityCount.summary(world_rows), "month_stop": _month_summary(rows, regime), "tally": tally, "rows": rows,
		"closure_picks": _closure_picks.duplicate(), "sector_answers": _sector_answers.duplicate(), "called": called}


## The active player's modelled habit (header): at most one process a year, only
## when a reason is on the desk -- a foreign bid on a major, a major failing, or a
## plant closure open --
## and only on that firm, the minority stake first, else the break-up. Returns the
## month a process was last opened.
func _open_process(state, ns, now: int, opened_at: int) -> int:
	if now - opened_at < 12:
		return opened_at
	var reasons: Array = []
	for company_id in ns.companies.keys():
		if String((ns.companies[company_id] as Dictionary).get("bid_bidder", "")) != "":
			reasons.append(String(company_id))
	for f in Industry.failing(state, ns, _loader):
		reasons.append(String(f["company_id"]))
	# The parent's call on #248: the habit waits for the plant closures, so a firm
	# with a closure open (closures.gd) is a reason too.
	for row in Closures.open(ns):
		reasons.append(String(row["company_id"]))
	for company_id in reasons:
		for verb in ["minority_stake", "break_up"]:
			var action = _action(verb)
			if action != null and bool(Processes.start(state, ns, _loader, action, String(company_id)).get("applied", false)):
				return now
	return opened_at


func _action(id: String):
	for a in _loader.company_actions:
		if String(a.id) == id:
			return a
	return null


## A desk entry is offered at its arrival (not on the desk before the Events step)
## and again in its last month; the rule counts an arrival and its deadline once.
func _event_candidates(state, ns, desk_before: Dictionary, out: Array) -> void:
	for entry in ns.event_queue:
		var event_id := String(entry.get("event_id", ""))
		var arrived := not desk_before.has(event_id)
		var due := int(entry.get("months_left", 0)) <= 1
		if not arrived and not due:
			continue
		var ev = Events.event_by_id(_loader, event_id)
		if ev == null:
			continue
		var answers: Array = []
		for c in ev.choices:
			answers.append(_effects_strip(state, c.get("effects", {})))
		out.append({"source": "event", "subject": "event|%s" % event_id, "state": "",
			"domain": String(entry.get("category", "event")),
			"due": "arrival" if arrived else "deadline", "answers": answers})


func _request_candidates(state, ns, report: Dictionary, now: int, out: Array) -> void:
	var arrived := {}
	for r in (report.get("audience_requests", {}) as Dictionary).get("arrived", []):
		arrived[String(r["id"])] = true
	# A pending request's last month is Audiences.answer_by (the deadline month since #431);
	# it lapses as the month after begins.
	for r in Audiences.pending(ns):
		var request_id := String(r["id"])
		var is_new := arrived.has(request_id)
		if not is_new and Audiences.answer_by(r) != now:
			continue
		out.append({"source": "request", "subject": "request|%s" % String(r["person_id"]),
			"state": "%s|%s" % [String(r["object"]), String(r["stance"])], "domain": "audience",
			"due": "arrival" if is_new else "deadline", "answers": _request_answers(state, ns, r)})


## Each open answer as the feeling bands the person lands in -- the sim's own
## definition (src/sim/request_landings.gd, V5.3 B7), the one the quiet-month call
## stamps `differs` with, so the call and this count cannot disagree on a request.
func _request_answers(state, ns, r: Dictionary) -> Array:
	return RequestLandings.landings(state, ns, _loader, r)


## A bid and a rescue window, per major: the stamp month and the window's last.
func _firm_candidates(state, ns, now: int, out: Array) -> void:
	for company_id in ns.companies.keys():
		var entry: Dictionary = ns.companies[company_id]
		var bidder := String(entry.get("bid_bidder", ""))
		if bidder != "":
			var is_new := int(entry.get("bid_month", -1)) == now
			if is_new or int(entry.get("bid_months_left", 0)) <= 1:
				out.append({"source": "bid", "subject": "bid|%s" % String(company_id), "state": bidder,
					"domain": "industrial", "due": "arrival" if is_new else "deadline",
					"answers": _firm_answers(state, ns, String(company_id), ["block_bid", "allow_bid"])})
	for f in Industry.failing(state, ns, _loader):
		var company_id := String(f["company_id"])
		var is_new := int((ns.companies[company_id] as Dictionary).get("failed_month", -1)) == now
		if is_new or int(f["months_left"]) <= 1:
			out.append({"source": "failing", "subject": "failing|%s" % company_id, "state": "",
				"domain": "industrial", "due": "arrival" if is_new else "deadline",
				"answers": _firm_answers(state, ns, company_id, ["subsidise"])})


## A plant closure, the month it is announced and in its last month to answer:
## each answer as its bloc offsets (the jobs a cut loses under `other`). A buyer that
## came back at the old sweetener (Negotiate PR 2, the parent's ruling (b): status
## offered) is asked again, a new state of the same subject, the month it returns.
func _closure_candidates(state, ns, now: int, out: Array) -> void:
	for row in Closures.open(ns):
		var offered := String(row["status"]) == Closures.OFFERED
		if String(row["status"]) != Closures.ANNOUNCED and not offered:
			continue
		var is_new := int(row["offered"] if offered else row["announced"]) == now
		if not is_new and int(row["due"]) - now != 1:
			continue
		var answers: Array = []
		for a in Closures.answers(state, ns, _loader, String(row["id"])):
			var strip := _effects_strip(state, {"bloc_offset": a["bloc_offset"]})
			strip["other"]["jobs"] = -float(a["jobs_lost"])
			# A buyer search, plain or countered, is a process stage (density_count's
			# `stage` axis); a buyer that came back sells, it searches nothing.
			if ["buyer", "negotiate"].has(String(a["kind"])) and not offered:
				strip["stage"] = "buyer search"
			answers.append(strip)
		out.append({"source": "closure", "subject": "closure|%s" % String(row["id"]), "state": "offered" if offered else "",
			"domain": "industrial", "due": "arrival" if is_new else "deadline", "answers": answers})


## A sector warning, the month its figure crossed into the bad band: hold, or raise
## its line by what brings the figure back (SectorWarnings' own number, so the money
## on the strip is what the answer would cost). A share move is the free answer and
## sits on no axis of the strip, so it is not what makes this decision count.
func _sector_candidates(state, ns, now: int, out: Array) -> void:
	for row in SectorWarnings.arrivals(ns, _loader, now):
		var line := String(row["line"])
		out.append({"source": "sector", "subject": "sector|%s" % String(row["id"]), "state": "",
			"domain": line, "due": "arrival",
			"answers": [{}, _effects_strip(state, SectorWarnings.raise_effects(ns, _loader, line, String(row["id"])))]})


## A regional warning, the month it is stamped: leave it, or build the band's units there.
func _unit_candidates(state, ns, now: int, out: Array) -> void:
	for key in ns.unit_warned:
		if int(ns.unit_warned[key].get("month", -1)) != now:
			continue
		var parts := String(key).split("|")
		var strips: Array = []
		for effects in UnitWarnings.answers(state, ns, _loader, parts[0], parts[1]):
			# The running cost is keyed to the type's sector, not a budget line, so it is read as
			# the warning's own stamp reads it (EventDraw.money_bn), never booked on a copy.
			var strip := _effects_strip(state, {"bloc_offset": effects.get("bloc_offset", {})})
			strip["money_bn"] = EventDraw.money_bn(ns, effects)
			strip["debt_bn"] = float(effects.get("debt_eur_bn", 0.0))
			strips.append(strip)
		out.append({"source": "unit", "subject": "unit|%s" % String(key), "state": "",
			"domain": String(_loader.unit_types[parts[0]]["line"]), "due": "arrival", "answers": strips})


## Doing nothing, then every verb Companies.available offers on the firm whose op
## answers this window.
func _firm_answers(state, ns, company_id: String, ops: Array) -> Array:
	var answers: Array = [{}]
	for action in Companies.available(state, ns, _loader.company_actions, company_id, _loader):
		var op := String((action.effects.get("company", {}) as Dictionary).get("op", ""))
		if ops.has(op):
			answers.append(_effects_strip(state, action.effects))
	return answers


## A process's ask, the month it is posted: each answer as the debt it books once
## and the bloc offsets it moves (process_asks.gd builds them from the sim's numbers).
func _process_candidates(state, ns, now: int, out: Array) -> void:
	for row in ns.processes:
		var ask: Dictionary = row.get("ask", {})
		if String(row["status"]) != "open" or ask.is_empty() or int(ask["posted"]) != now:
			continue
		var answers: Array = []
		for a in ask["answers"]:
			var strip := _effects_strip(state, {"bloc_offset": a["bloc_offset"]})
			strip["debt_bn"] = float(a["debt_eur_bn"])
			answers.append(strip)
		out.append({"source": "process", "subject": "process|%s" % String(row["id"]), "state": String(ask["kind"]),
			"domain": "industrial", "due": "arrival", "answers": answers})


## A council division the player's vote decides, the month it opens (Orgs stamps the
## swing then): its answers are the division's outcomes, which differ by construction.
func _council_candidates(state, ns, now: int, out: Array) -> void:
	for org_id in ns.orgs:
		var pending: Dictionary = Orgs.pending(state, String(org_id))
		if not bool(pending.get("player_swings", false)) \
				or int(pending.get("opened_year", 0)) * 12 + int(pending.get("opened_month", 0)) != now:
			continue
		out.append({"source": "council", "subject": "council|%s|%s" % [org_id, String(pending.get("proposal_id", ""))],
			"state": "", "domain": "council", "due": "arrival",
			"answers": [{"division": "carried"}, {"division": "falls"}]})


## A backbench bill the president has not taken a stand on, the first month it is seen:
## endorsing it costs PMB_ENDORSE_PRICE in bloc offsets, staying out costs nothing.
func _bill_candidates(state, ns, out: Array) -> void:
	for bill_id in ns.assembly_bills:
		var entry: Dictionary = ns.assembly_bills[bill_id]
		if float(entry.get("endorse_bonus", 0.0)) != 0.0 or _bills_seen.has(bill_id):
			continue
		_bills_seen[bill_id] = true
		out.append({"source": "bill", "subject": "bill|%s" % String(bill_id), "state": "", "domain": "legislature",
			"due": "arrival", "answers": [{}, _effects_strip(state, {"bloc_offset": SK.PMB_ENDORSE_PRICE})]})


## A treaty the council carried that awaits the player's assembly, the month the window
## opens (its months_left still the whole window): ratified, or it falls.
func _treaty_candidates(state, ns, out: Array) -> void:
	for org_id in ns.orgs:
		var rat: Dictionary = (state.orgs.get(org_id, {}) as Dictionary).get("ratifying", {})
		if String((rat.get("nations", {}) as Dictionary).get(ns.id, "")) != CouncilK.RATIFY_PENDING \
				or int(rat.get("months_left", 0)) != CouncilK.RATIFY_WINDOW_MONTHS:
			continue
		out.append({"source": "treaty", "subject": "treaty|%s|%s" % [org_id, String(rat.get("proposal_id", ""))],
			"state": "", "domain": "council", "due": "arrival",
			"answers": [{"division": "ratified"}, {"division": "falls"}]})


## The Regions arrival, as src/ui/region_arrival.gd tells it: the worst region past the
## rule's ratio, no fund open there, not told within the rearm. Answered by a fund at the
## lowest level and term (its bill a year and its bloc offsets), or by nothing.
func _region_candidates(state, ns, now: int, out: Array) -> void:
	var rule: Dictionary = _loader.region_fund_rule
	if rule.is_empty() or not bool(ns.in_government):
		return
	var found: Dictionary = RegionArrival.worst(state, ns)
	if found.is_empty() or float(found["problem"]["ratio"]) < float(rule["arrival"]["ratio"]):
		return
	var id := String(found["region"].id)
	for row in RegionFunds.open_funds(ns):
		if String(row["region_id"]) == id:
			return
	if _regions_told.has(id) and now - int(_regions_told[id]) < int(rule["arrival"]["rearm_months"]):
		return
	_regions_told[id] = now
	var fund: Dictionary = RegionFunds.estimate(state, ns, _loader, id, float(rule["share_pct"][0]), int(rule["years"][0]))
	var answer := {}
	if bool(fund.get("ok", false)):
		answer = _effects_strip(state, {"bloc_offset": fund["bloc_offset"]})
		answer["money_bn"] = -float(fund["eur_bn_per_year"])
	out.append({"source": "region", "subject": "region|%s" % id, "state": "", "domain": "regions",
		"due": "arrival", "answers": [{}, answer]})


func _programme_candidate(state, ns, programme: Array) -> Dictionary:
	var answers: Array = [{}]
	for entry in programme:
		answers.append(_effects_strip(state, entry.get("immediate", {})))
	return {"source": "programme", "subject": "programme|%d" % int(ns.terms_served), "state": "",
		"domain": "programme", "due": "arrival", "answers": answers}


## One answer's strip (density_count.gd's header): money through the sim's own
## applier on a copy, approval and arrows from the bloc offsets, and the channels
## the strip does not print under `other`.
func _effects_strip(state, effects: Dictionary) -> Dictionary:
	var strip := {"arrows": {}, "other": {}}
	var offsets: Dictionary = effects.get("bloc_offset", {})
	var weighted := 0.0
	for bloc in offsets:
		strip["arrows"][bloc] = DensityCount.arrow(float(offsets[bloc]))
		weighted += float(OpinionK.BLOC_SIZE.get(bloc, 0.0)) * float(offsets[bloc])
	strip["approval"] = float(OpinionK.APPROVAL_SPAN) * weighted
	var fiscal := {}
	for key in ["spending_pct_gdp", "tax_rates_pct", "other_revenue_pct_gdp"]:
		if effects.has(key):
			fiscal[key] = effects[key]
	if not fiscal.is_empty():
		strip["money_bn"] = _balance_move(state, fiscal)
	for term in effects.get("society", {}):
		var v = effects["society"][term]
		strip["other"]["society|%s" % term] = float(v.get("", 0.0)) if typeof(v) == TYPE_DICTIONARY else float(v)
	var company: Dictionary = effects.get("company", {})
	if company.has("sector"):
		strip["other"]["company|%s" % String(company["sector"])] = float(company.get("burden", 0.0))
	return strip


## The balance move, EUR bn a year, of a choice's fiscal channels: applied on a copy
## through Legislature.apply_effects (what the answer books), recomputed, read off
## the deficit. Positive is a better balance.
func _balance_move(state, fiscal: Dictionary) -> float:
	var copy = state.duplicate_state()
	var cns = copy.player()
	Budget.recompute(copy, cns)
	var before := float(cns.deficit_pct_gdp)
	Legislature.apply_effects(copy, cns, fiscal, _loader, "laws")
	Budget.recompute(copy, cns)
	return -(float(cns.deficit_pct_gdp) - before) * float(cns.gdp_eur_bn) / 100.0


func _print_density(run: Dictionary) -> void:
	var b: Dictionary = run["band"]
	var t: Dictionary = run["tally"]
	print("%s %-6s %3d months  B7 %s: >= 1 in %.0f %% of months, mean %.2f, max %d, longest none %d, over %d: %d, quarters with %d domains %d/%d" % [
		run["nation"], run["regime"], int(b["months"]), "PASS" if bool(b["pass"]) else "FAIL",
		100.0 * float(b["share"]), float(b["mean"]), int(b["max"]), int(b["longest_none"]),
		DensityCount.BAND_MAX, int(b["over_max"]), DensityCount.BAND_DOMAINS, int(b["quarters_ok"]), int(b["quarters"])])
	var w: Dictionary = run["band_world"]
	print("    world only (no own-process asks): B7 %s, >= 1 in %.0f %% of months, mean %.2f, longest none %d" % [
		"PASS" if bool(w["pass"]) else "FAIL", 100.0 * float(w["share"]), float(w["mean"]), int(w["longest_none"])])
	if not (run.get("closure_picks", {}) as Dictionary).is_empty():
		print("    closure answers %s" % JSON.stringify(run["closure_picks"]))
		print("    sector answers %s" % JSON.stringify(run["sector_answers"]))
	print("    the quiet-month call brought %s" % JSON.stringify(run.get("called", {})))
	print("    counted %s; dull %s (saved by %s); repeats %s" % [
		JSON.stringify(t["counted"]), JSON.stringify(t["dull"]), JSON.stringify(t["saved_by"]), JSON.stringify(t["repeat"])])
	var empty := {}
	var dates: Array = []
	for row in run["rows"]:
		if int(row["count"]) > 0:
			continue
		dates.append("%04d-%02d" % [int(row["year"]), int(row["month"])])
		for tag in row["tags"]:
			empty[tag] = int(empty.get(tag, 0)) + 1
	print("    empty months %d %s; with %s" % [dates.size(), JSON.stringify(dates), JSON.stringify(empty)])
	var s: Dictionary = run["month_stop"]
	print("    MONTH STOP %s: %.0f %% of %d governing months stop, no_candidate %d, unstopped_lapse %d, %.1f stops a year; holds %s; lapses seen %s" % [
		"PASS" if bool(s["pass"]) else "FAIL", 100.0 * float(s["share"]), int(s["governing"]),
		(s["no_candidate"] as Array).size(), (s["unstopped_lapse"] as Array).size(), float(s["stops_a_year"]),
		JSON.stringify(s["counts"]), JSON.stringify(s["lapses_seen"])])
	for row in s["no_candidate"]:
		print("      no_candidate %s" % JSON.stringify(row))
	if not (s["unstopped_lapse"] as Array).is_empty():
		print("      unstopped_lapse %s" % JSON.stringify(s["unstopped_lapse"]))
	for key in ["uncovered", "empty_stops"]:
		if not (s[key] as Array).is_empty():
			print("      %s %s" % [key, JSON.stringify(s[key])])
