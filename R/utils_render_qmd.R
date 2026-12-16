#------------------------------------------------------------------------------#
#
#                /$$
#               | $$
#     /$$$$$$  /$$$$$$
#    /$$__  $$|_  $$_/
#   | $$  \ $$  | $$
#   | $$  | $$  | $$ /$$
#   |  $$$$$$$  |  $$$$/
#    \____  $$   \___/
#    /$$  \ $$
#   |  $$$$$$/
#    \______/
#
#  This file is part of the 'rstudio/gt' project.
#
#  Copyright (c) 2018-2026 gt authors
#
#  For full copyright and license information, please look at
#  https://gt.rstudio.com/LICENSE.html
#
#------------------------------------------------------------------------------#


# Quarto 2 list-table output -------------------------------------------------
#
# Quarto 2 has no reader for raw HTML tables, so a gt table that should become
# a real table in a Quarto 2 document (cross-references, filters, Typst and
# other formats) is written as a Quarto list-table instead:
#
#   ::: {#<id> style="<container css>"}
#
#   ::: {.list-table .gt_table header-rows="2" aligns="l,r" style="..."}
#
#   Caption text
#
#   - []{.gt_col_headings style="..."}
#     - []{.gt_col_heading .gt_left align="l" style="..."} label
#     - ...
#   - - []{.gt_row .gt_left align="l" style="..."} value
#     - ...
#   :::
#
#   :::
#
# The cell layout comes from the same long-format layout the grid renderer
# uses (`create_*_component_g()`), built in the `"qmd"` context.
#
# Text. In the `"qmd"` context formatters write plain text, as for `"grid"`.
# Text that is already markdown (`md()`, `html()` as raw inline HTML, gt's own
# markup such as footnote marks) is wrapped by `qmd_verbatim()` in private-use
# sentinel characters. The serializer escapes everything outside the sentinels
# (`qmd_escape()`) and copies the inside verbatim, so there is one escaping
# point and every formatter's output is covered.
#
# Styling. Every cell (and row, and the table) carries its *computed* CSS in a
# `style` attribute, as `as_raw_html(inline_css = TRUE)` would give it: HTML
# gets it directly and Quarto's Typst writer turns it into fills, strokes and
# text settings. To compute it, the layout is written as an HTML skeleton with
# gt's elements, classes and `tab_style()` styles, `compile_scss()` is inlined
# into it with `juicyjuice::css_inline()`, and each element's resulting style
# is read back with xml2.

qmd_verbatim_open <- "\UE000"
qmd_verbatim_close <- "\UE001"

#' Mark text as markdown to be copied verbatim into list-table output
#'
#' @param x A character vector; `NA` values stay `NA`.
#' @noRd
qmd_verbatim <- function(x) {
  x <- as.character(x)
  ok <- !is.na(x)
  x[ok] <- paste0(qmd_verbatim_open, x[ok], qmd_verbatim_close)
  x
}

#' Write a value as an inline raw HTML span
#'
#' @noRd
qmd_raw_html <- function(x) {
  x <- as.character(x)
  ok <- !is.na(x)
  x[ok] <- vapply(x[ok], FUN.VALUE = character(1), USE.NAMES = FALSE, function(h) {
    h <- gsub("\\s*\n\\s*", " ", h)
    # Use a backtick fence longer than any backtick run in the HTML
    runs <- gregexpr("`+", h)[[1]]
    n <- if (runs[1] == -1) 1 else max(attr(runs, "match.length")) + 1
    fence <- strrep("`", n)
    pad <- if (startsWith(h, "`") || endsWith(h, "`")) " " else ""
    paste0(fence, pad, h, pad, fence, "{=html}")
  })
  qmd_verbatim(x)
}

#' Escape plain text for Quarto markdown
#'
#' Follows the plain-text escaping of Quarto 2's own markdown writer
#' (`pampa::writers::qmd::escape_markdown`), so that the text reads back as the
#' same characters.
#'
#' @param x A single string.
#' @param starts_line Whether `x` begins a line in the output.
#' @noRd
qmd_escape_plain <- function(x, starts_line = TRUE) {

  if (is.na(x) || !nzchar(x)) {
    return(if (is.na(x)) "" else x)
  }

  # Line breaks inside plain text are just whitespace
  x <- gsub("[\r\n]+", " ", x)

  chars <- strsplit(x, "")[[1]]
  n <- length(chars)
  out <- character(n)
  is_alnum <- function(ch) grepl("^[[:alnum:]]$", ch, perl = TRUE)

  # Character references that the reader would decode (`&amp;`, `&#36;`)
  amp_ref <- function(i) {
    rest <- paste(chars[i:min(n, i + 40)], collapse = "")
    grepl("^&(#[0-9]{1,7}|#[xX][0-9a-fA-F]{1,6}|[A-Za-z][A-Za-z0-9]{0,31});", rest)
  }

  i <- 1
  while (i <= n) {
    ch <- chars[i]
    if (ch %in% c("\\", "<", "$", "*", "_", "[", "]", "`", "|", "~", "^", "@", "{", "}", "\"")) {
      out[i] <- paste0("\\", ch)
    } else if (ch %in% c("#", ">")) {
      out[i] <- if (i == 1 && starts_line) paste0("\\", ch) else ch
    } else if (ch == "-" || ch == ".") {
      j <- i
      while (j <= n && chars[j] == ch) j <- j + 1
      run <- j - i
      needs <- if (ch == "-") run >= 2 else run >= 3
      out[i:(j - 1)] <- if (needs) paste0("\\", ch) else ch
      i <- j
      next
    } else if (ch == "'") {
      prev_alnum <- i > 1 && is_alnum(chars[i - 1])
      next_alnum <- i < n && is_alnum(chars[i + 1])
      out[i] <- if (prev_alnum && next_alnum) "'" else "\\'"
    } else if (ch == "&") {
      out[i] <- if (amp_ref(i)) "\\&" else "&"
    } else {
      out[i] <- ch
    }
    i <- i + 1
  }

  # A line-start list or fenced-div marker: `- x`, `+ x`, `: x`, `1. x`, `1) x`
  if (starts_line) {
    ends_token <- function(k) k > n || grepl("^\\s$", chars[k])
    if (chars[1] %in% c("-", "+", ":") && ends_token(2) && !startsWith(out[1], "\\")) {
      out[1] <- paste0("\\", chars[1])
    } else if (grepl("^[0-9]$", chars[1])) {
      k <- 1
      while (k <= n && grepl("^[0-9]$", chars[k])) k <- k + 1
      if (k <= n && k - 1 <= 9 && chars[k] %in% c(".", ")") && ends_token(k + 1) &&
          !startsWith(out[k], "\\")) {
        out[k] <- paste0("\\", chars[k])
      }
    }
  }

  paste(out, collapse = "")
}

#' Turn a processed `"qmd"` context label into markdown
#'
#' Escapes the plain parts and copies the `qmd_verbatim()` parts as they are.
#'
#' @param x A single string.
#' @noRd
qmd_escape <- function(x) {

  if (length(x) == 0 || is.na(x)) {
    return("")
  }

  x <- as.character(x)
  pieces <- strsplit(x, qmd_verbatim_open, fixed = TRUE)[[1]]
  out <- character(0)
  at_start <- TRUE

  for (k in seq_along(pieces)) {
    piece <- pieces[k]
    if (k == 1) {
      plain <- piece
      verbatim <- ""
    } else {
      parts <- strsplit(piece, qmd_verbatim_close, fixed = TRUE)[[1]]
      if (length(parts) == 0) parts <- ""
      verbatim <- parts[1]
      plain <- paste(parts[-1], collapse = "")
      out <- c(out, verbatim)
      if (nzchar(verbatim)) at_start <- FALSE
    }
    if (nzchar(plain)) {
      out <- c(out, qmd_escape_plain(plain, starts_line = at_start))
      at_start <- FALSE
    }
  }

  # Drop any stray sentinels
  out <- paste(out, collapse = "")
  gsub(paste0("[", qmd_verbatim_open, qmd_verbatim_close, "]"), "", out)
}

#' Footnote mark as a markdown span
#'
#' The `"qmd"` counterpart of `footnote_mark_to_html()`.
#'
#' @noRd
footnote_mark_to_qmd <- function(
    data,
    mark,
    location = c("ref", "ftr")
) {

  location <- match.arg(location)

  if (is.na(mark)) {
    return("")
  }

  spec <- get_footnote_spec_by_location(data = data, location = location)

  if (is.null(spec)) {
    spec <- "^i"
  }

  if (!grepl("^[\\*]+?$", mark)) {
    sup_class <- ".gt_footnote_marks"
  } else {
    sup_class <- ".gt_footnote_marks .gt_asterisk"
  }

  is_sup <- grepl("^", spec, fixed = TRUE)

  if (grepl(".", spec, fixed = TRUE)) mark <- paste0(mark, ".")
  if (grepl("(", spec, fixed = TRUE)) mark <- paste0("(", mark)
  if (grepl("[", spec, fixed = TRUE)) mark <- paste0("[", mark)
  if (grepl(")", spec, fixed = TRUE)) mark <- paste0(mark, ")")
  if (grepl("]", spec, fixed = TRUE)) mark <- paste0(mark, "]")

  font_style <- if (grepl("i", spec, fixed = TRUE)) "italic" else "normal"
  font_weight <- if (grepl("b", spec, fixed = TRUE)) "bold" else "normal"

  text <- qmd_escape_plain(mark, starts_line = FALSE)
  if (is_sup) {
    text <- paste0("^", gsub(" ", "\\ ", text, fixed = TRUE), "^")
  }

  style <- paste0(
    "white-space: nowrap; font-style: ", font_style,
    "; font-weight: ", font_weight, "; line-height: 0;"
  )

  qmd_verbatim(
    paste0(
      "[", text, "]{",
      if (is_sup) paste0(sup_class, " ") else "",
      "style=\"", style, "\"}"
    )
  )
}


# Layout -----------------------------------------------------------------------

#' The list-table layout of a built table
#'
#' One row per cell, with the grid layout's `left`, `right`, `top`, `bottom`
#' (table rows, counted from 1 below the caption), `label`, `classes` and
#' `style` (the `tab_style()` CSS), plus:
#'
#' - `section`: `"head"`, `"body"` or `"foot"`;
#' - `element`: `"th"` or `"td"`, as in gt's HTML.
#'
#' Row-level information is returned in the `rows` attribute: one entry per
#' table row with `section` and `classes`.
#'
#' @noRd
qmd_layout <- function(data) {

  components <- list(
    head = list(
      heading = create_heading_component_g(data = data),
      columns = create_columns_component_g(data = data)
    ),
    body = list(
      body = create_body_component_g(data = data)
    )
  )

  stub_layout <- get_stub_layout(data = data)
  n_stub <- length(stub_layout)

  cells <- list()
  rows <- list()
  offset <- 0L

  for (section in names(components)) {
    for (component in names(components[[section]])) {

      layout <- components[[section]][[component]]

      if (is.null(layout) || nrow(layout) == 0) {
        next
      }

      # The body component counts rows from 1 already; the others from 1 too
      n_rows <- max(layout$bottom)
      first <- min(layout$top)
      layout$top <- layout$top - first + 1L + offset
      layout$bottom <- layout$bottom - first + 1L + offset
      layout$section <- section

      layout$element <- "td"
      if (component == "columns") {
        layout$element <- "th"
      }
      if (component == "body" && n_stub > 0) {
        layout$element[layout$left <= n_stub] <- "th"
      }

      row_ids <- seq(offset + 1L, max(layout$bottom))

      row_classes <- lapply(row_ids, function(r) {
        switch(
          component,
          heading = "gt_heading",
          columns = "gt_col_headings",
          body = {
            in_row <- layout$top == r
            first_in_group <- vapply(
              layout$classes[in_row], function(cl) "gt_row_group_first" %in% cl,
              logical(1)
            )
            if (any(first_in_group)) "gt_row_group_first" else character(0)
          }
        )
      })

      # gt puts `gt_row_group_first` on the row, where its CSS expects it.
      # The grid builders write some class pairs as one compound selector
      # (`gt_first_summary_row.thick`); HTML has them as two classes.
      layout$classes <- lapply(layout$classes, function(cl) {
        cl <- unlist(strsplit(unlist(cl), "[. ]+"))
        unique(setdiff(cl[nzchar(cl)], "gt_row_group_first"))
      })

      rows <- c(rows, lapply(row_classes, function(cl) list(section = section, classes = cl)))
      cells <- c(cells, list(layout))
      offset <- max(layout$bottom)
    }
  }

  cells <- vctrs::vec_rbind(!!!cells)

  # Fill grid positions that no cell covers with empty cells, so that every
  # list-table row has a cell for every column
  n_cols <- get_effective_number_of_columns(data = data)
  covered <- matrix(FALSE, nrow = offset, ncol = n_cols)
  for (i in seq_len(nrow(cells))) {
    covered[cells$top[i]:cells$bottom[i], cells$left[i]:cells$right[i]] <- TRUE
  }
  holes <- which(!covered, arr.ind = TRUE)
  if (nrow(holes) > 0) {
    filler <- vctrs::data_frame(
      left = holes[, "col"], right = holes[, "col"],
      top = holes[, "row"], bottom = holes[, "row"],
      label = "",
      classes = rep(list(character(0)), nrow(holes)),
      style = NA_character_,
      name = "empty",
      section = vapply(holes[, "row"], function(r) rows[[r]]$section, character(1)),
      element = "td"
    )
    cells <- vctrs::vec_rbind(cells, filler)
  }

  cells <- cells[order(cells$top, cells$left), , drop = FALSE]
  attr(cells, "rows") <- rows
  cells
}


# Computed styles ----------------------------------------------------------------

#' Compute the inline CSS of every element of the layout
#'
#' @return A list with `table` (a string), `rows` (one string per table row)
#'   and `cells` (one string per layout row), `NA` where there is no style.
#' @noRd
qmd_computed_styles <- function(data, layout, id, table_style) {

  rows <- attr(layout, "rows")

  css <- compile_scss(data = data, id = id)

  # As in `as_raw_html(inline_css = TRUE)`: drop the `html {}` rule and set
  # the font family on the table
  font_vec <- unique(dt_options_get_value(data = data, option = "table_font_names"))
  font_family_attr <- as_css_font_family_attr(font_vec = font_vec)
  css <- gsub("html \\{.*?\\}", "", css)
  css <- gsub(
    ".gt_table {\n",
    paste0(".gt_table { \n  ", font_family_attr, "\n"),
    css,
    fixed = TRUE
  )

  attr_str <- function(name, value) {
    if (length(value) == 0 || all(is.na(value)) || !nzchar(paste(value, collapse = " "))) {
      return("")
    }
    paste0(" ", name, "=\"", htmltools::htmlEscape(paste(value, collapse = " "), attribute = TRUE), "\"")
  }

  html <- character(0)
  section <- ""

  for (r in seq_along(rows)) {
    if (rows[[r]]$section != section) {
      if (nzchar(section)) {
        html <- c(html, paste0("</", qmd_section_tag(section), ">"))
      }
      section <- rows[[r]]$section
      html <- c(
        html,
        paste0(
          "<", qmd_section_tag(section),
          if (section == "body") " class=\"gt_table_body\"" else "",
          ">"
        )
      )
    }
    html <- c(html, paste0("<tr", attr_str("class", rows[[r]]$classes), " data-gt-r=\"", r, "\">"))
    in_row <- which(layout$top == r)
    for (k in in_row) {
      span <- ""
      if (layout$right[k] > layout$left[k]) {
        span <- paste0(span, " colspan=\"", layout$right[k] - layout$left[k] + 1, "\"")
      }
      if (layout$bottom[k] > layout$top[k]) {
        span <- paste0(span, " rowspan=\"", layout$bottom[k] - layout$top[k] + 1, "\"")
      }
      html <- c(
        html,
        paste0(
          "<", layout$element[k], span,
          attr_str("class", layout$classes[[k]]),
          attr_str("style", layout$style[k]),
          " data-gt-k=\"", k, "\"></", layout$element[k], ">"
        )
      )
    }
    html <- c(html, "</tr>")
  }
  if (nzchar(section)) {
    html <- c(html, paste0("</", qmd_section_tag(section), ">"))
  }

  html <- paste0(
    "<html><head></head><body>",
    "<div id=\"", id, "\"><style>", css, "</style>",
    "<table class=\"gt_table\"", attr_str("style", table_style), " data-gt-t=\"1\">",
    paste(html, collapse = ""),
    "</table></div></body></html>"
  )

  inlined <- juicyjuice::css_inline(html = html)
  doc <- xml2::read_html(inlined)

  style_of <- function(xpath) {
    node <- xml2::xml_find_first(doc, xpath)
    if (inherits(node, "xml_missing")) {
      return(NA_character_)
    }
    style <- xml2::xml_attr(node, "style")
    if (is.na(style) || !nzchar(trimws(style))) NA_character_ else trimws(style)
  }

  cell_nodes <- xml2::xml_find_all(doc, "//*[@data-gt-k]")
  cell_styles <- rep(NA_character_, nrow(layout))
  keys <- as.integer(xml2::xml_attr(cell_nodes, "data-gt-k"))
  styles <- xml2::xml_attr(cell_nodes, "style")
  styles[!is.na(styles)] <- trimws(styles[!is.na(styles)])
  styles[!is.na(styles) & !nzchar(styles)] <- NA_character_
  cell_styles[keys] <- styles

  row_nodes <- xml2::xml_find_all(doc, "//tr[@data-gt-r]")
  row_styles <- rep(NA_character_, length(rows))
  rkeys <- as.integer(xml2::xml_attr(row_nodes, "data-gt-r"))
  rstyles <- xml2::xml_attr(row_nodes, "style")
  rstyles[!is.na(rstyles)] <- trimws(rstyles[!is.na(rstyles)])
  rstyles[!is.na(rstyles) & !nzchar(rstyles)] <- NA_character_
  row_styles[rkeys] <- rstyles

  list(
    table = style_of("//table[@data-gt-t]"),
    rows = row_styles,
    cells = cell_styles
  )
}

qmd_section_tag <- function(section) {
  switch(section, head = "thead", body = "tbody", foot = "tfoot")
}


# Serializer ---------------------------------------------------------------------

#' Write a `{...}` attribute block: id, then classes, then key-value pairs
#'
#' @noRd
qmd_attr <- function(id = NULL, classes = character(0), kvs = list()) {

  parts <- character(0)

  if (!is.null(id) && !is.na(id) && nzchar(id)) {
    if (grepl("^[A-Za-z0-9._-]+$", id)) {
      parts <- c(parts, paste0("#", id))
    } else {
      kvs <- c(list(id = id), kvs)
    }
  }

  classes <- classes[!is.na(classes) & nzchar(classes)]
  if (length(classes) > 0) {
    parts <- c(parts, paste0(".", classes))
  }

  for (key in names(kvs)) {
    value <- kvs[[key]]
    if (is.null(value) || is.na(value)) next
    value <- gsub("\\", "\\\\", value, fixed = TRUE)
    value <- gsub("\"", "\\\"", value, fixed = TRUE)
    value <- gsub("[\r\n]+", " ", value)
    parts <- c(parts, paste0(key, "=\"", value, "\""))
  }

  if (length(parts) == 0) {
    return("")
  }

  paste0("{", paste(parts, collapse = " "), "}")
}

#' The `align` letter for a cell, or `NULL`
#'
#' Quarto's Typst writer appends a cell's alignment to the alignment that
#' Quarto's CSS filter derives from `text-align` (it translates only `start`,
#' `end` and `center`). A cell whose computed style has one of those must not
#' also carry `align`, or Typst gets `center + center` and fails.
#'
#' @noRd
qmd_cell_align <- function(classes, style) {

  align <- NULL
  if ("gt_left" %in% classes) align <- "l"
  if ("gt_right" %in% classes) align <- "r"
  if ("gt_center" %in% classes) align <- "c"

  if (!is.null(align) && !is.na(style) &&
      grepl("text-align:\\s*(start|end|center)\\b", style)) {
    return(NULL)
  }

  align
}

#' Indent all but the first line of a cell's content
#'
#' @noRd
qmd_indent_content <- function(text, indent) {
  lines <- strsplit(text, "\n", fixed = TRUE)[[1]]
  if (length(lines) <= 1) {
    return(text)
  }
  rest <- lines[-1]
  rest[nzchar(rest)] <- paste0(strrep(" ", indent), rest[nzchar(rest)])
  paste(c(lines[1], rest), collapse = "\n")
}

#' Render a gt table as a Quarto 2 list-table
#'
#' @return A single string of markdown.
#' @noRd
render_as_qmd <- function(data, id = NULL) {

  table_id <- dt_options_get_value(data = data, option = "table_id")

  if (is.null(id)) {
    id <- if (is.na(table_id)) random_id() else table_id
  }

  data <- build_data(data = data, context = "qmd")
  data <- add_css_styles(data = data)

  layout <- qmd_layout(data = data)
  rows <- attr(layout, "rows")

  table_style <- get_table_defs(data = data)$table_style

  styles <- qmd_computed_styles(
    data = data,
    layout = layout,
    id = id,
    table_style = table_style
  )

  # Column alignments, stub first
  col_align <- c(
    dt_boxhead_get_alignments_in_stub(data = data),
    dt_boxhead_get_vars_align_default(data = data)
  )
  col_align <- unname(c(left = "l", right = "r", center = "c")[col_align])
  col_align[is.na(col_align)] <- "d"

  n_head <- sum(vapply(rows, function(r) r$section == "head", logical(1)))
  stub_layout <- get_stub_layout(data = data)
  n_stub <- if ("rowname" %in% stub_layout) length(stub_layout) else 0L

  table_kvs <- list(
    `header-rows` = as.character(n_head),
    `header-cols` = if (n_stub > 0) as.character(n_stub) else NULL,
    aligns = paste(col_align, collapse = ","),
    style = styles$table
  )

  # Container `<div>` options, as in `as.tags.gt_tbl()`
  container_style <- htmltools::css(
    `padding-left` = dt_options_get_value(data, option = "container_padding_x"),
    `padding-right` = dt_options_get_value(data, option = "container_padding_x"),
    `padding-top` = dt_options_get_value(data, option = "container_padding_y"),
    `padding-bottom` = dt_options_get_value(data, option = "container_padding_y"),
    `overflow-x` = dt_options_get_value(data, option = "container_overflow_x"),
    `overflow-y` = dt_options_get_value(data, option = "container_overflow_y"),
    width = dt_options_get_value(data, option = "container_width"),
    height = dt_options_get_value(data, option = "container_height")
  )

  out <- c(
    paste0("::: ", qmd_attr(id = id, kvs = list(style = container_style))),
    "",
    paste0("::: ", qmd_attr(classes = c("list-table", "gt_table"), kvs = table_kvs)),
    ""
  )

  # Caption
  table_caption <- dt_options_get_value(data = data, option = "table_caption")
  if (!all(is.na(table_caption))) {
    caption <- qmd_escape(process_text(table_caption, context = "qmd"))
    out <- c(out, caption, "")
  }

  # Rows
  for (r in seq_along(rows)) {

    row_attr <- qmd_attr(
      classes = rows[[r]]$classes,
      kvs = list(style = styles$rows[r])
    )

    first <- TRUE
    if (nzchar(row_attr)) {
      out <- c(out, paste0("- []", row_attr))
      first <- FALSE
    }

    for (k in which(layout$top == r)) {

      classes <- layout$classes[[k]]
      style <- styles$cells[k]

      kvs <- list()
      if (layout$right[k] > layout$left[k]) {
        kvs$colspan <- as.character(layout$right[k] - layout$left[k] + 1)
      }
      if (layout$bottom[k] > layout$top[k]) {
        kvs$rowspan <- as.character(layout$bottom[k] - layout$top[k] + 1)
      }
      kvs$align <- qmd_cell_align(classes, style)
      kvs$style <- style

      cell_attr <- qmd_attr(classes = classes, kvs = kvs)
      # As in gt's HTML (where htmltools prints `NA` in a tag as "NA")
      label <- layout$label[k]
      if (is.na(label)) label <- "NA"
      content <- qmd_escape(label)
      content <- qmd_indent_content(content, indent = 4)

      text <- trimws(paste0(if (nzchar(cell_attr)) paste0("[]", cell_attr) else "", " ", content))

      prefix <- if (first) "- - " else "  - "
      first <- FALSE
      out <- c(out, sub("\\s+$", "", paste0(prefix, text)))
    }
  }

  out <- c(out, ":::", "", ":::")
  paste(out, collapse = "\n")
}

#' Escape text for use inside `^...^` or `~...~`
#'
#' Spaces must be escaped inside superscripts and subscripts.
#'
#' @noRd
qmd_escape_script <- function(x) {
  x <- qmd_escape(x)
  gsub(" ", "\\ ", x, fixed = TRUE)
}

#' Decode HTML character references to characters
#'
#' @noRd
qmd_decode_entities <- function(x) {
  if (length(x) == 0 || all(is.na(x)) || !any(grepl("&", x, fixed = TRUE))) {
    return(x)
  }
  vapply(
    x, FUN.VALUE = character(1), USE.NAMES = FALSE,
    function(s) {
      if (is.na(s) || !grepl("&", s, fixed = TRUE)) {
        return(s)
      }
      s <- gsub("<", "&lt;", s, fixed = TRUE)
      xml2::xml_text(xml2::read_html(paste0("<p>", s, "</p>")))
    }
  )
}
