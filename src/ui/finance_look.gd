extends RefCounted

## What the Finances page is drawn with (the author's pick, 2026-12-15, "the row is the bar"): the hue of a spending line
## and of each tax family, their glyphs, the column widths a row is laid on, and the one money scale every row shares.
## A hue is IDENTITY, the same on the row, in the sheet's balance bars and on the slider; it is never a state, and each
## stands 24 degrees or more from GOOD, BAD and WARN (tests/test_finance_list.gd).

const UiTheme = preload("res://src/ui/ui_theme.gd")
const Icon = preload("res://src/ui/icon.gd")
const EK = preload("res://src/sim/economy_constants.gd")

const SPENDING := Color("#7E93B5")
const UNSET := Color("#68737D")
const FAMILY := {
	"consumption": Color("#CC6C97"), "income": Color("#8E7DEB"), "companies_finance": Color("#33AEB4"),
	"wealth_property": Color("#B56AD6"), "energy_environment": Color("#9DB53F"),
}
const GLYPH := {
	"health": "ui/health_cross", "education": "material/school", "defence": "ui/shield_plain", "pensions": "material/person",
	"infrastructure": "material/construction", "debt_service": "material/percent", "other_spending": "material/inventory_2",
	"consumption": "material/shopping_cart", "income": "material/account_balance_wallet",
	"companies_finance": "material/domain", "wealth_property": "material/home",
	"energy_environment": "material/eco", "other_revenue": "material/receipt_long",
}
## A row's columns at text 100; ROOMY is what they grow by where the text is one class up (the picture's 2K and 1080).
const COLUMNS := {"icon": 27.0, "name": 210.0, "change": 67.0, "rate": 96.0, "amount": 70.0}
## A raise that fits beside the largest row before its bar is cut short (finance_bar.gd).
const ROOM := 1.15
const ROW_H := 34.0
const ROOMY := 1.2
const PAD := 12.0
const RADIUS := 7.0


static func hue(family: String) -> Color:
	return FAMILY.get(family, UNSET)


static func glyph(key: String, color: Color, px: float) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = Icon.load_icon("res://assets/icons/%s.svg" % String(GLYPH[key]), color.lerp(Color.WHITE, 0.4), roundi(px))
	picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.set_meta("glyph", key)
	return picture


## Where a row's figures start, from its right edge: its amount, and its change and rate where a rate sets it; 3 px for
## the columns' own rounding.
static func figures_width(settable: bool, grown: float) -> float:
	return (float(COLUMNS["amount"]) + (float(COLUMNS["rate"]) + float(COLUMNS["change"]) if settable else 0.0) + PAD) * grown + 3.0


## Pixels for a billion a year, one for the whole list: every row's fill ends clear of its own figures, a row a rate sets
## with ROOM to grow. `rows` is [[bn, settable]], `width` a row's. Read from the nation's own money, never a constant.
static func px_per_bn(rows: Array, width: float, grown: float) -> float:
	var most := INF
	for row in rows:
		if float(row[0]) > 0.0:
			most = minf(most, maxf(width - figures_width(row[1], grown), 1.0) / (float(row[0]) * (ROOM if row[1] else 1.0)))
	return most if is_finite(most) else 1.0


## The line between two groups of the sheet. Drawn with no width, a hairline of one screen pixel: a width of 1 vanishes
## at the small interface size (chart_today.gd).
static func rule() -> Control:
	var line := Control.new()
	line.custom_minimum_size.y = 1.0
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.draw.connect(func() -> void: line.draw_line(Vector2(0.0, 0.5), Vector2(line.size.x, 0.5), UiTheme.SHEET_RIM))
	return line
