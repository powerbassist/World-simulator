extends RefCounted

## The words for a day the diary refuses. The sim answers with data (Calendar.refusal: a code
## and its date or months) because it cannot call tr(); every surface that shows one reads here,
## so its date is DateText's, as everywhere else. Never wrap the result in Strings.t() again.

const K = preload("res://src/sim/calendar_constants.gd")
const Strings = preload("res://src/ui/strings.gd")
const DateText = preload("res://src/ui/date_text.gd")


## Calendar.refusal()'s sentence, "" for {}.
static func refusal(why: Dictionary) -> String:
	match String(why.get("code", "")):
		K.REFUSE_KIND:
			return Strings.t("not a bookable kind of act")
		K.REFUSE_PASSED:
			return Strings.t("that date has passed")
		K.REFUSE_HORIZON:
			var months := int(why["months"])
			return Strings.tn("further ahead than %d month", "further ahead than %d months", months) % months
		K.REFUSE_BOOKED:
			return Strings.t("already booked for %s") % _date(why["date"])
		K.REFUSE_FULL:
			return Strings.t("the diary is full")
		K.REFUSE_DEPARTURE:
			return Strings.t("the journey would have to leave in the past")
		K.REFUSE_HOST:
			return Strings.t("the host received this too recently -- it carries from %s") % _date(why["date"])
		K.REFUSE_TAKEN:
			return Strings.t("those days are already taken -- %s") % _date(why["date"])
	return ""


## The words of a sim row or result: the diary's data when it carries it under "refusal", else
## the other system's own English under `key`, translated.
static func of(row: Dictionary, key := "reason") -> String:
	var why: Dictionary = row.get("refusal", {})
	if not why.is_empty():
		return refusal(why)
	var words := String(row.get(key, ""))
	return "" if words == "" else Strings.t(words)  # i18n: row-ok the sim's reason, its English the msgid


static func _date(date: Dictionary) -> String:
	return DateText.date_long(int(date["day"]), int(date["month"]), int(date["year"]))
