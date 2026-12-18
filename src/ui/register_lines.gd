extends RefCounted

## The order form's lines that read the sim beyond the quote (V5.3 c' register slice 2),
## here because register_panel.gd is at its size ratchet: the warning band's chip and range,
## the blocs a vote moves, and the Union's line. Each is a read of one sim call; none writes.
## And a drawn line's name (V5.4d), which every reader of the register shows.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")
const Labels = preload("res://src/ui/labels.gd")
const UK = preload("res://src/sim/units_constants.gd")
const UnitBuild = preload("res://src/sim/unit_build.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const UnitEnvelope = preload("res://src/sim/unit_envelope.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const Lines = preload("res://src/sim/lines.gd")
const Region = preload("res://src/core/region.gd")

## A line's mode in words (docs/design/v5.4d-words.md E4): its keys are LinesConstants.MODES'.
const MODE_WORDS := {"motorway": "Motorway", "rail": "Railway", "high_speed": "High-speed"}  # i18n: msgid

## The word for a mode that has none yet.
const MODE_FALLBACK := "Line"  # i18n: msgid


## A drawn line's name, from a tabled bill row or a register programme: its two end cities and
## its mode (words L1). An end may be the partner's city, so every nation's regions are searched.
static func drawn_name(loader, line: Dictionary) -> String:
	# A mode added to LinesConstants.MODES before its word, or a row with no sections, still reads as a line.
	var mode := Strings.t(MODE_WORDS.get(String(line.get("type", "")), MODE_FALLBACK))
	var sections: Array = line.get("sections", [])
	if sections.is_empty():
		return mode
	return Strings.t("%s – %s, %s") % [_city(loader, String(sections[0]["from"])), _city(loader, String(sections[-1]["to"])), mode]


static func _city(loader, id: String) -> String:
	for regions in loader.regions.values():
		var city = Region.find_city(regions, id)
		if city != null:
			return String(city.city_name)
	return Strings.t("Unknown")  # never the raw id: a city outside every loaded region


## The band (Units.band, read once by the caller) as the dot plot's range: from the worst
## band region's figure to the least behind's. The band is a rank, but every region between
## two of its members is further behind than the last of them, so the range is exactly the
## band's rows. NAN for an empty band (no zone, no glyph).
static func band_range(band: Dictionary, shown: Dictionary) -> Vector2:
	if band.is_empty():
		return Vector2(NAN, NAN)
	var lo := INF
	var hi := -INF
	for id in band:
		lo = minf(lo, float(shown[id]))
		hi = maxf(hi, float(shown[id]))
	return Vector2(lo, hi)


## The band's threshold said in words beside the glyph (the tone never alone).
static func band_chip(parent: Control, band: Dictionary) -> void:
	if band.is_empty():
		return
	# The rule as it is: a rank (the few furthest behind), each past a share of the nation's figure.
	var chip := PanelKit.chip(parent, Strings.t("The %d furthest behind, each %s%% or more") % [UK.UNIT_REGION_WORST, Num.f(100.0 * UK.UNIT_REGION_BAND, 0)],
		UiTheme.CHIP_BAD, "warning")  # bad news, with its glyph (Register in C)
	chip.set_meta("band_chip", true)


## Who the vote pleases and who it does not, by bloc (UnitBuild.blocs, the vote's own move):
## the sizes are a fraction of a point, so the line names the blocs, not the points.
static func blocs(parent: Control, ns, loader, programme: Dictionary) -> void:
	var moves: Dictionary = UnitBuild.blocs(ns, loader, programme)
	var pleased: Array = []
	var against: Array = []
	for bloc in moves:
		if float(moves[bloc]) > 0.0:
			pleased.append(Labels.bloc(String(bloc)))
		elif float(moves[bloc]) < 0.0:
			against.append(Labels.bloc(String(bloc)))
	if pleased.is_empty() and against.is_empty():
		return
	var said: Array = []
	if not pleased.is_empty():
		said.append(Strings.t("Blocs for it: %s.") % ", ".join(pleased))
	if not against.is_empty():
		said.append(Strings.t("Blocs against it: %s.") % ", ".join(against))
	PanelKit.plain_line(parent, " ".join(said), PanelKit.Tone.PLAIN).set_meta("blocs", true)


## The order as UnitEnvelope.reserve would see it at the vote; {} where the order has no Union
## line at all: a nation in no organisation, a type it does not cofinance, or a drawn line (card S6).
static func _union_draft(state, ns, loader, programme: Dictionary, quote: Dictionary) -> Dictionary:
	if UnitEnvelope.org_of(loader, ns) == "" or Lines.is_line(programme) \
			or not bool(loader.unit_types[String(programme["type"])].get("cofinanced", false)):
		return {}
	var draft := {"type": programme["type"], "op": UK.OP_BUILD, "rows": programme["rows"], "voted": UnitPrice.now(state),
		"months_left": int(quote["build_months"]), "surcharge": quote.get("surcharge", {})}
	UnitEnvelope.reserve(loader, ns, draft)
	return draft


## What the Union would reserve for the order, in bn, 0 for nothing: the build sheet's money unit.
static func union_bn(state, ns, loader, programme: Dictionary, quote: Dictionary) -> float:
	return float(_union_draft(state, ns, loader, programme, quote).get("union", {}).get("reserved_eur_m", 0.0)) / 1000.0


## The Union's line on the order: what it would reserve at the vote (UnitEnvelope.reserve on
## a draft, as UnitWarnings.answers reads it), or why nothing. A caller keeping one money unit
## for its sums passes the sum that sets it; -1 for none.
static func union(parent: Control, state, ns, loader, programme: Dictionary, quote: Dictionary, in_unit_bn := -1.0) -> void:
	var draft := _union_draft(state, ns, loader, programme, quote)
	if draft.is_empty():
		return
	var org := UnitEnvelope.org_of(loader, ns)
	var now := UnitPrice.now(state)
	var reserved := float(draft.get("union", {}).get("reserved_eur_m", 0.0))
	var period := UnitEnvelope.period_of(loader, org, UnitEnvelope.year_of(now))
	var text := ""
	if reserved > 0.0:
		var bn := reserved / 1000.0
		var sum := EffectsStrip.size_text(bn, 2) if in_unit_bn < 0.0 else EffectsStrip.size_in(bn, in_unit_bn, in_unit_bn, 2)
		text = Strings.t("Union: about %s back once open.") % sum
	elif period.is_empty():
		text = Strings.t("No Union money this year.")
	elif UnitEnvelope.year_of(UnitPrice.opens_at(draft)) > int(period["pays_until_year"]):
		text = Strings.t("No Union money: opens after %d.") % int(period["pays_until_year"])
	else:
		text = Strings.t("No Union money: its envelope is spent.")
	PanelKit.plain_line(parent, text, PanelKit.Tone.DIM).set_meta("union", true)
