extends RefCounted

## The ONE formatter for a figure with decimals -- V5.1b2. `"%.2f" % x` prints a decimal
## point in every language ("7.40 %" in French, where the rule is the comma); a figure
## goes through here instead, so the separator is the language's own
## (data/i18n/languages.json `decimal`). A format string keeps a `%s` for it:
## `tr("Rate %s%%") % Num.f(rate, 2)`. tests/test_i18n_lint.gd fails a raw `%.Nf`.
##
## A negative wears the true minus (U+2212) at this root, so no caller swaps it in; ledger_box.gd reads it back.
##
## No thousands separator in these two (2910 Bn, not 2,910 Bn). grouped() is for a sum
## shown whole, where the digits cannot be counted without one.

const Strings = preload("res://src/ui/strings.gd")

const MINUS := "\u2212"


## `value` with `places` decimals ("%.2f"), the language's decimal separator.
static func f(value: float, places: int) -> String:
	return _local(("%." + str(places) + "f") % value, places)


## The same with a sign ("%+.2f").
static func fs(value: float, places: int) -> String:
	return _local(("%+." + str(places) + "f") % value, places)


## `value` to the unit with its thousands apart: a comma where the decimal is a point, else a no-break space, so the
## figure never wraps.
## shortcut: read off the decimal separator; a language that groups with "." needs its own field in languages.json.
static func grouped(value: float) -> String:
	var whole := roundi(value)
	var apart := "," if Strings.decimal() == "." else "\u00a0"
	var text := str(absi(whole))
	var out := ""
	while text.length() > 3:
		out = apart + text.substr(text.length() - 3) + out
		text = text.substr(0, text.length() - 3)
	return (MINUS if whole < 0 else "") + text + out


## Whether a deficit (spending minus revenue) prints as a surplus at `places` decimals: under half the last printed
## digit it is a zero, and a zero is no surplus. The one threshold for every surface that words the sign.
static func reads_surplus(deficit: float, places := 2) -> bool:
	return deficit <= -0.5 * pow(10.0, -places)


static func _local(text: String, places: int) -> String:
	text = text.replace("-", MINUS)
	var separator := Strings.decimal()
	if places <= 0 or separator == ".":
		return text
	return text.replace(".", separator)
