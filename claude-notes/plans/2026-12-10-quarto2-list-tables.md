---
title: "gt emits Quarto 2 list-tables"
date: 2026-12-10
description: "Teach gt to print its tables as Quarto 2 list-table markdown, so Quarto 2 parses them into real Table nodes for every format, instead of relying on the HTML-table parsing that Quarto 1 did and Quarto 2 lacks."
status: in-progress
---

Branch: `feature/quarto2-list-tables` (gt). Companion work lands in q2
(`~/rooms/room-1/q2`); its items are listed under § Q2 prerequisites and
should become braid strands there.

## Overview

**Problem.** Under Quarto 1, gt prints raw HTML (`as.tags()`:
`<div id><style>…</style><table class="gt_table">…</table></div>`), and
Quarto 1 turns that into a Pandoc `Table`:
`normalize/astpipeline.lua` finds `<table>` in raw HTML blocks, rewrites
`<th>` to `<td data-quarto-table-cell-role="th">`, parses the HTML with
`pandoc.read(…, "html+raw_html")`, and splices the resulting `Table` back
in. The HTML postprocessor (`format-html.ts`) later restores `th` vs `td`.
gt cooperates with this with `data-qmd-base64` spans (markdown that Quarto
re-parses, `R/quarto.R`) and the `quarto_disable_processing` /
`quarto_use_bootstrap` options.

Quarto 2's native pipeline (HTML, revealjs, the preview and hub) has no
HTML reader. A raw HTML gt table passes through as an opaque `RawBlock`:
no `data-qmd` processing, no AST table for crossref, filters or
format-neutral styling. (Typst/LaTeX/docx still go through Pandoc with
Q1's vendored Lua filters, so today they get the Q1 HTML parse, plus a
Rust CSS-inlining stage, `inline_table_css.rs`. That is a bridge and
should not be the long-term route.)

**Proposal.** gt gains a renderer that writes the table as a Quarto 2
**list-table** (a fenced div of nested bullet lists, documented in
`q2/docs/guides/authoring/tables.qmd`). knitr inserts it into the
markdown as `asis` output; q2's parser desugars it into a Pandoc `Table`
(`transform_list_table_div` in
`q2/crates/pampa/src/pandoc/treesitter_utils/postprocess.rs`), which
every writer understands. Cell text is emitted as **markdown**, so
`md()` content, math, shortcodes and crossrefs are handled by Quarto
directly, and `data-qmd-base64` is no longer needed.

### What the target can express

Pandoc's `Table` (q2: `crates/quarto-pandoc-types/src/table.rs`) has
`attr`, `caption`, `colspec` (alignment, width), `head: TableHead`,
`bodies: Vec<TableBody>` (each with `attr`, `rowhead_columns`,
intermediate `head` rows, `body` rows), `foot: TableFoot`; `Row` and
`Cell` carry `attr`; cells carry `alignment`, `row_span`, `col_span` and
block content.

q2's list-table syntax reaches only part of that:

| Pandoc `Table` feature            | list-table today                         |
|----------------------------------|------------------------------------------|
| table id / classes / kvs         | yes (div attrs)                          |
| caption (long)                    | yes (blocks before the list)             |
| column alignments / widths       | yes (`aligns`, `widths` ratios)          |
| head rows                         | yes (`header-rows`, default 1)           |
| row-head columns                  | yes (`header-cols`)                      |
| row attrs                         | yes (leading empty span, GH #1336)       |
| cell colspan / rowspan / align    | yes (leading empty span)                 |
| **cell id / classes / other kvs** | **no: parsed, then dropped**             |
| multiple bodies, intermediate heads | no (one body)                          |
| foot rows                          | no                                      |
| head/body/foot attrs               | no                                      |

Verified with q2 2.0.51 (probe in the session scratchpad): spans, empty
cells (`-` alone) and full-width group rows work in HTML and Typst; cell
`.class` and `style=` are silently lost; span attributes **must** be
ordered id, classes, then kvs, or the parse fails; the table also gets
Bootstrap's `table caption-top` and `odd`/`even` row classes.

Also found in q2's HTML writer (`writers/html.rs`, `Block::Table`):
`TableBody.head` rows are never written, and head/body/foot `attr`s are
ignored. Neither matters for list-tables today, since the syntax can't
produce them.

### How gt maps onto it

gt's HTML structure (`R/utils_render_html.R`) and the list-table:

| gt part                              | list-table                                         |
|-------------------------------------|----------------------------------------------------|
| `tab_caption()`                      | caption blocks                                     |
| title / subtitle (`<thead>` rows)    | head rows, one full-width cell each                |
| spanners (n levels) + column labels  | head rows with `colspan`; stubhead with `rowspan`  |
| stub (1+ columns)                     | `header-cols = <stub width>`                       |
| row group headings                    | full-width body row with `.gt_group_heading` (no intermediate-head syntax) |
| `row_group_as_column`                 | first column cell with `rowspan`                   |
| summary / grand summary rows          | body rows with gt's summary classes                |
| footnotes, source notes (`<tfoot>`)   | foot rows (needs q2 work) or, until then, body rows |
| column classes / `tab_style()` CSS    | cell `.gt_*` classes + `style="…"` (needs q2 work)  |
| `cols_width()`                         | `widths` (px/% → ratios); table width → table `style` |
| `opt_*` / `tab_options()` theme CSS    | `<style>` raw HTML block scoped by id, HTML formats only |
| `opt_interactive()`                    | out of scope: keep the HTML path                    |

### Where in gt

- **Contexts.** gt renders through `build_data(data, context)` with
  contexts `html`, `latex`, `rtf`, `word`, `grid`, `default`
  (`all_contexts`, `R/utils_render_common.R`). Formatters registered with
  `fmt()` fall back to `default` when a context has no function
  (`render_formats`), so a new **`qmd`** context works for most `fmt_*`
  calls on day one. The `context_*_mark()` helpers in `R/fmt.R` (minus,
  percent, exponent, parens, symbols, …), `process_text()` (`R/utils.R`),
  footnote marks (`R/z_utils_render_footnotes.R`) and units
  (`R/utils_units.R`) need explicit `qmd` branches (~50 `context ==`
  sites in all).
- **Layout.** `R/utils_render_grid.R` already builds a long-format cell
  layout (`left/right/top/bottom/label/classes/style/name`) for the
  whole table, which is almost exactly a list-table. It lags the HTML
  renderer, though: no hierarchical stub rowspans
  (`calculate_hierarchical_stub_rowspans`, used by the HTML, OOXML and
  XML renderers) and less multi-column-stub support. The HTML builders
  (`create_*_component_h`) are the reference.
- **Entry point.** `knit_print.gt_tbl()` (`R/print.R`) dispatches on
  RTF / LaTeX / Word and otherwise prints `as.tags()`. q2's knitr engine
  sets `rmarkdown.pandoc.to` to the format's `pandoc$to` but does **not**
  set `QUARTO_BIN_PATH` (so gt's `check_quarto()` is `FALSE` under q2),
  and it copies Q1's `opts_knit$quarto.version = 1`
  (`q2/crates/quarto-core/src/engine/knitr/resources/rmd/execute.R:323`).
  gt has no way to tell q2 from plain R Markdown yet.

## Design decisions

1. **Markdown list-table, not Pandoc JSON.** knitr output is parsed by
   q2's own reader, the list-table is the documented authoring syntax,
   and a human can read and debug it.
2. **One intermediate layout, one serializer.** New
   `R/utils_render_qmd.R`: builders produce a layout data frame like
   grid's, plus a `section` column (`head`/`body`/`foot`); a serializer
   writes it as a list-table (span attributes in id/classes/kvs order,
   continuation lines indented under their `-`, and empty cells as
   bare `-`). Start from the grid builders for the spike, then bring
   them up to HTML-renderer parity rather than keeping two layouts.
3. **A `qmd` context whose text is markdown.** Plain values go through a
   conservative markdown escaper (`\ * _ [ ] < > $ @ # ^ ~ \` | { }`, plus a
   leading `-`, `+` or `1.`); `md()` passes through verbatim; `html()`
   becomes an inline raw span `` `…`{=html} `` (HTML formats only, with a
   warning). Footnote marks become `^1^{.gt_footnote_marks}`-style spans.
   Check the escaper against q2's qmd writer
   (`pampa::writers::qmd::write_inlines_fragment`) so the two agree.
   *Implementation (Phase 1):* escaping happens once, in the serializer.
   In the `qmd` context formatters write plain text, as for `grid`;
   `process_text()` wraps text that is already markdown (`md()`, `html()`
   raw spans, gt's own markup) in private-use sentinels (U+E000 … U+E001).
   The serializer escapes everything outside sentinels and copies the
   inside verbatim, so every formatter's output is covered without a
   `qmd` arm of its own.
4. **Styling has two layers.** Semantic classes (`gt_col_heading`,
   `gt_row`, `gt_stub`, …) and per-cell `tab_style()` CSS go on cells as
   attributes. Those reach HTML directly and Typst through Q1's
   `typst-css-property-processing`. The compiled theme CSS
   (`compile_scss()`, scoped by `#id`) goes in a raw HTML block for HTML
   formats only. The list-table sits in a `::: {#<id>}` wrapper div so the
   scoped CSS still applies. Don't put the gt id on the table itself:
   q2 promoted an id-bearing table into a crossref float in the probe.
   *Decided after Phase 0 (option A, 2026-12-16):* for Typst parity every
   cell also carries its **computed** CSS inline, as
   `as_raw_html(inline_css = TRUE)` does. The serializer builds an HTML
   skeleton of its own layout (gt's elements, classes, ids and
   `tab_style()` styles, plus a `data-gt-k` marker per cell), inlines
   `compile_scss()` into it with `juicyjuice::css_inline()`, and reads each
   cell's `style` back with xml2. The layout stays the source of truth.
   Cost (Phase 0): ~11× the markdown and ~1 s per 1,000 rows. Later, q2
   can inline CSS onto AST tables itself (option B, q2 strand), and gt
   would then emit classes plus user styles only.
   Cell `align` follows the Phase 0 rule: emit `align=l|c|r` unless the
   computed style has a `text-align` that Quarto's Typst CSS filter
   translates (`start`/`end`/`center`).
5. **Opt-in first, then auto-detect.** During development the path is
   enabled with `options(gt.quarto_list_table = TRUE)`. Auto-detection
   keys on `knitr::opts_knit$get("quarto.version") >= 2` (Q2-5, landed),
   **and** on a minimum q2 version: the list-table features gt uses
   (cell attributes, `footer-rows`) first shipped in q2 v2.0.53, and
   Phase 2 will need v2.0.54 (Q2-4). Older q2 would drop gt's styling.

## Q2 prerequisites (q2 epic `bd-uwzmh53d`)

Status as of 2026-12-15:

- [x] **Q2-1 Cell attributes in list-tables** (`bd-ujmhufrf`, q2 #1597).
  A cell's leading empty span gives the cell its id, classes and other
  kvs (`colspan`/`rowspan`/`align` still set spans and alignment).
- [x] **Q2-2 `footer-rows="N"`** (`bd-j3azqw1a`, q2 #1597). The last N rows
  become `TableFoot`: `<tfoot>` in HTML, `table.footer` in Typst.
- [x] **Q2-3 HTML writer sections** (`bd-v0ad7g2v`, q2 #1597). Intermediate
  body heads and head/body/foot attrs are written; the preview matches.
- [ ] **Q2-4 Multiple bodies** (`bd-qvn49405`, open; Carlos to look at
  it). Until then, row groups are full-width body rows.
- [x] **Q2-5 Engine signal** (`bd-5qaw6rtk`, q2 #1580). Under q2,
  `knitr::opts_knit$get("quarto.version")` is `2` (Quarto 1 sets `1`).
  This is gt's detection signal.
- [x] **Q2-6 Bootstrap** (`bd-c8q0j75r`, q2 #1598). No opt-out: Quarto 1
  gives gt tables `table table-sm table-striped small` regardless of
  `data-quarto-bootstrap` (nothing reads it), and styles them with
  `table.gt_table` theme rules. q2 now has those rules and Quarto 1's
  `:root { --quarto-* }` variables. gt's `quarto.use_bootstrap` option
  therefore has no effect in either Quarto, so gt need not emit it in
  list-table output.

Related, filed in q2 but not blocking: `bd-zpfvxmol` (tables in code-cell
output don't get Quarto 1's `table-sm table-striped small`) and
`bd-s69rwoi3` (default theme border colour differs from Quarto 1).

## Phases

Each phase ends with something rendered by `q2` and a short note in this
file.

### Phase 0: spike and corpus (research)

- [x] Pick ~10 reference tables: `claude-notes/phase0/corpus.R` (11).
- [x] Render each with Quarto 1 and q2 (HTML and Typst) for a baseline:
      `phase0/render.sh`; results in `phase0/findings.md`.
- [x] Write them as list-tables (a throwaway HTML → list-table spike,
      `phase0/spike_html2lt.py`, instead of 2 by hand) and compare: all 11
      render; Typst is byte-identical for 6 and close for the rest.
- [x] Decide how per-cell Typst styling gets there: option A now
      (2026-12-16), option B later (q2 strand); see design decision 4.
- [x] Settle Q2-5 (detection) and Q2-6 (Bootstrap) with the q2 side.

### Phase 1: skeleton, end to end

- [x] `qmd` context in `all_contexts`; `process_text()` branch; markdown
      escaper with tests (`tests/testthat/test-as_qmd.R`, snapshot of the
      structure with styles elided). `qmd` mirrors `grid` in the context
      switches; `qmd` arms for `fmt_markdown()`, `fmt_passthrough()`
      (`escape = FALSE` → raw HTML), `sub_missing/zero/values/small/large`,
      footnote marks and units (markdown `^…^`/`~…~`, Unicode symbols).
- [x] `R/utils_render_qmd.R`: layout from the grid builders (heading,
      column labels, body incl. groups and summaries), computed-CSS
      skeleton (design decision 4), list-table serializer.
- [x] Internal `render_as_qmd()`; `knit_print.gt_tbl()` branch behind
      `options(gt.quarto_list_table = TRUE)`.
- [x] Renders in q2 for HTML and Typst: all 11 corpus tables
      (`TOOLS=q2lt phase0/render.sh`). Typst is identical to today's
      raw-HTML route for 01, 07 and 11 (1,000 rows); HTML screenshots
      match for 01, 02, 04, 05, 07, 10 apart from Phase 2 parts.

Notes from Phase 1:
- The caption now sits above the table: q2 gives list-tables Bootstrap's
  `caption-top`, as Quarto 1 does for gt tables (q2's raw-HTML route
  showed it below).
- Not emitted yet: cell ids (gt's `id="char"` would become document-wide
  ids in q2; decide in Phase 3), `<colgroup>` widths (Phase 3), source
  notes and footnotes (Phase 2).
- Typst: nanoplot SVGs (raw HTML) are dropped; the raw-HTML route left
  stray text. Inline code is `#NormalTok(...)` in both routes.
- With every style inlined, q2's `table.gt_table` theme rules (#1598) can
  no longer override gt's colours in HTML. Phase 3 should decide which
  properties to leave to the theme.

### Phase 2: structure

*Sequencing (decided 2026-12-16):* do Q2-4 (multiple bodies, with body
attributes) in q2 and release q2 v2.0.54 first, then Phase 2 here, so row
groups can be real table bodies and the `<tbody>` border needs no
workaround. Phase 1 needs only q2 v2.0.53.

- [ ] Spanners (all levels), stubhead, stub and `header-cols`, multi-column
      stub with hierarchical rowspans (port
      `calculate_hierarchical_stub_rowspans` use).
- [ ] Row groups (full-width rows; `row_group_as_column` rowspans),
      summary and grand-summary rows, hidden rows/columns.
- [ ] Footnotes and source notes as `footer-rows` (Q2-2 landed); the rule above them is a `<tbody>` border (Phase 0 finding 3).
- [ ] Snapshot tests per structure feature, mirroring `test-table_parts.R`
      / `test-tab_spanner.R`.

### Phase 3: styling (q2 side landed: Q2-1, Q2-6)

- [ ] Cell classes matching the HTML renderer; `tab_style()` CSS as cell
      `style`; `data_color()`.
- [ ] Theme CSS raw block plus id wrapper div for HTML formats; check that
      Typst receives the cell styles through the CSS property filter.
- [ ] `cols_width()` → `widths`; table width / font options → table
      attrs.

### Phase 4: content fidelity

- [ ] `qmd` branches for every `context_*` helper in `R/fmt.R`, footnote
      marks, `define_units()` / `cols_units()` (superscripts,
      subscripts as `^x^` / `~x~`), `fmt_markdown()`, `fmt_url()`,
      `fmt_email()`.
- [ ] Images (`fmt_image()`, `fmt_flag()`, `fmt_icon()`, nanoplots): SVG
      or image files written next to the document and emitted as
      `![](…)`, or raw HTML for HTML-only output. Decide per helper.
- [ ] `text_transform()` / `text_replace()` in the `qmd` context.

### Phase 5: integration and defaults

- [ ] `gt_group` / `gt_split` printing; `tab_caption()` against a chunk's
      `tbl-cap` / `label: tbl-…` (crossref floats).
- [ ] Decide per format whether gt uses the list-table or keeps its native
      LaTeX / RTF / Word output under q2.
- [ ] Turn on auto-detection (Q2-5); keep the raw-HTML path for
      `opt_interactive()` and an escape hatch option.
- [ ] Optional: export `as_qmd()` (API naming is the gt maintainers'
      call).

## Risks and open questions

- **th vs td fidelity.** Pandoc's model decides `th` by section and
  `rowhead_columns`. gt's heading rows use `td` inside `<thead>` and its
  group headings use `th scope="colgroup"`. Q1 restored exact tags in
  postprocessing; we will not. That's acceptable for appearance, but
  check accessibility (`scope`, `headers` ids; gt 1.4 fixed `headers`
  attributes).
- **Markdown re-parsing.** Every cell is parsed by q2. Escaping bugs show
  up as wrong output, and stray `@` or `$` become citations or math.
  The escaper needs good tests, including the edge cases in
  `test-escaping.R`.
- **Large tables.** Markdown parsing cost for tables with thousands of
  cells; measure in Phase 0.
- **Typst styling coverage.** Which CSS properties the Typst path honours
  is set by the vendored Lua filter; anything else silently disappears.
- **Two layouts.** The grid and qmd builders can drift apart. Prefer
  eventually sharing one layout for both.
