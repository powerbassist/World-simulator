extends VBoxContainer

## The effects strip -- docs/design/v5.3-ab.md 2.1: what a verb will do, read
## before it is pressed. At most three lines: the money (the balance in EUR bn a
## year, signed), who it moves, and when and what can go wrong. Every verb that
## shows one builds it here, so the player learns one shape once; V5.3 a + b step
## 1 fills the money line for the Budget's and the Tax Code's Commit, and the
## verbs with blocs, durations and risks (the Industry processes) fill the rest.
##
## THE FIGURES ARE THE SIM'S OWN. A money figure is the difference of two
## Budget.preview() snapshots -- the books with nothing pending and the books
## with the verb committed, on copies of the state -- so the strip shows exactly
## what Commit will book (band B1) and copies no formula. Today's estimate is
## exact because the sim is deterministic on a copy; the statistics service of e
## will turn it into a range here, in one place.
##
## TWO KINDS OF COLOUR, never mixed (AGENTS.md): the money wears a STATUS tone --
## GOOD on a balance gain, BAD on a loss, plain when it rounds to nothing -- and
## never the accent. Its sign is printed too, so the colour is never alone.

const Budget = preload("res://src/sim/budget.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Labels = preload("res://src/ui/labels.gd")

## The money line's grain: a tenth of a billion.
const MONEY_PLACES := 1

## Under a euro a sum is a subtraction's float noise, the only thing sum_text prints as zero.
const SUM_ZERO_BN := 0.000000001

## The strip's own keys among a panel's per-lever figures: the whole commit and
## the other tab's draft. Not words a tax key can be (Statute admits lowercase
## letters, digits and underscores), so a born key named "commit" keeps its row.
const COMMIT := "@commit"
const ELSEWHERE := "@elsewhere"

## What Commit will move the balance by, in EUR bn a year; read by the tests
## beside the text the line prints.
## G3 decision 1 (red is bad news only): a strip pricing a verb on a G3 screen prints the
## price in the body ink with its minus sign; the old screens keep their tones.
var price_neutral := false
var money_bn := 0.0
var money_label: Label
var _caption: Label
var _money_row: HBoxContainer
var _who: Label
var _when: Label
## Beneath the three lines, the OTHER tab's uncommitted draft on the same books
## (the Budget's line about the Tax Code's, and the mirror): never merged into
## this tab's figures, which are what this tab's Commit books, never silent
## either. Its Go is the panel's to route (go_pressed).
var elsewhere_label: Label
var _elsewhere_row: HFlowContainer

signal go_pressed


func _init() -> void:
	add_theme_constant_override("separation", PanelKit.ROW_SEPARATION)
	_money_row = PanelKit.row(self, tr("Balance this year"), "", PanelKit.Tone.PLAIN, 0.0)  # its cards are 300 px
	_caption = _money_row.get_child(0)
	money_label = _money_row.get_child(1)
	_who = PanelKit.plain_line(self, "")
	_when = PanelKit.plain_line(self, "")
	_elsewhere_row = PanelKit.buttons(self)
	elsewhere_label = PanelKit.plain_line(_elsewhere_row, "")
	# One line, sized to its text: a wrapping label in a flow container has no
	# width of its own and wraps at every letter.
	elsewhere_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	var go := PanelKit.sized(Button.new())
	go.text = tr("Go")
	go.pressed.connect(func() -> void: go_pressed.emit())
	_elsewhere_row.add_child(go)
	hide()


## The three lines, and the other tab's draft. A line given nothing is not drawn,
## and a strip with neither money nor a draft elsewhere is not drawn at all: a
## verb that moves nothing has nothing to say here.
func show_effects(gain_bn: float, who := "", when := "", has_money := true,
		elsewhere := "", elsewhere_bn := 0.0) -> void:
	money_bn = gain_bn
	_caption.text = tr("Balance this year")
	_caption.visible = true
	money_label.text = sum_text(gain_bn)
	money_label.theme_type_variation = "" if price_neutral else cell_variation(money_tone(gain_bn))
	_money_row.visible = has_money
	_who.text = who
	_who.visible = who != "" and has_money
	_when.text = when
	_when.visible = when != "" and has_money
	elsewhere_label.text = elsewhere
	elsewhere_label.theme_type_variation = cell_variation(money_tone(elsewhere_bn))
	_elsewhere_row.visible = elsewhere != ""
	visible = has_money or elsewhere != ""


## A verb whose money is not one balance figure a year -- a process priced as a
## range on the debt, its Stop, a firm's verb with a one-off price beside a yearly
## bill (V5.3 a + b step 2, the Industry tab): the same three lines, the money line
## under the verb's own caption and already printed by the caller from the sim's
## figures. `gain_bn` gives the tone its sign: a gain to the public purse is GOOD.
func show_lines(caption: String, money: String, gain_bn: float, who := "", when := "") -> void:
	money_bn = gain_bn
	_caption.text = caption
	# No caption: the money stands at the line's start (a closure's narrow columns).
	_caption.visible = caption != ""
	money_label.text = money
	money_label.theme_type_variation = "" if price_neutral else cell_variation(money_tone(gain_bn))
	_money_row.visible = true
	_who.text = who
	_who.visible = who != ""
	_when.text = when
	_when.visible = when != ""
	_elsewhere_row.visible = false
	visible = true


## "-4.6 to -4.1 bn €", the strip's range (the truth's fog, spec 2.1), in ONE unit, the one its larger end needs
## ("0.10 to 0.13 bn €", never "99 m to 0.13 bn"), one figure where both ends print alike. Where one end is nothing in
## that unit, a price (unsigned, neither end below zero) reads "up to"; a signed or negative range names its zero,
## "0 to -40 m €": "up to -40 m" reads as a floor or a ceiling. Unsigned keeps a minus and prints no "+".
static func range_text(lo_bn: float, hi_bn: float, places := MONEY_PLACES, signed := true) -> String:
	var unit := _range_unit(lo_bn, hi_bn, places)
	var lo := _figure(lo_bn, unit, signed)
	var hi := _figure(hi_bn, unit, signed)
	if lo == hi:
		return _sum(unit[0], hi)
	if _is_nothing(lo_bn, unit) or _is_nothing(hi_bn, unit):
		var other := _sum(unit[0], hi if _is_nothing(lo_bn, unit) else lo)
		if not signed and minf(lo_bn, hi_bn) > -SUM_ZERO_BN:
			return PanelKit.Strings.t("up to %s") % other
		return PanelKit.Strings.t("%s to %s") % [PanelKit.Num.f(0.0, 0), other]
	return PanelKit.Strings.t("%s to %s") % [lo, _sum(unit[0], hi)]


## One figure printed in the unit of the range `lo_bn` to `hi_bn` it stands in (a range bar's three marks), as a size.
static func size_in(bn: float, lo_bn: float, hi_bn: float, places := MONEY_PLACES) -> String:
	var unit := _range_unit(lo_bn, hi_bn, places)
	return _sum(unit[0], _figure(absf(bn), unit, false))


## Who a verb moves, read off its authored bloc offsets: the blocs it pleases, then
## the blocs it angers, each a sentence of its own.
static func who_text(offsets: Dictionary) -> String:
	var up := PackedStringArray()
	var down := PackedStringArray()
	for bloc in offsets:
		if float(offsets[bloc]) > 0.0:
			up.append(Labels.bloc(String(bloc)))
		elif float(offsets[bloc]) < 0.0:
			down.append(Labels.bloc(String(bloc)))
	var out := PackedStringArray()
	if not up.is_empty():
		out.append(PanelKit.Strings.t("Pleases %s.") % ", ".join(up))
	if not down.is_empty():
		out.append(PanelKit.Strings.t("Angers %s.") % ", ".join(down))
	return " ".join(out)


# -- The sim's figures, as the strip and the cells beside each lever print them --

## The balance gain from `before` to `after`, in EUR bn a year: each snapshot's
## own deficit in euros, the balance being its negative.
static func balance_bn(before: Dictionary, after: Dictionary) -> float:
	return (float(before["deficit_pct_gdp"]) * float(before["gdp_eur_bn"])
		- float(after["deficit_pct_gdp"]) * float(after["gdp_eur_bn"])) / 100.0


## A key of two snapshots, moved in EUR bn a year (a share of each one's GDP).
static func moved_bn(before: Dictionary, after: Dictionary, key: String) -> float:
	return (float(after[key]) * float(after["gdp_eur_bn"])
		- float(before[key]) * float(before["gdp_eur_bn"])) / 100.0


## "+6.0 bn €", "-14.5 bn €"; a figure that rounds to nothing prints unsigned.
static func money_text(bn: float, places := MONEY_PLACES) -> String:
	if absf(bn) < 0.05:
		return _sum(PanelKit.Strings.t("%s bn €"), PanelKit.Num.f(0.0, places))
	return _sum(PanelKit.Strings.t("%s bn €"), PanelKit.Num.fs(bn, places))


## A sum whole to the euro, "18,427,500,000 €" (the author, 2026-12-06: a drawn line's cost is exact, V5.4d). A price,
## not a change: a minus is kept, no "+".
static func euros_text(bn: float) -> String:
	return _sum(PanelKit.Strings.t("%s €"), PanelKit.Num.grouped(bn * 1e9))


## A sum that may be small, its unit scaling by itself (the author, 2026-11-28):
## billions, under a tenth of one millions ("-23 m €"; QA's TAKE on #270: a third of
## the playable majors' buyer searches cost under 0.05 bn), under half a million
## thousands ("+10 k €"), under half a thousand euros. A sum that moved never reads
## zero; an exact zero, and float noise, read it in billions. Millions under ten keep one decimal, as billions do
## ("1.9 m €"; the parent's ruling on this card). `places` is the billions' grain: a page whose sums sit close under a
## billion (the register's prices) asks for two.
static func sum_text(bn: float, places := MONEY_PLACES) -> String:
	var size := absf(bn)
	if size >= 0.1 or size < SUM_ZERO_BN:
		return money_text(bn, places)
	var unit := _unit_of(bn, places)
	return _sum(unit[0], PanelKit.Num.fs(bn * unit[1], unit[2]))


## The unit a sum of this size is printed in: [the words around the figure, the figure's factor of a billion, its
## decimals].
static func _unit_of(bn: float, places: int) -> Array:
	var size := absf(bn)
	if size >= 0.1 or size < SUM_ZERO_BN:
		return [PanelKit.Strings.t("%s bn €"), 1.0, places]
	if size > 0.0005:
		# From 9.95 m one decimal would print "10.0".
		return [PanelKit.Strings.t("%s m €"), 1000.0, 1 if size < 0.00995 else 0]
	if size > 0.0000005:
		return [PanelKit.Strings.t("%s k €"), 1000000.0, 0]
	return [PanelKit.Strings.t("%s €"), 1000000000.0, 0]


## The unit of the larger end; an end that would be printed finer on its own keeps one more figure here (billions two
## decimals, millions one) when that figure shows it, so it does not read as the other end.
static func _range_unit(lo_bn: float, hi_bn: float, places: int) -> Array:
	var wider := absf(lo_bn) > absf(hi_bn)
	var unit := _unit_of(lo_bn if wider else hi_bn, places)
	var low := hi_bn if wider else lo_bn
	if absf(low) >= SUM_ZERO_BN and _unit_of(low, places)[1] > unit[1]:
		var finer := [unit[0], unit[1], maxi(unit[2], 2 if unit[1] == 1.0 else 1)]
		if not _is_nothing(low, finer):
			return finer
	return unit


static func _is_nothing(bn: float, unit: Array) -> bool:
	return PanelKit.Num.f(absf(bn) * unit[1], unit[2]) == PanelKit.Num.f(0.0, unit[2])


## A range's figure without its unit; nothing prints unsigned.
static func _figure(bn: float, unit: Array, signed: bool) -> String:
	if _is_nothing(bn, unit):
		return PanelKit.Num.f(0.0, unit[2])
	if signed:
		return PanelKit.Num.fs(bn * unit[1], unit[2])
	return PanelKit.Num.f(bn * unit[1], unit[2])


## A figure in its unit's words, held together by no-break spaces: a sum never wraps between its figure, its unit and
## its euro.
static func _sum(words: String, figure: String) -> String:
	return (words % figure).replace(" ", "\u00a0")


## The aid's price a job, in whole euros the caller has printed (to the hundred), beside the same money as a share of
## a tax point. One sentence, one msgid: a sum translated apart and set inside it doubled the pseudo-locale's padding
## and pushed the firm sheet past its column.
static func per_job_text(figure: String, tax_points: String) -> String:
	return PanelKit.Strings.t("%s € a job · %s tax point").replace(" €", "\u00a0€") % [figure, tax_points]


## The unit beside a box that is typed in billions a year (the programme's price): its figure is the box's own.
static func year_unit() -> String:
	return PanelKit.Strings.t("bn € a year")


## A total as its size, the word beside it saying which side: unsigned, in the unit its size calls for.
static func size_text(bn: float, places := MONEY_PLACES) -> String:
	return sum_text(absf(bn), places).trim_prefix("+")


## A sum on a page kept in millions (a party's books, an offer): its zero reads there too, never in billions; no "+".
static func millions_text(bn: float) -> String:
	if absf(bn) < SUM_ZERO_BN:
		return _sum(PanelKit.Strings.t("%s m €"), PanelKit.Num.f(0.0, 0))
	return sum_text(bn).trim_prefix("+")


## A level in a table or a sentence (a yield, a line's year): whole billions from ten, else sum_text's unit and
## grain; a minus kept, no "+".
static func level_text(bn: float) -> String:
	if absf(bn) >= 9.95:  # one decimal would print "10.0"
		return _sum(PanelKit.Strings.t("%s bn €"), PanelKit.Num.f(bn, 0))
	return sum_text(bn).trim_prefix("+")


## A total in whole billions, or in the unit its size calls for when whole billions would read "0 bn €" for money
## that is there (call 12 on #468).
static func whole_text(bn: float) -> String:
	return _sum(PanelKit.Strings.t("%s bn €"), PanelKit.Num.f(absf(bn), 0)) if reads_whole(bn) else size_text(bn)


static func reads_whole(bn: float) -> bool:
	return absf(bn) > 0.5 or absf(bn) < SUM_ZERO_BN  # "%.0f" of 0.5 is "0"


## A one-off sum to or from the treasury, or the words for none: a verb or an
## answer that moves no money says so rather than printing "0.0 bn €".
static func cost_text(bn: float) -> String:
	if absf(bn) < SUM_ZERO_BN:
		return PanelKit.Strings.t("No cost to the treasury.")
	return sum_text(bn)


## GOOD only on a gain to the balance (band B1), BAD on a loss, plain only at zero (the kit card after #478). A sum
## that takes this tone is printed with sum_text (or range_text, cost_text), never money_text, so none reads 0.0.
static func money_tone(gain_bn: float) -> PanelKit.Tone:
	if absf(gain_bn) < SUM_ZERO_BN:
		return PanelKit.Tone.PLAIN
	return PanelKit.Tone.GOOD if gain_bn > 0.0 else PanelKit.Tone.BAD


static func cell_variation(tone: PanelKit.Tone) -> String:
	match tone:
		PanelKit.Tone.GOOD:
			return PanelKit.UiTheme.GOOD_TEXT
		PanelKit.Tone.BAD:
			return PanelKit.UiTheme.BAD_TEXT
	return ""


## The cell that prints one lever's effect, in the column beside its value.
## Empty until the lever moves; wide enough for "-14.5 bn €" so the column does
## not open under the player's drag and shift the slider they are holding.
static func cell(grid: Control) -> Label:
	var label := Label.new()
	label.custom_minimum_size.x = 76
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grid.add_child(label)
	return label


## Each moved lever's own effect on the balance: `alone` maps a key to the
## pending that commits it and nothing else. Priced through Budget.preview(), one
## per key, CACHED by that pending and by the `now` books it was measured against
## -- a drag moves one key a frame, so one preview a frame, not one per lever (the
## lever drag is 37 ms since V5.1-0a and one preview is ~19 ms). A key moved alone
## is the whole proposal, so its figure is `whole`'s (priced here, once, when the
## caller has not) and costs nothing more.
static func per_key(cache: Dictionary, state, now: Dictionary, alone: Dictionary,
		whole_pending: Dictionary, whole: Dictionary) -> Dictionary:
	if not is_same(cache.get("", null), now):
		cache.clear()
		cache[""] = now
	var out := {}
	for key in alone:
		var hit: Array = cache.get(key, [])
		if hit.is_empty() or hit[0] != alone[key]:
			var after: Dictionary
			if alone[key] == whole_pending:
				if whole.is_empty():
					whole = Budget.preview(state, whole_pending)
				after = whole
			else:
				after = Budget.preview(state, alone[key])
			hit = [alone[key].duplicate(true), balance_bn(now, after)]
			cache[key] = hit
		out[key] = hit[1]
	return out


## The books with `pending` committed on a copy -- Budget.preview()'s own body --
## read for the three figures the Tax Code prints from: the balance's two (what
## Budget.snapshot() copies of them, so balance_bn() reads it like a preview) and
## each revenue line, the yields the snapshot does not carry. Not snapshot()
## itself: an effect baseline is Trends' (tests/test_effect_baselines.gd), and
## this is not one. Read only off the copy, so the panel writes no state.
static func books(state, pending: Dictionary) -> Dictionary:
	var sim = state.duplicate_state()
	Budget.commit(sim, pending)
	var ns = sim.player()
	return {"deficit_pct_gdp": ns.deficit_pct_gdp, "gdp_eur_bn": ns.gdp_eur_bn,
		"revenue_lines": ns.revenue_pct_gdp.duplicate()}


## Writes each lever's cell: its effect, toned, or nothing while it is unmoved.
static func paint(cells: Dictionary, effects: Dictionary) -> void:
	for key in cells:
		var label: Label = cells[key]
		label.text = sum_text(effects[key]) if effects.has(key) else ""
		label.theme_type_variation = cell_variation(money_tone(effects[key])) if effects.has(key) else ""
