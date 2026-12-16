#!/usr/bin/env python3
"""Phase 0 SPIKE (throwaway): convert gt's HTML table into a q2 list-table.

    spike_html2lt.py [--classes-only] < gt.html > table.md

This is not the design: the real renderer builds the list-table in R from
gt's layout. The spike only answers "if gt wrote this list-table, would q2
render it as well as today's HTML route?", using gt's own HTML (from
`as_raw_html(inline_css = TRUE)`, so every cell carries its CSS) as the
source of truth for structure, classes and styles.

Default mode keeps each element's inline `style` and its classes. With
--classes-only, styles are dropped and gt's <style> block is kept as a raw
HTML block instead (only meaningful for HTML output; feed it the
non-inlined HTML).

Content conversion is deliberately small: text, strong/b, em/i, code, a,
sup, sub, br, span/div (as spans with their attrs); anything else (svg,
img, ...) is kept as raw inline HTML.
"""

import re
import sys
from html.parser import HTMLParser

MD_SPECIAL = re.compile(r"([\\`*_\[\]<>$@#^~|{}!&])")


def esc(text: str) -> str:
    text = MD_SPECIAL.sub(r"\\\1", text)
    return re.sub(r"\s+", " ", text)


def attr_block(id_="", classes=(), kvs=()):
    """A {…} attribute block in q2's required order: id, classes, kvs."""
    parts = []
    # `{#id}` only takes [A-Za-z0-9._-]; gt ids such as `a::stub` need the
    # `id="..."` form, which goes after the classes (as q2's qmd writer does).
    short_id = bool(re.fullmatch(r"[A-Za-z0-9._-]+", id_ or ""))
    if id_ and short_id:
        parts.append("#" + id_)
    parts += ["." + c for c in classes if c]
    if id_ and not short_id:
        kvs = [("id", id_)] + list(kvs)
    for k, v in kvs:
        parts.append('%s="%s"' % (k, v.replace("\\", "\\\\").replace('"', '\\"')))
    return "{" + " ".join(parts) + "}" if parts else ""


class Node:
    def __init__(self, tag, attrs, parent=None):
        self.tag, self.attrs, self.parent = tag, dict(attrs), parent
        self.children = []  # Node or str

    def find_all(self, tag):
        for c in self.children:
            if isinstance(c, Node):
                if c.tag == tag:
                    yield c
                yield from c.find_all(tag)


VOID = {"br", "img", "hr", "col", "input", "meta", "link", "source"}


class Tree(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.root = Node("#root", [])
        self.cur = self.root

    def handle_starttag(self, tag, attrs):
        n = Node(tag, attrs, self.cur)
        self.cur.children.append(n)
        if tag not in VOID:
            self.cur = n

    def handle_startendtag(self, tag, attrs):
        self.cur.children.append(Node(tag, attrs, self.cur))

    def handle_endtag(self, tag):
        n = self.cur
        while n is not self.root and n.tag != tag:
            n = n.parent
        if n is not self.root:
            self.cur = n.parent

    def handle_data(self, data):
        self.cur.children.append(data)


def raw_html(node) -> str:
    if isinstance(node, str):
        return node.replace("&", "&amp;").replace("<", "&lt;")
    attrs = "".join(' %s="%s"' % (k, (v or "").replace('"', "&quot;")) for k, v in node.attrs.items())
    if node.tag in VOID:
        return "<%s%s>" % (node.tag, attrs)
    return "<%s%s>%s</%s>" % (node.tag, attrs, "".join(raw_html(c) for c in node.children), node.tag)


def inline_md(node, keep_style=True) -> str:
    if isinstance(node, str):
        return esc(node)
    inner = "".join(inline_md(c, keep_style) for c in node.children)
    t = node.tag
    if t in ("strong", "b"):
        return "**%s**" % inner
    if t in ("em", "i"):
        return "*%s*" % inner
    if t == "code":
        text = "".join(c for c in node.children if isinstance(c, str))
        return "`%s`" % text
    if t == "a":
        return "[%s](%s)" % (inner, node.attrs.get("href", ""))
    if t == "sup":
        return "^%s^" % inner.replace(" ", "\\ ")
    if t == "sub":
        return "~%s~" % inner.replace(" ", "\\ ")
    if t == "br":
        return " "
    if t in ("span", "div", "p"):
        classes = (node.attrs.get("class") or "").split()
        kvs = [("style", node.attrs["style"])] if keep_style and node.attrs.get("style") else []
        block = attr_block(classes=classes, kvs=kvs)
        if not block:
            return inner
        return "[%s]%s" % (inner, block)
    return "`%s`{=html}" % raw_html(node).replace("`", "&#96;").replace("\n", " ")


ALIGN_CLASSES = {"gt_left": "left", "gt_right": "right", "gt_center": "center"}


def cell_align(cell):
    for c in (cell.attrs.get("class") or "").split():
        if c in ALIGN_CLASSES:
            return ALIGN_CLASSES[c]
    return None


def cell_md(cell, keep_style) -> str:
    classes = (cell.attrs.get("class") or "").split()
    kvs = []
    # Pandoc's Typst writer appends the cell's alignment to the
    # `typst:align` that Quarto's CSS filter derives from `text-align`.
    # That filter translates only start/end/center, so a cell whose style
    # has one of those must not also carry `align` (Typst rejects
    # `center + center`); left/right still need it.
    m = re.search(r"text-align:\s*(start|end|center)\b", cell.attrs.get("style") or "") if keep_style else None
    if cell_align(cell) and not m:
        kvs.append(("align", cell_align(cell)[0]))
    for k in ("colspan", "rowspan"):
        if cell.attrs.get(k) and cell.attrs[k] != "1":
            kvs.append((k, cell.attrs[k]))
    if keep_style and cell.attrs.get("style"):
        kvs.append(("style", cell.attrs["style"]))
    content = "".join(inline_md(c, keep_style) for c in cell.children).strip()
    block = attr_block(cell.attrs.get("id", ""), classes, kvs)
    head = "[]" + block if block else ""
    return (head + " " + content).strip()


def rows_of(section):
    return [tr for tr in section.children if isinstance(tr, Node) and tr.tag == "tr"]


def main():
    keep_style = "--classes-only" not in sys.argv
    tree = Tree()
    tree.feed(sys.stdin.read())
    root = tree.root
    table = next(root.find_all("table"))
    wrapper = table.parent if table.parent.tag == "div" else None
    out = []

    if wrapper is not None and wrapper.attrs.get("id"):
        out.append("::: " + attr_block(wrapper.attrs["id"]))
        out.append("")
    if not keep_style:
        for st in root.find_all("style"):
            out += ["```{=html}", "<style>" + "".join(c for c in st.children if isinstance(c, str)) + "</style>", "```", ""]

    sections = {t: None for t in ("caption", "thead", "tbody", "tfoot")}
    for c in table.children:
        if isinstance(c, Node) and c.tag in sections:
            sections[c.tag] = c
    head = rows_of(sections["thead"]) if sections["thead"] else []
    body = rows_of(sections["tbody"]) if sections["tbody"] else []
    foot = rows_of(sections["tfoot"]) if sections["tfoot"] else []

    # Row-head columns: the leading <th> cells of the first plain body row.
    header_cols = 0
    for tr in body:
        cells = [c for c in tr.children if isinstance(c, Node) and c.tag in ("td", "th")]
        if len(cells) > 1:
            for c in cells:
                if c.tag != "th":
                    break
                header_cols += 1
            break

    classes = ["list-table"] + (table.attrs.get("class") or "").split()
    kvs = [("header-rows", str(len(head)))]
    # Column alignment from the first body row with one cell per column.
    ncols = max((sum(int(c.attrs.get("colspan") or 1) for c in tr.children
                     if isinstance(c, Node) and c.tag in ("td", "th")) for tr in head + body), default=0)
    for tr in body:
        cells = [c for c in tr.children if isinstance(c, Node) and c.tag in ("td", "th")]
        if len(cells) == ncols:
            letters = {"left": "l", "right": "r", "center": "c"}
            kvs.append(("aligns", ",".join(letters.get(cell_align(c), "d") for c in cells)))
            break
    if foot:
        kvs.append(("footer-rows", str(len(foot))))
    if header_cols:
        kvs.append(("header-cols", str(header_cols)))
    if keep_style and table.attrs.get("style"):
        kvs.append(("style", table.attrs["style"]))
    out.append("::: " + attr_block("", classes, kvs))
    out.append("")
    if sections["caption"] is not None:
        out.append("".join(inline_md(c, keep_style) for c in sections["caption"].children).strip())
        out.append("")

    for tr in head + body + foot:
        cells = [c for c in tr.children if isinstance(c, Node) and c.tag in ("td", "th")]
        if not cells:
            continue
        row_classes = (tr.attrs.get("class") or "").split()
        row_kvs = [("style", tr.attrs["style"])] if keep_style and tr.attrs.get("style") else []
        row_attr = attr_block("", row_classes, row_kvs)
        first = True
        if row_attr:
            out.append("- []" + row_attr)
            first = False
        for c in cells:
            text = cell_md(c, keep_style)
            prefix = "- - " if first else "  - "
            first = False
            out.append((prefix + text).rstrip())
    out.append(":::")
    if wrapper is not None and wrapper.attrs.get("id"):
        out.append("")
        out.append(":::")
    print("\n".join(out))


if __name__ == "__main__":
    main()
