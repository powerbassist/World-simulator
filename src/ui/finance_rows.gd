extends RefCounted

## What the Finances page's parts share about a row of the bill: its identity, its family's name, what a drafted change is
## called and how its move is written. The rows themselves are finance_list.gd's.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const ChartStyle = preload("res://src/ui/chart_style.gd")
const EK = preload("res://src/sim/economy_constants.gd")
const Strings = preload("res://src/ui/strings.gd")
const Labels = preload("res://src/ui/labels.gd")
const LedgerBox = preload("res://src/ui/ledger_box.gd")
const TaxLibrary = preload("res://src/core/tax_library.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")
const FinanceUnits = preload("res://src/ui/finance_units.gd")

## A part nobody sets here: the muted neutral.
const MUTED := Color("#56616A")

const GROUP_NAME := {
	"consumption": "Consumption", "income": "Income", "companies_finance": "Companies and finance",  # i18n: msgid
	"wealth_property": "Wealth and property", "energy_environment": "Energy and environment",  # i18n: msgid
}
## A sector row's columns at text 100 (finance_sectors.gd).
const CAPTION_MIN := 120.0
const PCT_WIDTH := 44.0
const BAR_MIN := 160.0


## A spending line's colour among the others (Register's running money).
static func line_color(key: String) -> Color:
	var series := ChartStyle.series_for(UiTheme.accent())
	return series[maxi(EK.SPENDING_KEYS.find(key), 0) % series.size()]


static func group_name(group_id: String) -> String:
	return Strings.t(String(GROUP_NAME.get(group_id, group_id)))


## The identity of an editable row: its channel and key, the one string the page, the goal panel's Go and the
## tests name a row by.
static func row_id(channel: String, key: String) -> String:
	return "%s:%s" % [channel, key]


## A drafted change's name (finance_draft.gd's rows()): a line, a tax, a kind put in force or abolished, the brackets.
## The bill's sheet and the Books page's tray both say it.
static func change_label(ns, row: Dictionary) -> String:
	if row.has("name"):
		return row["name"]  # i18n: row-ok a project of the bill at vote, built through Strings in bill_projects.gd
	var key := String(row["key"])
	match String(row["channel"]):
		FinanceDraft.SPENDING:
			return Labels.portfolio(key)
		FinanceDraft.TAX:
			var tax := Strings.row_name("taxes", ns.tax_library[key])
			return Strings.t("Creation of %s") % tax if bool(row.get("birth", false)) else tax
		FinanceDraft.ABOLISH:
			return Strings.t("Abolition of %s") % Strings.row_name("taxes", ns.tax_library[key])
	return Strings.t("Income brackets")


## "11 → 12.5 % of GDP": the change's value today and in the draft, in its row's own unit and decimals.
static func change_figures(ns, row: Dictionary) -> String:
	var key := String(row["key"])
	var places := 1
	var code := ""
	match String(row["channel"]):
		FinanceDraft.TAX, FinanceDraft.ABOLISH:
			places = TaxLibrary.step_decimals(ns, key)
			code = String(ns.tax_library[key]["unit"])
		FinanceDraft.BRACKETS:
			places = 2
	var was := LedgerBox.text(float(row["live"]), places)
	var to := LedgerBox.text(float(row["draft"]), places)
	if String(row["channel"]) == FinanceDraft.SPENDING:
		return "%s → %s%s" % [was, to, Strings.t("% of GDP")]
	return FinanceUnits.arrow(was, to, code)
