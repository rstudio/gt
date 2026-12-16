# Phase 0 reference corpus for the Quarto 2 list-table work.
#
# Each entry builds one gt table that exercises a part of the mapping in
# claude-notes/plans/2026-12-10-quarto2-list-tables.md. Only gt and dplyr
# are needed. `render.sh` makes one .qmd per entry and renders it with
# Quarto 1 and q2.

library(gt)

corpus <- list(

  # 1. Plain table: column labels, body, alignment, caption.
  `01-basic` = function() {
    exibble[1:4, c("char", "num", "date")] |>
      gt() |>
      tab_caption("A basic table")
  },

  # 2. Title, subtitle, source note.
  `02-header-source` = function() {
    exibble[1:4, c("char", "num", "currency")] |>
      gt() |>
      tab_header(title = "Title text", subtitle = md("A *markdown* subtitle")) |>
      tab_source_note("Source: exibble")
  },

  # 3. Two levels of spanners over a subset of columns.
  `03-spanners` = function() {
    gtcars[1:5, c("mfr", "model", "hp", "hp_rpm", "trq", "trq_rpm", "msrp")] |>
      gt() |>
      tab_spanner(label = "Horsepower", columns = c(hp, hp_rpm), id = "sp_hp") |>
      tab_spanner(label = "Torque", columns = c(trq, trq_rpm), id = "sp_trq") |>
      tab_spanner(label = "Performance", spanners = c("sp_hp", "sp_trq"))
  },

  # 4. Stub with row groups and a stubhead label.
  `04-stub-groups` = function() {
    gtcars[c(1:3, 15:17, 30:32), c("ctry_origin", "model", "year", "hp", "msrp")] |>
      gt(rowname_col = "model", groupname_col = "ctry_origin") |>
      tab_stubhead("Model") |>
      fmt_currency(msrp, decimals = 0)
  },

  # 5. Group summary rows and a grand summary.
  `05-summaries` = function() {
    data.frame(
      grp = rep(c("A", "B"), each = 3),
      id = as.character(1:6),
      value = c(1.5, 2.25, 3, 10.5, NA, 12)
    ) |>
      gt(rowname_col = "id", groupname_col = "grp") |>
      summary_rows(columns = value, fns = list(total = ~ sum(., na.rm = TRUE))) |>
      grand_summary_rows(columns = value, fns = list(mean = ~ mean(., na.rm = TRUE)))
  },

  # 6. Footnotes in several locations, plus a source note.
  `06-footnotes` = function() {
    exibble[1:4, c("char", "num", "currency")] |>
      gt() |>
      tab_header(title = "Footnotes") |>
      tab_footnote("A title note.", locations = cells_title("title")) |>
      tab_footnote("A label note.", locations = cells_column_labels(num)) |>
      tab_footnote("A body note.", locations = cells_body(columns = currency, rows = 2)) |>
      tab_source_note("Source: exibble")
  },

  # 7. Cell styling: tab_style() on labels and body, and data_color().
  `07-styling` = function() {
    exibble[1:5, c("char", "num", "currency")] |>
      gt() |>
      tab_style(
        style = list(cell_fill(color = "orange"), cell_text(color = "white", weight = "bold")),
        locations = cells_body(columns = num, rows = 1)
      ) |>
      tab_style(
        style = cell_text(size = px(20)),
        locations = cells_column_labels(columns = char)
      ) |>
      data_color(columns = currency, palette = c("white", "steelblue"))
  },

  # 8. Row groups as a column (rowspan in the first column).
  `08-group-as-column` = function() {
    gtcars[c(1:3, 15:17), c("ctry_origin", "model", "hp")] |>
      gt(rowname_col = "model", groupname_col = "ctry_origin", row_group_as_column = TRUE)
  },

  # 9. Multi-column stub with repeated (hierarchical) labels.
  `09-multicolumn-stub` = function() {
    data.frame(
      region = c("North", "North", "North", "South", "South"),
      city = c("A", "A", "B", "C", "D"),
      year = c(2020, 2021, 2020, 2020, 2020),
      value = c(1, 2, 3, 4, 5)
    ) |>
      gt(rowname_col = c("region", "city"))
  },

  # 10. Content: md() labels, units, fmt_markdown(), a nanoplot.
  # (No `$math$` in fmt_markdown(): for HTML gt renders it with the katex
  # R package, which this machine lacks. Under q2 the math could pass
  # through as markdown instead; see the Phase 0 findings.)
  `10-content` = function() {
    data.frame(
      item = c("**bold** and `code`", "~~struck~~ text", "a [link](https://gt.rstudio.com)"),
      area = c(1.5, 22.25, 300),
      series = c("1 2 3 4", "4 3 2 1", "2 4 1 3")
    ) |>
      gt() |>
      fmt_markdown(columns = item) |>
      cols_label(item = md("*Item*"), area = "Area, m^2") |>
      cols_units(area = "m^2") |>
      cols_nanoplot(columns = series, new_col_name = "trend")
  },

  # 11. Large: parse/render cost (1,000 rows x 6 columns).
  `11-large` = function() {
    set.seed(1)
    data.frame(
      id = 1:1000,
      a = round(runif(1000) * 100, 2),
      b = sample(letters, 1000, replace = TRUE),
      c = round(rnorm(1000), 3),
      d = sample(c(TRUE, FALSE), 1000, replace = TRUE),
      e = as.Date("2020-01-01") + 0:999
    ) |>
      gt() |>
      fmt_number(c(a, c), decimals = 2)
  }
)
