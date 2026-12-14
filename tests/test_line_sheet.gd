extends SceneTree

## V5.4 card I-S3c: "What it changes" on the New line sheet, state by state, from hand-made answers of the what-if's
## shape (src/sim/line_whatif.gd): computing, two openings, one region, nothing at all, a trip to a third nation, the
## rail works paying first, a total that steps down, and which trip a row names. test_line_mode.gd runs the real job.

const DataLoader = preload("res://src/core/data_loader.gd")
const Block = preload("res://src/ui/line_whatif_block.gd")
const LineWhatIf = preload("res://src/sim/line_whatif.gd")
const Chart = preload("res://src/ui/line_whatif_chart.gd")
const FigureRow = preload("res://src/ui/figure_row.gd")

## Today is January 2026 and the next vote May 2027, as year * 12 + month - 1.
const MONTH := 2026 * 12
const VOTE := 2027 * 12 + 4

var _loader
var _failures: Array[String] = []
var _frame := 0


## The two things the block asks of the draft.
class Draft:
	var cities := {}
	var regions := {}
	func city(id: String):
		return cities[id]
	func region_of_city(id: String) -> String:
		return regions[id]


var _draft := Draft.new()
var _ids := {}  ## region id by its principal city's name


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	for region in _loader.regions["FRA"]:
		var first = region.cities[0]
		_ids[String(first.city_name)] = String(region.id)
		for city in region.cities:
			_draft.cities[String(city.id)] = city
			_draft.regions[String(city.id)] = String(region.id)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 2:
		return false
	_test_the_trip_a_row_names()
	_test_figures()
	_test_computing()
	_test_two_openings()
	_test_one_region()
	_test_nothing_changes()
	_test_a_third_nation_alone_is_something()
	_test_an_opening_that_changes_nothing()
	_test_the_rail_works_pay_it_all()
	_test_the_rail_works_pay_part()
	_test_a_refused_answer_keeps_the_openings()
	_test_the_vote_marker()
	for f in _failures:
		print("FAIL: ", f)
	print("test_line_sheet: %s" % ("ok" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)
	return false


func _city_id(name: String) -> String:
	for id in _draft.cities:
		if String(_draft.cities[id].city_name) == name:
			return id
	_failures.append("no city %s" % name)
	return ""


## A quote of the sections `stops` draw, each opening `months` after the vote.
func _quote(stops: Array, months: Array) -> Dictionary:
	var sections: Array = []
	for i in months.size():
		sections.append({"from": _city_id(stops[i]), "to": _city_id(stops[i + 1]), "build_months": months[i]})
	return {"sections": sections}


func _pair(a: String, b: String, before: float, after: float) -> Dictionary:
	return LineWhatIf.pair(_ids[a], _ids[b], before, after)


func _opening(months: int, index: int, growth: float, total: float, pairs: Array, offset := {}, worth := -1.0) -> Dictionary:
	return {"months": months, "sections": [index], "worth_pct": growth if worth < 0.0 else worth, "growth_pct": growth,
		"total_pct": total, "pairs": pairs, "offset": offset}


## The block's shown texts, in order: each label, and each figure whole (FigureUnit cuts it into labels). The box is
## freed by the next call.
var _box: VBoxContainer


func _show(quote: Dictionary, openings, other := 0.0) -> Array:
	if _box != null:
		_box.free()
	_box = VBoxContainer.new()
	root.add_child(_box)
	Block.fill(_box, _ctx(quote, openings, other))
	var said: Array = []
	for node in _box.find_children("*", "Control", true, false):
		if node.has_meta("shown"):
			said.append(node.get_meta("shown"))
		elif node is Label:
			said.append(node.text)
		elif node is RichTextLabel:
			said.append(node.get_parsed_text())
	return said


func _ctx(quote: Dictionary, openings, other := 0.0) -> Dictionary:
	var answer := {} if openings == null else {"ok": true, "openings": openings}
	return {"loader": _loader, "draft": _draft, "quote": quote, "answer": answer, "month": MONTH, "vote": VOTE,
		"other_worth": other}


func _count(kind) -> int:
	return _box.find_children("*", "Control", true, false).filter(func(n): return is_instance_of(n, kind)).size()


func _chart() -> Chart:
	for node in _box.find_children("*", "Control", true, false):
		if node is Chart:
			return node
	return null


func _has(said: Array, text: String, what: String) -> void:
	_check(said.has(text), "%s: no \"%s\" in %s" % [what, text, said])


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures.append(what)


func _test_the_trip_a_row_names() -> void:
	var ends: Array = [[_ids["Paris"], _ids["Bordeaux"]]]
	var line: Array = [_ids["Paris"], _ids["Toulouse"]]
	var pairs := [_pair("Lyon", "Toulouse", 6.0, 4.0), _pair("Paris", "Toulouse", 4.4, 4.2),
		_pair("Paris", "Bordeaux", 2.5, 2.3)]
	_check(Block.pick_pair(pairs, ends, line) == pairs[2], "the opened section's ends first, whichever way round")
	_check(Block.pick_pair(pairs.slice(0, 2), ends, line) == pairs[1], "then the line's ends")
	var others := [_pair("Lyon", "Toulouse", 6.0, 4.0), _pair("Lyon", "Bordeaux", 6.0, 5.0)]
	_check(Block.pick_pair(others, ends, line) == others[0], "then the biggest gain")
	var tied := [_pair("Lyon", "Toulouse", 6.0, 5.0), _pair("Lyon", "Bordeaux", 4.0, 3.0001)]
	_check(Block.pick_pair(tied, ends, line) == tied[1], "gains that read alike go to the shorter trip")
	var flat := [_pair("Paris", "Bordeaux", 2.5, 2.4999), _pair("Lyon", "Bordeaux", 6.0, 5.0)]
	_check(Block.pick_pair(flat, ends, line) == flat[1], "a trip whose hours read the same comes last")


func _test_figures() -> void:
	_check(Block.hours_text(4.4) == "4 h 24", "hours: %s" % Block.hours_text(4.4))
	_check(Block.hours_text(1.05) == "1 h 03", "two digits of minutes: %s" % Block.hours_text(1.05))
	_check(Block.hours_text(0.8333) == "50 min", "under an hour: %s" % Block.hours_text(0.8333))
	_check(Block.hours_text(1.9999) == "2 h 00", "never 1 h 60: %s" % Block.hours_text(1.9999))
	_check(Block.gain_text(0.0183) == "+0.018 pt", "three decimals: %s" % Block.gain_text(0.0183))
	_check(Block.gain_text(0.0) == "0 pt", "zero: %s" % Block.gain_text(0.0))
	_check(Block.gain_text(0.0006) == "less than 0.001 pt", "never +0.000: %s" % Block.gain_text(0.0006))


func _two() -> Dictionary:
	return _quote(["Paris", "Bordeaux", "Toulouse"], [103, 149])


func _test_computing() -> void:
	var said := _show(_two(), null)
	_has(said, "Working out…", "computing")
	_has(said, "Paris – Bordeaux", "the rows are there")
	_has(said, "2034, after the election", "with their years")
	_check(not said.any(func(t): return t.contains("pt") or t.contains("down from")), "no figure yet: %s" % [said])
	var held := [_count(FigureRow), _count(RichTextLabel)]
	_check(held == [2, 2], "a row and a trip line an opening, held for the figures: %s" % [held])
	_show(_two(), [_opening(103, 0, 0.018, 0.018, [_pair("Paris", "Bordeaux", 2.5, 2.3)]),
		_opening(149, 1, 0.038, 0.056, [_pair("Toulouse", "Bordeaux", 1.9, 1.05)])])
	_check([_count(FigureRow), _count(RichTextLabel)] == held, "and the answer fills the same lines")
	_check(Block.warning(_ctx(_two(), null)) == "", "no warning before the answer")


func _test_two_openings() -> void:
	var said := _show(_two(), [
		_opening(103, 0, 0.018, 0.018, [_pair("Paris", "Bordeaux", 2.517, 2.333), _pair("Paris", "Toulouse", 4.4, 4.217)]),
		_opening(149, 1, 0.037, 0.055, [_pair("Toulouse", "Bordeaux", 1.883, 1.05)])])
	_has(said, "GROWTH FROM YOUR LINES, A YEAR", "the plate")
	_has(said, "+0.055", "the head is the total after the last opening")
	_has(said, "from 2038", "with its year")
	_has(said, "+0.018", "the first opening's own")
	_has(said, "+0.037", "the second's")
	_has(said, "Paris – Bordeaux: 2 h 20, down from 2 h 31. And 1 more trip.", "the trip")
	_has(said, "Toulouse – Bordeaux: 1 h 03, down from 1 h 53.", "one trip, no tail")
	var small := Block._small_units("1 h 03, 50 min", 8)
	_check(small == "1 [font_size=8]h[/font_size] 03, 50 [font_size=8]min[/font_size]",
		"only the unit's letters go a class down: %s" % small)
	_has(said, "The works advance from Paris.", "where the works start")
	var chart := _chart()
	_check(chart != null and chart.steps.size() == 2 and chart.vote == VOTE - MONTH and chart.base == 0.0,
		"the step chart: a step an opening, the vote on its axis")
	_check(chart != null and chart.vote_label == "vote 2027", "named")


func _test_one_region() -> void:
	var quote := _quote(["Lyon", "Grenoble"], [30])
	var still := [_opening(30, 0, 0.0, 0.0, [])]
	var said := _show(quote, still)
	_check(not said.has("GROWTH FROM YOUR LINES, A YEAR"), "one region: no plate: %s" % [said])
	_check(not said.any(func(t): return t.contains("pt") or t.contains("No trip")), "no zero, no line a row: %s" % [said])
	_has(said, "Lyon – Grenoble", "the row")
	var warning := Block.warning(_ctx(quote, still))
	_check(warning == "Every stop of this line is in Auvergne-Rhône-Alpes: no trip between regions gets faster. "
		+ "The works still bring jobs.", "why: %s" % warning)
	_check(not _show(quote, null).has("GROWTH FROM YOUR LINES, A YEAR"), "and no plate while it is worked out")


func _test_nothing_changes() -> void:
	var quote := _quote(["Bordeaux", "Toulouse"], [47])
	var still := [_opening(47, 0, 0.0, 0.0, [])]
	_check(not _show(quote, still).has("GROWTH FROM YOUR LINES, A YEAR"), "nothing: no plate")
	_check(Block.warning(_ctx(quote, still)) == "No trip between regions gets faster. The works still bring jobs.",
		"and no cause made up")


func _test_a_third_nation_alone_is_something() -> void:
	var quote := _quote(["Paris", "Lyon"], [70])
	var abroad := [_opening(70, 0, 0.002, 0.002, [])]
	var said := _show(quote, abroad)
	_has(said, "+0.002", "growth with no pair listed is still growth")
	_check(Block.warning(_ctx(quote, abroad)) == "", "no warning on it")
	_check(not said.any(func(t): return t.contains("No trip")), "nor on the row: %s" % [said])


func _test_an_opening_that_changes_nothing() -> void:
	var said := _show(_quote(["Toulouse", "Montpellier", "Marseille"], [47, 83]), [
		_opening(47, 0, 0.0, 0.0, []),
		_opening(83, 1, 0.0006, 0.0006, [_pair("Toulouse", "Marseille", 2.8, 1.78)])])
	_has(said, "No trip between regions gets faster.", "its row says so")
	_has(said, "less than 0.001 pt", "and a gain too small to print is said")
	_check(not said.any(func(t): return t.contains("0.000")), "never +0.000: %s" % [said])


func _test_the_rail_works_pay_it_all() -> void:
	var rail := {"pct": 0.30, "works": ["high_speed_rail"]}
	var said := _show(_two(), [
		_opening(103, 0, 0.0, 0.0, [_pair("Paris", "Bordeaux", 2.5, 2.3)], rail, 0.018),
		_opening(149, 1, 0.0, 0.0, [_pair("Toulouse", "Bordeaux", 1.9, 1.05)], rail, 0.037)])
	_has(said, "0", "the head reads zero")
	_has(said, "The High-Speed Rail Spine already pays the first 0.30 pt of growth from rail. This line adds nothing above it.",
		"with its reason")
	_check(said.any(func(t): return t.ends_with("Worth\u00a0+0.018\u00a0pt.")), "and each row what it would be worth: %s" % [said])
	_check(_chart() == null, "the sentence stands where the curve would")
	_check(not said.has("from 2038"), "and no year on nothing")


func _test_a_refused_answer_keeps_the_openings() -> void:
	var refused := {"ok": false, "refusal": "no"}
	if _box != null:
		_box.free()
	_box = VBoxContainer.new()
	root.add_child(_box)
	var ctx := _ctx(_two(), null)
	ctx["answer"] = refused
	Block.fill(_box, ctx)
	var said: Array = _box.find_children("*", "Label", true, false).map(func(n): return n.text)
	_has(said, "What the line changes could not be worked out.", "refused: it says so")
	_has(said, "The works advance from Paris.", "where the works start")
	_has(said, "Paris – Bordeaux", "the rows stay")
	_has(said, "2034, after the election", "with their years and the vote")
	_check(_count(FigureRow) == 2 and _count(RichTextLabel) == 0 and not said.has("GROWTH FROM YOUR LINES, A YEAR"),
		"and no figure, trip or plate: %s" % [said])
	_check(Block.warning(ctx) == "", "nothing claimed above the button")


## The vote's tick: nowhere in the election month, held on the axis when the vote is past the last step's room.
func _test_the_vote_marker() -> void:
	_check(Chart.vote_x(0, 120.0, 300.0) < 0.0, "no mark for a vote this month")
	_check(Chart.vote_x(-3, 120.0, 300.0) < 0.0, "nor for one past")
	_check(is_equal_approx(Chart.vote_x(30, 120.0, 300.0), 75.0), "on the axis by its month")
	_check(Chart.vote_x(600, 120.0, 300.0) <= 299.0, "never off the right end")


func _test_the_rail_works_pay_part() -> void:
	var rail := {"pct": 0.01, "works": ["high_speed_rail"]}
	var openings := [_opening(103, 0, 0.008, 0.008, [_pair("Paris", "Bordeaux", 2.5, 2.3)], rail, 0.018),
		_opening(149, 1, 0.037, 0.045, [_pair("Toulouse", "Bordeaux", 1.9, 1.05)])]
	var said := _show(_two(), openings)
	_check(said.any(func(t): return t.ends_with("This line adds +0.045 pt above it.")), "a first line: %s" % [said])
	said = _show(_two(), openings, 0.2)
	_has(said, "The High-Speed Rail Spine already pays the first 0.01 pt of growth from rail.",
		"with other lines the total is not this line's")
	# A rail work finishing between two openings takes its share back: the curve steps down.
	_show(_two(), [_opening(103, 0, 0.02, 0.12, []), _opening(149, 1, 0.01, 0.05, [])])
	_check(_chart() != null and float(_chart().steps[1]["total"]) < float(_chart().steps[0]["total"])
		and is_equal_approx(_chart().base, 0.10), "a lower total is drawn, from the level before")
