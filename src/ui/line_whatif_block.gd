extends Object

## "What it changes" on the New line sheet (V5.4 card I-S3c, the author's pick A): a head plate with what your lines pay
## a year once the last section is open, then one row per opening with the trip it shortens. It shows what
## src/sim/line_whatif.gd returns and nothing else: no sum over openings (a rail work finishing between two lowers the
## total), no figure while the answer is being worked out.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Num = preload("res://src/ui/num.gd")
const Strings = preload("res://src/ui/strings.gd")
const FigurePlate = preload("res://src/ui/figure_plate.gd")
const FigureRow = preload("res://src/ui/figure_row.gd")
const FigureUnit = preload("res://src/ui/figure_unit.gd")
const StepChart = preload("res://src/ui/line_whatif_chart.gd")
const Projects = preload("res://src/sim/projects.gd")

## A gain under this would print as "+0.000".
const SMALLEST := 0.001


## The quote's openings, as the answer will group them: the sections that open in the same month, in month order. The
## rows are drawn from this while the answer is being worked out.
static func openings_of(quote: Dictionary) -> Array:
	var by_month := {}
	var sections: Array = quote.get("sections", [])
	for i in sections.size():
		var months := int(sections[i]["build_months"])
		if not by_month.has(months):
			by_month[months] = []
		by_month[months].append(i)
	var order: Array = by_month.keys()
	order.sort()
	return order.map(func(m): return {"months": m, "sections": by_month[m]})


## No opening shortens a trip and none is worth anything. Both together: growth also counts trips to a third nation,
## which the pairs do not list.
static func changes_nothing(answer: Dictionary) -> bool:
	for o in answer["openings"]:
		if not (o["pairs"] as Array).is_empty() or float(o["worth_pct"]) > 0.0:
			return false
	return true


## The one trip a row names: the two ends of a section it opens, then the two ends of the line, then the biggest gain,
## ties to the shortest trip. In whole minutes, so two trips that read alike tie; one whose hours read the same before
## and after comes last. `section_ends` and `line_ends` hold [region, region] pairs.
static func pick_pair(pairs: Array, section_ends: Array, line_ends: Array) -> Dictionary:
	var best := {}
	var best_key: Array = []
	for p in pairs:
		var after := roundi(float(p["after_h"]) * 60.0)
		var gain := 1 << 30 if p["new_link"] else roundi(float(p["before_h"]) * 60.0) - after
		var key: Array = [0 if gain > 0 else 1,
			0 if section_ends.any(func(e): return _joins(p, e)) else 1,
			0 if _joins(p, line_ends) else 1, -gain, after]
		if best.is_empty() or key < best_key:
			best = p
			best_key = key
	return best


static func _joins(pair: Dictionary, ends: Array) -> bool:
	return (pair["from"] == ends[0] and pair["to"] == ends[1]) or (pair["from"] == ends[1] and pair["to"] == ends[0])


## "4 h 24", or "50 min" under an hour. Rounded to minutes first, so never "2 h 60".
static func hours_text(hours: float) -> String:
	var minutes := roundi(hours * 60.0)
	if minutes < 60:
		return Strings.t("%d min") % minutes
	return Strings.t("%d h %02d") % [minutes / 60, minutes % 60]


## A yearly growth figure with its unit, three decimals: "+0.018 pt", "0 pt", never "+0.000 pt".
static func gain_text(pct: float) -> String:
	if pct <= 0.0:
		return Strings.t("%s pt") % "0"
	if pct < SMALLEST:
		return Strings.t("less than 0.001 pt")
	return Strings.t("%s pt") % Num.fs(pct, 3)


## Fills `into` (already in the tree). `ctx`: {loader, draft, quote, answer ({} while computing), month (today, as
## year * 12 + month - 1), vote (the next vote, the same way), other_worth (what the nation's lines pay already)}.
static func fill(into: VBoxContainer, ctx: Dictionary) -> void:
	var quote: Dictionary = ctx["quote"]
	var answer: Dictionary = ctx["answer"]
	var sections: Array = quote["sections"]
	# A refused line keeps its openings from the quote, with no figure.
	var refused: bool = not answer.get("ok", true)
	var openings: Array = openings_of(quote) if answer.is_empty() or refused else answer["openings"]
	var places := _places(ctx["loader"])
	var draft = ctx["draft"]
	var nothing: bool = refused or (not answer.is_empty() and changes_nothing(answer))
	PanelKit.heading(into, Strings.t("What it changes"))
	if refused:
		PanelKit.plain_line(into, Strings.t("What the line changes could not be worked out."), PanelKit.Tone.PLAIN)
	if not nothing and not (answer.is_empty() and one_region(draft, quote) != ""):
		_plate(into, ctx, openings)
	PanelKit.plain_line(into, Strings.t("The works advance from %s.") % String(draft.city(sections[0]["from"]).city_name),
		PanelKit.Tone.DIM)
	var line_ends := _ends(draft, sections[0]["from"], sections[-1]["to"])
	for o in openings:
		var first: Dictionary = sections[o["sections"][0]]
		var last: Dictionary = sections[o["sections"][-1]]
		var month := int(ctx["month"]) + int(o["months"])
		var when := Strings.t("%s, before the election") if month < int(ctx["vote"]) else Strings.t("%s, after the election")
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		into.add_child(box)
		var changes: bool = answer.is_empty() or refused or not (o["pairs"] as Array).is_empty() or float(o["worth_pct"]) > 0.0
		var figure := "" if nothing or not changes else " "
		if figure != "" and not answer.is_empty():
			figure = gain_text(float(o["growth_pct"]))
		_row(box, "%s – %s" % [draft.city(first["from"]).city_name, draft.city(last["to"]).city_name],
			when % str(month / 12), figure)
		if nothing:
			continue
		if answer.is_empty():
			_trip(box, " ")
			continue
		var said: Array[String] = []
		if not changes:
			said.append(Strings.t("No trip between regions gets faster."))
		var pairs: Array = o["pairs"]
		if not pairs.is_empty():
			var ends: Array = []
			for i in o["sections"]:
				ends.append(_ends(draft, sections[i]["from"], sections[i]["to"]))
			said.append(_trip_text(pick_pair(pairs, ends, line_ends), places))
			if pairs.size() > 1:
				said.append(Strings.tn("And %d more trip.", "And %d more trips.", pairs.size() - 1) % (pairs.size() - 1))
		if not (o["offset"] as Dictionary).is_empty():
			# Held on one line: the word is not to wrap away from its figure.
			said.append((Strings.t("Worth %s.") % gain_text(float(o["worth_pct"]))).replace(" ", "\u00a0"))
		if not said.is_empty():
			_trip(box, " ".join(said))


## The line above the main action when no trip changes and nothing is paid, "" otherwise.
static func warning(ctx: Dictionary) -> String:
	var answer: Dictionary = ctx["answer"]
	if answer.is_empty() or not answer.get("ok", true) or not changes_nothing(answer):
		return ""
	var region := one_region(ctx["draft"], ctx["quote"])
	if region == "":
		return Strings.t("No trip between regions gets faster. The works still bring jobs.")
	return Strings.t("Every stop of this line is in %s: no trip between regions gets faster. The works still bring jobs.") \
		% String(_places(ctx["loader"])[region]["region"])


## The one region every stop is in, "" for several. The stops, never the path: a track may swing through a neighbour.
static func one_region(draft, quote: Dictionary) -> String:
	var found := {}
	for section in quote["sections"]:
		for end in _ends(draft, section["from"], section["to"]):
			found[end] = true
	return String(found.keys()[0]) if found.size() == 1 else ""


static func _ends(draft, from: String, to: String) -> Array:
	return [draft.region_of_city(from), draft.region_of_city(to)]


## region id -> {region: its name, city: its principal city's}. Hours run between principal cities.
static func _places(loader) -> Dictionary:
	var out := {}
	for nation in loader.regions:
		for region in loader.regions[nation]:
			out[String(region.id)] = {"region": String(region.region_name),
				"city": String(region.cities[0].city_name) if not region.cities.is_empty() else String(region.region_name)}
	return out


static func _trip_text(pair: Dictionary, places: Dictionary) -> String:
	var from: String = places[pair["from"]]["city"]
	var to: String = places[pair["to"]]["city"]
	if pair["new_link"]:
		return Strings.t("%s – %s: no link today, %s then.") % [from, to, hours_text(float(pair["after_h"]))]
	return Strings.t("%s – %s: %s, down from %s.") % [from, to, hours_text(float(pair["after_h"])),
		hours_text(float(pair["before_h"]))]


static func _plate(into: VBoxContainer, ctx: Dictionary, openings: Array) -> void:
	var answer: Dictionary = ctx["answer"]
	var plate := FigurePlate.new()
	into.add_child(plate)
	var caption := Strings.t("Growth from your lines, a year")
	if answer.is_empty():
		plate.setup(caption, "", Strings.t("Working out…"), {}, PackedFloat64Array())
		var held := Control.new()
		held.custom_minimum_size.y = StepChart.HEIGHT * UiTheme.text_scale()
		plate.add_below(held)
		return
	var last: Dictionary = openings[-1]
	var total := float(last["total_pct"])
	var offset := {}
	for o in openings:
		if not (o["offset"] as Dictionary).is_empty():
			offset = o["offset"]
	var covered := total <= 0.0 and not offset.is_empty()
	var month := int(ctx["month"])
	var pill := {}
	if total > 0.0:
		pill = {"text": Strings.t("from %s") % str((month + int(last["months"])) / 12), "variation": UiTheme.CHIP}
	plate.setup(caption, "", gain_text(total), pill, PackedFloat64Array())
	plate.set_meta("head", true)
	if not covered and total > 0.0:
		var chart := StepChart.new()
		for o in openings:
			chart.steps.append({"months": int(o["months"]), "total": float(o["total_pct"])})
		# The level before the first opening: its total less what it adds, the identity line_whatif.gd builds both from.
		chart.base = maxf(0.0, float(openings[0]["total_pct"]) - float(openings[0]["growth_pct"]))
		chart.vote = int(ctx["vote"]) - month
		chart.vote_label = Strings.t("vote %s") % str(int(ctx["vote"]) / 12)
		chart.year_of = func(months: int) -> int: return (month + months) / 12
		plate.add_below(chart)
	if not offset.is_empty():
		var said := _offset_text(ctx["loader"], offset, total, float(ctx["other_worth"]))
		PanelKit.plain_line(into, said, PanelKit.Tone.PLAIN).set_meta("spine", true)


## What the rail works already pay, and what that leaves this line. "This line adds X above it" only where the nation
## had no line before: the total is then this line's own.
static func _offset_text(loader, offset: Dictionary, total: float, other_worth: float) -> String:
	var names: Array = []
	for id in offset["works"]:
		var pid := String(id)
		names.append(Strings.noun("project-actions", loader.project_actions, "project", "project_id", pid, "project_name", Projects.name_of(loader, pid)))
	var said := ", ".join(names)
	var share := Num.f(float(offset["pct"]), 2)
	var n := names.size()
	# Each pair of forms on one line: the string extractor reads a line at a time.
	if total <= 0.0:
		return Strings.tn("%s already pays the first %s pt of growth from rail. This line adds nothing above it.", "%s already pay the first %s pt of growth from rail. This line adds nothing above it.", n) % [said, share]
	if other_worth <= 0.0:
		return Strings.tn("%s already pays the first %s pt of growth from rail. This line adds %s above it.", "%s already pay the first %s pt of growth from rail. This line adds %s above it.", n) % [said, share, gain_text(total)]
	return Strings.tn("%s already pays the first %s pt of growth from rail.", "%s already pay the first %s pt of growth from rail.", n) % [said, share]


## A list line (figure_row.gd): the section, when it opens, what it adds. "" for no figure, " " for one to come.
static func _row(into: VBoxContainer, name: String, when: String, figure: String) -> void:
	var line := FigureRow.new()
	into.add_child(line)
	var label := Label.new()
	label.text = name  # i18n: row-ok two city names
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.set_meta("opening", true)
	var reference := PanelKit.plain_line(line, when)
	reference.autowrap_mode = TextServer.AUTOWRAP_OFF
	reference.set_meta("when", true)
	var value: Control
	if figure == "":
		value = Control.new()
	else:
		var unit := FigureUnit.new()
		unit.setup(figure)
		value = unit
	line.setup(label, reference, null, value, null)


## A caption sentence whose hours wear their units a class down, as every figure does.
static func _trip(into: VBoxContainer, text: String) -> void:
	var label := RichTextLabel.new()
	label.theme_type_variation = UiTheme.RICH_CAPTION
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	into.add_child(label)
	label.text = _small_units(text.replace("[", "[lb]"), label.get_theme_font_size("font_size", UiTheme.MICRO))  # i18n: ok shown text
	label.set_meta("trip", true)


## The "h" and "min" of every duration in `text`, in the smaller size; the spaces around them stay the sentence's.
static func _small_units(text: String, px: int) -> String:
	var units := RegEx.create_from_string("(\\d )(h|min)\\b")  # i18n: ok a pattern
	return units.sub(text, "$1[font_size=%d]$2[/font_size]" % px, true)
