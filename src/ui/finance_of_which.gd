extends RefCounted

## What the books spend and take that no row of the Finances page sets -- V5.3 Finances slice 5, carried over from the
## Budget tab's "of which" lines when that tab went. Each is money the player did not set with a slider: a tariff he
## imposed, the dividends of a holding, the Union's contribution, a deployment he is bound to, a subsidy, an investment
## programme, public works, a regional fund, a plant rescue, the energy fleet. A budget that quietly widened its deficit
## for a reason nothing on screen names is the unnamed-reason failure these lines exist to prevent (docs/scenario-model.md).
##
## "Other revenue" and "Other spending" list them when picked. A part at zero is never listed, so a game that has never
## used the verb behind it shows nothing of it.

const PanelKit = preload("res://src/ui/panel_kit.gd")
const Strings = preload("res://src/ui/strings.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")

## [snapshot key, name] per side, in the order the Budget printed them.
const SPENDING := [
	["bloc_transfer_pct_gdp", "the Union"],  # i18n: msgid
	["deployment_bill_pct_gdp", "deployments"],  # i18n: msgid
	["subsidy_bill_pct_gdp", "subsidies"],  # i18n: msgid
	["investment_bill_pct_gdp", "investment"],  # i18n: msgid
	["project_bill_pct_gdp", "public works"],  # i18n: msgid
	["region_fund_bill_pct_gdp", "regional aid"],  # i18n: msgid
	["rescue_bill_pct_gdp", "plant rescues"],  # i18n: msgid
	["energy_bill_pct_gdp", "energy"],  # i18n: msgid
]
const REVENUE := [
	["tariff_revenue_pct_gdp", "tariffs"],  # i18n: msgid
	["dividend_revenue_pct_gdp", "dividends"],  # i18n: msgid
]


## {spending: [{part, bn}], revenue: [{part, bn}]} from a Budget snapshot: the parts that are not zero, signed (a net
## receiver of the Union's money reads negative).
static func read(snapshot: Dictionary) -> Dictionary:
	var gdp := float(snapshot.get("gdp_eur_bn", 0.0))
	return {"spending": _parts(snapshot, SPENDING, gdp), "revenue": _parts(snapshot, REVENUE, gdp)}


static func _parts(snapshot: Dictionary, table: Array, gdp: float) -> Array:
	var out := []
	for entry in table:
		var pct := float(snapshot.get(String(entry[0]), 0.0))
		# Any figure that is not zero is a part (the Budget's own em-dash rule): a plant rescue can cost a few tens of millions.
		if not is_zero_approx(pct):
			var bn := pct / 100.0 * gdp
			out.append({"part": String(entry[1]), "bn": bn})
	return out


## The parts, one a line, each with its figure.
static func build(box: Control, parts: Array) -> void:
	for part in parts:
		var text := Strings.t("of which %s: %s") % [Strings.t(String(part["part"])), EffectsStrip.sum_text(float(part["bn"]), 2 if absf(float(part["bn"])) < 1.0 else 1)]
		PanelKit.plain_line(box, text, PanelKit.Tone.DIM)
