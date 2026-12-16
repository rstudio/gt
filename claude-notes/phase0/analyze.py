#!/usr/bin/env python3
"""Phase 0: summarise what each renderer made of each corpus table.

    analyze.py <out-dir>

Reads <out-dir>/results.tsv and the outputs render.sh left behind, and
prints one Markdown table per format. Structural facts only (no pixels):

HTML
  table-classes  classes on the first <table class="... gt_table ...">
  ast            "yes" when the table went through Quarto's table
                 processing (Bootstrap's `table` class added), else "raw"
  qmd-left       data-qmd / data-qmd-base64 spans still in the output
                 (markdown Quarto was asked to process but didn't)
  warnings       WARN / warning lines in the render log

Typst
  tables         `table(` calls in the .typ (not `#set table(`)
  cols           the first table's `columns:` value
  header/footer  table.header( / table.footer( present
  spans          table.cell(colspan|rowspan ...) count
  fills          `fill:` count inside the table (backgrounds + text)
  text-fill      `#set text(... fill:` count (text colours)
  strokes        `stroke:` count (cell borders)
  pdf            a PDF was produced
"""

import csv
import re
import sys
from pathlib import Path


def first(pattern, text, default="-"):
    m = re.search(pattern, text, re.S)
    return m.group(1).strip() if m else default


def warnings(log: Path) -> int:
    if not log.exists():
        return 0
    return sum(1 for line in log.read_text(errors="replace").splitlines()
               if re.search(r"\bWARN|warning", line, re.I))


def html_facts(d: Path) -> dict:
    html = (d / "doc.html").read_text(errors="replace") if (d / "doc.html").exists() else ""
    classes = first(r'<table[^>]*class="([^"]*gt_table[^"]*)"', html)
    return {
        "table-classes": classes,
        "ast": "yes" if re.search(r"\btable\b", classes.replace("gt_table", "")) else "raw",
        "qmd-left": str(len(re.findall(r"data-qmd(?:-base64)?=", html))),
        "warnings": str(warnings(d / "render-html.log")),
    }


# A table call, `table(` not preceded by `#set ` or a `.` (table.cell etc.).
TABLE_CALL = re.compile(r"(?<![.\w])(?<!#set )table\(")


def table_regions(typ: str) -> list:
    """The text of each table call: from `table(` to the `)` closing it."""
    regions = []
    for m in TABLE_CALL.finditer(typ):
        depth, i = 0, m.end() - 1
        while i < len(typ):
            if typ[i] == "(":
                depth += 1
            elif typ[i] == ")":
                depth -= 1
                if depth == 0:
                    break
            i += 1
        regions.append(typ[m.start():i + 1])
    return regions


def typst_facts(d: Path) -> dict:
    typ = (d / "doc.typ").read_text(errors="replace") if (d / "doc.typ").exists() else ""
    regions = table_regions(typ)
    body = "\n".join(regions)
    return {
        "tables": str(len(regions)),
        "cols": first(r"columns:\s*([^\n]*?),?\n", body),
        "header": "y" if "table.header(" in body else "n",
        "footer": "y" if "table.footer(" in body else "n",
        "spans": str(len(re.findall(r"table\.cell\([^)]*(?:colspan|rowspan)", body))),
        "fills": str(len(re.findall(r"\bfill:", body))),
        "text-fill": str(len(re.findall(r"#set text\([^)]*fill:", body))),
        "strokes": str(len(re.findall(r"\bstroke:", body))),
        "pdf": "y" if (d / "doc.pdf").exists() else "n",
        "warnings": str(warnings(d / "render-typst.log")),
    }


def table(rows, cols):
    out = ["| " + " | ".join(cols) + " |", "|" + "---|" * len(cols)]
    out += ["| " + " | ".join(r[c] for c in cols) + " |" for r in rows]
    return "\n".join(out)


def main():
    out = Path(sys.argv[1])
    with open(out / "results.tsv") as f:
        results = list(csv.DictReader(f, delimiter="\t"))
    html_rows, typst_rows = [], []
    for r in results:
        d = out / r["tool"] / r["entry"]
        base = {"entry": r["entry"], "tool": r["tool"], "exit": r["exit"], "s": r["seconds"]}
        if r["format"] == "html":
            html_rows.append({**base, **html_facts(d)})
        else:
            typst_rows.append({**base, **typst_facts(d)})
    print("### HTML\n")
    print(table(html_rows, ["entry", "tool", "exit", "s", "ast", "table-classes", "qmd-left", "warnings"]))
    print("\n### Typst\n")
    print(table(typst_rows, ["entry", "tool", "exit", "s", "tables", "cols", "header", "footer",
                             "spans", "fills", "text-fill", "strokes", "pdf", "warnings"]))


if __name__ == "__main__":
    main()
