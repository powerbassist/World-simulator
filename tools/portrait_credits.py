"""PORTRAIT_CREDITS.txt, the photo credits the game ships, from docs/portrait-attribution.md.

Dev only, never shipped, stdlib only. CC BY and BY-SA want title, author, licence with its
link and what was changed, so the credits screen carries them and works offline. The record
also says which character each photo became; that stays out (parent's call, 2026-12-05): the
rows are sorted by photo title, so their order says nothing either.

  python tools/portrait_credits.py --write | --check | --selftest
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RECORD = ROOT / "docs" / "portrait-attribution.md"
OUT = ROOT / "PORTRAIT_CREDITS.txt"

ROW = re.compile(r'^`\w+` \(as [^)]*\): "File:(?P<title>.+?)" — (?P<author>.+?), '
                 r'(?P<licence>cc0|public domain|pdm-owner|cc by(?:-sa)? \d\.\d(?: [a-z]{2})?)\.(?: https?://\S+)?$')  # curate_references may add the source URL

HEAD = """PORTRAIT PHOTOGRAPHS

Many portraits in this game are AI-generated pictures made with one of the photographs
below as the starting image. Each photograph was modified: redrawn image to image into a
new bust (also in other expressions), its background removed, cropped and resized. The
portraits made this way are licensed CC BY-SA 4.0,
https://creativecommons.org/licenses/by-sa/4.0/. No photographer or person pictured
endorses this game. Each photograph is on Wikimedia Commons as "File:" followed by its title,
https://commons.wikimedia.org/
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
    rows = set()
    for chunk in re.split(r"(?m)^- (?=`)", record)[1:]:
        flat = " ".join(chunk.split())
        m = ROW.match(flat)
        if not m:
            raise ValueError("unreadable credit row: " + flat[:120])
        rows.add((m["title"], m["author"], licence(m["licence"])))
    return HEAD + "".join('\n"%s", by %s. %s.' % row for row in sorted(rows)) + "\n"


def selftest():
    record = ('# T\n\nIntro.\n\n'
              '- `BBB_y` (as Vex Draal): "File:Zed.jpg" — Ann, cc by-sa 2.0. \n'
              '- `AAA_x` (as Mo Quell): "File:Amber_(cropped).jpg" — Original: Bo\n'
              'derivative work: Cy, cc by 2.5 se. \n'
              '- `CCC_z` (as Ru V): "File:Mid.jpg" — Dee, cc0. \n'
              '- `DDD_w` (as Al Po): "File:Nil.jpg" — Eve, pdm-owner. https://example.org/Nil\n')
    text = build(record)
    assert text.startswith(HEAD)
    assert text[len(HEAD):] == (
        '\n"Amber_(cropped).jpg", by Original: Bo derivative work: Cy. CC BY 2.5 SE, '
        'https://creativecommons.org/licenses/by/2.5/se/.'
        '\n"Mid.jpg", by Dee. CC0 1.0, https://creativecommons.org/publicdomain/zero/1.0/.'
        '\n"Nil.jpg", by Eve. public domain.'
        '\n"Zed.jpg", by Ann. CC BY-SA 2.0, https://creativecommons.org/licenses/by-sa/2.0/.\n')
    # No character, no person id.
    assert not any(s in text for s in ("Draal", "Quell", "AAA_x", "(as "))
    try:
        build('- `AAA_x` (as Mo Quell): "File:A.jpg" — Bo, all rights reserved. \n')
    except ValueError:
        pass
    else:
        raise AssertionError("an unknown licence passed")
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
