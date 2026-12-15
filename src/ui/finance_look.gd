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
	"companies_finance": "material/corporate_fare", "wealth_property": "material/home",
	"energy_environment": "material/eco", "other_revenue": "material/receipt_long",
}
## A row's columns at text 100; ROOMY is what they grow by where the text is one class up (the picture's 2K and 1080).
const COLUMNS := {"icon": 27.0, "name": 210.0, "change": 67.0, "rate": 96.0, "amount": 70.0}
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


## Pixels for a billion a year, one for the whole list: the largest row keeps its own figures clear of its fill's end.
## `rows` is [[bn, settable]], `width` a row's. Read from the nation's own money, never a constant.
static func px_per_bn(rows: Array, width: float, grown: float) -> float:
	var most := INF
	for row in rows:
		var clear := (float(COLUMNS["amount"]) + (float(COLUMNS["rate"]) if row[1] else 0.0)) * grown + PAD
		if float(row[0]) > 0.0:
			most = minf(most, maxf(width - clear, 1.0) / float(row[0]))
	return most if is_finite(most) else 1.0
