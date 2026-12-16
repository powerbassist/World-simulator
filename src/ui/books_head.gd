extends MarginContainer

## The Books page's head where the fixed sheet does not fit (a 1080 screen with the inbox open): the sheet's own pieces
## (finance_standing.gd) side by side in one low sheet, the deficit and the debt, the balance's two bars, the two years'
## three lines. No box in the sheet and no heading in capitals (the author, 2026-12-15). A width too short for the three
## lays the last under the first.

const FinanceStanding = preload("res://src/ui/finance_standing.gd")
const Forecast = preload("res://src/ui/budget_forecast.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

## The list's own inset, so the sheet's words start where the list's do (finance_columns.gd).
const SIDE := 16
const EDGE := 6
## The least widths, at text 100, the bars and the forecast's lines still read at.
const BARS := 260.0
const AHEAD := 380.0

var standing := FinanceStanding.new()


func _init() -> void:
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		add_theme_constant_override(side, SIDE if side in ["margin_left", "margin_right"] else EDGE)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 48)
	flow.add_theme_constant_override("v_separation", 12)
	add_child(flow)
	standing.figures.add_theme_constant_override("separation", 40)
	standing.ahead.add_theme_constant_override("separation", 4)
	standing.balance.gap = 6.0
	for piece: Control in [standing.figures, standing.balance, standing.ahead]:
		piece.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		flow.add_child(piece)
	standing.balance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	standing.ahead.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func refresh(ns, book: Dictionary, changes: int, priced: Dictionary, forecast: Forecast, note: String, births: int, moved: Dictionary, amendment: bool) -> void:
	standing.balance.custom_minimum_size.x = BARS * UiTheme.text_scale()
	standing.ahead.custom_minimum_size.x = AHEAD * UiTheme.text_scale()
	standing.refresh(ns, book, changes, priced, forecast, note, births, moved, amendment)
