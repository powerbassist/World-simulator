extends RefCounted

## The need lenses -- V5.4 A1 (docs/design/v5.4-need-lenses.md, the author's pick of 2026-12-11, "A puis C"):
## the Regions tab's Map chips gain one lens per unit type the nation's data offers (hospital beds,
## pupils per teacher), and the map tints by it. A pure read over the sim's public figures; the tab
## (region_panel.gd), the list (need_lens_list.gd) and the map (map_regions.gd) draw it.
##
## ONE rule for "behind": the warning card's (Units.band: the nation's few furthest behind, each at least
## a set share behind), never RegionTint's 5 % and 15 %, so the map and the card cannot disagree. Its two
## constants are still the stand-ins "pending the author's table"; the lens inherits them and says so in
## the list's own sentence, which reads them from units_constants.gd.
## The chips are the data's, never a list: a nation without a school type shows no school chip.

const Units = preload("res://src/sim/units.gd")
const UK = preload("res://src/sim/units_constants.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")

## A lens is a measure of the tab ("jobless", "per_head", "change") with this before its type.
const PREFIX := "unit:"
## Behind, and behind with a build under way: a glyph beside the tone so the map never rests on colour
## alone (the tint's rule); the hatch (region_hatch.gd) is the pattern for the second.
const BEHIND := "▲ "
const NONE := Color(0, 0, 0, 0)


static func measure_of(type_id: String) -> String:
	return PREFIX + type_id


static func is_lens(measure: String) -> bool:
	return measure.begins_with(PREFIX)


static func type_of(measure: String) -> String:
	return measure.trim_prefix(PREFIX)


## The unit types the nation's data offers, in the catalogue's order (id order): a stock file names it.
static func types(loader, nation_id: String) -> Array:
	var out: Array = []
	for row in Units.catalogue(loader):
		var id := String(row["id"])
		if loader.unit_types.has(id) and Units.offered(loader, nation_id, id):
			out.append(id)
	return out


## The chip's words: the type's own name.
static func label(loader, type_id: String) -> String:
	return Strings.row_name("units", Units.row(loader, type_id))


## What the figure counts ("beds per 1 000 inhabitants").
static func unit_text(loader, type_id: String) -> String:
	var row: Dictionary = Units.row(loader, type_id)
	return Strings.row("units", type_id, "figure.unit", String((row.get("figure", {}) as Dictionary).get("unit", "")))


## Region id -> how far behind the nation's figure, a share of it (negative when ahead), for every region
## that holds the type: Units.band's own formula, so a banded region carries the band's number.
static func gaps(ns, loader, type_id: String) -> Dictionary:
	var out := {}
	var national := Units.national_figure(ns, loader, type_id)
	if national == 0.0:
		return out
	var sign := 1.0 if String(loader.unit_types[type_id]["figure"]["better"]) == "lower" else -1.0
	var shown := Units.preview(ns, loader, type_id, {})
	for id in shown:
		out[String(id)] = sign * (float(shown[id]) / national - 1.0)
	return out


## The regions worst first by their gap, ties to the regions' file order: the list's order.
static func order(ns, loader, regions: Array, type_id: String) -> Array:
	var gap := gaps(ns, loader, type_id)
	var keyed: Array = []
	for i in regions.size():
		var id := String(regions[i].id)
		if gap.has(id):
			keyed.append([float(gap[id]), i, regions[i]])
	keyed.sort_custom(func(a, b) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	return keyed.map(func(k): return k[2])


## Region id -> the month (absolute, UnitPrice.now's count) its build under way opens; the earliest when
## two programmes build there. A programme of another type, or one already open, is not a build under way.
static func building(ns, type_id: String) -> Dictionary:
	var out := {}
	for p in ns.unit_programmes:
		if String(p.get("type", "")) != type_id or String(p.get("state", "")) != UK.STATE_BUILDING:
			continue
		var opens := UnitPrice.opens_at(p)
		for r in p.get("rows", []):
			var id := String(r.get("region", ""))
			if not out.has(id) or opens < int(out[id]):
				out[id] = opens
	return out


## The year a month (absolute) falls in.
static func year_of(month: int) -> int:
	return (month - 1) / 12


## The banded regions with a build under way: the map hatches them, "behind, a build is under way".
static func hatched(ns, loader, type_id: String) -> Array:
	var out: Array = []
	var under_way := building(ns, type_id)
	for id in Units.band(ns, loader, type_id):
		if under_way.has(id):
			out.append(String(id))
	return out


## region id -> {tone, label} for the map's overlay: the banded regions in BAD with their glyph, every
## region holding the type with its figure printed.
static func rows(ns, loader, regions: Array, type_id: String) -> Dictionary:
	var out := {}
	var band := Units.band(ns, loader, type_id)
	var shown := Units.preview(ns, loader, type_id, {})
	for region in regions:
		var id := String(region.id)
		if not shown.has(id):
			out[id] = {"tone": NONE, "label": ""}
		elif band.has(id):
			out[id] = {"tone": UiTheme.BAD, "label": BEHIND + Num.f(float(shown[id]), 2)}
		else:
			out[id] = {"tone": NONE, "label": Num.f(float(shown[id]), 2)}
	return out
