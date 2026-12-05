extends SceneTree

## Headless test: godot --headless --script res://tests/test_calendar_panel.gd
## Non-zero exit on any failure.
##
## U6a's surface. Loads the actual main scene and drives it a frame at a time --
## a Control outside the scene tree has not run _ready(), so everything it builds
## is null. See docs/engine-decision.md.
##
## Every assertion is a MUTATION check scoped to this panel's own containers. A
## "some label exists" walk from the scene root passes against the action bar and
## proves nothing, which is the failure tests/test_nation_panel.gd records.
##
## The two that matter most are the ones a green suite could otherwise hide:
##
##   - the strip shows dated state the player NEVER BOOKED. That is U6a's whole
##     headline, and a panel that only ever draws the player's own bookings would
##     be a to-do list. It has to have an election on it out of the box.
##   - a refused booking SAYS SO on screen. docs/trade-model.md's unread
##     `refused_by_partner` shipped a live button that refused silently, and this
##     project has now recorded that failure three times.

const Calendar = preload("res://src/sim/calendar.gd")
const K = preload("res://src/sim/calendar_constants.gd")

## U5a's usable band. A window taller than this has rows the player cannot reach,
## which is a fold no headless assertion can see -- so the one thing that CAN be
## checked headlessly is that the panel does not open past it.
const USABLE_BAND_PX := 886.0

const UiTheme = preload("res://src/ui/ui_theme.gd")
const DateText = preload("res://src/ui/date_text.gd")
const VisitBooking = preload("res://src/ui/visit_booking.gd")
const Legislature = preload("res://src/sim/legislature.gd")
const LawGate = preload("res://src/sim/law_gate.gd")
const Strings = preload("res://src/ui/strings.gd")
const DiaryLabels = preload("res://src/ui/diary_labels.gd")

var _failures: Array[String] = []
var _main
var _frame := 0


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 2:
		return false  # let the scene's _ready() run
	if _frame == 2:
		_run()
		# #439 QA T2: a visit verb fills the form at 1920x1080 and the page shows its Book.
		root.size = Vector2i(1920, 1080)
		_fill_a_visit()
	elif _frame == 6:
		_check_book_in_sight("text 100")
		_finish()
	return false


func _fill_a_visit() -> void:
	var action = _main._loader.diplomatic_actions[0]
	_main._calendar_panel.fill_booking(String(action.id), "DEU", _main._windows)


## The Diary lays out its own sheets, so its page draws no fold mark: the form a verb filled has
## to bring its Book into the page's sight itself.
func _check_book_in_sight(where: String) -> void:
	var book: Control = _main._calendar_panel.primary_action()
	var scroll: ScrollContainer = _main._windows.frame("calendar")._scroll
	if book == null:
		_fail("%s: premise: the filled form has no Book to press" % where)
	elif book.get_global_rect().end.y > scroll.get_global_rect().end.y + 0.5:
		_fail("%s: a visit verb filled the form and its Book sits below the page (%.0f, the page ends %.0f)" % [where, book.get_global_rect().end.y, scroll.get_global_rect().end.y])


func _run() -> void:
	if _main._state == null:
		_fail("main scene did not build a GameState")
		return
	if _main._calendar_panel == null:
		_fail("main scene did not build a calendar panel")
		return

	var panel = _main._calendar_panel
	var state = _main._state

	_check_registered_and_reachable()
	_check_fits_the_band(panel)
	_check_strip_shows_unbooked_dates(panel, state)
	_check_strip_spans_the_horizon(panel, state)
	_check_booking_appears_on_the_strip(panel, state)
	_check_a_refusal_is_printed(panel, state)
	_check_the_form_offers_what_can_be_booked(panel)
	_check_away_line_months(panel, state)
	_check_a_visit_verb_opens_the_fold(panel)
	_check_only_a_wait_announces_a_return(panel, state)  # last: it passes two laws


## #498: a passage writes a wait even on a law that stays shut after it (an electoral Act in
## force). The Diary says "Available again" only where the wait is what shuts the law, and a
## row it drops leaves no hole in LATER.
func _check_only_a_wait_announces_a_return(panel, state) -> void:
	var ns = state.player()
	var act = null
	var plain = null
	for law in _main._loader.laws:
		if law.once or law.cooldown_months <= 0 or law.repeals != "":
			continue
		var inst: Dictionary = law.effects.get("institutional", {})
		if act == null and inst.has("election_system") and String(inst["election_system"]) != ns.election_system:
			act = law
		elif plain == null and inst.is_empty():
			plain = law
	if act == null or plain == null:
		_fail("stage: no repeatable electoral Act and plain law with a wait")
		return
	Legislature.apply(state, ns, act, _main._loader)
	Legislature.apply(state, ns, plain, _main._loader)
	if LawGate.shut(ns, act) != LawGate.IN_FORCE or LawGate.shut(ns, plain) != LawGate.COOLDOWN:
		_fail("stage: the gate reads '%s' for the Act and '%s' for the plain law" % [LawGate.shut(ns, act), LawGate.shut(ns, plain)])
		return
	var shut_line: String = "Available again: %s" % Strings.law_name(act)
	var open_line: String = "Available again: %s" % Strings.law_name(plain)

	# Inside the horizon: the Act's wait ends first, so "Next" is where it would be named.
	state.appointments.clear()  # "Next" would name an earlier booking
	ns.law_cooldown_months[act.id] = 1
	ns.law_cooldown_months[plain.id] = 2
	_refresh(panel)
	if panel._next_up.text.contains(shut_line) or not panel._next_up.text.contains(open_line):
		_fail("Next read '%s', not the plain law's return" % panel._next_up.text)
	for months in [1, 2]:
		var total: int = state.year * 12 + (state.month - 1) + months
		panel._grid.show_month(total / 12, total % 12 + 1)
		panel._grid._pick(1)
		var day := "\n".join(_live_lines(panel._body))
		if months == 1 and day.contains(shut_line):
			_fail("the month page announces a law in force: '%s'" % shut_line)
		if months == 2 and not day.contains(open_line):
			_fail("the month page lost the plain law's return: '%s'" % day)

	# Past the horizon: LATER drops the Act and still fills to its cap.
	ns.law_cooldown_months[act.id] = K.BOOKING_HORIZON_MONTHS + 1
	ns.law_cooldown_months[plain.id] = K.BOOKING_HORIZON_MONTHS + 2
	for i in K.LATER_SHOWN:
		ns.diplo_cooldown_months["state_visit|%s" % state.nations.keys()[i]] = K.BOOKING_HORIZON_MONTHS + 3
	_refresh(panel)
	var lines := _live_lines(panel._body)
	var later := lines.slice(lines.find("LATER") + 1)  # the footer is the body's last section
	var all := "\n".join(later)
	if all.contains(shut_line) or not all.contains(open_line):
		_fail("LATER read:\n%s" % all)
	if later.size() != K.LATER_SHOWN:
		_fail("LATER drew %d rows of %d" % [later.size(), K.LATER_SHOWN])

	# Nothing inside the horizon: "Next" then reads past it, and skips the Act there too.
	state.appointments.clear()
	ns.diplo_cooldown_months.clear()
	ns.event_queue.clear()
	for org in state.orgs.values():
		org["months_to_next"] = 0
	if not Calendar.upcoming(state, K.BOOKING_HORIZON_MONTHS).is_empty():
		_fail("stage: the horizon is not empty: %s" % [Calendar.upcoming(state, K.BOOKING_HORIZON_MONTHS)])
	_refresh(panel)
	if panel._next_up.text.contains(shut_line) or not panel._next_up.text.contains(open_line):
		_fail("Next past the horizon read '%s'" % panel._next_up.text)

	# A drafted law's wait row says its name, never its id.
	ns.custom_laws["draft_named"] = {"id": "draft_named", "name": "Harbour Dues Act"}
	var named: String = panel._fixed_text({"kind": K.FIXED_COOLDOWN, "ref": "draft_named"})
	if named != "Available again: Harbour Dues Act":
		_fail("a drafted law's wait row read '%s'" % named)

	# A drafted repeal is on no book: the composed register names it, and spent it is dropped.
	ns.custom_laws["draft_spent_repeal"] = {"id": "draft_spent_repeal", "repeals": "nothing_passed"}
	ns.law_cooldown_months["draft_spent_repeal"] = 5
	if not DiaryLabels.announced([{"kind": K.FIXED_COOLDOWN, "ref": "draft_spent_repeal"}], state, _main._loader).is_empty():
		_fail("a spent drafted repeal is announced as available again")


## The label texts under `node` as of the last refresh: the rows it replaced are still in
## the tree until the frame ends.
func _live_lines(node) -> Array:
	if node.is_queued_for_deletion():
		return []
	var out: Array = [node.text] if node is Label else []
	for child in node.get_children():
		out.append_array(_live_lines(child))
	return out


## The two lines main.gd's own comment predicted three sessions ago. Checked
## because a panel that is built but never registered is invisible, and nothing
## else in this file would notice.
func _check_registered_and_reachable() -> void:
	if not _main._windows.is_open("calendar"):
		_main._windows.open("calendar")
	if _main._windows.frame("calendar") == null:
		_fail("no window frame registered under the id 'calendar'")

	# V5.1-c2.3: the sidebar's route, the only one -- the domain that holds the
	# tab is listed, and the tab is one of its tabs.
	var Domains = load("res://src/ui/domains.gd")
	var domain: String = Domains.domain_of("calendar")
	if not _main._hud.sidebar.entry_ids().has(domain) or not Domains.tabs(domain, _main._windows.panel_ids()).has("calendar"):
		_fail("the sidebar does not reach 'calendar' (domain '%s') -- the panel is unreachable without it" % domain)


func _check_fits_the_band(panel) -> void:
	if panel.custom_minimum_size.y > USABLE_BAND_PX:
		_fail("the diary opens at %.0fpx, past U5a's %.0fpx usable band" % [
			panel.custom_minimum_size.y, USABLE_BAND_PX,
		])


## THE HEADLINE, and the one assertion in this file written against a measured
## fact rather than an intention. A brand-new game has booked nothing. U6a
## measured nothing dated inside the strip's own horizon either; since V4.5b1
## (one proposal per presidency, PROPOSAL_INTERVAL_MONTHS 6) the councils' first
## openings fall six months in, so the horizon carries those and nothing else.
## France's presidential election is sixteen months out and the legislative
## election forty-one, both past the horizon, so the "later" footer is still what
## names the dates that matter most. Cooldowns do not exist until the player has
## acted. If this fails, the diary opens with the big dates missing.
func _check_strip_shows_unbooked_dates(panel, state) -> void:
	if not state.appointments.is_empty():
		_fail("a new game started with %d bookings -- this check needs an empty diary to mean anything" % state.appointments.size())
		return

	_refresh(panel)
	var text := _strip_text(panel)
	var carries := false
	for label in [
		panel.FIXED_LABEL[K.FIXED_ELECTION],
		panel.FIXED_LABEL[K.FIXED_EP_ELECTION],
		panel.FIXED_LABEL[K.FIXED_EXECUTIVE],
		panel.FIXED_LABEL[K.FIXED_COUNCIL_PROPOSAL],
	]:
		if text.contains(String(label)):
			carries = true
	if not carries:
		_fail("a new game's diary opened with no dated state anywhere on it -- U6a's headline is that the game already knows these dates")
	if not text.contains("LATER"):
		_fail("no `later` footer was drawn -- a new game's elections are all past the horizon, and the footer is what names them")
	# And it must be readable WITHOUT scrolling. The footer sits under thirteen
	# em dashes on a new game, so the strip alone answers "what is coming" only
	# for a player who already scrolled to find out that nothing is.
	if not panel._next_up.text.begins_with("Next:"):
		_fail("the always-visible next-up line read '%s' -- a new game's only content is below the fold of the strip's own scroll" % panel._next_up.text)


## Twelve months plus the current one. U6a's probe measured 31 % of months
## carrying a dated event and drew a strip; V5.2 b+ R8 made the Diary a month grid
## (the author's call) -- paged, so every month of the horizon is still one press
## away, and a later session quietly shortening the paging would undo the finding.
func _check_strip_spans_the_horizon(panel, state) -> void:
	_refresh(panel)
	var months_shown := 0
	for offset in range(K.BOOKING_HORIZON_MONTHS + 1):
		var total: int = state.year * 12 + (state.month - 1) + offset
		# G3 S2: the month's title is written in full ("March 2026", g3-spec.md decision 4).
		var heading: String = preload("res://src/ui/date_text.gd").month_long_year(total % 12 + 1, total / 12)
		panel._grid.show_month(total / 12, total % 12 + 1)
		if panel._grid._title.text == heading:
			months_shown += 1
	if months_shown != K.BOOKING_HORIZON_MONTHS + 1:
		_fail("the grid paged to %d months, expected %d" % [
			months_shown, K.BOOKING_HORIZON_MONTHS + 1,
		])


func _check_booking_appears_on_the_strip(panel, state) -> void:
	var total: int = state.year * 12 + (state.month - 1) + 3
	var entry := Calendar.make_entry(
		K.KIND_DIPLOMATIC, total / 12, total % 12 + 1, 11, "state_visit", "DEU"
	)
	var result: Dictionary = Calendar.book(state, entry)
	if not bool(result["ok"]):
		_fail("the panel test could not book a state visit: %s" % String(result["error"]))
		return

	_refresh(panel)
	# The grid: the booking's day, picked, lists it (R8).
	panel._grid.show_month(total / 12, total % 12 + 1)
	panel._grid._pick(11)
	if not _strip_text(panel).contains("State Visit"):
		_fail("a booking made it into the register and never appeared on its day")

	# And it carries a cancel button, which a fixed date must not -- the player
	# cannot move an election.
	var cancels := 0
	for node in _walk(panel._body):
		if node is Button and String(node.text) == "Cancel":
			cancels += 1
	if cancels != 1:
		_fail("the day list drew %d cancel buttons for one booking" % cancels)


## A refusal must be visible. The same verb again is the refusal that is easiest
## to trigger and hardest to explain if it is silent.
## An audience is booked from its request and an address is given at once: the form's kinds
## are the other three, and picking one reads that kind.
func _check_the_form_offers_what_can_be_booked(panel) -> void:
	if panel._kind_pick.item_count != 3:
		_fail("the form offers %d kinds" % panel._kind_pick.item_count)
	for i in panel._kind_pick.item_count:
		var kind: String = String(K.KINDS[i])
		if kind == K.KIND_AUDIENCE or kind == K.KIND_ADDRESS:
			_fail("the form's item %d reads %s" % [i, kind])


func _check_a_refusal_is_printed(panel, state) -> void:
	var total: int = state.year * 12 + (state.month - 1) + 4
	var twin := Calendar.make_entry(
		K.KIND_DIPLOMATIC, total / 12, total % 12 + 1, 2, "state_visit", "DEU"
	)
	var before: int = state.appointments.size()
	var result: Dictionary = Calendar.book(state, twin)
	if bool(result["ok"]):
		_fail("the same verb booked twice -- the previous check left one in flight")
		return
	if state.appointments.size() != before:
		_fail("a refused booking still changed the register")

	panel._status.text = ""
	panel._on_book.call()
	# _on_book reads the form rather than this entry, so the only thing asserted
	# here is that the status line is WRITTEN to at all -- a panel that leaves it
	# blank after a press is one where a refusal goes unsaid.
	if panel._status.text.is_empty():
		_fail("pressing Book left the status line empty -- a refusal the player cannot read is `refused_by_partner` a fourth time")


## B8 (playtest 2026-09-16): the away suffix printed both month tokens even when
## the whole trip sat inside one month -- "(away 08-16, MAR-MAR)" -- which every
## single-month trip renders as a duplicate. One month prints once; a trip that
## crosses a month boundary keeps the span form. Exercised through the panel's
## own line builder, so a formatter regression fails here and not on a player's
## screen. Checked as "no repeated token" rather than the exact string, so a
## later copy edit that keeps the rule stays green.
func _check_away_line_months(panel, state) -> void:
	var year: int = state.year
	# Far enough ahead that the horizon and the passed-date refusals stay out of
	# the way; the formatter reads only the entry.
	var month: int = state.month + 3 if state.month <= 8 else 3
	var single := Calendar.make_entry(
		K.KIND_DIPLOMATIC, year, month, 20, "state_visit", "DEU", "", "", "", "", 3
	)
	var one: String = panel._booking_text(single)
	if not one.contains("(away "):
		_fail("a booking with travel produced no away suffix: '%s'" % one)
	var halves: PackedStringArray = one.split("(")
	var away: String = halves[halves.size() - 1]
	var tokens: PackedStringArray = away.replace("–", " ").replace("-", " ").replace(",", " ").split(" ", false)
	for i in tokens.size():
		for j in range(i + 1, tokens.size()):
			if tokens[i] == tokens[j] and String(tokens[i]).length() == 3 \
					and String(tokens[i]) == String(tokens[i]).to_upper():
				_fail("the away suffix repeats a month token: '%s'" % one)
				return

	var crossing := Calendar.make_entry(
		K.KIND_DIPLOMATIC, year, month, 2, "summit", "ITA", "", "", "", "", 6
	)
	var two: String = panel._booking_text(crossing)
	var d: Dictionary = Calendar.departure(crossing)
	var h: Dictionary = Calendar.arrival_home(crossing)
	if int(d["month"]) == int(h["month"]):
		_fail("the multi-month fixture did not actually cross a month boundary")
		return
	var dm: String = DateText.month(int(d["month"])).substr(0, 3)
	var hm: String = DateText.month(int(h["month"])).substr(0, 3)
	if not two.contains(dm) or not two.contains(hm):
		_fail("a month-crossing trip lost one of its months: '%s'" % two)
	if not two.contains("–"):
		_fail("the two-month away form lost its month span dash: '%s'" % two)

	# The booking form's sentence says the same trip in full, and keeps the rule: one month once.
	var home: Dictionary = Calendar.arrival_home(single)
	var inside: String = VisitBooking.form_note(state, single)["travel"]
	var want := "Away %d–%d %s (" % [int(Calendar.departure(single)["day"]), int(home["day"]), DateText.month_long(month)]
	if not inside.begins_with(want):
		_fail("a trip inside one month does not read '%s...': '%s'" % [want, inside])
	var across: String = VisitBooking.form_note(state, crossing)["travel"]
	want = "Away %d %s – %d %s (" % [int(d["day"]), DateText.month_long(int(d["month"])), int(h["day"]), DateText.month_long(int(h["month"]))]
	if not across.begins_with(want):
		_fail("a month-crossing trip does not read '%s...': '%s'" % [want, across])


## Pass 2 TAKE 2 (#434): a nation's visit verb fills the booking form (main.gd's
## book_requested); the form lives in the "Book an act" fold, so the fold must open with it,
## or the player lands on a page with nothing filled in sight.
func _check_a_visit_verb_opens_the_fold(panel) -> void:
	var fold := panel.find_child("BookAnAct", true, false) as Button
	if fold == null or fold.button_pressed:
		_fail("premise: no closed Book an act fold")
		return
	var action = _main._loader.diplomatic_actions[0]
	panel.fill_booking(String(action.id), "DEU", _main._windows)
	if not fold.button_pressed or not panel._kind_pick.is_visible_in_tree():
		_fail("a visit verb filled a booking form left hidden in the closed fold")


func _refresh(panel) -> void:
	panel.show()
	panel.mark_dirty()
	panel._process(0.0)


## Scoped to the strip's own container. A walk from the scene root would read the
## top bar's date and pass whatever this panel drew.
func _strip_text(panel) -> String:
	var text := ""
	for node in _walk(panel._body):
		if node is Label:
			text += node.text + "\n"
	return text


func _walk(node) -> Array:
	var out: Array = [node]
	for child in node.get_children():
		out.append_array(_walk(child))
	return out


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_calendar_panel: all checks passed")
	else:
		for f in _failures:
			printerr("FAIL: %s" % f)
	_main.queue_free()
	quit(0 if _failures.is_empty() else 1)
