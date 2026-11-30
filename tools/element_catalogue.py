"""Every UI element of a set of screenshot frames, one crop each, and what changed between two sets.

    python tools/element_catalogue.py build FRAME_DIR... --out CAT_DIR
    python tools/element_catalogue.py diff OLD_CAT NEW_CAT --out DIFF_DIR [--any-sets]
    python tools/element_catalogue.py zones FRAME.png --out DIR
    python tools/element_catalogue.py crop FRAME.png --zone NAME|--node PATH|--rect x,y,w,h --out DIR [--pad 16]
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

`zones` and `crop` read one frame, so a judge of one item reads that item and not the screen. A zone
is a pane, sheet, tile or popover by its variation, a plain panel with a box of its own (the modals), or
a custom-drawn node of 80x32 px or more; it is
named `<script file>:<heading>` (else its node name, else its first text), `#2` for the second of a
name, in tree order. zones.txt lists them, a zone's .txt gives the rects and texts inside it, its .png
is the clip rect cut at native size; zones.json holds all of it. A zone under a dim layer (a shade
over the whole window: the modal backdrop, a see-through ColorRect that paints), or more than nine tenths under
opaque panels painted after it, is listed and not cut, and what is so hidden is not read. Every
coordinate is the whole frame's pixels: a crop's JSON gives `origin`, so a point in the crop is
origin + that point. Names come from the words shown, so they change with the text or the language.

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

from panel_page import COVER_LIMIT, STYLE, game_drawn, match, overlap, paints_box, redrawn, style_changes
from screenshot_all import SIZE_DIR

# A zone by theme variation (ui_theme.gd, control_style.gd): panes, sheets, tiles, popovers.
ZONE_VARIATION = re.compile(r"^(Pane|Plate|Tile|PopoverPanel)")
# A custom-drawn node under this (px) is read inside the zone around it: a meter or a flag is not a chart.
ZONE_MIN = (80, 32)
FULL = 0.95  # of the window: a node this large is the frame itself, or a shade over it
BURIED = 0.9  # of a node under opaque panels: nobody sees it
# What zones and crop read of every node; panel_page.predates() asks less than they do.
NEEDS = frozenset(("alpha", "behind", "class", "clip", "custom_draw", "image", "index_path", "layer", "material",
                   "name", "path", "rebuilt", "rect", "script", "text", "variation", "z"))
HEADINGS = ("Title", "Heading", "Micro", "MicroChrome", "Lead", "Masthead", "Headline")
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


def pixel_box(rect, size):
    """The whole pixels a rect [x, y, w, h] touches inside the window, as left, top, right, bottom."""
    x, y, w, h = rect
    return (max(0, math.floor(round(x, 2))), max(0, math.floor(round(y, 2))),
            min(size[0], math.ceil(round(x + w, 2))), min(size[1], math.ceil(round(y + h, 2))))


def elements(dump, image):
    """(node, pixel box) for every node of one frame that draws something inside the window."""
    for node in dump["nodes"]:
        if node["alpha"] < 0.01 or not (redrawn(node) or game_drawn(node)):
            continue
        box = pixel_box(node["clip"], image.size)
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


def repainted(old, new, folders):
    """False for equal pixels and for render noise: no channel more than one level apart."""
    if old["hash"] == new["hash"]:
        return False
    a, b = (Image.open(folder / row["crop"]) for folder, row in zip(folders, (old, new)))
    return a.size != b.size or max(high for _, high in ImageChops.difference(a, b).getextrema()) > 1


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


def drawn(node):
    """It puts pixels of its own on the frame; a blur behind a pane does not count."""
    return not node["behind"] and node["alpha"] >= 0.01 and (redrawn(node) or game_drawn(node))


def read(node):
    """It shows something a reader can judge: its words, or pixels of its own."""
    return node["alpha"] >= 0.01 and bool(node["text"] or drawn(node))


def buried(nodes):
    """Per node, True when opaque panels painted later, outside its subtree, take more than BURIED of
    it: nobody sees it. A material (the modal backdrop) is not opaque, whatever its colour says."""
    order = sorted(range(len(nodes)), key=lambda i: (nodes[i]["layer"], nodes[i]["z"]))
    over, out = [], [False] * len(nodes)  # `over`: the opaque painters later than the one at hand
    for i in reversed(order):
        node = nodes[i]
        path, (w, h) = node["index_path"], node["clip"][2:]
        later = [clip for other, clip in over if other[:len(path)] != path]
        limit = BURIED * w * h
        out[i] = sum(overlap(node["clip"], clip) for clip in later) > limit and union_area(node["clip"], later) > limit
        colour = node.get("box", {}).get("bg")
        if colour and not node["material"] and not node["behind"] and node["alpha"] * float(
                colour.rstrip(")").split(",")[-1]) >= 0.9:
            over.append((path, node["clip"]))
    return out


def dimmed(nodes, size):
    """Per node, True when a shade is painted after it: a ColorRect over the whole window that blurs
    (the modal backdrop's material) or is see-through."""
    order = sorted(range(len(nodes)), key=lambda i: (nodes[i]["layer"], nodes[i]["z"]))
    out, shaded = [False] * len(nodes), False
    for i in reversed(order):
        node = nodes[i]
        out[i] = shaded
        if node["class"] == "ColorRect" and node["clip"][2] * node["clip"][3] >= FULL * size[0] * size[1]:
            opacity = node["alpha"] * float(node["box"]["bg"].rstrip(")").split(",")[-1])
            # It must paint: a catcher at opacity 0, or a backdrop faded out, darkens nothing.
            shaded = shaded or (node["alpha"] >= 0.01 and (node["material"] or 0.01 <= opacity < 1))
    return out


def mostly_in(node, area):
    """Half of what the node shows, or more, lies in the area [x, y, w, h]."""
    return overlap(node["clip"], area) >= 0.5 * node["clip"][2] * node["clip"][3]


def find_zones(nodes, size):
    """(node index, zone record) for every zone of one frame, in tree order. A zone is a pane, a sheet,
    a tile or a popover by its theme variation, or a custom-drawn node big enough to be read alone."""
    picked = []
    for i, node in enumerate(nodes):
        w, h = node["clip"][2:]
        chart = (node["custom_draw"] and not node["material"] and w >= ZONE_MIN[0] and h >= ZONE_MIN[1]
                 and w * h < FULL * size[0] * size[1])
        # A panel with a box of its own and no variation: the modals (pause, confirm, settings).
        plain = node["class"] in ("Panel", "PanelContainer") and not node["variation"] and paints_box(node.get("box"))
        if chart or plain or ZONE_VARIATION.match(node["variation"]):
            picked.append(i)
    zoned = set(picked)
    painted = [i for i, node in enumerate(nodes) if i in zoned or drawn(node)]
    marked = dict(zip(painted, covered([nodes[i] for i in painted])))
    shaded, gone = dimmed(nodes, size), buried(nodes)
    ids = {}  # index path -> zone id
    out = []
    paths = {tuple(nodes[i]["index_path"]) for i in picked}
    for i in picked:
        node, path = nodes[i], tuple(nodes[i]["index_path"])
        inner = {p for p in paths if len(p) > len(path) and p[:len(path)] == path}
        own = [n for j, n in enumerate(nodes) if tuple(n["index_path"][:len(path)]) == path
               and read(n) and (gone[i] or not gone[j])  # words seen; a hidden zone keeps its own
               and not any(tuple(n["index_path"][:len(p)]) == p for p in inner)
               and any(c.isalnum() for c in n["text"])]  # "<" names nothing
        heading = next((n["text"] for n in own if n["variation"] in HEADINGS), "")
        name = "" if node["name"].startswith("@") or node["name"] == node["class"] else node["name"]
        said = heading or name or (own[0]["text"] if own else "") or node["variation"] or node["class"]
        file = node["script"].rsplit("/", 1)[-1]
        base = ident = "%s:%s" % (file, " ".join(said.split())[:40].rstrip())
        number = 1
        while ident in ids.values():  # "#2" for the second of a name, and past a heading that ends so
            number += 1
            ident = "%s #%d" % (base, number)
        ids[path] = ident
        left, top, right, bottom = pixel_box(node["clip"], size)
        parent = next((ids[path[:n]] for n in range(len(path) - 1, 0, -1) if path[:n] in ids), None)
        out.append((i, {"id": ident, "file": file, "path": node["path"], "variation": node["variation"],
                        "class": node["class"], "rect": [left, top, right - left, bottom - top], "parent": parent,
                        "under_dim": shaded[i], "hidden": gone[i], "covered": marked[i], "crop": None, "text": None}))
    return out


def load(frame, dump=None, scale=None):
    """A frame's picture, its nodes and what says where both came from. The dump is --dump, `<frame>.json`,
    or the `dump.json` of a panel_page.py folder."""
    frame = Path(frame).resolve()
    own = frame.with_suffix(".json")
    path = Path(dump) if dump else own if own.exists() else frame.parent / "dump.json"
    if not frame.exists() or not path.exists():
        sys.exit("no frame, or no dump beside it: %s (pass --dump)" % frame)
    data = json.loads(path.read_text(encoding="utf-8"))
    if not dump and path != own and data.get("frame") not in (None, frame.name):
        sys.exit("no dump for %s: %s is the dump of %s" % (frame.name, path, data["frame"]))
    image = Image.open(frame).convert("RGB")
    if image.size != (data["width"], data["height"]):
        sys.exit("%s is %dx%d, its dump says %dx%d" % (frame, *image.size, data["width"], data["height"]))
    lacks = sorted(set().union(*(NEEDS - node.keys() for node in data["nodes"])))
    if lacks:
        sys.exit("%s is older than the fields a zone needs (it lacks %s): shoot it again" % (path, ", ".join(lacks)))
    folder = SIZE_DIR.match(frame.parent.name)
    head = {"frame": str(frame), "frame_sha256": hashlib.sha256(frame.read_bytes()).hexdigest(),
            "frame_size": list(image.size), "commit": data.get("commit") or None,
            "interface_size": scale if scale else int(folder[1]) / 100 if folder else None}
    return image, data["nodes"], head


def at(rect):
    return "%g,%g %gx%g" % tuple(round(v, 1) for v in rect)


def node_line(node, ident):
    """One node as text: where it is, what it is, what it says."""
    parts = [at(node["rect"]), node["variation"] or node["class"]]
    if ident:
        parts.append("= zone %s" % ident)
    elif node["custom_draw"] and not node["text"]:
        parts.append(node["script"].rsplit("/", 1)[-1])
    if node["text"]:
        parts += [word for word in (("", "centre", "right", "fill")[node.get("align") or 0],
                                    ("", "middle", "bottom", "fill")[node.get("valign") or 0]) if word]
        if node.get("font_px"):
            parts.append("%gpx" % round(node["font_px"], 1))
        parts.append(json.dumps(" ".join(node["text"].split()), ensure_ascii=False))
    if any(abs(a - b) > 0.5 for a, b in zip(node["rect"], node["clip"])):
        parts.append("(shown: %s)" % at(node["clip"]))
    return " ".join(parts)


def zones(frame, out, dump=None, scale=None):
    """The zones of one frame: zones.json (the manifest), zones.txt (the index) and, for each zone no
    dim layer covers, its crop and its text-only view."""
    image, nodes, head = load(frame, dump, scale)
    out = Path(out)
    if out.exists() and any(out.iterdir()):
        sys.exit("not empty, nothing written: %s" % out)
    out.mkdir(parents=True, exist_ok=True)
    found = find_zones(nodes, image.size)
    shaded, gone = dimmed(nodes, image.size), buried(nodes)
    ids = {i: zone["id"] for i, zone in found}
    listing = ["%s %dx%d, interface size %s, commit %s. Global px: x,y wxh. Zone NN: NN.png its crop, NN.txt its text." % (
        Path(frame).name, *image.size, head["interface_size"], head["commit"])]
    depth = {None: -1}
    for number, (i, zone) in enumerate(found):
        depth[zone["id"]] = depth[zone["parent"]] + 1
        stem = "%02d" % number
        line = "%s %s%d,%d %dx%d %s%s" % (stem, "  " * depth[zone["id"]], *zone["rect"], zone["id"],
                                          " (covered)" if zone["covered"] else "")
        x, y, w, h = zone["rect"]
        why = ("no pixel of it shows" if w <= 0 or h <= 0 else "under a dim layer" if zone["under_dim"]
               else "hidden under another panel" if zone["hidden"] else "")
        if why:
            listing.append("%s | %s, not cut" % (line, why))
            continue
        zone["crop"], zone["text"] = stem + ".png", stem + ".txt"
        image.crop((x, y, x + w, y + h)).save(out / zone["crop"])
        path = nodes[i]["index_path"]
        body = ["%s  %d,%d %dx%d  %s%s" % (zone["id"], *zone["rect"], zone["variation"] or zone["class"],
                                           "  (covered)" if zone["covered"] else "")]
        body += [node_line(node, ids.get(j)) for j, node in enumerate(nodes)
                 if j != i and node["index_path"][:len(path)] == path and not gone[j] and not shaded[j]
                 and (j in ids or read(node)) and mostly_in(node, zone["rect"])]
        (out / zone["text"]).write_text("\n".join(body) + "\n", encoding="utf-8", newline="\n")
        listing.append(line)
    records = [zone for _, zone in found]
    text = '%s, "zones": [\n%s\n]}\n' % (json.dumps(head)[:-1], ",\n".join(json.dumps(zone) for zone in records))
    (out / "zones.json").write_text(text, encoding="utf-8", newline="\n")
    (out / "zones.txt").write_text("\n".join(listing) + "\n", encoding="utf-8", newline="\n")
    return records


def only(wanted, names, kind, exact, partial):
    """The one index whose name is `wanted`, or the one partial match; else the candidates, and stop."""
    hits = [i for i, name in names if exact(name)] or [i for i, name in names if partial(name)]
    if len(hits) != 1:
        shown = [name for i, name in names if not hits or i in hits][:40]
        sys.exit("%s %s like %r:\n  %s" % (len(hits) or "no", kind, wanted, "\n  ".join(shown)))
    return hits[0]


def crop(frame, out, zone=None, node=None, rect=None, pad=16, dump=None, scale=None):
    """One zone, node or rect of a frame at native size, `pad` px around it, and a JSON that places it
    in the whole frame."""
    image, nodes, head = load(frame, dump, scale)
    shaded, gone = dimmed(nodes, image.size), buried(nodes)
    if zone is not None:
        found = dict(find_zones(nodes, image.size))
        i = only(zone, [(i, z["id"]) for i, z in found.items()], "zone",
                 lambda name: name == zone, lambda name: zone.lower() in name.lower())
        zone, node, rect = found[i]["id"], nodes[i]["path"], nodes[i]["clip"]
        if shaded[i]:
            sys.exit("%s is under a dim layer: --node or --rect cuts its dimmed pixels" % zone)
        if gone[i]:
            sys.exit("%s is hidden under another panel: --node or --rect cuts the pixels at its place" % zone)
        under = False
    elif node is not None:
        i = only(node, [(i, n["path"]) for i, n in enumerate(nodes)], "node",
                 lambda path: path == node, lambda path: path.endswith(node))
        node, rect, under = nodes[i]["path"], nodes[i]["clip"], shaded[i]
    box = pixel_box(rect, image.size)
    if box[2] <= box[0] or box[3] <= box[1]:
        sys.exit("outside the window: %s" % (rect,))
    if node is None:  # a bare rect is dimmed when everything that lies wholly in it is
        within = [shaded[i] for i, n in enumerate(nodes)
                  if drawn(n) and overlap(n["clip"], [box[0], box[1], box[2] - box[0], box[3] - box[1]])
                  >= 0.99 * n["clip"][2] * n["clip"][3]]
        under = bool(within) and all(within)
    pad = max(0, pad)
    wide = (max(0, box[0] - pad), max(0, box[1] - pad), min(image.width, box[2] + pad), min(image.height, box[3] + pad))
    area = [wide[0], wide[1], wide[2] - wide[0], wide[3] - wide[1]]
    name = "%s_%d_%d_%dx%d_%s.png" % (Path(frame).stem, *area, head["frame_sha256"][:8])
    got = {**head, "crop": name, "zone": zone, "node": node,
           "rect": [box[0], box[1], box[2] - box[0], box[3] - box[1]], "origin": area[:2], "size": area[2:],
           "pad": pad, "under_dim": under,
           "nodes": [{**{k: n[k] for k in ("path", "class", "variation", "text", "rect", "clip")}, "under_dim": shaded[i]}
                     for i, n in enumerate(nodes) if read(n) and not gone[i] and mostly_in(n, area)]}
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    image.crop(wide).save(out / name)
    text = '%s, "nodes": [\n%s\n]}\n' % (json.dumps({k: v for k, v in got.items() if k != "nodes"})[:-1],
                                         ",\n".join(json.dumps(n) for n in got["nodes"]))
    (out / name).with_suffix(".json").write_text(text, encoding="utf-8", newline="\n")
    return got


def selftest_zones(temp, node, label, box):
    """zones and crop: which nodes are zones, their names, the dim layer, and crops that carry their place."""
    ui = Path(__file__).resolve().parent.parent / "src" / "ui"
    styles = (ui / "ui_theme.gd").read_text(encoding="utf-8") + (ui / "control_style.gd").read_text(encoding="utf-8")
    for const in ("PANE", "PLATE", "PLATE_FOLDED", "TILE_PANEL", "POPOVER_PANEL", "TILE_FAILS"):
        name = re.search(r'^const %s := "(\w+)"' % const, styles, re.M)
        assert name and ZONE_VARIATION.match(name[1]), "a renamed zone variation: %s" % const

    def zone(index, variation, rect, name="@PanelContainer@5", **more):
        return node(index, "PanelContainer", rect, variation=variation, name=name,
                    box=box("rgba(1,1,1,1.000)"), **more)

    def drawn(index, rect, script, name="@Control@7", **more):
        return node(index, "Control", rect, custom_draw=True, rebuilt=False, name=name,
                    script="res://src/ui/%s" % script, **more)

    def picture(folder, stem, nodes, dump_name=None, **head):
        folder.mkdir(parents=True, exist_ok=True)
        image = Image.new("RGB", (200, 160))
        image.putdata([(x, y, (x * 7 + y * 13) % 256) for y in range(160) for x in range(200)])
        image.save(folder / (stem + ".png"))
        (folder / (dump_name or stem + ".json")).write_text(
            json.dumps({"width": 200, "height": 160, "nodes": nodes, **head}), encoding="utf-8")
        return folder / (stem + ".png")

    def stops(call, *words):
        try:
            call()
        except SystemExit as stop:
            assert all(word in str(stop) for word in words), stop
        else:
            raise AssertionError("not refused: %s" % (words,))

    nodes = [
        drawn([0], [0, 0, 200, 160], "map.gd"),  # the whole window: not a zone
        zone([1], "Pane", [0, 0, 90, 150], script="res://src/ui/side.gd"),
        drawn([1, 0], [2, 2, 86, 146], "frost.gd", name="Frost", material=True, behind=True),
        zone([1, 1], "Plate", [4, 4, 80, 40], script="res://src/ui/card.gd"),
        label([1, 1, 0], [8, 8, 40, 10], "APPROVAL", variation="Heading"),
        label([1, 2], [4, 50.4, 60, 10], "DOMAINS", variation="MicroChrome"),
        zone([2], "Plate", [95.4, 0.6, 100.2, 60.2]),
        label([2, 0], [100, 5, 60, 10], "No change\n  yet.", align=2),
        node([2, 1], "ColorRect", [100, 20, 40, 4], box=box("rgba(9,9,9,1.000)")),
        node([2, 2], "VBoxContainer", [100, 30, 40, 20]),
        zone([3], "Plate", [95, 62, 100, 40]),
        label([3, 0], [100, 65, 60, 10], "No change yet."),
        drawn([4], [95, 104, 90, 40], "chart_line.gd", name="Rates"),
        drawn([5], [95, 146, 20, 10], "meter_bar.gd"),
        zone([6], "TileFails", [120, 146, 50, 30], clip=[120, 146, 50, 10]),
        zone([7], "Chip", [175, 146, 20, 10]),
        zone([8], "", [150, 104, 40, 30], script="res://src/ui/pause.gd"),  # a modal's plain boxed panel
        label([8, 0], [152, 106, 8, 8], "<"),
        node([9], "PanelContainer", [150, 136, 20, 8], rebuilt=True, box=box("rgba(1,1,1,0.000)")),  # layout only
        node([10], "PanelContainer", [172, 136, 20, 8], box={"bg": "", "border": "", "widths": [0, 0, 0, 0]}),
        label([2, 3], [100, 40, 20, 5], "ghost", alpha=0.0),  # drawn by nobody
    ]
    frame = picture(temp / "t075", "03_books", nodes)
    out = temp / "zones"
    found = zones(frame, out)
    assert [z["id"] for z in found] == [
        "side.gd:DOMAINS", "card.gd:APPROVAL", "a.gd:No change yet.", "a.gd:No change yet. #2", "chart_line.gd:Rates",
        "a.gd:TileFails", "pause.gd:PanelContainer"], [z["id"] for z in found]
    assert [z["parent"] for z in found] == [None, "side.gd:DOMAINS", None, None, None, None, None]
    assert found[2]["rect"] == [95, 0, 101, 61], "floor and ceil of the clip: %s" % found[2]["rect"]
    assert found[5]["rect"] == [120, 146, 50, 10], "the clip, not the rect"
    saved = json.loads((out / "zones.json").read_text(encoding="utf-8"))
    assert saved["zones"] == found and saved["interface_size"] == 0.75 and saved["commit"] is None
    assert saved["frame_sha256"] == hashlib.sha256(frame.read_bytes()).hexdigest() and saved["frame_size"] == [200, 160]
    # reassembly from the written files: each crop pasted at its manifest origin equals the frame there
    whole, canvas, mask = Image.open(frame).convert("RGB"), Image.new("RGB", (200, 160)), Image.new("L", (200, 160))
    for z in saved["zones"]:
        piece = Image.open(out / z["crop"]).convert("RGB")
        assert piece.size == tuple(z["rect"][2:]), z
        canvas.paste(piece, tuple(z["rect"][:2]))
        mask.paste(255, (z["rect"][0], z["rect"][1], z["rect"][0] + piece.width, z["rect"][1] + piece.height))
    off = ImageChops.difference(whole, canvas)
    off.paste((0, 0, 0), mask=ImageChops.invert(mask))
    assert mask.getbbox() and off.getbbox() is None, "a crop is off its place: %s" % (off.getbbox(),)
    text = (out / found[2]["text"]).read_text(encoding="utf-8")
    assert "a.gd:No change yet." in text and "95,0 101x61" in text, text
    assert '100,5 60x10 Label right 12px "No change yet."' in text, text
    assert "100,20 40x4 ColorRect" in text and "VBoxContainer" not in text, "textless drawn nodes, not layout: %s" % text
    assert "ghost" not in text, "an invisible node is not read: %s" % text
    twins = [zone([i], "Plate", [4, 4 + 40 * i, 80, 30]) for i in range(3)]
    twins += [label([i, 0], [8, 8 + 40 * i, 40, 10], said) for i, said in enumerate(("Seat #2", "Seat", "Seat"))]
    names = [z["id"] for _, z in find_zones(twins, (200, 160))]
    assert len(set(names)) == 3, names
    side = (out / found[0]["text"]).read_text(encoding="utf-8")
    assert "frost.gd" not in side and "card.gd:APPROVAL" in side and '"APPROVAL"' in side, side
    listing = (out / "zones.txt").read_text(encoding="utf-8")
    assert [(z["crop"], z["text"]) for z in found[:2]] == [("00.png", "00.txt"), ("01.png", "01.txt")], found
    rows = listing.splitlines()[1:]
    assert [row.split()[0] for row in rows] == ["00", "01", "02", "03", "04", "05", "06"], "a row starts with its files' number"
    assert rows[0] == "00 0,0 90x150 side.gd:DOMAINS" and rows[1] == "01   4,4 80x40 card.gd:APPROVAL", rows
    stops(lambda: zones(frame, out), "not empty")

    # a dim layer: a later full-window shade (a material, or a see-through colour) puts what lies under it out
    sheet = zone([1], "Plate", [4, 4, 80, 40])
    modal = zone([3], "Plate", [50, 50, 90, 60], script="res://src/ui/modal.gd")
    shades = (([0, 0, 200, 160], True, "rgba(255,255,255,1.000)", True),
              ([0, 0, 200, 160], False, "rgba(18,20,23,0.450)", True),
              ([0, 0, 200, 160], False, "rgba(18,20,23,1.000)", False),
              ([0, 0, 100, 60], True, "rgba(1,1,1,1.000)", False),
              ([0, 0, 200, 160], False, "rgba(0,0,0,0.000)", False),  # an input catcher: it paints nothing
              ([0, 0, 200, 160], False, "rgba(0,0,0,0.005)", False))
    for number, (rect, material, colour, dim) in enumerate(shades):
        shade = node([2], "ColorRect", rect, material=material, box=box(colour))
        shaded = picture(temp / ("dim%d" % number), "00_modal", [sheet, shade, modal])
        got = zones(shaded, shaded.parent / "z")
        assert [z["under_dim"] for z in got] == [dim, False], (shade, got)
        gone = number == 2  # the opaque one is no shade: it hides what it lies on
        assert [z["hidden"] for z in got] == [gone, False], (shade, got)
        assert [bool(z["crop"] and z["text"]) for z in got] == [not (dim or gone), True], "not cut: %s" % got
        if dim:
            assert "under a dim layer" in (shaded.parent / "z" / "zones.txt").read_text(encoding="utf-8")
            stops(lambda: crop(shaded, shaded.parent / "c", zone=got[0]["id"]), "under a dim layer")
            assert crop(shaded, shaded.parent / "c", rect=[4, 4, 80, 40])["under_dim"]
            assert not crop(shaded, shaded.parent / "c", zone="modal")["under_dim"]

    # hidden: what an opaque panel painted later lies over (more than nine tenths) is seen by nobody
    for number, (over, colour, gone) in enumerate((([0, 0, 100, 60], "rgba(1,1,1,1.000)", True),
                                                   ([0, 0, 100, 60], "rgba(1,1,1,0.500)", False),
                                                   ([0, 0, 100, 24], "rgba(1,1,1,1.000)", False),
                                                   ([0, 0, 100, 34], "rgba(1,1,1,1.000)", False))):  # three quarters
        stack = [zone([1], "Plate", [4, 4, 80, 40], script="res://src/ui/under.gd"),
                 label([1, 0], [8, 8, 40, 10], "beneath"),
                 label([1, 1], [8, 30, 40, 10], "lower"),
                 zone([2], "PopoverPanel", over, rebuilt=True)]
        stack[-1]["box"] = box(colour)
        stacked = picture(temp / ("hid%d" % number), "00_card", stack)
        got = zones(stacked, stacked.parent / "z")
        assert [z["hidden"] for z in got] == [gone, False], (over, colour, got)
        assert bool(got[0]["crop"]) != gone, got
        assert [z["covered"] for z in got] == [True, False], got
        assert "(covered)" in (stacked.parent / "z" / "zones.txt").read_text(encoding="utf-8")
        said = [n["text"] for n in crop(stacked, stacked.parent / "c", rect=[0, 0, 100, 60])["nodes"] if n["text"]]
        assert ("beneath" in said) == (colour != "rgba(1,1,1,1.000)"), (over, colour, said)
        assert ("lower" in said) == (not gone), "only what lies under the panel goes: %s" % said
        if gone:
            assert "hidden under another panel" in (stacked.parent / "z" / "zones.txt").read_text(encoding="utf-8")
            stops(lambda: crop(stacked, stacked.parent / "c", zone="under"), "hidden under")
            assert crop(stacked, stacked.parent / "c", node=stack[0]["path"])["size"]
        elif colour == "rgba(1,1,1,1.000)":
            text = (stacked.parent / "z" / got[0]["text"]).read_text(encoding="utf-8")
            assert '"lower"' in text and '"beneath"' not in text, text

    unseen = node([2], "ColorRect", [0, 0, 200, 160], material=True, alpha=0.0, box=box("rgba(255,255,255,1.000)"))
    assert dimmed([sheet, unseen, modal], (200, 160)) == [False, False, False], "a backdrop faded out dims nothing"

    # a zone is named by words seen on it: not an invisible label's, not what an opaque tile lies over
    tile = zone([1, 2], "TilePanel", [8, 8, 60, 12])
    named = [zone([1], "Plate", [4, 4, 80, 60]),
             label([1, 0], [8, 30, 40, 5], "Ghost", variation="Heading", alpha=0.0),
             label([1, 1], [10, 10, 40, 5], "Buried", variation="Heading"),
             tile,
             label([1, 3], [8, 40, 40, 5], "Seen", variation="Heading")]
    assert find_zones(named, (200, 160))[0][1]["id"] == "a.gd:Seen", find_zones(named, (200, 160))
    # a hidden zone keeps its words for a name: it is listed, never cut
    under = [zone([1], "Plate", [4, 4, 80, 40]), label([1, 0], [8, 8, 40, 5], "Kept", variation="Heading"),
             zone([2], "PopoverPanel", [0, 0, 100, 60])]
    assert find_zones(under, (200, 160))[0][1]["id"] == "a.gd:Kept", find_zones(under, (200, 160))

    # a zone that shows no whole pixel is listed, and the rest of the frame is still written
    flat = picture(temp / "flat", "00_scroll", [zone([1], "TilePanel", [120, 150, 50, 20], clip=[120, 150, 50, 0.001]),
                                                sheet | {"index_path": [2]}])
    got = zones(flat, flat.parent / "z")
    assert [bool(z["crop"]) for z in got] == [False, True] and got[0]["rect"][3] == 0, got
    assert "no pixel of it shows" in (flat.parent / "z" / "zones.txt").read_text(encoding="utf-8")
    stops(lambda: crop(flat, flat.parent / "c", zone=got[0]["id"]), "outside")

    # a zone's text holds the words its crop shows, not what a sheet that does not clip lets run past it
    spill = picture(temp / "spill", "00_spill", [zone([1], "Plate", [4, 4, 80, 40]),
                                                 label([1, 0], [8, 8, 40, 10], "within"),
                                                 label([1, 1], [8, 100, 40, 10], "overflow"),
                                                 label([1, 2], [70, 30, 40, 10], "half out")])
    got = zones(spill, spill.parent / "z")
    text = (spill.parent / "z" / got[0]["text"]).read_text(encoding="utf-8")
    assert '"within"' in text and "overflow" not in text and "half out" not in text, text

    # crop: by zone, node or rect; padded, clamped to the window, with its place and what lies inside
    got = crop(frame, temp / "crops", zone="a.gd:No change yet.", pad=16)
    assert got["rect"] == [95, 0, 101, 61] and got["origin"] == [79, 0] and got["size"] == [121, 77], got
    assert got["interface_size"] == 0.75 and got["pad"] == 16 and got["zone"] == "a.gd:No change yet."
    file = temp / "crops" / got["crop"]
    assert json.loads(file.with_suffix(".json").read_text(encoding="utf-8")) == got
    assert ImageChops.difference(Image.open(file).convert("RGB"), whole.crop((79, 0, 200, 77))).getbbox() is None
    inside = {n["path"]: n for n in got["nodes"]}
    assert nodes[7]["path"] in inside and nodes[11]["path"] in inside and nodes[10]["path"] not in inside, sorted(inside)
    assert inside[nodes[7]["path"]]["rect"] == [100, 5, 60, 10] and nodes[2]["path"] not in inside
    assert nodes[0]["path"] not in inside, "what only passes under the crop is not inside it"
    assert crop(frame, temp / "crops", zone="approval")["zone"] == "card.gd:APPROVAL", "a unique part of a name"
    assert crop(frame, temp / "crops", zone="approval", scale=1.0)["interface_size"] == 1.0
    by_node = crop(frame, temp / "crops", node=nodes[8]["path"][-8:], pad=0)
    assert by_node["origin"] == [100, 20] and by_node["size"] == [40, 4] and by_node["node"] == nodes[8]["path"], by_node
    by_rect = crop(frame, temp / "crops", rect=[190, 150, 40, 40], pad=0)
    assert by_rect["origin"] == [190, 150] and by_rect["size"] == [10, 10], by_rect
    assert "ghost" not in [n["text"] for n in crop(frame, temp / "crops", zone="a.gd:No change yet.")["nodes"]]
    assert crop(frame, temp / "crops", rect=[10, 10, 5, 5], pad=-20)["size"] == [5, 5], "no negative pad"
    for number, lacks in enumerate((("index_path",), ("behind",), ("rebuilt",), ("behind", "rebuilt"))):
        old = picture(temp / ("ancient%d" % number), "00_z", [{k: v for k, v in n.items() if k not in lacks} for n in nodes])
        stops(lambda: crop(old, temp / "crops", zone="approval"), "older", *lacks)
        stops(lambda: crop(old, temp / "crops", rect=[0, 0, 10, 10]), "older")
        stops(lambda: zones(old, old.parent / "z"), "older")
        assert not (old.parent / "z").exists(), "a refused dump leaves nothing behind"
    stops(lambda: crop(frame, temp / "crops", zone="No change"), "a.gd:No change yet.", "a.gd:No change yet. #2")
    stops(lambda: crop(frame, temp / "crops", zone="nowhere"), "side.gd:DOMAINS")
    stops(lambda: crop(frame, temp / "crops", node="@nowhere"), "no node")
    stops(lambda: crop(frame, temp / "crops", rect=[300, 300, 5, 5]), "outside")
    # the dump: --dump, the frame's own, or a page folder's dump.json; its commit goes along
    page = picture(temp / "page", "00_x", nodes, dump_name="dump.json", commit="2e172274", frame="00_x.png")
    assert crop(page, temp / "crops", zone="approval")["commit"] == "2e172274"
    assert crop(page, temp / "crops", zone="approval")["interface_size"] is None, "the folder names no size"
    shutil.copyfile(page, page.with_name("00_x_bare.png"))  # a page folder's text-stripped frame
    stops(lambda: crop(page.with_name("00_x_bare.png"), temp / "crops", zone="approval"), "is the dump of 00_x.png")
    moved = picture(temp / "elsewhere", "00_y", nodes, dump_name="other.json")
    stops(lambda: crop(moved, temp / "crops", zone="approval"), "no dump")
    assert crop(moved, temp / "crops", zone="approval", dump=moved.parent / "other.json")["zone"]
    Image.new("RGB", (50, 50)).save(moved)
    stops(lambda: crop(moved, temp / "crops", zone="approval", dump=moved.parent / "other.json"), "50x50")


def selftest():
    red, green, blue, grey = (200, 0, 0), (0, 200, 0), (0, 0, 200), (90, 90, 90)

    def node(index, cls, rect, **more):
        base = {"path": "/root/M/@%s@%s" % (cls, "-".join(map(str, index))), "index_path": index, "class": cls, "name": "",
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
        selftest_zones(temp / "zoned", node, label, box)
    print("element_catalogue selftest ok")


def rect_of(text):
    parts = [float(v) for v in text.split(",")]
    if len(parts) != 4:
        raise argparse.ArgumentTypeError("x,y,w,h")
    return parts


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
    three = commands.add_parser("zones", help="one frame's zones: manifest, a text view and a crop of each")
    three.add_argument("--out", required=True, type=Path, help="created; must be empty")
    four = commands.add_parser("crop", help="one zone, node or rect of a frame, with its place in the frame")
    four.add_argument("--out", required=True, type=Path, help="created if missing; names carry the rect and the frame")
    target = four.add_mutually_exclusive_group(required=True)
    target.add_argument("--zone", help="a zone's name from zones.txt, or a part of it that only one has")
    target.add_argument("--node", help="a node path, or an ending only one node has")
    target.add_argument("--rect", type=rect_of, help="x,y,w,h in the frame's pixels")
    four.add_argument("--pad", type=int, default=16, help="px kept around the target (default 16)")
    for command in (three, four):
        command.add_argument("frame", type=Path, help="the frame's PNG")
        command.add_argument("--dump", type=Path, help="its dump, when not <frame>.json or a page folder's dump.json")
        command.add_argument("--scale", type=float, help="the interface size, when the folder (t100, t075) does not say")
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
    elif args.command == "zones":
        found = zones(args.frame, args.out, args.dump, args.scale)
        print("%s: %d zones, %d under a dim layer, %.0f s" % (
            args.out / "zones.txt", len(found), sum(z["under_dim"] for z in found), time.time() - started))
    elif args.command == "crop":
        got = crop(args.frame, args.out, args.zone, args.node, args.rect, args.pad, args.dump, args.scale)
        print("%s: %dx%d at %d,%d%s" % (args.out / got["crop"], *got["size"], *got["origin"],
                                        ", under a dim layer" if got["under_dim"] else ""))
    elif args.command == "diff":
        result = diff(args.old, args.new, args.out, args.any_sets)
        print("%s: %d shared states (%d only old, %d only new), %s, %.0f s" % (
            args.out / "diff.html", result["shared"], len(result["only_old"]), len(result["only_new"]),
            ", ".join("%s %d" % (k, len(result["kinds"].get(k, []))) for k in KINDS), time.time() - started))
    else:
        parser.error("build, diff, zones, crop or --selftest")


if __name__ == "__main__":
    main()
