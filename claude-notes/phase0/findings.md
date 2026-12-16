# Phase 0 findings (2026-12-15)

## Setup

| File | What it does |
|---|---|
| `corpus.R` | 11 reference tables, one per mapping area (needs gt + dplyr only) |
| `render.sh <out> [entries]` | baseline: each table in a `.qmd`, rendered by Quarto 1 and q2 to HTML and Typst |
| `spike.sh <out> [entries]` | the list-table route: gt's inline-CSS HTML → `spike_html2lt.py` → `.qmd` → q2 |
| `spike_html2lt.py` | **throwaway** HTML → list-table converter (the real serializer works from gt's layout) |
| `analyze.py <out>` | summary tables; `table_regions()` extracts each Typst `table(...)` call |
| `shots.sh <out> <a> <b> [entries]` | headless-Chrome screenshots of two routes side by side |

Tools: Quarto 1 dev (`99.9.9`), q2 2.0.53, gt 1.4.0.9000 from this branch,
installed with `R CMD INSTALL -l <lib>` and selected with `R_LIBS`. Each
baseline document prints a hidden `gt-version` marker; both tools loaded
the branch build, not the CRAN 1.3.0 also installed.

## Baseline: what Quarto 1 and q2 do today

All 44 renders (11 tables × {Quarto 1, q2} × {HTML, Typst}) succeed with no
warnings.

**HTML.**
- Quarto 1 parses every gt table into a Pandoc `Table` and writes it back
  with `class="gt_table caption-top table table-sm table-striped small"`.
- q2 passes gt's HTML through untouched (`class="gt_table"`). The table is
  raw HTML, not in the AST: no crossref, no filters, no Bootstrap classes.
  It is styled only by gt's own CSS plus q2's `table.gt_table` theme rules
  (#1598).
- Neither output has `data-qmd` spans. gt emits them only when
  `check_quarto()` (`QUARTO_BIN_PATH`) holds, which q2 doesn't set, so under
  q2 gt renders `md()` text with its own markdown engine.

**Typst.**
- Quarto 1 and q2 produce **byte-identical** table code for all 11 tables.
  q2's Typst route goes through Pandoc with Quarto 1's filters. First,
  q2's `inline_table_css` stage moves gt's `<style>` rules onto the
  elements. Then Pandoc's HTML reader parses the table, and the
  `typst-css-property-processing` filter turns each cell's CSS into
  `table.cell(fill:, stroke:, align:)` plus `#set text(...)`.
- This is the bar for list-table Typst output: per-cell fills, text
  colour, size and weight, strokes, spans, `table.header`, and
  `table.footer` for notes.
- Existing gaps in that route: nanoplot SVGs become stray text
  (`[#block[4 1 1 2 3 4]]`); inline code in `fmt_markdown()` becomes
  `#NormalTok("code");`.

## Spike: would a list-table from gt match?

`spike_html2lt.py` writes each table as a list-table and keeps everything
gt's HTML carries:
- the `#id` wrapper div;
- every element's classes and inline `style` (from
  `as_raw_html(inline_css = TRUE)`);
- `colspan`/`rowspan`, header rows, row-head columns, footer rows;
- `aligns` from the `gt_left`/`gt_right`/`gt_center` classes.

**Typst.** All 11 render. Diffing each Typst `table(...)` against the
baseline:

| Table | Matching lines | Remaining difference |
|---|---|---|
| 01 basic, 02 header/source, 07 styling, 08 group-as-column, 09 multi-col stub, 11 large (1,000 rows) | all | none: byte-identical |
| 06 footnotes | 19/20 | a `&nbsp;` became a space (spike's whitespace handling) |
| 04 stub/groups, 05 summaries | 31/36, 29/32 | group-heading cells lack `+ left` (they have no `gt_left` class); colspec `align:` now follows the columns (baseline: all `left`) |
| 03 spanners | 19/29 | no `#block[...]` around spanner labels; equal % widths gone (`columns: 7`). Both arguably better. |
| 10 content | 8/18 | spike doesn't convert `<del>` or the nanoplot SVG. Not a q2 issue: the serializer starts from gt's markdown, not its HTML |

**HTML.** Screenshots (`shots.sh`) of q2's raw-HTML route and the
list-table route look the same: rules, spanners, fills, alignment, group
rows. Two differences:
- The list-table sits 18px higher, because the spike drops the padding on
  gt's wrapper div. Trivial for the real serializer.
- With footnotes, the rule between the body and the notes is missing. gt
  draws it as a border on `<tbody class="gt_table_body">`, and list-table
  syntax has no way to set attributes on a section. See finding 3.

q2 already gives a list-table `class="gt_table caption-top table"`.

## Findings that shape the design

1. **Alignment and CSS interact in the Typst writer.**
   - Pandoc's Typst writer appends a cell's alignment to the `typst:align`
     that Quarto's CSS filter derives from `text-align`. The filter
     translates only `start`/`end`/`center`.
   - So a cell whose style has `text-align: center` (spanners, centred
     columns) must not also carry `align=c`: Typst rejects
     `center + center`, and the render fails.
   - A cell with `left`/`right` needs `align=l|r`, or it loses its
     horizontal alignment.
   - Rule for the serializer: emit `align=` unless the cell's style sets a
     `text-align` the filter translates.
   - Cell `align` takes `l|c|r|d`, like the table's `aligns`, not
     `left`/`right`.
2. **A caption made only of raw HTML crashes the Typst render.**
   - The vendored `parsefiguredivs.lua:529` does `#last.content` on a
     caption block that has no `content`.
   - The serializer must write caption text as markdown, which it will do
     anyway.
   - Worth a defensive fix in q2's vendored filter (not filed yet).
3. **Section attributes need list-table syntax.**
   - gt styles `<tbody>` (the rule above the notes, `gt_table_body`). q2's
     HTML writer writes section attrs (#1597), but the list-table parser
     has no way to set them.
   - This belongs with Q2-4 (body syntax). Until then, gt can move the
     border onto the last body row's cells.
4. **Inline CSS makes Typst work, at a cost.** On the 1,000 × 6 table:

   | Variant | `.qmd` size | q2 → HTML | q2 → Typst | Typst styling |
   |---|---|---|---|---|
   | every cell's CSS inlined | 2.9 MB | 1.09 s | 2.55 s | full (identical to baseline) |
   | classes + gt `<style>` block | 0.26 MB | 0.16 s | 1.36 s | **none** (0 fills, 0 strokes) |

   With classes only, HTML looks identical (gt's `<style>` still applies)
   but Typst is unstyled. Almost all of the 2.9 MB is gt's default theme
   CSS repeated on every cell.

## The open design question (for the plan)

How should per-cell Typst styling get there?

- **A. gt inlines all CSS** (what the spike does). It works today with no
  q2 change, but costs 11× the markdown size and about 1 s of parse time
  per 1,000 rows. Hand-reading the `.qmd` becomes impractical.
- **B. gt emits classes and only the user's styles inline** (`tab_style`,
  `data_color`), plus its `<style>` block. q2 then inlines CSS for **AST**
  tables in Typst output: serialize the Table to HTML with section, row
  and cell attrs, run the existing `inline_css` (`css_inline`), and copy
  each cell's resulting `style` back by position. Small output, readable
  `.qmd`. Needs a new q2 strand.
- **C. B's output with no q2 change.** Typst gets the user's styles but not
  gt's theme: no rules, no heading fills. That's not parity.

Recommendation: start Phase 1 with **A**, which needs nothing from q2 and
is correct, behind the opt-in option. File the q2 strand for **B** now,
and switch gt to B once it lands, keeping A as the fallback for older q2.
