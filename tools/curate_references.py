"""V3.7 Phase B3: the reference-photo curation workbench (the author's call of
2026-09-13: scraped photos need curation AFTER generation -- never stop a
running batch for it).

--sheet        build sources/portraits/reference_sheet.png: every reference
               photo as a labelled thumbnail in a grid, for eyeball review.
--reject pid   [repeatable] un-curate a person: the reference photo and its
               sources entry are removed, the person's five raws/masks/WebPs
               are deleted, and the attribution doc regenerates without them.
               The NEXT batch pass re-renders that person through the
               seed-locked text path (skip-existing logic picks them up).

All real names, and which photo grounds which person, stay in the uncommitted sources file
(its `pageid` and `credit` fields feed the doc); the attribution doc is the committed record of
author, licence and Commons page id per photo, with no person and no file title in it, and no
author at all for a CC0 photo (check_names exclusion documented).

A photo added by tools/fetch_photos.py (which does not record them) needs two fields by hand in
its sources entry before --reject or a regen will run: `pageid` (the Commons page id of its file
page, the number in `?curid=`) and `credit` (the author as the licence asks, the licensor's own
requested text first where Commons gives one; no file name or title; a CC0 credit is kept here
and left out of the record)."""

import json
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import portrait_credits  # noqa: E402
import portraits_generate as pg  # noqa: E402

REPO = HERE.parent
MAPPING = HERE / "portraits_counterparts.json"
SOURCES_PATH = HERE / "portraits_photo_sources.json"
REF_DIR = REPO / "sources" / "portraits" / "reference"
ATTR = REPO / "docs" / "portrait-attribution.md"

C = json.loads(MAPPING.read_text(encoding="utf-8"))
SOURCES = json.loads(SOURCES_PATH.read_text(encoding="utf-8")) if SOURCES_PATH.exists() else {}


def attribution_entries(rejected=()):
    """(page id, credit, licence) per kept photo; stops, naming the person, at one that lacks its
    page id or credit, so a reject can check before it deletes anything."""
    entries = []
    for pid in sorted(SOURCES):
        ref = REF_DIR / (pid + ".jpg")
        ref2 = REF_DIR / (pid + ".png")
        if pid in rejected or not (ref.exists() or ref2.exists()):
            continue  # rejected: the reference is gone
        s = SOURCES[pid]
        # The credit is not the artist field: a licensor may ask for its own text. No fallback.
        if "pageid" not in s or "credit" not in s:
            sys.exit("%s has no pageid or credit in %s: add the photo's Commons page id and the credit "
                     "it needs first" % (pid, SOURCES_PATH.name))
        try:
            entry = (int(s["pageid"]), s["credit"], s.get("license", "?"))
            portrait_credits.record_text([entry])  # the same checks the record gets, naming the person
        except (TypeError, ValueError) as exc:
            sys.exit("%s in %s: %s" % (pid, SOURCES_PATH.name, exc))
        entries.append(entry)
    return entries


def regen_attribution():
    """The public record: author, licence and Commons page id per photo, nothing that names the
    person or the file (docs/fictionalization.md). The id and the shipped author are the
    `pageid` and `credit` fields of this uncommitted sources file -- the mapping stays here."""
    entries = attribution_entries()
    ATTR.write_text(portrait_credits.record_text(entries), encoding="utf-8")
    print("attribution regenerated:", ATTR, "| entries:", len(entries))


def reject(pids):
    attribution_entries(rejected=pids)  # a gap in the others stops it before a file is deleted
    for pid in pids:
        for ext in (".jpg", ".jpeg", ".png"):
            ref = REF_DIR / (pid + ext)
            if ref.exists():
                ref.unlink()
        SOURCES.pop(pid, None)
        removed = 0
        for emotion in pg.EMOTIONS:
            for sub in ("raw", "mask"):
                p = REPO / "sources" / "portraits" / sub / emotion / (pid + ".png")
                if p.exists():
                    p.unlink()
                    removed += 1
            for webp in (REPO / "assets" / "portraits" / emotion).glob(pid + ".webp"):
                webp.unlink()
                removed += 1
        print("rejected %s: reference removed, %d renders cleared -> text path next pass" % (pid, removed))
    SOURCES_PATH.write_text(json.dumps(SOURCES, indent=1, ensure_ascii=False), encoding="utf-8")
    regen_attribution()


def sheet():
    from PIL import Image, ImageDraw
    refs = sorted(p for p in REF_DIR.glob("*.png")) + sorted(p for p in REF_DIR.glob("*.jpg"))
    cols, cell_w, cell_h, label_h = 8, 180, 247, 18
    rows = (len(refs) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cell_w, rows * (cell_h + label_h)), (24, 28, 40))
    draw = ImageDraw.Draw(sheet)
    for i, p in enumerate(refs):
        img = Image.open(p).convert("RGB")
        img.thumbnail((cell_w - 4, cell_h - 4))
        x = (i % cols) * cell_w
        y = (i // cols) * (cell_h + label_h)
        sheet.paste(img, (x + 2, y + 2))
        draw.text((x + 4, y + cell_h + 2), p.stem, fill=(220, 220, 200))
    out = REF_DIR.parent / "reference_sheet.png"
    sheet.save(out)
    print("reference sheet:", out, "| photos:", len(refs))


def main():
    args = sys.argv[1:]
    if "--reject" in args:
        pids = [args[i + 1] for i, a in enumerate(args) if a == "--reject" and i + 1 < len(args)]
        reject(pids)
    elif "--sheet" in args or not args:
        sheet()


if __name__ == "__main__":
    main()
