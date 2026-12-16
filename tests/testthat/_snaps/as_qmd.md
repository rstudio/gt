# a basic table becomes a list-table

    Code
      cat(qmd_structure(out))
    Output
      ::: {#tbl0 style=...}
      
      ::: {.list-table .gt_table header-rows="3" aligns="l,r,r" style=...}
      
      Caption \$1
      
      - []{.gt_heading style=...}
        - []{.gt_heading .gt_title .gt_font_normal colspan="3" style=...} Title \*x\*
      - []{.gt_heading style=...}
        - []{.gt_bottom_border .gt_heading .gt_subtitle .gt_font_normal colspan="3" style=...} A *markdown* subtitle
      - []{.gt_col_headings style=...}
        - []{.gt_col_heading .gt_columns_bottom_border .gt_left align="l" style=...} char
        - []{.gt_col_heading .gt_columns_bottom_border .gt_right align="r" style=...} num
        - []{.gt_col_heading .gt_columns_bottom_border .gt_right align="r" style=...} currency
      - []{style=...}
        - []{.gt_left .gt_row align="l" style=...} apricot
        - []{.gt_right .gt_row align="r" style=...} 0.1111
        - []{.gt_right .gt_row align="r" style=...} \$49.95
      - []{style=...}
        - []{.gt_left .gt_row align="l" style=...} banana
        - []{.gt_right .gt_row align="r" style=...} 2.2220
        - []{.gt_right .gt_row align="r" style=...} \$17.95
      - []{style=...}
        - []{.gt_left .gt_row align="l" style=...} coconut
        - []{.gt_right .gt_row align="r" style=...} 33.3300
        - []{.gt_right .gt_row align="r" style=...} \$1.39
      :::
      
      :::

