"""A screenshot.gd frame and its tree dump as a static HTML page where a comment leads to the code.

    python tools/panel_page.py DIR/books.json --out PAGE_DIR --state "Books, France, January" --commit <sha>
    python tools/panel_page.py DIR/books.json --out PAGE_DIR2 --base PAGE_DIR --commit <sha2>
    python tools/panel_page.py --selftest

Every Control is one absolutely positioned element, in draw order, whose opening tag carries
`id`, `data-comment-target`, `data-script` and `data-node`: a comment on a published copy
quotes that tag, read from the page SOURCE, so nothing here is built by a script.

Text and flat boxes are redrawn from the dump's theme values over the bare frame (the capture
without them). What Godot draws itself (custom draw, shader, image, slider, rich text) is game
pixels: a window cut out of the full frame where nothing redrawn lies on top of it, and the
bare frame underneath otherwise. The "Game frame" box swaps the rebuild for the real capture.
The "What changed" box, on by default, outlines in dashed amber what differs from `--base` (an
earlier run's PAGE_DIR, whose dump.json this tool writes, or a dump .json). A named path pairs on
path, class and script; the rest, since an auto name is a counter that drifts, by match(). A node
changed when it is new, its text, theme variation or own style differs, or it moved or resized by
more than MOVE_PX; a node the game draws itself (a chart, a slider) changed when the two frames'
pixels differ where nothing drawn later lies over it (Pillow; without it, or without the base's
frame, the header says drawn content was not compared). The header lists them, removed nodes
included, and asks when the base looks like another screen.
Without a `_bare.png` (a capture taken without --bare) nothing is redrawn: the page is the game
frame with the same commentable elements over it.

Dev-only, never shipped. Publish PAGE_DIR/index.html as a private artifact, the PNGs beside it
as its files. It has no doctype: the artifact host wraps a page in its own.
"""
import argparse
import base64
import html
import json
import shutil
import sys
import tempfile
from collections import Counter, defaultdict
from pathlib import Path

FONT = Path(__file__).resolve().parent.parent / "assets" / "fonts" / "Archivo-Variable.ttf"
ALIGN = ["left", "center", "right", "justify"]
VALIGN = ["flex-start", "center", "flex-end", "flex-start"]
# The share of a game-drawn node that redrawn nodes may cover and it still be cut from the frame:
# a sidebar row's badge is 8 %, the top strip's figures about 30 %.
COVER_LIMIT = 0.1
# The theme values that tell textless siblings apart in match() (element_catalogue.py reads them too).
STYLE = ("color", "font_px", "weight", "width_axis", "spacing_px", "tabular", "box", "icon")
# Rect drift, in window px, under which a node did not move: layout rounding shifts a pixel or two.
MOVE_PX = 2
# Changed (and removed) nodes the header names before it only counts the rest.
LISTED = 20
# Under this share of nodes paired, the base is probably another screen (a rework of one panel
# keeps the shell's few hundred nodes, so it stays well above).
SAME_SCREEN = 0.5
# Px a node drawn later covers beyond its rect when the pixels under it are compared: its
# antialiased edge and a sheet's contact shadow spill a few px out.
COVER_GROW = 4
# The page's own words are French (the author reads them, 2026-12-12), with U+00A0 before : ? % and
# inside guillemets. A change kind stays an English key in marks; this is how the page says it.
NB = "\u00a0"
KINDS = {"text": "texte", "restyled": "restylé", "moved": "déplacé", "resized": "redimensionné",
         "new": "nouveau", "drawn": "redessiné"}

CSS = """@font-face{font-family:Archivo;src:url(data:font/ttf;base64,%(font)s);font-weight:100 900;font-stretch:62%% 125%%}
:root{color-scheme:dark}body{margin:0;background:#111;color:#ddd;font:14px Archivo,sans-serif}
header,table{margin:8px 16px}#game{margin-left:16px}label{margin-right:12px}.scroll{overflow-x:auto}
#stage{position:relative;overflow:hidden;width:%(w)dpx;height:%(h)dpx;background:url(%(bare)s) no-repeat;text-align:left}
.n{position:absolute;box-sizing:border-box;margin:0;border:0 solid transparent;font-kerning:normal}
.n:hover{outline:2px solid #f0f;outline-offset:-1px}.pass{pointer-events:none}
#what:checked~.scroll .chg::after{content:"";position:absolute;inset:0;border:2px dashed #f5a623;pointer-events:none}
#what:not(:checked)~.changes{display:none}
.t{position:absolute;display:flex;flex-direction:column}
#z50:checked~.scroll #stage{zoom:.5}#z75:checked~.scroll #stage{zoom:.75}
#game:checked~.scroll #stage{background-image:url(%(frame)s)}
#game:checked~.scroll .n,#game:checked~.scroll .n *{background:none!important;border-color:transparent!important;
box-shadow:none!important;color:transparent!important}
table{border-collapse:collapse;font-size:12px}td{border-top:1px solid #333;padding:2px 8px;vertical-align:top}
th{padding:2px 8px;text-align:left;color:#999;font-weight:normal}"""


def px(value):
    return "%gpx" % round(value, 2)


def sides(values):
    return " ".join(px(v) for v in values)


def visible(colour):
    return bool(colour) and not colour.endswith(",0.000)")


def paints_box(box):
    return bool(box) and (visible(box["bg"]) or (any(box["widths"]) and visible(box["border"]))
                          or (box.get("shadow", {}).get("size", 0) > 0 and visible(box["shadow"]["color"])))


def redrawn(node):
    """True when the page itself puts pixels on the stage for this node, as text or a box."""
    return node["rebuilt"] and (bool(node["text"]) or paints_box(node.get("box")))


def game_drawn(node):
    """True when Godot draws something here that the page does not redraw."""
    plain = node["class"] == "Control" or node["class"].endswith("Container")
    return not node["rebuilt"] and (node["custom_draw"] or node["material"] or node["image"] or not plain)


def overlap(a, b):
    return (max(0, min(a[0] + a[2], b[0] + b[2]) - max(a[0], b[0]))
            * max(0, min(a[1] + a[3], b[1] + b[3]) - max(a[1], b[1])))


def crops(ordered):
    """Indices (in draw order) that can be cut out of the full frame: a game-drawn node that
    redrawn nodes painted later barely cover, since the cut carries their pixels too and they
    land a second time. A badge on a sidebar row is fine; a panel of text over the map is not,
    so that node stays in the bare frame, under whatever the page redraws above it."""
    return {i for i, node in enumerate(ordered)
            if game_drawn(node) and not node["behind"]
            and sum(overlap(node["clip"], later["clip"]) for later in ordered[i + 1:] if redrawn(later))
            <= COVER_LIMIT * node["clip"][2] * node["clip"][3]}


def match(old, new):
    """Pairs of (old row, new row) for one frame, then what is left on each side. The four passes
    are listed in element_catalogue.py's header; siblings without text that share one look cannot
    be told apart, so an insert among them reads as moves."""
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


def style_changes(old, new):
    """The style keys that differ. A dump holds the text keys only for a node with text, so when one
    side has none, a text key missing there says nothing; a box or an icon that comes or goes does."""
    emptied = bool(old["text"]) != bool(new["text"])
    return [k for k in STYLE if old["style"].get(k) != new["style"].get(k)
            and not (emptied and k not in ("box", "icon") and not (k in old["style"] and k in new["style"]))]


def predates(nodes):
    """True for a dump taken before the dumps carried what match() pairs on."""
    return any("variation" not in n or "index_path" not in n for n in nodes)


def changes(old_nodes, nodes):
    """{(path, script): [kinds]} for the new dump's changed nodes, the old nodes that went, and how
    many pairs were found. A named path (no '@') is a stable identity, so it pairs on path, class and
    script first, whatever its text; the rest go to match(), not to path alone: an auto name
    (@Label@932) is a counter, and one node created earlier renames every later one (measured on two
    Books dumps: 233 new, 233 removed)."""
    def rows(dump_nodes):
        return [dict(n, style={k: n[k] for k in STYLE if n.get(k) not in (None, "")}) for n in dump_nodes]

    def named(row):
        return (row["path"], row["class"], row["script"]) if "@" not in row["path"] else None

    old, new = rows(old_nodes), rows(nodes)
    by_name = {named(r): r for r in old if named(r)}
    pairs = [(by_name.pop(named(r)), r) for r in new if named(r) in by_name]
    taken = {id(r) for pair in pairs for r in pair}
    more, removed, added = match([r for r in old if id(r) not in taken], [r for r in new if id(r) not in taken])
    marks = {(n["path"], n["script"]): ["new"] for n in added}
    for was, node in pairs + more:
        kinds = [kind for kind, differs in (
            ("text", was["text"] != node["text"]),
            ("restyled", was["variation"] != node["variation"] or bool(style_changes(was, node))),
            ("moved", any(abs(a - b) > MOVE_PX for a, b in zip(was["rect"][:2], node["rect"][:2]))),
            ("resized", any(abs(a - b) > MOVE_PX for a, b in zip(was["rect"][2:], node["rect"][2:])))) if differs]
        if kinds:
            marks[node["path"], node["script"]] = kinds
    return marks, removed, pairs + more


def frame_compare(old_png, new_png):
    """pixels(clip, covers): whether the two captures differ inside clip outside the covers, or, when
    they cannot be compared, the reason as a string. Pillow is imported here so the page builds without it."""
    try:
        from PIL import Image, ImageChops, ImageDraw
    except ImportError:
        return "Pillow n'est pas installé"
    if not old_png or not Path(old_png).exists():
        return "pas d'image à côté de la base"
    a, b = (Image.open(p).convert("RGB") for p in (old_png, new_png))
    if a.size != b.size:
        return "les deux images n'ont pas la même taille"

    def pixels(clip, covers):
        x, y, w, h = clip
        box = (max(0, int(x)), max(0, int(y)), min(a.width, int(x + w + 0.999)), min(a.height, int(y + h + 0.999)))
        if box[2] <= box[0] or box[3] <= box[1]:
            return False
        red, green, blue = ImageChops.difference(a.crop(box), b.crop(box)).split()
        level = ImageChops.lighter(ImageChops.lighter(red, green), blue)
        # One level per channel is render noise, as in element_catalogue.repainted().
        changed = level.point(lambda v: 255 if v > 1 else 0)
        mask = Image.new("L", changed.size, 255)
        draw = ImageDraw.Draw(mask)
        for cx, cy, cw, ch in covers:
            g = COVER_GROW
            draw.rectangle((cx - g - box[0], cy - g - box[1], cx + cw + g - box[0], cy + ch + g - box[1]), fill=0)
        return ImageChops.multiply(changed, mask).getbbox() is not None
    return pixels


def drawn_changes(numbered, marks, removed, pairs, pixels):
    """Marks 'drawn' on a paired node the game draws itself (a chart, a slider, an image, or any node
    on a page without a bare frame) whose pixels changed where nothing drawn later lies over it:
    its text, style and rect can all stay while its picture moves. numbered is in draw order.
    Returns the keys of the nodes compared by picture."""
    key = (lambda n: (n["path"], n["script"]))
    paired = {key(node) for _, node in pairs}
    # What the other marks already explain: a removed or new node, or a moved one's old place.
    explained = [n["clip"] for n in removed] + [was["clip"] for was, node in pairs if key(node) in marks]
    explained += [node["clip"] for _, node in numbered if marks.get(key(node)) == ["new"]]
    painters = [redrawn(n) or game_drawn(n) or n["custom_draw"] for _, n in numbered]
    compared = set()
    for i, (_, node) in enumerate(numbered):
        if key(node) in marks or key(node) not in paired or node["behind"] or not (game_drawn(node) or node["custom_draw"]):
            continue
        compared.add(key(node))
        covers = [n["clip"] for j, (_, n) in enumerate(numbered) if j > i and painters[j]] + explained
        if pixels(node["clip"], covers):
            marks[key(node)] = ["drawn"]
    return compared


def element(ident, node, crop, frame, changed=False):
    x, y, w, h = node["rect"]
    style = ["left:" + px(x), "top:" + px(y), "width:" + px(w), "height:" + px(h)]
    cx, cy, cw, ch = node["clip"]
    cut = [cy - y, x + w - cx - cw, y + h - cy - ch, cx - x]
    if any(v > 0.5 for v in cut):
        style.append("clip-path:inset(%s)" % sides(max(v, 0) for v in cut))
    box = node.get("box") if node["rebuilt"] else None
    widths = box["widths"] if box else [0, 0, 0, 0]
    inner = ""
    if crop:
        style.append("background:url(%s) %s %s no-repeat" % (frame, px(-x), px(-y)))
    else:
        if node["alpha"] < 0.999:
            style.append("opacity:%g" % round(node["alpha"], 3))
        if box:
            if visible(box["bg"]):
                style.append("background:" + box["bg"])
            if any(widths):
                style += ["border-width:" + sides(widths), "border-color:" + box["border"]]
            if any(box["radii"]):
                style.append("border-radius:" + sides(box["radii"]))
            shadow = box.get("shadow", {})
            if shadow.get("size", 0) > 0 and visible(shadow["color"]):
                style.append("box-shadow:%s %s %s %s" % (px(shadow["x"]), px(shadow["y"]), px(shadow["size"]), shadow["color"]))
        if node["rebuilt"] and node["text"]:
            inner = text_span(node, box["pad"] if box else [0, 0, 0, 0], widths)
    # A container whose look is a stylebox (a sheet, a pane, a tile) is a target too, page without a
    # bare frame included: else a click on a tile goes through to the map and the comment anchors on
    # #stage. Its children come later in the DOM, so their text and drawn leaves still win.
    hit = crop or redrawn(node) or (game_drawn(node) or node["custom_draw"] or paints_box(node.get("box"))) and not node["behind"]
    title = " · ".join(p for p in (ident, node["script"].rsplit("/", 1)[-1] or node["class"], node["text"][:80]) if p)
    # The four attributes come first: a comment thread quotes the opening tag, and paths run long.
    return '<div id="%s" data-comment-target data-script="%s" data-node="%s" class="n%s" title="%s" style="%s">%s</div>' % (
        ident, html.escape(node["script"]), html.escape(node["path"]), ("" if hit else " pass") + (" chg" if changed else ""),
        html.escape(" ".join(title.split())), html.escape(";".join(style)), inner)


def text_span(node, pad, widths):
    outer = ["%s:%s" % (side, px(pad[i] - widths[i])) for i, side in enumerate(("top", "right", "bottom", "left"))]
    button = "valign" not in node
    outer.append("justify-content:" + VALIGN[1 if button else node["valign"]])
    style = ["color:" + node["color"], "font-size:" + px(node["font_px"]), "line-height:" + px(node["line_px"]),
             "text-align:" + ALIGN[node.get("align", 0)], "white-space:" + ("pre-wrap" if node.get("wrap") else "pre")]
    if "weight" in node:
        style.append("font-variation-settings:'wght' %g,'wdth' %g" % (node["weight"], node["width_axis"]))
    if node.get("spacing_px"):
        style.append("letter-spacing:" + px(node["spacing_px"]))
    if node.get("tabular"):
        style.append("font-variant-numeric:tabular-nums")
    if node.get("trim"):
        style.append("overflow:hidden;text-overflow:ellipsis")
    return '<span class="t" style="%s"><span style="%s">%s</span></span>' % (
        ";".join(outer), html.escape(";".join(style)), html.escape(node["text"]))


def base_label(base):
    """'commit abc' when the base knows its commit, else the file or folder it was read from."""
    commit = base.get("commit")
    return "commit %s" % commit if commit not in (None, "", "unknown") else base.get("source", "une capture antérieure")


def count(n, word):
    """'1 encadré', '0 retiré', '3 encadrés': French keeps 0 and 1 singular."""
    return "%d %s%s" % (n, word, "" if n <= 1 else "s")


def summary(numbered, marks, removed, since):
    if since is None:
        return "Première version, rien à comparer."
    since = html.escape(since)
    if not marks and not removed:
        return "Rien n'a changé depuis %s." % since
    def few(items, what):
        # A moved container moves every node in it: the outlines show them all, the header a few.
        return items[:LISTED] + (["%s de plus" % count(len(items) - LISTED, what)] if len(items) > LISTED else [])

    parts = few(["%s %s" % (ident, "/".join(KINDS[k] for k in marks[node["path"], node["script"]])) for ident, node in numbered
                 if (node["path"], node["script"]) in marks], "encadré")
    # An auto name (@Label@1779) tells a reader nothing; the text it showed does.
    parts += few(["retiré %s (%s)" % ("«" + NB + " ".join(n["text"].split())[:40] + NB + "»" if n["text"] else n["path"].rsplit("/", 1)[-1],
                                      n["script"].rsplit("/", 1)[-1] or n["class"]) for n in removed], "retiré")
    return "Changements depuis %s (%s, %s)%s: %s." % (
        since, count(len(marks), "encadré"), count(len(removed), "retiré"), NB, html.escape(", ".join(parts)))


def page(dump, prefix, state, commit, frame, bare=None, font="", base=None, pixels="aucune image donnée"):
    """base: the earlier dump to mark changes against, None for a first version. pixels: frame_compare()'s
    test over the two captures, or the reason drawn content was not compared (said in the header)."""
    nodes = dump["nodes"] if bare else [dict(node, rebuilt=False) for node in dump["nodes"]]
    marks, removed, pairs = changes(base["nodes"], nodes) if base is not None else ({}, [], [])
    paired = len(pairs)
    since = None if base is None else base_label(base)
    warning = ""
    # The wrong folder as --base outlines everything: say so rather than look like a rework.
    if base is not None and nodes and base["nodes"] and (
            (base.get("width"), base.get("height")) != (dump["width"], dump["height"])
            or paired < SAME_SCREEN * min(len(nodes), len(base["nodes"]))):
        warning = "Même écran que %s" + NB + "? Nœuds appariés" + NB + ": %d sur %d, %sx%s contre %sx%s. "
        warning = warning % (
            since, paired, len(nodes), base.get("width"), base.get("height"), dump["width"], dump["height"])
    numbered = [("%s%d" % (prefix, i + 1), node) for i, node in enumerate(nodes)]
    # Godot draws by canvas layer, then z, then tree order; sorted() keeps the tree order.
    numbered = sorted(numbered, key=lambda pair: (pair[1]["layer"], pair[1]["z"]))
    note, compared = "", set()
    if base is not None and callable(pixels):
        compared = drawn_changes(numbered, marks, removed, pairs, pixels)
        # Which ones: the table's last column says "à l'image" on each.
        note = " Nœuds dessinés comparés à l'image" + NB + ": %d (marqués dans le tableau)." % len(compared)
    elif base is not None:
        # Never an unqualified "Nothing changed": a chart can be redrawn with every field the same.
        note = " Le contenu dessiné (graphiques, curseurs, images) n'a pas été comparé" + NB + ": %s." % pixels
    cut = crops([node for _, node in numbered])
    listed = sorted(numbered, key=lambda pair: int(pair[0][len(prefix):]))
    frame, bare = html.escape(frame), html.escape(bare or frame)
    out = ['<meta charset="utf-8"><title>Critique · %s</title>' % html.escape(state.split(",")[0]),
           "<style>%s</style>" % (CSS % {"w": dump["width"], "h": dump["height"], "frame": frame, "bare": bare, "font": font}),
           '<input type="checkbox" id="what" checked><label for="what">Ce qui a changé</label>',
           '<input type="checkbox" id="game"><label for="game">Image du jeu</label>',
           "".join('<input type="radio" name="zoom" id="z%s"%s><label for="z%s">%s%s%%</label>'
                   % (z, " checked" if z == 75 else "", z, z, NB) for z in (50, 75, 100)),
           "<header>%s · commit %s · le survol montre l'identifiant, un commentaire cite le nœud et son script</header>"
           % (html.escape(state), html.escape(commit)),
           '<header class="changes">%s%s%s</header>' % (html.escape(warning, False), summary(listed, marks, removed, since),
                                                       html.escape(note, False)),
           '<div class="scroll"><div id="stage">']
    out += [element(ident, node, i in cut, frame, (node["path"], node["script"]) in marks)
            for i, (ident, node) in enumerate(numbered)]
    out.append("</div></div><table>")
    out.append("<tr><th>Id</th><th>Classe</th><th>Script</th><th>Texte</th><th>Chemin</th><th>Comparé</th></tr>")
    for ident, node in listed:
        out.append("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % (ident, *(
            html.escape(v) for v in (node["class"], node["script"], node["text"], node["path"])),
            "à l'image" if (node["path"], node["script"]) in compared else ""))
    out.append("</table>")
    return "\n".join(out)


def selftest():
    def node(path, cls, rect, **more):
        base = {"path": path, "class": cls, "script": "res://a.gd", "rect": rect, "clip": rect, "alpha": 1, "layer": 0,
                "z": 0, "text": "", "custom_draw": False, "material": False, "image": False, "behind": False, "rebuilt": True,
                "variation": "", "index_path": []}
        return {**base, **more}

    label = {"color": "rgba(1,2,3,1.000)", "font_px": 15, "line_px": 18, "align": 1}
    nodes = [
        node("/root/Map", "Control", [0, 0, 100, 100], custom_draw=True, rebuilt=False),
        node('/root/Say "x"', "Button", [10, 10, 30, 20], text="<", **label),
        node("/root/Next", "Button", [40, 10, 30, 20], text=">", **label),
        node("/root/Slider", "HSlider", [10, 50, 30, 10], custom_draw=True, rebuilt=False),
        node("/root/Box", "HBoxContainer", [0, 0, 100, 100], rebuilt=False),
        node("/root/Badge", "Label", [10, 50, 5, 4], text="1", **label),
    ]
    for i, one in enumerate(nodes):
        one["index_path"] = [i]
    dump = {"width": 100, "height": 100, "nodes": nodes}
    out = page(dump, "B", "s", "c", "f.png", "b.png")
    tags = {line.split('"')[1]: line for line in out.splitlines() if line.startswith("<div id=")}
    assert list(tags) == ["B1", "B2", "B3", "B4", "B5", "B6"]
    assert tags["B2"].startswith('<div id="B2" data-comment-target data-script="res://a.gd" data-node="/root/Say &quot;x&quot;"')
    assert "&lt;</span>" in tags["B2"] and "&gt;</span>" in tags["B3"]
    assert "url(f.png) -10px -50px" in tags["B4"], "a barely covered slider is cut from the frame"
    assert "url(f.png)" not in tags["B1"] and 'class="n"' in tags["B1"], "a covered map stays in the base, clickable"
    assert 'class="n pass"' in tags["B5"], "a container that draws nothing lets the click through"
    # A sheet (a PanelContainer with a Plate stylebox) is a comment target on a page without a bare
    # frame too, where nothing is rebuilt: the author's click on a tile anchored on #stage before.
    plate = node("/root/Sheet", "PanelContainer", [0, 0, 50, 50], rebuilt=False, variation="Plate",
                 box={"bg": "rgba(30,30,30,1.000)", "border": "", "widths": [0, 0, 0, 0], "radii": [0, 0, 0, 0],
                      "pad": [0, 0, 0, 0]})
    assert ' class="n"' in element("S1", plate, False, "f.png"), "a sheet lets the click through"
    assert ' class="n pass"' in element("S2", dict(plate, behind=True), False, "f.png"), "show_behind_parent stays pass"
    assert ' class="n pass"' in element("S3", dict(plate, box=dict(plate["box"], bg="")), False, "f.png"), \
        "a stylebox that paints nothing stays pass"
    only = page(dump, "B", "s", "c", "f.png")
    assert "b.png" not in only and "&lt;</span>" not in only, "without a bare frame nothing is redrawn"
    assert 'id="B2" data-comment-target' in only and "url(f.png) -10px -10px" in only
    assert "Première version, rien à comparer." in out and " chg" not in out
    assert '<input type="checkbox" id="what" checked><label for="what">Ce qui a changé</label>' in out, "on by default"
    assert '<input type="radio" name="zoom" id="z75" checked><label for="z75">75\u00a0%</label>' in out, "75 % by default"
    assert out.count(" checked>") == 2 and "<th>Chemin</th>" in out
    # The fixture pair: one label retexted, one box moved, one node new, one removed, one nudged by rounding,
    # one restyled, and one whose auto name drifted (@Label@5 -> @Label@6) with nothing else changed.
    gone = node("/root/Gone", "Label", [0, 90, 9, 9], text="bye", index_path=[9], **label)
    old = {"commit": "abc", "width": 100, "height": 100, "nodes": [nodes[0], nodes[1], dict(nodes[2], text="old"), dict(nodes[3], rect=[10, 40, 30, 10]),
                                      dict(nodes[4], rect=[0, 2, 100, 100]), dict(nodes[5], variation="Title"), gone,
                                      node("/root/@Label@5", "Label", [80, 80, 9, 9], text="same", index_path=[7], **label)]}
    new = dict(dump, nodes=nodes + [node("/root/Fresh", "Label", [60, 60, 9, 9], text="hi", index_path=[8], **label),
                                    node("/root/@Label@6", "Label", [80, 80, 9, 9], text="same", index_path=[7], **label)])
    diff = page(new, "B", "s", "c", "f.png", "b.png", base=old)
    tags = {line.split('"')[1]: line for line in diff.splitlines() if line.startswith("<div id=")}
    assert [i for i, tag in tags.items() if " chg" in tag] == ["B3", "B4", "B6", "B7"], "B5 moved 2 px, B8 renamed: no change"
    assert ("Changements depuis commit abc (4 encadrés, 1 retiré)\u00a0: B3 texte, B4 déplacé, B6 restylé, B7 nouveau, "
            "retiré «\u00a0bye\u00a0» (a.gd).") in diff
    assert "Même écran" not in diff
    assert predates([{"path": "/a"}]) and not predates(new["nodes"]), "an old dump on either side is refused"
    # A named node retexted and restyled after a sibling went in before it: still the same node, not new +
    # removed. A box filled another colour and a label resized in place, both with the variation unchanged.
    shifted = [dict(n, index_path=[n["index_path"][0] + 1]) for n in nodes]
    shifted[5] = dict(shifted[5], text="2", variation="Title")
    shifted[1] = dict(shifted[1], rect=[10, 10, 50, 20])
    shifted[2] = dict(shifted[2], color="rgba(9,9,9,1.000)")
    moved = page(dict(dump, nodes=[node("/root/First", "Label", [0, 0, 5, 5], text="x", index_path=[0], **label)] + shifted),
                 "B", "s", "c", "f.png", "b.png", base={"nodes": nodes, "width": 100, "height": 100})
    assert ("Changements depuis une capture antérieure (4 encadrés, 0 retiré)\u00a0: B1 nouveau, B3 redimensionné, "
            "B4 restylé, B7 texte/restylé.") in moved
    many = page(new, "B", "s", "c", "f.png", "b.png", base={"nodes": [], "commit": "unknown", "source": "PAGE_DIR"})
    assert "Changements depuis PAGE_DIR (8 encadrés, 0 retiré)" in many and "B8 nouveau" in many
    other = [node("/root/@X@%d" % i, "Label", [0, 0, 1, 1], text="t%d" % i, index_path=[50 + i], **label) for i in range(8)]
    assert "Même écran que commit z\u00a0? Nœuds appariés\u00a0: 2 sur 8, 100x100 contre 100x100." in page(
        new, "B", "s", "c", "f.png", "b.png", base={"nodes": other[:6] + nodes[:2], "commit": "z", "width": 100, "height": 100})
    assert "Même écran que commit z\u00a0? Nœuds appariés\u00a0: 8 sur 8, 50x100 contre 100x100." in page(
        new, "B", "s", "c", "f.png", "b.png", base=dict(new, commit="z", width=50))
    global LISTED
    LISTED, kept = 2, LISTED
    try:
        assert "B1 nouveau, B2 nouveau, 6 encadrés de plus." in page(new, "B", "s", "c", "f.png", "b.png", base={"nodes": []})
        assert "Changements depuis une capture antérieure" in page(new, "B", "s", "c", "f.png", "b.png", base={"nodes": []})
    finally:
        LISTED = kept
    again = page(new, "B", "s", "c", "f.png", "b.png", base=dict(new, commit="c"))
    assert "Rien n'a changé depuis commit c." in again and " chg" not in again
    assert "Le contenu dessiné (graphiques, curseurs, images) n'a pas été comparé\u00a0: Pillow n'est pas installé." in page(
        new, "B", "s", "c", "f.png", "b.png", base=dict(new, commit="c"), pixels="Pillow n'est pas installé")
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        # Through main(): an old-format MAIN dump is refused even when the base is current.
        (tmp / "old.json").write_text(json.dumps({"width": 100, "height": 100, "nodes": [{"path": "/a", "script": ""}]}))
        (tmp / "base.json").write_text(json.dumps(dump))
        try:
            main([str(tmp / "old.json"), "--out", str(tmp / "o"), "--base", str(tmp / "base.json")])
            raise AssertionError("an old main dump went through")
        except SystemExit as stop:
            assert "old.json predates" in str(stop.code), stop.code
        try:
            from PIL import Image
        except ImportError:
            print("panel_page selftest: Pillow missing, drawn-content cases skipped")
        else:
            def frame(name, *dots):
                image = Image.new("RGB", (100, 100), (20, 20, 20))
                for dot in dots:
                    image.putpixel(dot, (200, 120, 0))
                image.save(tmp / name)
                return tmp / name

            same = dict(dump, commit="c")
            plain = frame("a.png")
            # The slider B4 redrawn where nothing lies over it: outlined. Under the badge B6 drawn later: not.
            slid = page(dump, "B", "s", "c", "f.png", "b.png", base=same, pixels=frame_compare(plain, frame("b.png", (30, 55))))
            assert ("Changements depuis commit c (1 encadré, 0 retiré)\u00a0: B4 redessiné. "
                    "Nœuds dessinés comparés à l'image\u00a0: 2") in slid
            assert "pas été comparé" not in slid and slid.count("<td>à l'image</td>") == 2, "the map B1 and the slider B4"
            assert "<td>/root/Slider</td><td>à l'image</td>" in slid and "<td>/root/Next</td><td></td>" in slid
            under = page(dump, "B", "s", "c", "f.png", "b.png", base=same, pixels=frame_compare(plain, frame("c.png", (11, 51))))
            assert "Rien n'a changé depuis commit c." in under and " chg" not in under
            assert "B1 redessiné" in page(dump, "B", "s", "c", "f.png", "b.png", base=same,
                                      pixels=frame_compare(plain, frame("d.png", (90, 90)))), "the map where it shows"
            noise = Image.open(plain)
            noise.putpixel((90, 90), (21, 21, 21))
            noise.save(tmp / "e.png")
            assert "Rien n'a changé" in page(dump, "B", "s", "c", "f.png", "b.png", base=same,
                                             pixels=frame_compare(plain, tmp / "e.png")), "one level is render noise"
            assert frame_compare(tmp / "none.png", plain) == "pas d'image à côté de la base"
            Image.new("RGB", (50, 50)).save(tmp / "small.png")
            assert frame_compare(tmp / "small.png", plain) == "les deux images n'ont pas la même taille"
            # Through main(): the first run's folder, with its frame, is the second run's base.
            for name, image in (("one", plain), ("two", tmp / "b.png")):
                (tmp / (name + ".json")).write_text(json.dumps(dump))
                shutil.copyfile(image, tmp / (name + ".png"))
            main([str(tmp / "one.json"), "--out", str(tmp / "p1"), "--commit", "abc"])
            main([str(tmp / "two.json"), "--out", str(tmp / "p2"), "--base", str(tmp / "p1")])
            second = (tmp / "p2" / "index.html").read_text(encoding="utf-8")
            assert "Changements depuis commit abc (1 encadré, 0 retiré)\u00a0: T4 redessiné." in second, second[-600:]
    print("panel_page selftest ok")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("dump", nargs="?", type=Path, help="the .json beside a screenshot.gd frame")
    parser.add_argument("--out", type=Path, help="page folder, created")
    parser.add_argument("--state", default="", help="what is on screen, shown in the header")
    parser.add_argument("--commit", default="unknown", help="the commit the capture was taken from")
    parser.add_argument("--base", type=Path, help="an earlier run's PAGE_DIR (or a dump .json) to mark changes against")
    parser.add_argument("--prefix", help="id prefix, default the dump name's first letter (frame sets start with digits)")
    parser.add_argument("--selftest", action="store_true")
    args = parser.parse_args(argv)
    if args.selftest:
        selftest()
        return
    if not args.dump or not args.out:
        parser.error("a dump and --out are needed")
    dump = json.loads(args.dump.read_text(encoding="utf-8"))
    base = None
    if args.base:
        base_file = args.base / "dump.json" if args.base.is_dir() else args.base
        if not base_file.exists():
            sys.exit("no dump to compare against: %s (a page folder written before --base has none)" % base_file)
        base = json.loads(base_file.read_text(encoding="utf-8"))
        for name, one in ((base_file, base), (args.dump, dump)):
            if predates(one["nodes"]):
                sys.exit("%s predates the dumps' variation and index_path: re-capture it to compare" % name)
        # The header names this when the base knows no commit (a raw frame dump, a run without --commit).
        base["source"] = args.base.resolve().name
    # Found by name, not read from the dump: a frame set renames its files.
    frame, bare = (args.dump.with_name(args.dump.stem + end) for end in (".png", "_bare.png"))
    if not frame.exists():
        sys.exit("no frame beside the dump: %s" % frame)
    pixels = "no base"
    if base is not None:
        # Read before the copy below: --out may be the --base folder itself.
        pixels = frame_compare(args.base / base["frame"] if args.base.is_dir() and base.get("frame")
                               else None if args.base.is_dir() else args.base.with_suffix(".png"), frame)
    args.out.mkdir(parents=True, exist_ok=True)
    bare = bare if bare.exists() else None
    for source in filter(None, (frame, bare)):
        shutil.copyfile(source, args.out / source.name)
    letter = next((c for c in args.dump.stem if c.isalpha()), "n").upper()
    text = page(dump, args.prefix or letter, args.state or args.dump.stem, args.commit,
                frame.name, bare and bare.name, base64.b64encode(FONT.read_bytes()).decode("ascii"), base, pixels)
    (args.out / "index.html").write_text(text, encoding="utf-8", newline="\n")
    # The next version's --base: this dump, stamped with the commit it was captured from.
    (args.out / "dump.json").write_text(json.dumps(dict(dump, commit=args.commit, frame=frame.name)), encoding="utf-8", newline="\n")
    print("wrote %s: %d nodes" % (args.out / "index.html", len(dump["nodes"])))


if __name__ == "__main__":
    main()
