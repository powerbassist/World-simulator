extends RefCounted

## The Presidency page's worded reads (overview_under.gd and overview_bottom.gd draw them): the
## majority, the state's own reads, a past decision. Static, read-only over GameState, beside
## the page so its layout files keep to layout.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")
const Trends = preload("res://src/ui/trends.gd")
const DateText = preload("res://src/ui/date_text.gd")
const EffectsLedger = preload("res://src/ui/effects_ledger.gd")
const ResultTone = preload("res://src/ui/result_tone.gd")
const ActsOn = preload("res://src/ui/acts_on.gd")
const ChartKit = preload("res://src/ui/chart_kit.gd")
const Government = preload("res://src/sim/government.gd")
const Defence = preload("res://src/sim/defence.gd")
const Society = preload("res://src/sim/society.gd")
const SocietyK = preload("res://src/sim/society_constants.gd")
const K = preload("res://src/sim/opinion_constants.gd")

## A satisfaction inside this band reads as neither pleased nor angry (the Overview's band).
const SATISFACTION_BAND := 0.15
## Per past decision, the figures it names: its worst movers (the Overview's U4 number).
const EFFECT_FIGURES_SHOWN := 2
const SPARK_SIZE := Vector2(96, 24)


## A programme Go's landing on the Presidency page (#405 pass 2 T4): the lane door acting on `entry_id`
## (the first lane's for ""), focused, and scrolled into view once laid out -- ensure_control_visible
## does not work on a node added this frame (ScrollContainer's 4.7 page).
static func land(doors: Array, entry_id) -> void:
	if entry_id == null:
		return  # no Go asked for a lane
	var door: Control = null
	for d in doors:
		if door == null or ActsOn.acts_on(d, String(entry_id)):
			door = d
	if door == null or not door.is_visible_in_tree():
		return
	door.grab_focus()
	var scroll := door.get_parent()
	while scroll != null and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll != null:
		# A rebuild before the frame ends frees the door: scroll only to a door still under the scroll.
		door.get_tree().process_frame.connect(func() -> void:
			if is_instance_valid(door) and is_instance_valid(scroll) and scroll.is_ancestor_of(door):
				(scroll as ScrollContainer).ensure_control_visible(door), CONNECT_ONE_SHOT)


## The majority: the margin over the seats it needs, what a censure would do today at ordinary
## hostility, and Article 49.3 where the constitution has it. {margin, need, censure, tone, article
## ("" for a constitution without it: it says nothing rather than "unavailable")}.
static func majority(ns, loader) -> Dictionary:
	var need := Government.majority_seats(ns) + 1
	var out := {"margin": int(ns.coalition_seats) - need, "need": need, "article": "",
		"censure": Strings.t("No censure procedure."), "tone": PanelKit.Tone.DIM}
	if ns.censure_rule != "none" and loader != null:
		# A censure that would fail is good news, one that would carry bad; the glyph says it too.
		var censure: Dictionary = Government.resolve_censure(ns, loader.parties.get(ns.id, []), false)
		var carried := bool(censure["carried"])
		var said := Strings.t("✗ Censure carries: %d of %d") if carried else Strings.t("✓ Censure fails: %d of %d")
		out["censure"] = said % [int(censure["for_seats"]), int(censure["threshold"])]
		out["tone"] = PanelKit.Tone.BAD if carried else PanelKit.Tone.GOOD
	if ns.formation_method == "presidential_appointment":
		out["article"] = Strings.t("49.3 available") if Government.can_force(ns) \
			else Strings.t("49.3 in %s") % Trends.months_text(int(ns.force_cooldown_months))
	return out


## The state's own reads, which no other tab prints (the Overview's Government column, kept
## when the column went; the parent's call (a)): capability with the price it sets, an
## alliance only when there is one, a service's delivery and the press only once the player
## has moved them. [text, tone, window, sub line] rows: defence opens Diplomacy, the services and
## the administration Finances (their spending lines), the press the Legislature (its laws set it).
static func state_lines(state, ns) -> Array:
	var out: Array = [[Strings.t("Military capability %s") % Num.f(ns.military_capability, 2), PanelKit.Tone.PLAIN, "diplomacy",
		Strings.t("a deployment costs %s%% of GDP") % Num.f(Defence.deployment_cost_pct_gdp(ns), 2)]]
	var allies: Array = Defence.allies(state, ns.id)
	if not allies.is_empty():
		var deployed := Defence.deployment_count(state, ns.id)
		if deployed == 0:
			out.append([Strings.t("Allied with %s") % ", ".join(allies), PanelKit.Tone.PLAIN, "diplomacy", ""])
		else:
			out.append([Strings.t("Allied with %s") % ", ".join(allies), PanelKit.Tone.BAD, "diplomacy",
				Strings.tn("%d deployment running", "%d deployments running", deployed) % deployed])
	for key in SocietyK.QUALITY_KEYS:
		var deviation: float = Society.quality_deviation(ns, key)
		# Under half a hundredth prints as a signed zero: too small to print is not a line.
		if absf(deviation) >= 0.005:
			out.append([Strings.t("%s delivery %s on baseline") % [K.ISSUE_LABEL.get(key, key), Num.fs(deviation, 2)],
				PanelKit.Tone.BAD if deviation < 0.0 else PanelKit.Tone.PLAIN, "finances", ""])
	if not is_zero_approx(ns.corruption):
		var delivery: float = Society.delivery_factor(ns)
		out.append([Strings.t("Administration delivers %.0f%% of funding") % (delivery * 100.0),
			PanelKit.Tone.BAD if delivery < 1.0 else PanelKit.Tone.PLAIN, "finances", ""])
	if not is_zero_approx(ns.press_freedom):
		var oversight: bool = ns.press_freedom < 0.0
		var text := Strings.t("Press under state oversight (%s)") if oversight else Strings.t("Press independence guaranteed (%s)")
		out.append([text % Num.fs(ns.press_freedom, 2), PanelKit.Tone.BAD if oversight else PanelKit.Tone.PLAIN, "legislature", ""])
	return out


## A past decision: its month, what it was, and the figures it moved most -- never every watched figure.
static func effect_row(effect: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var date := Label.new()
	var decided := EffectsLedger.decided_in(effect)
	date.text = "%s %d" % [DateText.month_long(decided.x), decided.y]
	date.theme_type_variation = UiTheme.CAPTION
	box.add_child(date)
	PanelKit.plain_line(box, String(effect["label"]), PanelKit.Tone.PLAIN)  # i18n: row-ok an effect's label, routed when queued
	var ranked: Array = EffectsLedger.moved(effect)
	if ranked.is_empty():
		PanelKit.plain_line(box, Strings.t("nothing moved"))
		return box
	var figures := HFlowContainer.new()
	figures.add_theme_constant_override("h_separation", 12)
	figures.add_theme_constant_override("v_separation", 0)
	box.add_child(figures)
	for i in mini(EFFECT_FIGURES_SHOWN, ranked.size()):
		var m: Dictionary = ranked[i]
		var figure := Label.new()
		figure.text = "%s %s" % [String(m["label"]), Trends.change_text(float(m["change"]), String(m["unit"]))]  # i18n: row-ok Trends translates its labels
		figure.theme_type_variation = UiTheme.BAD_TEXT if float(m["severity"]) > 0.0 else UiTheme.GOOD_TEXT
		figures.add_child(figure)
	return box


## The lead's footer (the parent's rule on #217, carried from the retired plate): an item in its
## last month the lead's lines crowded out is never unshown -- here, folded by kind, each group's
## Go its first item's. `groups` [{text, index}]; `go` is called with the index.
static func also_due(parent: Control, groups: Array, go: Callable) -> void:
	if groups.is_empty():
		return
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	parent.add_child(flow)
	var label := Label.new()
	label.text = Strings.t("Also due this month:")
	label.theme_type_variation = UiTheme.WARN_TEXT
	flow.add_child(label)
	for g in groups:
		var button := PanelKit.sized(Button.new())
		button.text = String(g["text"])
		button.pressed.connect(go.bind(int(g["index"])))
		flow.add_child(button)


## What a choice did, booked by a register or else uncertain (briefing_effects.gd's honest
## rule), as the retired plate drew it: the tone word, the line, the spark.
static func choice_effect(effect: Dictionary) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var tag := Label.new()
	tag.uppercase = true
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if bool(effect.get("uncertain", false)):
		# Uncertain is never green or red (the author's "en gris", call 7).
		tag.text = Strings.t("Uncertain")
		tag.theme_type_variation = UiTheme.CAPTION
	else:
		ResultTone.apply(tag, String(effect.get("tone", "")))
	box.add_child(tag)
	var text := Label.new()
	text.text = String(effect.get("text", ""))  # i18n: row-ok worded by briefing_effects.gd
	text.autowrap_mode = TextServer.AUTOWRAP_WORD
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.tooltip_text = String(effect.get("tooltip", ""))  # i18n: row-ok worded by briefing_effects.gd
	text.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(text)
	var spark: PackedFloat64Array = effect.get("spark", PackedFloat64Array())
	if spark.size() >= 2:
		ChartKit.spark(box, spark, []).custom_minimum_size = SPARK_SIZE
	return box


static func satisfaction_word(sat: float) -> String:
	if sat > SATISFACTION_BAND:
		return Strings.t("satisfied")
	if sat < -SATISFACTION_BAND:
		return Strings.t("dissatisfied")
	return Strings.t("neither pleased nor angry")


## Three tones, not two: an electorate neither pleased nor angry is not bad news.
static func satisfaction_tone(sat: float) -> int:
	if sat > SATISFACTION_BAND:
		return PanelKit.Tone.GOOD
	if sat < -SATISFACTION_BAND:
		return PanelKit.Tone.BAD
	return PanelKit.Tone.DIM
