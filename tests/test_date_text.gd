extends SceneTree

## Headless test: godot --headless --script res://tests/test_date_text.gd
## Non-zero exit on any failure.
##
## V5.1b2. Every date the interface prints goes through DateText, so a language
## translates the month names once. The Diary used to read the English table
## directly ("Calendrier -- JAN 2026" beside a clock that said JANV); this pins the
## formatter and fails if a panel indexes a month table of its own again.

const DateText = preload("res://src/ui/date_text.gd")
const Strings = preload("res://src/ui/strings.gd")
const LeverWords = preload("res://src/ui/lever_words.gd")
const BookingWords = preload("res://src/ui/booking_words.gd")
const CalendarK = preload("res://src/sim/calendar_constants.gd")

## The short-form date calls each src/ui file may still hold: labels, columns, axes, dropdowns, dated
## prefixes. A sentence reads its date in full (G3 decision 4), so a new short label raises its row here.
const SHORT_CALLS := {"approval_causes_chart.gd": 1, "approval_draw.gd": 1, "audience_driver.gd": 2, "audience_verbs.gd": 2, "calendar_panel.gd": 2, "chart_line.gd": 1,
	"diary_grid.gd": 6, "economy_vote.gd": 1, "events_panel.gd": 3, "file_read.gd": 1, "finance_foot.gd": 1,
	"finance_sheet.gd": 1, "front_page.gd": 1, "growth_columns.gd": 2, "lever_words.gd": 1, "order_paper.gd": 3, "person_card.gd": 4,
	"overview_term.gd": 1, "register_lanes.gd": 1, "sectors_timeline.gd": 2, "term_lane.gd": 5, "term_reads.gd": 1, "timeline_bar.gd": 2,
	"visit_booking.gd": 2, "works_bill.gd": 1, "works_lane.gd": 1, "works_sheet.gd": 1}

var _failures: Array[String] = []


func _init() -> void:
	Strings.set_language("en")
	if DateText.day_month_year(1, 1, 2026) != "01 JAN 2026":
		_fail("an English date should read 01 JAN 2026, got %s" % DateText.day_month_year(1, 1, 2026))
	# G3's forms (g3-spec.md decision 4): "3 Mar" short, "March 2026" for a month's title.
	if DateText.day_mon(3, 3) != "3 Mar" or DateText.day_mon(1, 1) != "1 Jan" or DateText.day_mon(31, 12) != "31 Dec":
		_fail("day_mon: %s, %s, %s" % [DateText.day_mon(3, 3), DateText.day_mon(1, 1), DateText.day_mon(31, 12)])
	if DateText.day_long(31, 1) != "31 January" or DateText.day_long(3, 3) != "3 March" or DateText.date_long(1, 1, 2026) != "1 January 2026":
		_fail("day_long / date_long: %s, %s, %s" % [DateText.day_long(31, 1), DateText.day_long(3, 3), DateText.date_long(1, 1, 2026)])
	if DateText.month_long_year(3, 2026) != "March 2026":
		_fail("month_long_year: %s" % DateText.month_long_year(3, 2026))
	if DateText.month_year(5, 2027) != "MAY 2027" or DateText.day_month(3, 12) != "03 DEC":
		_fail("month_year / day_month in English: %s, %s" % [DateText.month_year(5, 2027), DateText.day_month(3, 12)])
	if DateText.month_long(1) != "January" or DateText.month_long(12) != "December":
		_fail("the long names should be English in English")
	Strings.set_language("fr")
	# The same call under French gives the translated abbreviation, everywhere at once.
	if DateText.month(1) == "JAN" or DateText.day_month_year(1, 1, 2026) != "01 %s 2026" % DateText.month(1):
		_fail("a French date should use the translated month, got %s" % DateText.day_month_year(1, 1, 2026))
	for m in range(1, 13):
		if DateText.month(m).strip_edges() == "":
			_fail("month %d has no name in French" % m)
	Strings.set_language("en")
	# Out-of-range months clamp rather than index past the table.
	if DateText.month(0) != "JAN" or DateText.month(13) != "DEC":
		_fail("a month outside 1-12 should clamp")
	# A month index is 1-based and its year turns after December (QA on #451): December must stay December.
	for year in [2026, 2027]:
		if LeverWords.when_long(year * 12 + 12) != "December %d" % year or LeverWords.when_long(year * 12 + 1) != "January %d" % year:
			_fail("when_long: %s / %s around the turn of %d" % [LeverWords.when_long(year * 12 + 12), LeverWords.when_long(year * 12 + 1), year])
		if LeverWords.when(year * 12 + 12) != "DEC %d" % year or LeverWords.when(year * 12 + 1) != "JAN %d" % year:
			_fail("when: %s / %s around the turn of %d" % [LeverWords.when(year * 12 + 12), LeverWords.when(year * 12 + 1), year])
	_check_promise_sentences()
	_check_booking_refusals()
	_check_no_private_month_tables()
	_check_short_dates_stay_labels()
	_check_local_stamp()
	_finish()
	quit(1 if not _failures.is_empty() else 0)


## Every sentence LeverWords writes about a dated word reads the long month (decision 4); the due
## field's own short form belongs to the dropdown alone.
func _check_promise_sentences() -> void:
	var due := 2027 * 12 + 3
	var feel := {"grudge": 0.0, "rapport": 0.0, "loyalty": 0.0, "office": false}
	var said := {"spends_text": LeverWords.spends_text({"promise": 1.0}, feel, due),
		"paid_text, iou": LeverWords.paid_text({"iou": due}, {}, Callable(), feel),
		"paid_text, promise": LeverWords.paid_text({"promise": due}, {}, Callable(), feel)}
	for kind in ["iou", "pledge", "delegated", "promise"]:
		said["commitment_text, %s" % kind] = LeverWords.commitment_text(kind, "A", "B", due)
	for what in said:
		if not String(said[what]).contains("March 2027") or String(said[what]).contains("MAR 2027"):
			_fail("%s does not read the long month: '%s'" % [what, said[what]])


## The diary refuses with a code and data (Calendar.refusal); BookingWords has a sentence for
## every REFUSE_ const, walked rather than listed, and a date in one reads through DateText.
func _check_booking_refusals() -> void:
	var date := {"year": 2027, "month": 5, "day": 1}
	var constants: Dictionary = (CalendarK as Script).get_script_constant_map()
	var said := {}
	for key in constants:
		if String(key).begins_with("REFUSE_"):
			var code: String = constants[key]
			said[code] = BookingWords.refusal({"code": code, "date": date, "months": 12})
			if said[code] == "" or said[code].contains(code) or said[code].contains("%"):
				_fail("%s has no sentence: '%s'" % [key, said[code]])
			elif said.values().count(said[code]) > 1:
				_fail("%s shares its sentence: '%s'" % [key, said[code]])
	if said.is_empty():
		_fail("no REFUSE_ const found: the walk reads nothing")
	var want := {
		CalendarK.REFUSE_HORIZON: "more than 12 months ahead",
		CalendarK.REFUSE_BOOKED: "already booked for 1 May 2027",
		CalendarK.REFUSE_HOST: "they cannot host this again before 1 May 2027",
		CalendarK.REFUSE_TAKEN: "taken by the booking on 1 May 2027",
	}
	for code in want:
		if said.get(code, "") != want[code]:
			_fail("%s reads '%s', want '%s'" % [code, said.get(code, ""), want[code]])
	var one := BookingWords.refusal({"code": CalendarK.REFUSE_HORIZON, "months": 1})
	if one != "more than 1 month ahead":
		_fail("a one-month horizon reads '%s'" % one)
	if BookingWords.refusal({}) != "" or BookingWords.of({"reason": ""}) != "":
		_fail("no refusal is worded: '%s' / '%s'" % [BookingWords.refusal({}), BookingWords.of({"reason": ""})])
	# A row of another system keeps its own words; one carrying the diary's data is worded from it.
	var taken := {"code": CalendarK.REFUSE_TAKEN, "date": date}
	if BookingWords.of({"reason": "after the last day they can see you", "refusal": {}}) != "after the last day they can see you":
		_fail("BookingWords.of lost another system's words")
	if BookingWords.of({"error": CalendarK.REFUSE_TAKEN, "refusal": taken}, "error") != want[CalendarK.REFUSE_TAKEN]:
		_fail("BookingWords.of did not word the diary's data")
	# The month follows the language, as every date does.
	Strings.set_language("fr")
	if not BookingWords.refusal(taken).contains(DateText.date_long(1, 5, 2027)) or BookingWords.refusal(taken).contains("May"):
		_fail("a French refusal's date is not DateText's: '%s'" % BookingWords.refusal(taken))
	Strings.set_language("en")


## V5.1-c4.1 (QA #48): the save list printed a save's time in UTC -- 20:35 for a
## save made at 22:35 in Paris. The stamp is local: UTC plus the bias in minutes,
## rolling the date when the hour does.
func _check_local_stamp() -> void:
	var at := int(Time.get_unix_time_from_datetime_string("2026-10-21T20:35:00"))
	if DateText.local_stamp(at, 120) != "2026-10-21 22:35":
		_fail("20:35 UTC at +120 min should read 2026-10-21 22:35, got %s" % DateText.local_stamp(at, 120))
	var late := int(Time.get_unix_time_from_datetime_string("2026-10-21T23:30:00"))
	if DateText.local_stamp(late, 120) != "2026-10-22 01:30":
		_fail("23:30 UTC at +120 min should roll to 2026-10-22 01:30, got %s" % DateText.local_stamp(late, 120))
	if DateText.local_stamp(at, -300) != "2026-10-21 15:35":
		_fail("20:35 UTC at -300 min should read 2026-10-21 15:35, got %s" % DateText.local_stamp(at, -300))


## The English table lives in date_text.gd (and clock_cluster.gd aliases it for callers
## that want the names); no panel may index a month table itself, which is how the
## Diary came to print a month the clock did not.
func _check_no_private_month_tables() -> void:
	for name in DirAccess.get_files_at("res://src/ui"):
		if not String(name).ends_with(".gd") or name == "date_text.gd":
			continue
		var text := FileAccess.get_file_as_string("res://src/ui/%s" % name)
		for line in text.split("\n"):
			# Any month table: the council kept its own ("Jan", "Feb" ... read as MONTHS[i])
			# beside a clock that printed JANV, until V5.1b3.
			if line.contains("MONTH_NAMES[") or line.contains("MONTH_NAMES.size") or line.contains("MONTHS[") \
					or line.to_lower().contains("\"jan\", \"feb\""):
				_fail("%s reads a month table directly instead of DateText: %s" % [name, line.strip_edges()])


## QA on #470: 18 changed sentences could go back to "31 JAN" with every test green. One count per file
## catches a sentence returning to the short form without staging each screen.
func _check_short_dates_stay_labels() -> void:
	var short := RegEx.create_from_string("\\b(DateText\\.(month|day_month|month_year|day_month_year|day_mon|mon_year)|(Lever)?Words\\.when)\\(")
	var seen := 0
	for name in DirAccess.get_files_at("res://src/ui"):
		if not String(name).ends_with(".gd"):
			continue
		var calls := 0
		for line in FileAccess.get_file_as_string("res://src/ui/%s" % name).split("\n"):
			if not line.strip_edges().begins_with("#"):
				calls += short.search_all(line).size()
		seen += calls
		if calls > int(SHORT_CALLS.get(name, 0)):
			_fail("%s holds %d short-form date calls, %d allowed: a sentence takes date_long, day_long, month_long_year or when_long; a new short label raises SHORT_CALLS" % [name, calls, int(SHORT_CALLS.get(name, 0))])
	if seen == 0:
		_fail("the short-form scan found no call at all: its pattern no longer matches the source")


func _fail(message: String) -> void:
	if _failures.size() < 20:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_date_text: all checks passed")
	else:
		for f in _failures:
			printerr(f)
