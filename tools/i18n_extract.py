#!/usr/bin/env python3
"""Localisation worklist -- V5.1b. Dev-only, never shipped. See docs/localisation.md.

What a translator needs to know, read off the tree rather than kept by hand:

  python tools/i18n_extract.py                    coverage of every language in data/i18n
  python tools/i18n_extract.py --todo fr > w.json the worklist for fr (format below)
  python tools/i18n_extract.py --apply w.json     write a filled worklist back into the tables
  python tools/i18n_extract.py --check            exit 1 on a stale key (its source went away),
                                                  an empty value, a placeholder mismatch, or one
                                                  row id in two files of the same kind

THE SOURCES are the ENGLISH itself, in two places:

  UI     every literal inside tr("...") or Strings.t("...") in src/ui/*.gd (dev_*.gd is
         English by design), plus the literals on a line that ends `# i18n: msgid`
         -- the way a const table of prose is marked, since a const cannot call tr().
         On a marked line a literal that is a dictionary KEY (followed by `:`) is not a
         msgid; `# i18n: msgid label caption` lists only the values of the keys named (a table
         whose rows also hold ids and numbers); `# i18n: msgid last` only the last literal of
         the line (a ["id", "Text"] pair). The table is data/i18n/<lang>/ui.json:
         {msgid: translation}.
  ROWS   the translatable fields of the rows in data/<kind>/*.json or data/<kind>.json
         (TRANSLATABLE below), keyed `<id>.<field>`; nested choices as
         `<event id>.choices.<choice id>.label`. The table is data/i18n/<lang>/<kind>.json.
         The English stays in the row.
  LINES  every spoken line and every response of data/audiences/*.dialogue and
         data/summits/*.dialogue. DialogueManager translates a line by tr() of its own
         English text, so a line is a UI msgid: its French goes in ui.json, and the report
         counts it apart ("dialogue lines").
  HEADLINES  data/headlines/*.json, {id: {answer: {tone: text}}}, read through
         Strings.row("headlines", "<id>.<answer>", tone): the table is
         data/i18n/<lang>/headlines.json, keyed `<id>.<answer>.<tone>`.

The report also lists player text with NO path to a translation yet (UNWIRED below):
counted so a translator knows it is there, never a --check failure.

A translation must keep its English's tokens: the %-placeholders in order, every
`{{variable}}` and every glossary mark `[g=id]`. A broken one is a placeholder
mismatch, which --check fails and --apply refuses.

There is no English table: English is the source (docs/localisation.md says why).

THE WORKLIST (--todo LANG) is JSON, one entry per untranslated string, the language's
slot empty, the English beside it so a translator never has to open the source:

  {"lang": "fr",
   "ui":   {"Save the game": {"en": "Save the game", "fr": ""}, ...},
   "rows": {"laws": {"single_term_reform.name": {"en": "Single-Term ...", "fr": ""}, ...},
            "events": {"com_gas_squeeze.choices.freeze_the_tariff.label": {...}, ...}}}

Fill the "fr" slots and run --apply on the file: every filled slot is written into
data/i18n/fr/ui.json or data/i18n/fr/<kind>.json (existing entries are kept, a filled slot
overwrites its key); an empty slot is skipped; a slot whose placeholders (%d %s %.1f ...)
differ from the English in kind or order is REFUSED and named; a key whose English has
gone away is refused as stale. A msgid with leading or trailing spaces (a fragment joined
to another string) gets the same spaces on its translation.
"""
import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BS = chr(92)
# tr( or Strings.t( ending the text before a literal; not str( / substr(.
WRAPPED = re.compile(r"(?<![A-Za-z0-9_])(?:tr|Strings\.t)\($")
MARKER = re.compile(r"# i18n: msgid((?: \w+)*)\s*$")
# A placeholder is % IMMEDIATELY followed by its conversion: a French "50 % du PIB" holds none.
PLACEHOLDER = re.compile(r"%[-+#0]*\d*(?:\.\d+)?[sdfxXc%]")
# A `{{variable}}` a line or a headline fills at runtime, and a glossary mark's id
# (`[g=id]word[/g]`, PanelKit.rich): a translation must keep the same ones. A headline
# whose French lost one is dropped silently (headlines.gd), a mark that lost its id
# shows its brackets.
TEMPLATE_VAR = re.compile(r"\{\{\s*(\w+)\s*\}\}")
GLOSSARY_MARK = re.compile(r"\[g=([^\]\s]+)\]")
# tr_n( or Strings.tn( ending the text before the SINGULAR of a plural msgid.
PLURAL_WRAPPED = re.compile(r"(?<![A-Za-z0-9_])(?:tr_n|Strings\.tn)\($")

# data directory -> the fields of a row (dotted for nested) that a player reads as
# prose. Names of people, parties, outlets, firms and places are proper nouns and are
# not here; a language that wants them adds the kind and the field to this table.
TRANSLATABLE = {
    "laws": ["name", "summary", "verb"],
    "events": ["name", "summary", "speaker_line", "choices.*.label", "choices.*.summary", "choices.*.short"],
    "programme": ["name", "summary"],
    # The authored NOUN beside the action's imperative name (V5.1b3): "The ground game"
    # in the register, "Start the ground game" on the button.
    "campaign-actions": ["name", "summary", "effects.campaign.effort_name"],
    "diplomatic-actions": ["name", "summary"],
    "company-actions": ["name", "summary"],
    "energy-actions": ["name", "summary"],
    "investment-actions": ["name", "summary"],
    "project-actions": ["name", "summary", "effects.project.project_name"],
    "bloc-proposals": ["name", "summary"],
    "pledges": ["name", "summary", "effects.pledge.pledge_name"],
    # An org's name is translated where the language has a usual form ("Commission
    # europeenne") and left as it is where it is a true proper noun: Content's call, row by row.
    "orgs": ["name", "summary"],
    # V5.1-c, the glossary the tooltips read (docs/design/glossary-tooltips.md).
    "glossary": ["term", "definition", "body"],
    # V5.3: the sectors a budget line funds (budget_sectors.gd, sector_warning_view.gd).
    # Their `summary` is not shown anywhere yet, so it is not counted. `about` is the line's own (the Finances page),
    # a row of its own beside the sectors (_rows_of).
    "domains": ["name", "quantity.unit", "about"],
    # The archetypes' voiced lines, shown as the subtitle (audience_voice.gd,
    # briefing_driver.gd); the clip itself stays in its recorded language.
    "voices": ["lines.*"],
    # The power plant catalogue, data/energy-sources.json (energy_panel.gd).
    "energy-sources": ["name"],
    # V5.3 e, the tax library (data/taxes/, tax_panel.gd): no rows until it merges.
    "taxes": ["name", "rate_meaning", "about"],
    # The goods register, data/commodities/goods.json (the Industry tab, the outliner, the strip).
    "goods": ["name"],
    # Approval's five cause families, the Society screen (approval_record.gd).
    "cause-families": ["name"],
}

# Player text that has no path to a translation yet: (what, glob, fields). Counted in
# the report so a translator sees it; adding a path is a UI change, then its kind moves
# to TRANSLATABLE.
UNWIRED = [
    ("summit names and summaries (summit_panel.gd shows them raw)", "data/summits/*.json", ["name", "summary"]),
]

# How src/ui displays a row field (V5.1b3): the Strings accessors, read off the source
# so `--check` can fail a field nobody shows -- "240/240 translated" once meant 0 on
# screen. An accessor that names its kind takes it as its first literal argument.
CALLER_FIXED = {
    "law_name": [("laws", "name")],
    "law_summary": [("laws", "summary")],
    "law_verb": [("laws", "verb")],
    "record_event_name": [("events", "name")],
    "choice_label": [("events", "choices.*.label")],
    "record_choice_label": [("events", "choices.*.label")],
    "choice_summary": [("events", "choices.*.summary")],
    "choice_short": [("events", "choices.*.short")],
    "record_action_name": [("diplomatic-actions", "name"), ("bloc-proposals", "name")],
}
CALLER_ANY = re.compile(r"Strings\.(\w+)\(")
LEADING_LITERAL = re.compile(r"^\s*\"([^\"]*)\"")
# The list a kind's rows sit in, per file: laws.json holds {"laws": [...]}; a file
# whose top level is a single row (orgs) is read as one.
ROW_LISTS = {"laws": "laws", "events": "events", "programme": "programme", "glossary": "terms",
             "domains": "sectors", "voices": "archetypes", "energy-sources": "sources", "goods": "goods",
             "cause-families": "families"}
# A kind whose file is not data/<kind>.json or data/<kind>/*.json.
SOURCE_FILES = {"goods": "commodities/goods.json"}


def literals(line):
    """[(start, end, text)] of the string literals of one GDScript line, comment cut."""
    out = []
    i = 0
    while i < len(line):
        c = line[i]
        if c == "#":
            break
        if c == '"':
            start = i
            i += 1
            text = ""
            while i < len(line) and line[i] != '"':
                if line[i] == BS and i + 1 < len(line):
                    text += line[i]
                    i += 1
                text += line[i]
                i += 1
            out.append((start, i, text))
        i += 1
    return out


def unescape(text):
    """The string GDScript makes of the literal's source."""
    text = re.sub(re.escape(BS) + r"u([0-9a-fA-F]{4})", lambda m: chr(int(m.group(1), 16)), text)
    return text.replace(BS + "n", "\n").replace(BS + "t", "\t").replace(BS + '"', '"').replace(BS + BS, BS)


def _marked_msgids(line, fields):
    """The literals of a `# i18n: msgid` line that are msgids: not dictionary keys; with
    field names after the marker, only the values of those keys; with `last`, only the
    last literal of the line (a [id, "Text"] pair)."""
    out = []
    lits = literals(line)
    for index, (start, end, text) in enumerate(lits):
        if re.match(r"\s*:", line[end + 1:]):
            continue  # a key
        if fields == ["last"]:
            if index != len(lits) - 1:
                continue
        elif fields:
            before = line[:start].rstrip()
            key = lits[index - 1][2] if index > 0 and before.endswith(":") else None
            if key not in fields:
                continue
        out.append(text)
    return out


def line_msgids(line):
    """([msgids], {singular: english plural}) of one GDScript line: the literals inside
    tr()/Strings.t(), the singular (and its plural) of tr_n()/Strings.tn(), or those of a
    `# i18n: msgid` marked line."""
    marker = MARKER.search(line)
    if marker:
        return _marked_msgids(line, marker.group(1).split()), {}
    texts = []
    plurals = {}
    lits = literals(line)
    for index, (start, end, text) in enumerate(lits):
        before = line[:start]
        if WRAPPED.search(before):
            texts.append(text)
        elif PLURAL_WRAPPED.search(before):
            texts.append(text)
            if index + 1 < len(lits) and re.match(r"\s*,", line[end + 1:]):
                plurals[unescape(text)] = unescape(lits[index + 1][2])
    return texts, plurals


def translatable(msgid):
    """A msgid with a word in it, or one that prints a percent sign: a language sets its own space
    before it (English "51%", French "51 %"), so "%s%%" is text to translate too."""
    return bool(re.search(r"[A-Za-z]{2,}|%%", msgid))


def ui_msgids():
    """({msgid: where}, {singular msgid: English plural}) over src/ui."""
    found = {}
    plurals = {}
    for path in sorted(glob.glob(os.path.join(ROOT, "src", "ui", "*.gd"))):
        if os.path.basename(path).startswith("dev_"):
            continue
        for number, line in enumerate(open(path, encoding="utf-8"), 1):
            where = "%s:%d" % (os.path.basename(path), number)
            texts, found_plurals = line_msgids(line)
            plurals.update(found_plurals)
            for text in texts:
                if translatable(text):
                    found.setdefault(unescape(text), where)
    return found, plurals


def _rows_of(kind, doc):
    key = ROW_LISTS.get(kind)
    if key and isinstance(doc.get(key), list):
        own = [{"id": doc["line"], "about": doc["about"]}] if kind == "domains" and doc.get("about") else []
        return doc[key] + own
    for value in doc.values():
        if isinstance(value, list) and value and isinstance(value[0], dict) and "id" in value[0]:
            return value
    return [doc] if "id" in doc else []


def _dig(row, parts):
    """[(field path, text)] for one dotted field (as parts); '*' walks a list of rows by id."""
    results = [("", row)]
    for depth, part in enumerate(parts):
        last = depth == len(parts) - 1
        nxt = []
        for path, node in results:
            if part == "*" and isinstance(node, list):
                for item in node:
                    if isinstance(item, dict) and "id" in item:
                        nxt.append((path + str(item["id"]) + ("" if last else "."), item))
            elif part == "*" and isinstance(node, dict):
                for key, item in node.items():
                    if not str(key).startswith("_"):
                        nxt.append((path + str(key) + ("" if last else "."), item))
            elif isinstance(node, dict) and part in node:
                nxt.append((path + part + ("" if last else "."), node[part]))
        results = nxt
    return [(p, v) for p, v in results if isinstance(v, str) and v.strip()]


def row_texts():
    """({kind: {"<id>.<field path>": english}}, [duplicate row ids "kind: id (file, file)"])."""
    out = {}
    duplicates = []
    for kind, fields in TRANSLATABLE.items():
        texts = {}
        seen = {}
        paths = sorted(glob.glob(os.path.join(ROOT, "data", kind, "*.json")))
        if os.path.isfile(os.path.join(ROOT, "data", kind + ".json")):
            paths.append(os.path.join(ROOT, "data", kind + ".json"))
        if kind in SOURCE_FILES:
            paths.append(os.path.join(ROOT, "data", SOURCE_FILES[kind]))
        for path in paths:
            doc = json.load(open(path, encoding="utf-8"))
            for row in _rows_of(kind, doc):
                if "id" not in row:
                    continue
                name = os.path.basename(path)
                if row["id"] in seen:
                    duplicates.append("%s: id '%s' in %s and %s" % (kind, row["id"], seen[row["id"]], name))
                    continue
                seen[row["id"]] = name
                for dotted in fields:
                    for field, value in _dig(row, dotted.split(".")):
                        texts["%s.%s" % (row["id"], field)] = value
        if texts:
            out[kind] = texts
    return out, duplicates


def dialogue_text(line):
    """The translatable text of one .dialogue line: what a speaker says (`Name: text`,
    `% ` for a random variant) or a response (`- text => title`); None for a title, a
    jump or a blank line. DialogueManager hands that text, untouched, to tr()."""
    line = line.strip()
    if line.startswith("% "):
        line = line[2:].strip()
    if not line or line.startswith(("~", "=>", "#")):
        return None
    if line.startswith("- "):
        # A summit's response carries its stable id, `- text [#id:title] => title`: the id is
        # the sidecar's key and never the translated text, so it is not part of the msgid.
        return re.sub(r"\s*\[#id:[^\]]*\]", "", line[2:].split(" =>", 1)[0]).strip() or None
    speaker, sep, text = line.partition(": ")
    return (text.strip() if sep else line) or None


def _is_response(line):
    return line.strip().lstrip("% ").startswith("- ")


def dialogue_msgids():
    """{line text: where} over data/audiences/ and data/summits/ .dialogue files, a summit's
    responses WITHOUT: the sidecar prices a choice by the response's stable id (`[#id:...]`,
    summit_panel.gd records response.translation_key), so a translated response keeps its
    effects, but the 120 responses are not translated yet. They stay counted under UNWIRED
    (summit_responses) until French reaches them."""
    found = {}
    for folder in ("audiences", "summits"):
        for path in sorted(glob.glob(os.path.join(ROOT, "data", folder, "*.dialogue"))):
            for number, line in enumerate(open(path, encoding="utf-8"), 1):
                if folder == "summits" and _is_response(line):
                    continue
                text = dialogue_text(line)
                if text and re.search(r"[A-Za-z]{2,}", text):
                    found.setdefault(text, "%s/%s:%d" % (folder, os.path.basename(path), number))
    return found


def summit_responses():
    """The response texts of data/summits/*.dialogue (not translatable yet, see above)."""
    out = set()
    for path in sorted(glob.glob(os.path.join(ROOT, "data", "summits", "*.dialogue"))):
        for line in open(path, encoding="utf-8"):
            if _is_response(line):
                text = dialogue_text(line)
                if text:
                    out.add(text)
    return out


def headline_texts():
    """{"<id>.<answer>.<tone>": english} over data/headlines/*.json."""
    out = {}
    for path in sorted(glob.glob(os.path.join(ROOT, "data", "headlines", "*.json"))):
        for hid, answers in json.load(open(path, encoding="utf-8")).items():
            if hid.startswith("_") or not isinstance(answers, dict):
                continue
            for answer, tones in answers.items():
                if not isinstance(tones, dict):
                    continue
                for tone, text in tones.items():
                    if isinstance(text, str) and text.strip():
                        out["%s.%s.%s" % (hid, answer, tone)] = text
    return out


def unwired_texts():
    """[(what, number of strings)] of UNWIRED: player text with no translation path yet."""
    out = []
    for what, pattern, fields in UNWIRED:
        n = 0
        for path in sorted(glob.glob(os.path.join(ROOT, pattern))):
            doc = json.load(open(path, encoding="utf-8"))
            for row in doc.get("families", [doc]):  # one row a file, or the family table's list
                n += sum(1 for f in fields if isinstance(row.get(f), str) and row[f].strip())
        out.append((what, n))
    out.append(("summit responses (the French pass has not reached them; their effects are keyed by id, so a translation is safe)", len(summit_responses())))
    return out


def tokens(text):
    """What a translation must keep of its English: the %-placeholders in order, the
    `{{variables}}` and glossary mark ids as sets of counts (a language may move them), and
    the number of `[/g]` closing marks (a lost one shows the rest of the line as a term)."""
    return (PLACEHOLDER.findall(text), sorted(TEMPLATE_VAR.findall(text)), sorted(GLOSSARY_MARK.findall(text)),
            text.count("[/g]"))


def line_callers(line):
    """[(kind, field pattern)] the Strings accessor calls on one GDScript line display;
    a comment is not a caller."""
    code = line
    lits = literals(line)
    cut = line.find("#", lits[-1][1] + 1 if lits else 0)
    if cut >= 0:
        code = line[:cut]
    out = []
    for m in CALLER_ANY.finditer(code):
        fn = m.group(1)
        if fn in CALLER_FIXED:
            out.extend(CALLER_FIXED[fn])
            continue
        args = _call_args(code, m.end())
        lit = [LEADING_LITERAL.match(a) for a in args]
        if fn in ("row_name", "row_summary", "row_about") and lit and lit[0]:
            out.append((lit[0].group(1), fn[len("row_"):]))
        elif fn == "row" and len(lit) > 2 and lit[0] and lit[2]:
            out.append((lit[0].group(1), lit[2].group(1).replace("%s", "*")))
        elif fn == "row" and lit and lit[0]:
            # A field picked at runtime (headlines.gd's tone): a display site of the kind,
            # with no field it could be checked against.
            out.append((lit[0].group(1), "?"))
        elif fn == "noun" and len(lit) > 5 and lit[0] and lit[2] and lit[5]:
            out.append((lit[0].group(1), "effects.%s.%s" % (lit[2].group(1), lit[5].group(1))))
    return out


def _call_args(code, start):
    """The top-level arguments of the call whose `(` ends at `start`, as source text; a
    call left open runs to the end of the line."""
    args, depth, quoted, current = [], 0, False, ""
    for c in code[start:]:
        if quoted:
            quoted = c != '"'
        elif c == '"':
            quoted = True
        elif c in "([{":
            depth += 1
        elif c in ")]}":
            if depth == 0:
                break
            depth -= 1
        elif c == "," and depth == 0:
            args.append(current)
            current = ""
            continue
        current += c
    args.append(current)
    return args


def display_callers():
    """{(kind, field pattern): number of call sites} over src/ui (strings.gd itself and the
    developer console are not display sites)."""
    out = {}
    for path in sorted(glob.glob(os.path.join(ROOT, "src", "ui", "*.gd"))):
        name = os.path.basename(path)
        if name.startswith("dev_") or name == "strings.gd":
            continue
        for line in open(path, encoding="utf-8"):
            for key in line_callers(line):
                out[key] = out.get(key, 0) + 1
    return out


def uncalled(kind, rows, callers):
    """The TRANSLATABLE field patterns of `kind` that hold rows and that no src/ui line
    displays through Strings."""
    missing = []
    for field in TRANSLATABLE.get(kind, []):
        pattern = re.compile("^[^.]+\\." + re.escape(field).replace("\\*", "[^.]+") + "$")
        if any(pattern.match(key) for key in rows) and callers.get((kind, field), 0) == 0:
            missing.append(field)
    return missing


def languages():
    return [
        d for d in sorted(os.listdir(os.path.join(ROOT, "data", "i18n")))
        if os.path.isdir(os.path.join(ROOT, "data", "i18n", d))
    ]


def table_path(lang, name):
    return os.path.join(ROOT, "data", "i18n", lang, name + ".json")


def load_table(lang, name):
    path = table_path(lang, name)
    if not os.path.exists(path):
        return {}
    return json.load(open(path, encoding="utf-8"))


def plural_forms(lang):
    """How many plural forms the language gives a plural msgid (languages.json)."""
    path = os.path.join(ROOT, "data", "i18n", "languages.json")
    for entry in json.load(open(path, encoding="utf-8")).get("languages", []):
        if entry.get("code") == lang:
            return int(entry.get("plural_forms", 2))
    return 2


def sources():
    """([(table name, {key: english})] UI first, duplicate row ids, {plural msgid: English plural}).
    The ui table holds the src/ui msgids AND the dialogue lines (one Translation serves both)."""
    rows, duplicates = row_texts()
    ui, plurals = ui_msgids()
    ui_all = {k: k for k in ui}
    ui_all.update({k: k for k in dialogue_msgids()})
    headlines = headline_texts()
    if headlines:
        rows["headlines"] = headlines
    return [("ui", ui_all)] + sorted(rows.items()), duplicates, plurals


def problems(source, table, plurals=None, forms=2):
    """(stale, empty, placeholder mismatches, plural-shape errors) of one table. A plural
    msgid's entry is a list of `forms` strings, every one with the singular's placeholders;
    any other entry is one string."""
    plurals = plurals or {}
    live = {k: v for k, v in table.items() if not k.startswith("_")}
    stale = sorted(k for k in live if k not in source)
    empty, holders, shape = [], [], []
    for k, v in live.items():
        if k not in source:
            continue
        is_list = isinstance(v, list)
        if (k in plurals) != is_list or (is_list and len(v) != forms):
            shape.append(k)
            continue
        for form in (v if is_list else [v]):
            if not str(form).strip():
                empty.append(k)
                break
            if tokens(source[k]) != tokens(str(form)):
                holders.append(k)
                break
    return stale, sorted(empty), sorted(holders), sorted(shape)


def todo(lang):
    out = {"lang": lang, "ui": {}, "rows": {}}
    tables, _dups, plurals = sources()
    forms = plural_forms(lang)
    for name, source in tables:
        table = load_table(lang, name)
        missing = {}
        for k, en in source.items():
            if k in table:
                continue
            if name == "ui" and k in plurals:
                missing[k] = {"en": en, "en_plural": plurals[k], lang: [""] * forms}
            else:
                missing[k] = {"en": en, lang: ""}
        if not missing:
            continue
        if name == "ui":
            out["ui"] = missing
        else:
            out["rows"][name] = missing
    return out


def _filled(slot):
    """Whether a worklist slot (a string, or a list of plural forms) holds any text."""
    return any(str(s).strip() for s in (slot if isinstance(slot, list) else [slot]))


def _edges(en, text):
    """The English msgid's leading and trailing spaces, put on a translation: a msgid built
    to be joined to another string (" -- kept only if %s is ratified") keeps them."""
    return en[:len(en) - len(en.lstrip())] + text + en[len(en.rstrip()):]


def apply_worklist(path):
    """Write the filled slots of a worklist into the tables; returns the number refused."""
    work = json.load(open(path, encoding="utf-8"))
    lang = work["lang"]
    all_tables, _dups, plurals = sources()
    tables = dict(all_tables)
    forms = plural_forms(lang)
    refused = 0
    written = 0
    groups = [("ui", work.get("ui", {}))] + sorted(work.get("rows", {}).items())
    for name, entries in groups:
        source = tables.get(name)
        if source is None:
            print("refused: no table '%s'" % name)
            refused += len(entries)
            continue
        table = load_table(lang, name)
        changed = False
        for key, entry in entries.items():
            slot = entry.get(lang, "")
            plural = name == "ui" and key in plurals
            if key not in source:
                if _filled(slot):
                    print("refused (stale, its English is gone): %s/%s" % (name, key))
                    refused += 1
                continue
            if plural:
                if not isinstance(slot, list) or len(slot) != forms:
                    print("refused (a plural msgid takes a list of %d forms): %s/%s" % (forms, name, key))
                    refused += 1
                    continue
                if not _filled(slot):
                    continue
                if not all(str(s).strip() for s in slot):
                    print("refused (every plural form must be filled): %s/%s" % (name, key))
                    refused += 1
                    continue
                values = [_edges(key, str(s).strip()) for s in slot]
            else:
                if isinstance(slot, list):
                    print("refused (this msgid is not a plural; one string): %s/%s" % (name, key))
                    refused += 1
                    continue
                text = str(slot).strip()
                if not text:
                    continue
                values = [_edges(source[key], text)]
            if any(tokens(source[key]) != tokens(v) for v in values):
                print("refused (placeholders, {{variables}} or [g=] marks differ from the English): %s/%s" % (name, key))
                refused += 1
                continue
            table[key] = values if plural else values[0]
            written += 1
            changed = True
        if changed:
            os.makedirs(os.path.dirname(table_path(lang, name)), exist_ok=True)
            with open(table_path(lang, name), "w", encoding="utf-8", newline="\n") as f:
                f.write(json.dumps(table, ensure_ascii=False, indent=2) + "\n")
    print("applied %d, refused %d" % (written, refused))
    return refused


def selftest():
    """What the tool itself must read right; run in CI (--selftest)."""
    bad = []

    def check(what, got, want):
        if got != want:
            bad.append("%s: got %r, wanted %r" % (what, got, want))

    check("spaced percent", PLACEHOLDER.findall("50 % du PIB"), [])
    check("non-breaking percent", PLACEHOLDER.findall("50\u00a0% du PIB"), [])
    check("real next to spaced", PLACEHOLDER.findall("%d %% of %s, 50 % du total"), ["%d", "%%", "%s"])
    check("precision", PLACEHOLDER.findall("%.1f%% (%+d)"), ["%.1f", "%%", "%+d"])
    check("tr", line_msgids('x.text = tr("Save %d")'), (["Save %d"], {}))
    check("static", line_msgids('return Strings.t("Done")'), (["Done"], {}))
    check("plural", line_msgids('return tr_n("%d month", "%d months", n) % n'), (["%d month"], {"%d month": "%d months"}))
    check("static plural", line_msgids('Strings.tn("%d day", "%d days", n)'), (["%d day"], {"%d day": "%d days"}))
    check("not a call", line_msgids('var s := str("not me")'), ([], {}))
    check("percent msgids", [translatable(s) for s in ("%s%%", "%d%%", "%s %s", "%+d")], [True, True, False, False])
    check("marked keys", line_msgids('"health": "Health",  # i18n: msgid'), (["Health"], {}))
    check("marked last", line_msgids('["revenue", "Revenue"],  # i18n: msgid last'), (["Revenue"], {}))
    check("problems ok", problems({"%d month": "%d month"}, {"%d month": ["%d mois", "%d mois"]}, {"%d month": "%d months"}), ([], [], [], []))
    check("problems shape", problems({"%d month": "%d month"}, {"%d month": "%d mois"}, {"%d month": "%d months"})[3], ["%d month"])
    check("problems placeholder", problems({"%d month": "%d month"}, {"%d month": ["%d mois", "mois"]}, {"%d month": "%d months"})[2], ["%d month"])
    # A wrong dotted path yields no key at all, silently: every noun and the orgs must
    # find rows in the real data.
    rows, _dups = row_texts()
    for kind, field in (("pledges", "effects.pledge.pledge_name"), ("campaign-actions", "effects.campaign.effort_name"),
                        ("project-actions", "effects.project.project_name"), ("orgs", "name"), ("orgs", "summary")):
        found = sum(1 for key in rows.get(kind, {}) if key.endswith("." + field))
        check("%s %s rows found" % (kind, field), found > 0, True)
    check("caller name", line_callers('x.text = Strings.row_name("events", ev)'), [("events", "name")])
    check("caller about", line_callers('x = Strings.row_about("taxes", key, tax)'), [("taxes", "about")])
    check("caller in a comment", line_callers('# Strings.row_name("events", ev)'), [])
    check("caller dotted", line_callers('Strings.row("events", id, "choices.%s.label" % c, e)'), [("events", "choices.*.label")])
    check("caller noun", line_callers('Strings.noun("pledges", a, "pledge", "pledge_id", id, "pledge_name", e)'),
          [("pledges", "effects.pledge.pledge_name")])
    check("caller fixed", line_callers('PanelKit.line(b, Strings.law_summary(law))'), [("laws", "summary")])
    check("caller of two kinds", line_callers('x = Strings.record_action_name(terms)'),
          [("diplomatic-actions", "name"), ("bloc-proposals", "name")])
    check("caller nested argument", line_callers(
        'PanelKit.line(body, Strings.row("bloc-proposals", String(p.get("proposal_id", "")), "summary", String(p.get("summary", ""))))'),
        [("bloc-proposals", "summary")])
    check("caller through PanelKit", line_callers('x = PanelKit.Strings.row_summary("orgs", org)'), [("orgs", "summary")])
    check("caller with a runtime field", line_callers('Strings.row("headlines", "%s.%s" % [id, a], tone, english)'), [("headlines", "?")])
    # The dialogue syntax the files use: a variant, a speaker, a response, a title, a jump.
    check("dialogue variant", dialogue_text("% {{name}}: Thank you, {{president}}."), "Thank you, {{president}}.")
    check("dialogue variant, no speaker", dialogue_text("% The room falls quiet."), "The room falls quiet.")
    check("dialogue speaker", dialogue_text("Chancellor Vogler: Freight is honest work."), "Freight is honest work.")
    check("dialogue response", dialogue_text("- Offer to co-finance the line => cofinance"), "Offer to co-finance the line")
    check("dialogue title", dialogue_text("~ lever_argue_success"), None)
    check("dialogue jump", dialogue_text("=> END"), None)
    check("dict star", _dig({"id": "a", "lines": {"greet": "Hi", "_note": "x"}}, ["lines", "*"]), [("lines.greet", "Hi")])
    # A lost {{variable}} or glossary mark is a mismatch like a lost %d.
    check("variable kept", problems({"k": "Hi {{president}}"}, {"k": "Salut {{president}}"})[2], [])
    check("variable lost", problems({"k": "Hi {{president}}"}, {"k": "Salut {{président}}"})[2], ["k"])
    check("mark lost", problems({"k": "The [g=deficit]deficit[/g] grows"}, {"k": "Le déficit croît"})[2], ["k"])
    check("closing mark lost", problems({"k": "The [g=deficit]deficit[/g] grows"}, {"k": "Le [g=deficit]déficit croît"})[2], ["k"])
    check("mark kept, moved", problems({"k": "[g=gdp]GDP[/g] and [g=deficit]deficit[/g]"},
                                       {"k": "[g=deficit]déficit[/g] et [g=gdp]PIB[/g]"})[2], [])
    # The new sources must find text in the real data, or a wrong path counts nothing.
    check("dialogue lines found", len(dialogue_msgids()) > 0, True)
    check("headlines found", len(headline_texts()) > 0, True)
    for kind, field in (("domains", "name"), ("domains", "quantity.unit"), ("domains", "about"), ("taxes", "about"), ("voices", "lines."), ("energy-sources", "name")):
        found = sum(1 for key in rows.get(kind, {}) if ("." + field) in key)
        check("%s %s rows found" % (kind, field), found > 0, True)
    check("unwired summits found", all(n > 0 for _what, n in unwired_texts()), True)
    # A summit response is never a msgid while its effects are keyed by its English text.
    check("summit responses kept out", bool(summit_responses()) and not (summit_responses() & set(dialogue_msgids())), True)
    for line in bad:
        print("selftest: " + line)
    print("i18n_extract selftest: %s" % ("failed" if bad else "all checks passed"))
    return 1 if bad else 0


def main(argv):
    # Windows consoles default to a legacy code page; the tables are UTF-8.
    sys.stdout.reconfigure(encoding="utf-8")
    if "--selftest" in argv:
        return selftest()
    if "--todo" in argv:
        json.dump(todo(argv[argv.index("--todo") + 1]), sys.stdout, ensure_ascii=False, indent=2)
        print()
        return 0
    if "--apply" in argv:
        return 1 if apply_worklist(argv[argv.index("--apply") + 1]) else 0
    bad = 0
    tables, duplicates, plurals = sources()
    callers = display_callers()
    lines = dialogue_msgids()
    for lang in languages():
        print("== %s" % lang)
        for name, source in tables:
            table = load_table(lang, name)
            done = sum(1 for k in source if k in table)
            stale, empty, holders, shape = problems(source, table, plurals if name == "ui" else {}, plural_forms(lang))
            shown = "" if name == "ui" else "   callers %d" % sum(n for (kind, _f), n in callers.items() if kind == name)
            print("  %-20s %5d / %-5d translated   stale %d, empty %d, placeholder mismatch %d, plural shape %d%s" % (name, done, len(source), len(stale), len(empty), len(holders), len(shape), shown))
            if name == "ui":
                said = sum(1 for k in lines if k in table)
                print("    of which dialogue lines %5d / %-5d translated   (data/audiences, data/summits)" % (said, len(lines)))
            for label, items in (("stale", stale), ("empty", empty), ("placeholders", holders), ("plural shape", shape)):
                for key in items[:5]:
                    print("      %s: %s" % (label, key))
            bad += len(stale) + len(empty) + len(holders) + len(shape)
    # A field with rows that no src/ui line displays through Strings: its translations
    # would count as done and never reach the screen.
    for name, source in tables[1:]:
        for field in uncalled(name, source, callers):
            print("no display caller -- %s %s (nothing in src/ui shows it through Strings)" % (name, field))
            bad += 1
    for what, n in unwired_texts():
        print("no translation path yet -- %d strings: %s" % (n, what))
    for line in duplicates:
        print("duplicate row id -- %s" % line)
    bad += len(duplicates)
    if "--check" in argv and bad:
        print("i18n check: %d problem(s)" % bad)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
