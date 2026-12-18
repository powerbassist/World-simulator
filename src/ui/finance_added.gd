extends RefCounted

## The inbox's word after "Add to the finance bill": the sheet or the drawn line closes on a yes, so this
## says what went in and when the bill divides. One place for both doors (unit_build_mode.gd, line_mode.gd).

const Strings = preload("res://src/ui/strings.gd")
const DateText = preload("res://src/ui/date_text.gd")
const RegisterLines = preload("res://src/ui/register_lines.gd")
const Units = preload("res://src/sim/units.gd")
const Lines = preload("res://src/sim/lines.gd")


## `programme`: the units row or the drawn line just tabled.
static func tell(main, programme: Dictionary) -> void:
	var bill: Dictionary = main._state.player().tabled_bill
	var forced := bool(bill.get("forced", false))
	var when := DateText.day_long(int(bill.get("vote_day", 1)), int(bill.get("vote_month", 1)))
	var text: String
	if Lines.is_line(programme):
		var said := Strings.t("%s: adopted without a vote on %s.") if forced else Strings.t("%s: it divides on %s.")
		text = said % [RegisterLines.drawn_name(main._loader, programme), when]
	else:
		var n := 0
		for r in programme.get("rows", []):
			n += int(r.get("units", 0))
		var said := Strings.tn("%d unit of %s: adopted without a vote on %s.", "%d units of %s: adopted without a vote on %s.", n) if forced else Strings.tn("%d unit of %s: it divides on %s.", "%d units of %s: it divides on %s.", n)
		text = said % [n, Strings.row_name("units", Units.row(main._loader, String(programme.get("type", "")))), when]
	main._hud.inbox.push(Strings.t("In the finance bill"), text)
