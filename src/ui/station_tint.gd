extends RefCounted

## The price tint behind the station's sheet -- V5.4 C2 (docs/design/v5.4-need-lenses.md, "A puis C"):
## while a station is placed, every own region is tinted by what its grid connection does to the build
## cost, on map_regions.gd (the need lens's overlay), with the figure on the region and the ramp's two
## ends in the sheet. A pure read over Energy.connection_multiplier().
##
## One hue, dearer is darker (flat prices stay pale, near the bare land), no GOOD or BAD: the game holds no threshold for a dear place.

const Energy = preload("res://src/sim/energy.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Num = preload("res://src/ui/num.gd")
const Strings = preload("res://src/ui/strings.gd")
const TipOn = preload("res://src/ui/tip_on.gd")

## Violet: no state tone's hue (alert red, good green, attention amber).
const CHEAP := Color(0.93, 0.84, 1.0)
const DEAR := Color(0.27, 0.13, 0.66)
## The map's own 0.42 washed the ramp out to one grey over the relief.
const ALPHA := 0.6
## The relief under the tint (sampled off a frame), so a swatch reads as its region does, not as it would on a sheet.
const RELIEF := Color(0.55, 0.54, 0.49)
## Percentage points of build cost the whole ramp stands for, at least. Germany's and Poland's regions lie within
## two points of each other: stretched end to end, that would read as France's sixteen.
const SPAN_FLOOR := 10.0
const STEPS := 5
const SWATCH := Vector2(16, 12)
## The true minus sign, for every negative the station prints.
const MINUS := "\u2212"


## region id -> the connection multiplier of a station there.
static func read(regions: Array, access: Dictionary) -> Dictionary:
	var out := {}
	for region in regions:
		out[String(region.id)] = Energy.connection_multiplier(access, region.id)
	return out


## The percent over the standard price as it is printed, without its unit: the chip, the tag, the sheet and
## the legend all print this one.
static func signed(multiplier: float) -> String:
	return "0" if is_standard(multiplier) else Num.fs((multiplier - 1.0) * 100.0, 1).replace("-", MINUS)


## Under half the last printed digit: no sign, and the words say "the standard price".
static func is_standard(multiplier: float) -> bool:
	return absf(multiplier - 1.0) * 100.0 < 0.05


static func figure(multiplier: float) -> String:
	return Strings.t("%s%%") % signed(multiplier)


static func tone(multiplier: float, low: float, high: float) -> Color:
	return CHEAP.lerp(DEAR, clampf((multiplier - low) / maxf(high - low, SPAN_FLOOR / 100.0), 0.0, 1.0))


## region id -> {tone, label}, map_regions.gd's set_tint() rows.
static func tint(prices: Dictionary) -> Dictionary:
	var out := {}
	if prices.is_empty():
		return out
	var low: float = prices.values().min()
	var high: float = prices.values().max()
	for id in prices:
		out[id] = {"tone": tone(prices[id], low, high), "label": figure(prices[id])}
	return out


## The cheapest price, the colours up to the dearest one, the dearest price; and what they are a percent of.
static func legend(into: Control, prices: Dictionary) -> void:
	var low: float = prices.values().min()
	var high: float = prices.values().max()
	PanelKit.heading(into, Strings.t("Grid connection on the map"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	into.add_child(row)
	PanelKit.figure_unit(row, figure(low)).set_meta("legend_low", true)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 0)
	strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i in STEPS:
		var swatch := ColorRect.new()
		swatch.color = RELIEF.lerp(tone(lerpf(low, high, i / float(STEPS - 1)), low, high), ALPHA)
		swatch.custom_minimum_size = SWATCH
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the strip's hover reaches the player
		strip.add_child(swatch)
	TipOn.put(strip, Strings.t("On the build cost, against the standard price."))
	row.add_child(strip)
	PanelKit.figure_unit(row, figure(high)).set_meta("legend_high", true)
