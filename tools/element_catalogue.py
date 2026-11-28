"""Every UI element of a set of screenshot frames, one crop each, and what changed between two sets.

    python tools/element_catalogue.py build FRAME_DIR... --out CAT_DIR
    python tools/element_catalogue.py diff OLD_CAT NEW_CAT --out DIFF_DIR [--any-sets]
    python tools/element_catalogue.py --selftest

A frame dir holds screenshot.gd's `<frame>.png` and `<frame>.json` (tools/panel_dump.gd). Nothing is
captured here. Needs Pillow. Dev-only, never shipped.

An element is a visible node that draws something: text or a flat box that shows (panel_page.redrawn),
or pixels Godot draws itself, custom draw, shader, image, slider, rich text (panel_page.game_drawn).
A container or label that draws nothing is layout and is skipped. The crop is the node's clip rect,
not its raw rect, clamped to the window; it is cut from the frame, so it carries whatever lies under
and over the node, and `covered` says later painters outside the node's subtree hide more than a
tenth of it (pixels two of them share count once). Equal crops are one file, named by the hash of
their pixels.

`diff` compares the frames both catalogues hold, by state: the frame name without its `NN_` number,
which moves between heads. Frames of one state in a folder are told apart by their number order
(orgs, orgs#2) and named on the console. A catalogue of several sets compares set by set; two
catalogues of one set each must name the same set, unless --any-sets is passed. A node is found
again in four passes, each over what the one before left:
1. node path, with the same class, script, text and variation; a node without text whose path holds
   an auto name (@Label@51: a counter, so after an insert another node holds it) needs the same
   style too;
2. class, script, text and variation, and the style for a node without text, when exactly one node
   left on each side has them (a node that moved in the tree, or past an inserted sibling);
3. index path, with the same class, script, text and variation;
4. index path, class and script.
Siblings without text that share one look cannot be told apart: an insert among them reads as moves.
A node whose text appears or goes is not restyled by the text style keys that come or go with it.
A pixel change is not reported on a node whose descendant already changed, so a parent's own repaint
is missed when a child changed too. No channel more than one level apart is render noise, not a
change. A node that is covered and differs in pixels only is listed apart (covered-pixels): usually
what lies on it changed, the map under a sheet whose words moved.

index.html shows one tile per look in each group (variation, then class) with its images inline, so it
publishes alone; a look is the node's theme values, plus its script when it draws itself (_draw) or
has no theme values. diff.html loads
the PNGs in its own crops/. Neither loads anything from outside its folder.
"""
import argparse
import base64
import contextlib
import hashlib
import html
import io
import json
import math
import re
import shutil
import sys
import tempfile
import time
from collections import Counter, defaultdict
from pathlib import Path

from PIL import Image, ImageChops

from panel_page import COVER_LIMIT, game_drawn, overlap, redrawn

STYLE = ("color", "font_px", "weight", "width_axis", "spacing_px", "tabular", "box", "icon")
KINDS = ("added", "removed", "moved", "resized", "restyled", "retexted", "pixels", "covered-pixels")
CSS = """body{margin:16px;background:#111;color:#ddd;font:13px sans-serif}
.g{display:flex;flex-wrap:wrap;gap:8px;align-items:flex-start}
figure{margin:0;padding:4px;border:1px solid #333;min-width:220px;max-width:560px}
img{display:block;max-width:100%;max-height:320px;outline:1px solid #f0f4}
figcaption{width:0;min-width:100%;font-size:11px;color:#999;overflow-wrap:anywhere}
section{display:flex;flex-wrap:wrap;gap:8px;border-top:1px solid #333;padding:8px 0}section p{flex-basis:100%;margin:0}"""


def empty_folder(out):
    if out.exists() and any(out.iterdir()):
        sys.exit("not empty, nothing written: %s" % out)
    (out / "crops").mkdir(parents=True, exist_ok=True)


def write_page(path, title, body):
    text = '<meta charset="utf-8"><title>%s</title><style>%s</style>\n<h1>%s</h1>\n%s\n' % (title, CSS, title, "\n".join(body))
    path.write_text(text, encoding="utf-8", newline="\n")


def figure(crop, caption, title=""):
    return '<figure><img loading="lazy" src="%s" title="%s"><figcaption>%s</figcaption></figure>' % (
        crop, html.escape(title), caption)


def elements(dump, image):
    """(node, pixel box) for every node of one frame that draws something inside the window."""
    for node in dump["nodes"]:
        if node["alpha"] < 0.01 or not (redrawn(node) or game_drawn(node)):
            continue
        x, y, w, h = node["clip"]
        box = (max(0, math.floor(round(x, 2))), max(0, math.floor(round(y, 2))),
               min(image.width, math.ceil(round(x + w, 2))), min(image.height, math.ceil(round(y + h, 2))))
        if box[2] > box[0] and box[3] > box[1]:
            yield node, box


def union_area(clip, others):
    """The area of `clip` that the `others` take together; pixels two of them share count once."""
    x, y, w, h = clip
    parts = [(max(x, a), max(y, b), min(x + w, a + c), min(y + h, b + d)) for a, b, c, d in others]
    parts = [p for p in parts if p[2] > p[0] and p[3] > p[1]]
    edges = sorted({edge for p in parts for edge in (p[0], p[2])})
    total = 0
    for left, right in zip(edges, edges[1:]):  # vertical strips: in each, merge the heights
        reach = -math.inf
        for top, bottom in sorted((p[1], p[3]) for p in parts if p[0] <= left and p[2] >= right):
            total += (right - left) * max(0, bottom - max(top, reach))
            reach = max(reach, bottom)
    return total


def covered(nodes):
    """Per node, True when painters drawn later and outside its subtree hide more than COVER_LIMIT of it."""
    order = sorted(range(len(nodes)), key=lambda i: (nodes[i]["layer"], nodes[i]["z"]))
    out = [False] * len(nodes)
    for at, i in enumerate(order):
        path, clip = nodes[i]["index_path"], nodes[i]["clip"]
        later = [nodes[j]["clip"] for j in order[at + 1:]
                 if not nodes[j]["behind"] and nodes[j]["index_path"][:len(path)] != path]
        limit = COVER_LIMIT * clip[2] * clip[3]
        # The sum is the cheap upper bound: only a node it puts over the limit needs the union.
        out[i] = sum(overlap(clip, other) for other in later) > limit and union_area(clip, later) > limit
    return out


def sources_of(dirs):
    """(set, state, dump path) for every frame with a dump in the folders."""
    sets = [d.name for d in dirs]
    if len(set(sets)) != len(sets):
        sys.exit("two folders with one name (%s): build them into separate catalogues" % ", ".join(sets))
    out = []
    for folder in dirs:
        dumps = [p for p in sorted(folder.glob("*.json")) if p.with_suffix(".png").exists()]
        if not dumps:
            sys.exit("no frame with its dump in %s" % folder)
        same = defaultdict(list)  # state -> its frames, in frame number order (unpadded: 100 sorts before 99)
        for p in sorted(dumps, key=lambda p: int((re.match(r"(\d+)_", p.stem) or (0, -1))[1])):
            state = re.sub(r"^\d+_", "", p.stem)
            same[state].append(p.stem)
            out.append((folder.name, state if len(same[state]) == 1 else "%s#%d" % (state, len(same[state])), p))
        for state, stems in same.items():
            if len(stems) > 1:
                print("%s: %d frames share the state %s, told apart by their order: %s" % (
                    folder, len(stems), state, ", ".join(stems)))
        bare = sorted(p.stem for p in folder.glob("*.png")
                      if not (p.stem.startswith("sheet_") or p.stem.endswith("_bare") or p.with_suffix(".json").exists()))
        if bare:
            print("%s: %d frame%s without a dump, not in the catalogue: %s" % (
                folder, len(bare), "" if len(bare) == 1 else "s", ", ".join(bare)))
    return sets, out


def index_page(out, rows, frames):
    """One tile per look in each group, the images inline: the page is one file."""
    groups = defaultdict(lambda: defaultdict(list))
    for row in rows:
        own = row["script"] if row["custom_draw"] or not row["style"] else ""
        look = json.dumps([row["style"], own], sort_keys=True)
        groups[row["variation"], row["class"]][look].append(row)
    body = ["<p>%d frames, %d elements, %d distinct crops, %d groups, %d looks. One tile per look (the theme values "
            "of a node, or its script when it has none), most frequent first. Pixels differ with text and with what "
            "lies under a node: every crop is in crops/, listed in catalogue.json.</p>"
            % (frames, len(rows), len({row["hash"] for row in rows}), len(groups), sum(map(len, groups.values())))]
    last = None
    for variation, cls in sorted(groups, key=lambda key: (not key[0], key)):
        if variation != last:
            body.append("<h2>%s</h2>" % html.escape(variation or "(no variation)"))
            last = variation
        body.append('<h3>%s</h3><div class="g">' % html.escape(cls))
        for same in sorted(groups[variation, cls].values(), key=len, reverse=True):
            # The sample: a whole node nothing lies on, when the look has one.
            row = min(same, key=lambda r: (r["covered"], r["clipped"]))
            heights = sorted({round(r["rect"][3]) for r in same})
            states = len({(r["set"], r["state"]) for r in same})
            caption = "%s/%s%s%s<br>heights %s · in %d state%s<br>%s" % (
                html.escape(row["set"]), html.escape(row["state"]), " &times;%d" % len(same) if len(same) > 1 else "",
                " (covered)" if row["covered"] else "",
                ", ".join(map(str, heights[:12])) + (" and more" if len(heights) > 12 else ""),
                states, "" if states == 1 else "s", html.escape(row["path"]))
            data = base64.b64encode((out / row["crop"]).read_bytes()).decode("ascii")
            body.append(figure("data:image/png;base64," + data, caption, row["text"]))
        body.append("</div>")
    return body


def build(dirs, out):
    out = Path(out)
    sets, sources = sources_of([Path(d).resolve() for d in dirs])
    dumps = [json.loads(path.read_text(encoding="utf-8")) for _, _, path in sources]
    for (_, _, path), dump in zip(sources, dumps):  # every size, before anything is written
        with Image.open(path.with_suffix(".png")) as image:
            if image.size != (dump["width"], dump["height"]):
                sys.exit("%s is %dx%d, its dump says %dx%d" % (path.with_suffix(".png"), *image.size, dump["width"], dump["height"]))
    empty_folder(out)
    rows, saved = [], set()
    for (name, state, path), dump in zip(sources, dumps):
        image = Image.open(path.with_suffix(".png")).convert("RGB")
        found = list(elements(dump, image))
        for (node, box), hidden in zip(found, covered([node for node, _ in found])):
            crop = image.crop(box)
            digest = hashlib.sha1(b"%dx%d " % crop.size + crop.tobytes()).hexdigest()[:16]
            if digest not in saved:
                crop.save(out / "crops" / (digest + ".png"))
                saved.add(digest)
            rows.append({"set": name, "state": state, "frame": path.stem, "script": node["script"], "path": node["path"],
                         "index_path": node["index_path"], "class": node["class"], "variation": node["variation"],
                         "text": node["text"], "rect": node["rect"], "custom_draw": node["custom_draw"],
                         "style": {k: node[k] for k in STYLE if node.get(k) not in (None, "")},
                         "covered": hidden,
                         "clipped": crop.width < int(node["rect"][2]) or crop.height < int(node["rect"][3]), "crop": "crops/%s.png" % digest, "hash": digest})
    head = json.dumps({"sets": sets, "frames": [[name, state] for name, state, _ in sources]})
    text = '%s, "rows": [\n%s\n]}\n' % (head[:-1], ",\n".join(json.dumps(row) for row in rows))
    (out / "catalogue.json").write_text(text, encoding="utf-8", newline="\n")
    write_page(out / "index.html", "Element catalogue", index_page(out, rows, len(sources)))
    return rows


def match(old, new):
    """Pairs of (old row, new row) for one frame, then what is left on each side (see the header)."""
    def same(row):
        return row["class"], row["script"], row["text"], row["variation"]

    def look(row):
        """Same, plus the style of a node without text: nothing else tells textless siblings apart."""
        return (*same(row), "" if row["text"] else json.dumps(row["style"], sort_keys=True))

    pairs = []
    # An auto name (@ColorRect@10) is a counter: after an insert, another node holds it.
    for key, unique in ((lambda r: (r["path"], *(look(r) if "@" in r["path"] else same(r))), False),
                        (look, True),
                        (lambda r: (tuple(r["index_path"]), *same(r)), False),
                        (lambda r: (tuple(r["index_path"]), r["class"], r["script"]), False)):
        table = defaultdict(list)
        for row in old:
            table[key(row)].append(row)
        counts = Counter(key(row) for row in new)
        used, left = set(), []
        for row in new:
            k = key(row)
            hits = table.get(k)
            if not hits or unique and (len(hits) != 1 or counts[k] != 1):
                left.append(row)
                continue
            hit = hits.pop(0)
            used.add(id(hit))
            pairs.append((hit, row))
        old, new = [row for row in old if id(row) not in used], left
    return pairs, old, new


def repainted(old, new, folders):
    """False for equal pixels and for render noise: no channel more than one level apart."""
    if old["hash"] == new["hash"]:
        return False
    a, b = (Image.open(folder / row["crop"]) for folder, row in zip(folders, (old, new)))
    return a.size != b.size or max(high for _, high in ImageChops.difference(a, b).getextrema()) > 1


def style_changes(old, new):
    """The style keys that differ. A dump holds the text keys only for a node with text, so when one
    side has none, a text key missing there says nothing; a box or an icon that comes or goes does."""
    emptied = bool(old["text"]) != bool(new["text"])
    return [k for k in STYLE if old["style"].get(k) != new["style"].get(k)
            and not (emptied and k not in ("box", "icon") and not (k in old["style"] and k in new["style"]))]


def changed(old, new, folders):
    kinds = [kind for kind, part in (("moved", slice(0, 2)), ("resized", slice(2, 4)))
             if any(abs(a - b) > 0.5 for a, b in zip(old["rect"][part], new["rect"][part]))]
    if old["variation"] != new["variation"] or style_changes(old, new):
        kinds.append("restyled")
    if old["text"] != new["text"]:
        kinds.append("retexted")
    if repainted(old, new, folders):
        kinds.append("pixels")
    return kinds


def ancestors(rows):
    return {tuple(row["index_path"][:n]) for row in rows for n in range(len(row["index_path"]))}


def diff_frame(old, new, folders):
    pairs, removed, added = match(old, new)
    found = [(o, n, kinds) for o, n in pairs for kinds in [changed(o, n, folders)] if kinds]
    above_new = ancestors([n for _, n, _ in found] + added)
    above_old = ancestors([o for o, _, _ in found] + removed)
    for o, n, kinds in found:
        if "pixels" in kinds and (tuple(n["index_path"]) in above_new or tuple(o["index_path"]) in above_old):
            kinds.remove("pixels")
        elif kinds == ["pixels"] and (o["covered"] or n["covered"]):
            kinds[0] = "covered-pixels"
    return ([{"old": None, "new": n, "kinds": ["added"]} for n in added]
            + [{"old": o, "new": None, "kinds": ["removed"]} for o in removed]
            + [{"old": o, "new": n, "kinds": kinds} for o, n, kinds in found if kinds])


def what(entry):
    """The values that differ, as one line."""
    old, new = entry["old"], entry["new"]
    if not old or not new:
        return (old or new)["text"]
    pairs = [("rect", old["rect"], new["rect"]), ("variation", old["variation"], new["variation"]),
             ("text", old["text"], new["text"])]
    pairs += [(k, old["style"].get(k), new["style"].get(k)) for k in style_changes(old, new)]
    return "; ".join("%s %r → %r" % p for p in pairs if p[1] != p[2])


def diff(old, new, out, any_sets=False):
    old, new, out = Path(old), Path(new), Path(out)
    cats = [json.loads((c / "catalogue.json").read_text(encoding="utf-8")) for c in (old, new)]
    single = all(len(cat["sets"]) == 1 for cat in cats)
    if single and cats[0]["sets"] != cats[1]["sets"] and not any_sets:
        sys.exit("the catalogues hold different sets (%s and %s): the diff would report the difference between the "
                 "sets as changes; pass --any-sets to compare them anyway" % (cats[0]["sets"][0], cats[1]["sets"][0]))

    def frame_key(name, state):
        return state if single else name + "/" + state

    sides = []
    for cat in cats:
        frames = {frame_key(*f): [] for f in cat["frames"]}
        for row in cat["rows"]:
            frames[frame_key(row["set"], row["state"])].append(row)
        sides.append(frames)
    shared = sorted(set(sides[0]) & set(sides[1]))
    if not shared:
        sys.exit("the two catalogues share no frame state")
    result = {"kinds": {}, "shared": len(shared), "only_old": sorted(set(sides[0]) - set(sides[1])),
              "only_new": sorted(set(sides[1]) - set(sides[0]))}
    # One block per distinct change: a top bar's change is on every frame.
    blocks = defaultdict(list)
    for frame in shared:
        for entry in diff_frame(sides[0][frame], sides[1][frame], (old, new)):
            for kind in entry["kinds"]:
                result["kinds"].setdefault(kind, []).append(entry)
            row = entry["new"] or entry["old"]
            hashes = tuple((r or {}).get("hash") for r in (entry["old"], entry["new"]))
            blocks[(tuple(entry["kinds"]), row["script"], row["variation"], what(entry), hashes)].append((frame, entry))
    empty_folder(out)
    body = ["<p>%d shared frame states. Elements: %s.</p>" % (len(shared), ", ".join(
        "%s %d" % (kind, len(result["kinds"].get(kind, []))) for kind in KINDS))]
    for label, side in (("only_old", "old"), ("only_new", "new")):
        if result[label]:
            body.append("<p>%d frames only in %s, not compared: %s</p>" % (
                len(result[label]), side, html.escape(", ".join(result[label]))))
    for key, same in sorted(blocks.items(), key=lambda item: (KINDS.index(item[0][0][0]), -len(item[1]))):
        frame, entry = same[0]
        row = entry["new"] or entry["old"]
        body.append("<section><p><b>%s</b> · %s %s · %s%s<br>%s<br><small>%s</small></p>" % (
            ", ".join(key[0]), html.escape(row["class"]), html.escape(row["variation"]), html.escape(frame),
            " &times;%d" % len(same) if len(same) > 1 else "", html.escape(what(entry)), html.escape(row["path"])))
        for side, source in (("old", old), ("new", new)):
            if entry[side]:
                shutil.copyfile(source / entry[side]["crop"], out / entry[side]["crop"])
                body.append(figure(entry[side]["crop"], side))
        body.append("</section>")
    write_page(out / "diff.html", "Element diff", body)
    return result


def selftest():
    red, green, blue, grey = (200, 0, 0), (0, 200, 0), (0, 0, 200), (90, 90, 90)

    def node(index, cls, rect, **more):
        base = {"path": "/root/M/@%s@%s" % (cls, "-".join(map(str, index))), "index_path": index, "class": cls,
                "script": "res://src/ui/a.gd", "variation": "", "rect": rect, "clip": rect, "alpha": 1.0, "layer": 0,
                "z": 0, "text": "", "custom_draw": False, "material": False, "image": False, "icon": "",
                "behind": False, "rebuilt": cls in ("Label", "Button", "ColorRect", "PanelContainer")}
        return {**base, **more}

    def label(index, rect, text, **more):
        look = {"color": "rgba(1,2,3,1.000)", "font_px": 12.0, "weight": 400}
        return node(index, "Label", rect, **{**look, "text": text, **more})

    def box(colour):
        return {"bg": colour, "border": "", "widths": [0, 0, 0, 0]}

    def frame(folder, stem, nodes, fills=()):
        folder.mkdir(parents=True, exist_ok=True)
        image = Image.new("RGB", (100, 100), grey)
        for (x, y, w, h), colour in fills:
            image.paste(colour, (x, y, x + w, y + h))
        image.save(folder / (stem + ".png"))
        (folder / (stem + ".json")).write_text(json.dumps({"width": 100, "height": 100, "nodes": nodes}), encoding="utf-8")

    def refused(dirs, out, why):
        try:
            build(dirs, out)
        except SystemExit:
            return
        raise AssertionError(why)

    with tempfile.TemporaryDirectory() as temp:
        temp = Path(temp)
        # build: what is kept, where the crop is cut, and how the page groups it
        nodes = [
            node([0], "VBoxContainer", [0, 0, 100, 100]),
            label([0, 0], [10, 10, 30, 10], "Head <1>", variation="Title"),
            node([0, 1], "Button", [50, 10, 40, 20], clip=[50, 10, 20, 20], text="Go", variation="PRIMARY"),
            node([0, 2], "HSlider", [200, 200, 10, 10]),
            node([0, 3], "HSlider", [90, 90, 30, 30]),
            node([0, 4], "Control", [10.2, 40.2, 9.6, 9.6], custom_draw=True),
            node([0, 5], "Label", [0, 60, 10, 10]),
            node([0, 6], "ColorRect", [0, 70, 20, 20], box=box("rgba(1,1,1,1.000)")),
            node([0, 7], "ColorRect", [0, 70, 20, 20], box=box("rgba(2,2,2,0.500)")),
            node([0, 8], "HSlider", [60, 60, 10, 10], alpha=0.0),
            node([0, 9], "ColorRect", [30, 70, 20, 12], box=box("rgba(2,2,2,0.500)")),
            node([0, 10], "PanelContainer", [60, 20, 20, 20], box=box("rgba(3,3,3,1.000)")),
            label([0, 10, 0], [60, 20, 20, 10], "inside"),
            node([0, 11], "PanelContainer", [30, 85, 10, 10], box=box("rgba(3,3,3,1.000)"), custom_draw=True,
                 script="res://src/ui/drawn.gd", rebuilt=False),
        ]
        frame(temp / "t100", "03_orgs", nodes, [((50, 10, 10, 20), red), ((60, 10, 40, 20), blue)])
        rows = build([temp / "t100"], temp / "cat")
        by = {tuple(r["index_path"]): r for r in rows}
        assert sorted(by) == [(0, 0), (0, 1), (0, 3), (0, 4), (0, 6), (0, 7), (0, 9), (0, 10), (0, 10, 0), (0, 11)], "kept: %s" % sorted(by)
        assert {r["state"] for r in rows} == {"orgs"} and by[0, 0]["set"] == "t100", "the NN_ prefix is not the state"
        crop = Image.open(temp / "cat" / by[0, 1]["crop"]).convert("RGB")
        assert crop.size == (20, 20), "the clip, not the raw rect: %s" % (crop.size,)
        assert crop.getpixel((0, 0)) == red and crop.getpixel((19, 19)) == blue
        assert Image.open(temp / "cat" / by[0, 3]["crop"]).size == (10, 10), "clamped to the window"
        assert Image.open(temp / "cat" / by[0, 4]["crop"]).size == (10, 10), "floor and ceil of a fractional clip"
        assert by[0, 6]["covered"] and not by[0, 7]["covered"] and not by[0, 0]["covered"]
        assert not by[0, 10]["covered"], "its own child does not cover a panel"
        saved = json.loads((temp / "cat" / "catalogue.json").read_text(encoding="utf-8"))
        assert saved["sets"] == ["t100"] and saved["rows"] == rows
        page = (temp / "cat" / "index.html").read_text(encoding="utf-8")
        assert page.index(">PRIMARY<") < page.index(">Title<") < page.index(">(no variation)<")
        assert "<1>" not in page and "Head &lt;1&gt;" in page, "node text is escaped"
        assert "t100/orgs" in page and by[0, 1]["path"] in page and "http" not in page
        assert page.count("<img") == 9 and "&times;2" in page, "one tile per look: two ColorRects share one, a drawn panel has its own"
        assert "heights 12, 20" in page and "in 1 state<" in page, "a look's heights and states are named"
        assert page.count('src="data:image/png;base64,') == 9 and 'src="crops/' not in page, "the page needs no other file"
        refused([temp / "t100"], temp / "cat", "a folder with files in it was written over")
        frame(temp / "bad" / "t100", "00_x", [])
        Image.new("RGB", (50, 50)).save(temp / "bad" / "t100" / "00_x.png")
        refused([temp / "bad" / "t100"], temp / "badcat", "a frame whose size is not its dump's was cropped")
        frame(temp / "late" / "t100", "00_good", [])
        frame(temp / "late" / "t100", "01_bad", [])
        Image.new("RGB", (50, 50)).save(temp / "late" / "t100" / "01_bad.png")
        refused([temp / "late" / "t100"], temp / "latecat", "a later bad frame was cropped")
        assert not (temp / "latecat").exists(), "a refused build leaves nothing behind"
        for name in ("02_bare-of-dumpless.png", "00_good_bare.png", "sheet_00.png"):
            Image.new("RGB", (100, 100)).save(temp / "late" / "t100" / name)
        (temp / "late" / "t100" / "01_bad.png").unlink()
        said = io.StringIO()
        with contextlib.redirect_stdout(said):
            build([temp / "late" / "t100"], temp / "latecat")
        assert "1 frame without a dump" in said.getvalue() and "02_bare-of-dumpless" in said.getvalue(), said.getvalue()
        assert "sheet_00" not in said.getvalue() and "00_good_bare" not in said.getvalue()

        # covered: the area later painters take together, not the sum of their overlaps
        under = node([0], "ColorRect", [0.5, 0.5, 10, 10])
        sheet = node([1], "PanelContainer", [0.5, 0.5, 3, 2])
        twice = [under, sheet, label([1, 0], [0.5, 0.5, 3, 2], "on it")]
        assert covered(twice) == [False, False, False], "a panel and its own label cover the same 6 %% once: %s" % covered(twice)
        apart = [under, sheet, label([2], [5.5, 5.5, 3, 2], "elsewhere")]
        assert covered(apart)[0], "6 % and 6 % elsewhere are over the limit"

        # two frames of one state in a folder: told apart by their order, so they pair across heads
        for head, numbers in (("a", ("3", "4")), ("b", ("99", "100"))):  # unpadded: name order is not frame order
            for number, text in zip(numbers, ("first", "second")):
                frame(temp / head / "t100", number + "_orgs", [label([0], [0, 0, 5, 5], text)])
        said = io.StringIO()
        with contextlib.redirect_stdout(said):
            build([temp / "a" / "t100"], temp / "cata")
            build([temp / "b" / "t100"], temp / "catb")
        assert "99_orgs, 100_orgs" in said.getvalue() and "orgs" in said.getvalue(), said.getvalue()
        result = diff(temp / "cata", temp / "catb", temp / "twin-delta")
        assert result["shared"] == 2 and not result["kinds"], result

        # a text that empties takes its text style keys with it: retexted, not restyled
        full = {"rect": [0, 0, 5, 5], "variation": "", "text": "Go", "hash": "h",
                "style": {"color": "rgba(1,2,3,1.000)", "font_px": 12.0, "box": box("rgba(1,1,1,1.000)")}}
        empty = {**full, "text": "", "style": {"box": box("rgba(1,1,1,1.000)")}}
        assert changed(full, empty, ()) == ["retexted"], changed(full, empty, ())
        assert changed(empty, full, ()) == ["retexted"], changed(empty, full, ())
        assert "color" not in what({"old": full, "new": empty}), what({"old": full, "new": empty})
        # but a box or an icon that comes or goes is a restyle, with or without the text
        for gained in ({"box": box("rgba(2,2,2,1.000)")}, {**empty["style"], "icon": "res://a.svg"}, {}):
            other = {**empty, "style": gained}
            assert changed(full, other, ()) == ["restyled", "retexted"], gained
            assert changed(empty, other, ()) == ["restyled"], gained

        # textless siblings: an inserted one is the only change, whatever the auto names did
        def plain(path, index, colour):
            return {"class": "ColorRect", "script": "a", "text": "", "variation": "", "path": path,
                    "index_path": [index], "style": {"box": box("rgba(%d,0,0,1.000)" % colour)}}

        before = [plain("/root/M/@ColorRect@10", 0, 1), plain("/root/M/@ColorRect@11", 1, 2)]
        for first in (20, 10):  # every auto name new, then the counter handing old names to other nodes
            after = [plain("/root/M/@ColorRect@%d" % (first + i), i, colour) for i, colour in enumerate((9, 1, 2))]
            pairs, removed, added = match(before, after)
            assert added == after[:1] and not removed and all(o["style"] == n["style"] for o, n in pairs), (first, added, pairs)
        # a textless node that was restyled in place, and a hand-named one restyled and moved in the tree
        for old_row, new_row in ((before[0], plain("/root/M/@ColorRect@30", 0, 3)),
                                 (plain("/root/M/Bar", 0, 1), plain("/root/M/Bar", 4, 3))):
            assert match([old_row], [new_row])[0] == [(old_row, new_row)], new_row

        # diff: every kind once, and the ways a node is found again
        old = [
            label([0, 0], [0, 0, 5, 5], "same"),
            label([0, 1], [10, 0, 5, 5], "mover"),
            label([0, 2], [20, 0, 5, 5], "sizer"),
            label([0, 3], [30, 0, 5, 5], "variant", variation="A"),
            label([0, 4], [40, 0, 5, 5], "colour"),
            label([0, 5], [50, 0, 5, 5], "font"),
            label([0, 6], [60, 0, 5, 5], "before"),
            label([0, 7], [70, 0, 5, 5], "pixels"),
            label([0, 8], [80, 0, 5, 5], "gone"),
            label([1, 0], [0, 20, 5, 5], "first"),
            label([1, 1], [10, 20, 5, 5], "second"),
            label([2, 0], [20, 20, 5, 5], "wanderer"),
            node([3], "PanelContainer", [0, 40, 40, 40], box=box("rgba(1,1,1,1.000)")),
            label([3, 0], [5, 45, 5, 5], "child"),
            label([5, 0], [80, 20, 5, 5], "twin"),
            label([5, 1], [90, 20, 5, 5], "twin"),
            node([6], "Control", [55, 0, 10, 5], custom_draw=True, z=-1),
            label([7], [50, 50, 5, 5], "faint"),
            label([8], [70, 60, 5, 5], "oldsheet"),
        ]
        new = [dict(n) for n in old if n["text"] not in ("gone", "oldsheet")]
        new.append(label([8], [70, 60, 5, 5], "newsheet", script="res://src/ui/b.gd", path="/root/M/@Label@1001"))
        found = {n["text"] or "box": n for n in new}
        found["same"]["path"] = "/root/M/@Label@999"  # an auto name that shifted
        found["mover"]["rect"] = found["mover"]["clip"] = [10, 2, 5, 5]
        found["sizer"]["rect"] = found["sizer"]["clip"] = [20, 0, 8, 5]
        found["variant"]["variation"] = "B"
        found["colour"]["color"] = "rgba(9,9,9,1.000)"
        found["font"]["weight"] = 700
        found["before"]["text"] = "after"
        # a sibling inserted before "first": the two shift one index, their auto names with them
        found["first"].update(index_path=[1, 1], path="/root/M/@Label@1-1")
        found["second"].update(index_path=[1, 2], path="/root/M/@Label@1-2")
        found["wanderer"].update(index_path=[4, 0], path="/root/M/Elsewhere/@Label@4-0")
        for n in new:
            if n["text"] == "twin":
                n["path"] += "-shifted"
        new.append(label([1, 0], [30, 20, 5, 5], "inserted", path="/root/M/@Label@1000"))
        fills = [((0, 40, 40, 40), blue)]
        frame(temp / "old" / "t100", "03_orgs", old, fills)
        frame(temp / "old" / "t100", "04_only-old", [label([0], [0, 0, 5, 5], "x")])
        frame(temp / "new" / "t075", "00_orgs", new, fills + [((70, 0, 5, 5), red), ((5, 45, 5, 5), green),
                                                  ((60, 0, 5, 5), red), ((50, 50, 5, 5), (91, 90, 90))])
        build([temp / "old" / "t100"], temp / "cold")
        build([temp / "new" / "t075"], temp / "cnew")
        try:
            diff(temp / "cold", temp / "cnew", temp / "delta")
        except SystemExit as stop:
            assert all(word in str(stop) for word in ("t100", "t075", "--any-sets")), stop
        else:
            raise AssertionError("two catalogues of different sets were compared")
        assert not (temp / "delta").exists(), "a refused diff leaves nothing behind"
        result = diff(temp / "cold", temp / "cnew", temp / "delta", any_sets=True)
        got = {kind: sorted((e["new"] or e["old"])["text"] for e in entries) for kind, entries in result["kinds"].items()}
        want = {"added": ["inserted", "newsheet"], "removed": ["gone", "oldsheet"], "moved": ["mover"], "resized": ["sizer"],
                "restyled": ["colour", "font", "variant"], "retexted": ["after"]}
        for kind, texts in want.items():
            assert got.get(kind) == texts, "%s: %s" % (kind, got.get(kind))
        assert "child" in got["pixels"] and "pixels" in got["pixels"], got["pixels"]
        assert "" not in got["pixels"], "a parent repeats its child's pixel change"
        assert [e["new"]["index_path"] for e in result["kinds"]["covered-pixels"]] == [[6]], "a node under a change is set apart"
        assert not {"same", "first", "second", "wanderer", "twin", "faint"} & {t for texts in got.values() for t in texts}, got
        assert result["only_old"] == ["only-old"] and not result["only_new"]
        page = (temp / "delta" / "diff.html").read_text(encoding="utf-8")
        entry = result["kinds"]["pixels"][0]
        assert (temp / "delta" / entry["old"]["crop"]).exists() and (temp / "delta" / entry["new"]["crop"]).exists()
        assert "inserted" in page and "only-old" in page and "http" not in page
    print("element_catalogue selftest ok")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--selftest", action="store_true")
    commands = parser.add_subparsers(dest="command")
    one = commands.add_parser("build", help="crop every element of the frames in one or more folders")
    one.add_argument("dirs", nargs="+", type=Path)
    two = commands.add_parser("diff", help="what changed between two catalogues")
    two.add_argument("old", type=Path)
    two.add_argument("new", type=Path)
    two.add_argument("--any-sets", action="store_true", help="compare two catalogues whose one set has another name")
    for command in (one, two):
        command.add_argument("--out", required=True, type=Path, help="created; must be empty")
    args = parser.parse_args()
    started = time.time()
    if args.selftest:
        selftest()
    elif args.command == "build":
        rows = build(args.dirs, args.out)
        page = (args.out / "index.html").stat().st_size / 1e6
        if page > 16:
            print("index.html is %.1f MB, over the 16 MB a published page may be: build one folder at a time" % page)
        print("%s: %d frames with elements, %d elements, %d distinct crops, %d groups, %.0f s" % (
            args.out / "index.html", len({(r["set"], r["frame"]) for r in rows}), len(rows),
            len({r["hash"] for r in rows}), len({(r["variation"], r["class"]) for r in rows}), time.time() - started))
    elif args.command == "diff":
        result = diff(args.old, args.new, args.out, args.any_sets)
        print("%s: %d shared states (%d only old, %d only new), %s, %.0f s" % (
            args.out / "diff.html", result["shared"], len(result["only_old"]), len(result["only_new"]),
            ", ".join("%s %d" % (k, len(result["kinds"].get(k, []))) for k in KINDS), time.time() - started))
    else:
        parser.error("build, diff or --selftest")


if __name__ == "__main__":
    main()
