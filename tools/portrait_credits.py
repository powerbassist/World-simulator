"""PORTRAIT_CREDITS.txt, the photo credits the game ships, from docs/portrait-attribution.md.

Dev only, never shipped, stdlib only. Each photo is credited by author, licence with its link,
"modified" and its Commons page by page id, so the credits screen carries them and works
offline. Left out (parent's licence call, 2026-12-05): the character each photo became, and the
file title or any link that spells it, because those name the person the character plays on.
Rows are sorted by page id, so their order says nothing either. The record itself holds none of
that mapping since 2026-12-06: a row is "- author, licence. page-id link"; curate_references.py
writes it (record_text) from the private photo-sources file.

  python tools/portrait_credits.py --write | --check | --selftest
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RECORD = ROOT / "docs" / "portrait-attribution.md"
OUT = ROOT / "PORTRAIT_CREDITS.txt"

# The one link shipped: by page id, so it spells no file name.
LINK_PREFIX = "https://commons.wikimedia.org/w/index.php?curid="
LINK = re.escape(LINK_PREFIX) + r"(?P<page>\d+)"
ROW = re.compile(r'^(?:(?P<author>.+?), )?'
                 r'(?P<licence>cc0|public domain|pdm-owner|cc by(?:-sa)? \d\.\d(?: [a-z]{2})?)\. '
                 r'(?P<link>' + LINK + r')$')
# A file name or title, or the old row's person id and "(as Character)", left in a credit. A
# derived work's author field can open with the original's file name: the credit is stripped of
# it where it is written (the private sources file), never here, so the record has none either.
FILE_NAME = re.compile(r"\.(?:jpe?g|png)\b|File:|\(as |`", re.I)
# CC0 owes no author, so its row has none and nothing ships for it (parent's licence call,
# 2026-12-06): an author field can name the person pictured, and the record agrees with the file.
NO_AUTHOR = "cc0"

HEAD = """PORTRAIT PHOTOGRAPHS

Many portraits in this game are AI-generated pictures made with one of the photographs
credited below as the starting image. Each photograph was modified: redrawn image to image
into a new bust (also in other expressions), its background removed, cropped and resized.
The portraits made this way are licensed CC BY-SA 4.0,
https://creativecommons.org/licenses/by-sa/4.0/. No photographer or person pictured
endorses this game. Each photograph is on Wikimedia Commons; the source link after its
credit opens its page.
"""


RECORD_HEAD = """---
title: Portrait Attribution
tags:
  - data
  - licensing
---

# Portrait reference attribution (V3.7 Phase B3)

The portrait wall's likeness comes from Wikimedia Commons photographs (the author's call of
2026-09-13: names differ, images ground the likeness). The generated busts are derivatives of
the works below; this file credits them as their licences require: author (none for CC0, which
owes none), licence and the photo's Commons page by page id, in that order. It names no person a bust plays on and no file,
and the id carries no order of people: which photograph grounds which person stays in the
uncommitted photo-sources file of the portrait tools (see fictionalization.md).
tools/portrait_credits.py makes the shipped PORTRAIT_CREDITS.txt from these rows and refuses
a row without its page-id link.

"""


def licence(tag):
    """The licence's name and its link."""
    if tag == "cc0":
        return "CC0 1.0, https://creativecommons.org/publicdomain/zero/1.0/"
    if not tag.startswith("cc "):
        return "public domain"
    kind, version, *country = tag[3:].split(" ")
    path = "/".join([kind, version, *country])
    name = " ".join(["CC", kind.upper(), version, *(c.upper() for c in country)])
    return "%s, https://creativecommons.org/licenses/%s/" % (name, path)


def build(record):
    """The shipped text. A row that does not parse stops it: a photo is never left uncredited."""
    rows = {}
    # The frontmatter is not a row, whatever list style an editor rewrites its tags in.
    record = re.sub(r"\A---\r?\n.*?\r?\n---\r?\n", "", record, flags=re.S)
    for chunk in re.split(r"(?m)^- ", record)[1:]:
        # A row ends at a blank line or a heading; what follows the last row is not part of it.
        flat = " ".join(re.split(r"(?m)^(?:[ \t]*\r?$|#)", chunk)[0].split())
        m = ROW.match(flat)
        if not m:
            raise ValueError("unreadable credit row, or no Commons page-id link at its end: " + flat[:160])
        author = m["author"]
        if author and FILE_NAME.search(author):
            raise ValueError("a file name in the author of: " + flat[:160])
        if (m["licence"] == NO_AUTHOR) == bool(author):
            raise ValueError("a CC0 row names an author, or another licence has none: " + flat[:160])
        rows[int(m["page"])] = ("By %s. " % author if author else "", licence(m["licence"]), m["link"])
    return HEAD + "".join("\n%s%s. Modified. Source: %s" % rows[page] for page in sorted(rows)) + "\n"


def record_text(entries):
    """The public record, from (page id, author, licence tag) rows: what curate_references writes.
    Which person each photo grounds is not in it (docs/fictionalization.md): that stays in the
    uncommitted tools/portraits_photo_sources.json, which holds the same page id and author."""
    rows = ""
    for page, author, tag in sorted(entries):
        author = " ".join(author.split())
        if tag == NO_AUTHOR:
            author = ""  # the sources file may keep a CC0 author; the record never does
        elif not author or FILE_NAME.search(author):
            raise ValueError("photo %d: a credit that is empty or holds a file name or title: %r" % (page, author))
        if not ROW.match("%s%s. %s%d" % (author + ", " if author else "", tag, LINK_PREFIX, page)):
            raise ValueError("photo %d: a licence this tool cannot credit: %r" % (page, tag))
        rows += "- %s%s. %s%d\n" % (author + ", " if author else "", tag, LINK_PREFIX, page)
    return RECORD_HEAD + rows


def selftest():
    link = "https://commons.wikimedia.org/w/index.php?curid="
    rows = ["- Ann, cc by-sa 2.0. %s40" % link,
            "- Original: Bo",
            "derivative work: Cy, cc by 2.5 se. %s9" % link,
            "- cc0. %s100" % link,
            "- Eve, pdm-owner. %s7" % link]
    record = "\n".join(["# T", "", "Intro.", "", *rows, "", "A footnote after the last row.", "", "## A heading", ""])
    text = build(record)
    assert text.startswith(HEAD)
    # Sorted by page id.
    assert text[len(HEAD):].split("\n") == [
        "",
        "By Eve. public domain. Modified. Source: %s7" % link,
        "By Original: Bo derivative work: Cy. CC BY 2.5 SE, https://creativecommons.org/licenses/by/2.5/se/."
        " Modified. Source: %s9" % link,
        "By Ann. CC BY-SA 2.0, https://creativecommons.org/licenses/by-sa/2.0/. Modified. Source: %s40" % link,
        "CC0 1.0, https://creativecommons.org/publicdomain/zero/1.0/. Modified. Source: %s100" % link,
        ""]
    # CC0 owes no author: its row has none, and the shipped line has no "By".
    for bad in ("- Bo, all rights reserved. %s1" % link,  # an unknown licence
                "- Bo, cc0. ",  # no source link
                "- Bo, cc0. https://commons.wikimedia.org/wiki/File:Zed_Person.jpg",  # a link that spells it
                "- see Zed.png here, cc0. %s1" % link,  # a file name left in the author
                # the old row, which keyed a photo to its character: it must not pass as an author
                '- `AAA_x` (as Mo Quell): "File:A.jpg" — Bo, cc0. %s1' % link,
                "- (as Mo Quell) Bo, cc0. %s1" % link,
                "- Bo, cc0. %s1" % link,  # a CC0 row that names an author: the record names no one for CC0
                "- cc by 4.0. %s1" % link,  # a licence that asks for the author, without one
                "- Zed_Person.jpg: Dee, cc by 4.0. %s1" % link):  # a file title in front of the author
        try:
            build(bad + "\n")
        except ValueError:
            continue
        raise AssertionError("passed: " + bad)
    # record_text() is what curate_references writes: it keeps the frontmatter, sorts by page id
    # and reads back through build(), so the record and the shipped text cannot drift apart.
    assert build("---\ntags:\n- data\n---\n\n- Ann, cc by 4.0. %s5\n" % link).count("Source:") == 1
    made = record_text([(40, "Ann", "cc by-sa 2.0"), (9, "Cy", "cc by 2.5 se")])
    assert made.startswith("---\ntitle: Portrait Attribution\n")
    assert made.index("curid=9\n") < made.index("curid=40\n")
    assert build(made).count("Modified. Source:") == 2
    assert not any(s in made for s in ("(as ", "`", "File:", ".jpg"))
    # CC0 entries lose their credit in the record; a credit holding a file name is refused there.
    assert "- cc0. %s5\n" % link in record_text([(5, "Ann", "cc0")])
    for entry in ((5, "Zed_Person.jpg: Dee", "cc by 4.0"), (5, "", "cc by 4.0"), (5, "Ann", "gpl")):
        try:
            record_text([entry])
        except ValueError:
            continue
        raise AssertionError("record_text took %r" % (entry,))
    print("selftest ok")


def main():
    if sys.argv[1:] == ["--selftest"]:
        selftest()
        return 0
    if sys.argv[1:] not in (["--write"], ["--check"]):
        print(__doc__)
        return 2
    text = build(RECORD.read_text(encoding="utf-8"))
    if sys.argv[1] == "--write":
        OUT.write_text(text, encoding="utf-8", newline="\n")
        print("wrote %s, %d lines" % (OUT.name, text.count("\n")))
        return 0
    if not OUT.exists() or OUT.read_text(encoding="utf-8") != text:
        print("%s is stale: python tools/portrait_credits.py --write" % OUT.name)
        return 1
    print("portrait credits current")
    return 0


if __name__ == "__main__":
    sys.exit(main())
