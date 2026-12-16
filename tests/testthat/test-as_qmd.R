# Quarto 2 list-table output (`render_as_qmd()`)

# The list-table with every `style="..."` value elided, for snapshots
qmd_structure <- function(x) {
  gsub('style="[^"]*"', 'style=...', x)
}

test_that("plain text is escaped as Quarto 2's markdown writer does", {

  esc <- function(x, starts_line = TRUE) qmd_escape_plain(x, starts_line = starts_line)

  expect_equal(esc("plain text 1.5"), "plain text 1.5")
  expect_equal(esc("$447,000"), "\\$447,000")
  expect_equal(esc("a *b* _c_ [d] `e`"), "a \\*b\\* \\_c\\_ \\[d\\] \\`e\\`")
  expect_equal(esc("x^2 ~y~ a|b {z} @cite \"q\""), "x\\^2 \\~y\\~ a\\|b \\{z\\} \\@cite \\\"q\\\"")
  expect_equal(esc("<b>"), "\\<b>")
  expect_equal(esc("back\\slash"), "back\\\\slash")

  # `#` and `>` only at the start of a line
  expect_equal(esc("# heading"), "\\# heading")
  expect_equal(esc("a # b > c"), "a # b > c")
  expect_equal(esc("> quote"), "\\> quote")
  expect_equal(esc("# x", starts_line = FALSE), "# x")

  # Smart-punctuation runs are kept literal; single characters are left alone
  expect_equal(esc("a-b"), "a-b")
  expect_equal(esc("a--b"), "a\\-\\-b")
  expect_equal(esc("1.5"), "1.5")
  expect_equal(esc("wait..."), "wait\\.\\.\\.")

  # Apostrophes inside words stay; quotes become literal
  expect_equal(esc("don't"), "don't")
  expect_equal(esc("'quoted'"), "\\'quoted\\'")

  # `&` only when it starts a character reference
  expect_equal(esc("AT&T"), "AT&T")
  expect_equal(esc("&amp; &#36;"), "\\&amp; \\&#36;")

  # Line-start list markers
  expect_equal(esc("- 5"), "\\- 5")
  expect_equal(esc("-5"), "-5")
  expect_equal(esc("+ x"), "\\+ x")
  expect_equal(esc("1. first"), "1\\. first")
  expect_equal(esc("1) first"), "1\\) first")
  expect_equal(esc("2020"), "2020")
  expect_equal(esc("1.5 x"), "1.5 x")

  # Line breaks are whitespace
  expect_equal(esc("a\nb"), "a b")

  expect_equal(esc(NA_character_), "")
  expect_equal(esc(""), "")
})

test_that("verbatim markdown passes through and the rest is escaped", {

  expect_equal(qmd_escape(qmd_verbatim("*md*")), "*md*")
  expect_equal(
    qmd_escape(paste0("a*", qmd_verbatim("^1^"), " $2")),
    "a\\*^1^ \\$2"
  )
  # Text after a verbatim part doesn't start the line
  expect_equal(qmd_escape(paste0(qmd_verbatim("x"), "# y")), "x# y")
  expect_equal(qmd_escape(NA_character_), "")
  expect_equal(qmd_verbatim(c("a", NA)), c(paste0("\UE000", "a", "\UE001"), NA))
})

test_that("process_text() keeps markdown and HTML for Quarto in the qmd context", {

  expect_equal(qmd_escape(process_text(md("**bold**"), context = "qmd")), "**bold**")
  expect_equal(
    qmd_escape(process_text(html("<b>x</b>"), context = "qmd")),
    "`<b>x</b>`{=html}"
  )
  expect_equal(
    qmd_escape(process_text(html("<code>`x`</code>"), context = "qmd")),
    "``<code>`x`</code>``{=html}"
  )
  expect_equal(process_text("a*b", context = "qmd"), "a*b")
  expect_equal(process_text(NA_character_, context = "qmd"), NA_character_)
})

test_that("a basic table becomes a list-table", {

  tbl <-
    exibble[1:3, c("char", "num", "currency")] |>
    gt() |>
    tab_header(title = "Title *x*", subtitle = md("A *markdown* subtitle")) |>
    tab_caption("Caption $1") |>
    fmt_currency(columns = currency)

  out <- render_as_qmd(tbl, id = "tbl0")

  expect_snapshot(cat(qmd_structure(out)))

  lines <- strsplit(out, "\n", fixed = TRUE)[[1]]
  expect_equal(lines[1], gsub("\n", "", lines[1]))
  expect_match(out, "header-rows=\"3\"", fixed = TRUE)
  expect_match(out, "aligns=\"l,r,r\"", fixed = TRUE)
  expect_match(out, "\nCaption \\$1\n", fixed = TRUE)
  expect_match(out, "} Title \\*x\\*\n", fixed = TRUE)
  expect_match(out, "} A *markdown* subtitle\n", fixed = TRUE)
  expect_match(out, "} \\$49.95\n", fixed = TRUE)
  expect_false(grepl("[\UE000\UE001]", out))
})

test_that("cells carry the CSS that inlining gt's HTML would give them", {

  tbl <-
    exibble[1:2, c("char", "num")] |>
    gt() |>
    tab_style(
      style = list(cell_fill(color = "orange"), cell_text(color = "white")),
      locations = cells_body(columns = num, rows = 1)
    )

  out <- render_as_qmd(tbl, id = "tbl0")

  # The styled cell, and an unstyled one with the theme's CSS
  styled <- regmatches(out, regexpr("- \\[\\]\\{\\.gt_right \\.gt_row align=\"r\" style=\"[^\"]*\"\\} 0.1111", out))
  expect_length(styled, 1)
  expect_match(styled, "background-color: #FFA500", fixed = TRUE)
  expect_match(styled, "color: #FFFFFF", fixed = TRUE)
  expect_match(styled, "border-top-color: #D3D3D3", fixed = TRUE)

  plain <- regmatches(out, regexpr("\\{\\.gt_right \\.gt_row align=\"r\" style=\"[^\"]*\"\\} 2.2220", out))
  expect_length(plain, 1)
  expect_false(grepl("FFA500", plain))

  # The same properties as `as_raw_html(inline_css = TRUE)` computes
  raw <- as.character(as_raw_html(tbl, inline_css = TRUE))
  raw_td <- regmatches(raw, regexpr("<td[^>]*class=\"gt_row gt_right\"[^>]*style=\"[^\"]*\"[^>]*>0.1111", raw))
  raw_style <- sub(".*style=\"([^\"]*)\".*", "\\1", raw_td)
  lt_style <- sub(".*style=\"([^\"]*)\".*", "\\1", styled)
  props <- function(s) sort(trimws(strsplit(s, ";", fixed = TRUE)[[1]]))
  expect_equal(props(lt_style), props(raw_style))

  # The table and the container `<div>` are styled too
  expect_match(out, "::: {#tbl0 style=\"padding-left:0px;", fixed = TRUE)
  expect_match(out, ".gt_table header-rows=\"1\" aligns=\"l,r\" style=\"[^\"]*font-family")
})

test_that("cell alignment avoids doubling a CSS text-align in Typst", {

  expect_equal(qmd_cell_align(c("gt_row", "gt_left"), "color: red"), "l")
  expect_equal(qmd_cell_align(c("gt_row", "gt_right"), NA_character_), "r")
  expect_equal(qmd_cell_align("gt_center", "text-align: left"), "c")
  expect_null(qmd_cell_align("gt_center", "x: y; text-align: center;"))
  expect_null(qmd_cell_align("gt_row", "text-align: start"))
  expect_null(qmd_cell_align("gt_heading", NA_character_))
})

test_that("attribute blocks follow id, classes, key-value order", {

  expect_equal(qmd_attr(), "")
  expect_equal(qmd_attr(id = "a1", classes = c("x", "y")), "{#a1 .x .y}")
  expect_equal(
    qmd_attr(classes = "x", kvs = list(colspan = "2", style = "a: \"b\"")),
    "{.x colspan=\"2\" style=\"a: \\\"b\\\"\"}"
  )
  # An id the `#id` form can't hold is written as a key-value pair
  expect_equal(qmd_attr(id = "a::stub", classes = "x"), "{.x id=\"a::stub\"}")
})

test_that("footnote marks become markdown spans", {

  tbl <- gt(exibble[1, "num"]) |> tab_footnote("note", locations = cells_column_labels(num))
  data <- build_data(tbl, context = "qmd")
  mark <- footnote_mark_to_qmd(data, mark = "1")
  expect_equal(
    qmd_escape(mark),
    "[^1^]{.gt_footnote_marks style=\"white-space: nowrap; font-style: italic; font-weight: normal; line-height: 0;\"}"
  )
  expect_equal(footnote_mark_to_qmd(data, mark = NA), "")
})

test_that("knit_print() writes a list-table when asked to", {

  tbl <- gt(exibble[1:2, c("char", "num")])

  withr::local_options(gt.quarto_list_table = TRUE)
  out <- knit_print.gt_tbl(tbl)
  expect_s3_class(out, "knit_asis")
  expect_match(out, "::: {.list-table .gt_table", fixed = TRUE)

  withr::local_options(gt.quarto_list_table = FALSE)
  out <- as.character(knit_print.gt_tbl(tbl))
  expect_false(grepl("list-table", out, fixed = TRUE))
})

test_that("formatted values come out as escaped plain text", {

  tbl <-
    data.frame(a = c(-1234.5, NA), b = c("x_y", "*z*")) |>
    gt() |>
    fmt_number(columns = a, decimals = 1) |>
    sub_missing(columns = a, missing_text = "---") |>
    fmt_markdown(columns = b, rows = 2) |>
    sub_values(columns = b, values = "x_y", replacement = "A&B <c>")

  out <- render_as_qmd(tbl, id = "t")
  expect_match(out, "} \U02212" , fixed = TRUE)
  expect_match(out, "1,234.5\n", fixed = TRUE)
  expect_match(out, "} \U2014\n", fixed = TRUE)
  expect_match(out, "} A&B \\<c>\n", fixed = TRUE)
  expect_match(out, "} *z*\n", fixed = TRUE)
})

test_that("a missing text value is written as NA, as in HTML", {

  out <- render_as_qmd(gt(data.frame(a = c("x", NA))), id = "t")
  expect_match(out, "} NA\n", fixed = TRUE)
})

test_that("units are written as markdown with Unicode symbols", {

  tbl <-
    data.frame(a = 1, b = 2) |>
    gt() |>
    cols_units(a = "m^2", b = ":micro:g s^-1")

  out <- render_as_qmd(tbl, id = "t")
  expect_match(out, "} a, m^2^\n", fixed = TRUE)
  expect_match(out, "} b, \U00B5g s^\U02212" , fixed = TRUE)
})

test_that("unescaped passthrough values are kept as raw HTML", {

  tbl <-
    data.frame(a = "<b>x</b>\n<i>y</i>") |>
    gt() |>
    fmt_passthrough(columns = a, escape = FALSE)

  out <- render_as_qmd(tbl, id = "t")
  expect_match(out, "} `<b>x</b> <i>y</i>`{=html}\n", fixed = TRUE)
})

test_that("compound grid classes become separate classes", {

  tbl <-
    data.frame(g = c("A", "A"), v = c(1, 2)) |>
    gt(groupname_col = "g") |>
    summary_rows(columns = v, fns = list(total = ~ sum(.)))

  out <- render_as_qmd(tbl, id = "t")
  expect_false(grepl("\\.[a-z_]+\\.[a-z]", gsub('style="[^"]*"', "", out)))
})
