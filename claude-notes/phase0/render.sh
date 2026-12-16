#!/usr/bin/env bash
# Phase 0: render every corpus table with Quarto 1 (`quarto`) and q2, to
# HTML and Typst, and record the exit status and wall time of each run.
#
#   render.sh <out-dir> [entry ...]
#
# Set R_LIBS to a library holding the gt build under test. TOOLS selects the
# routes (default "q1 q2"); "q2lt" is q2 with gt's list-table output
# (`options(gt.quarto_list_table = TRUE)`). Each entry gets
# <out-dir>/<tool>/<entry>/ with the .qmd, its outputs and render.log;
# <out-dir>/results.tsv collects one row per (entry, tool, format).

set -u
here="$(cd "$(dirname "$0")" && pwd)"
out="$1"; shift
mkdir -p "$out"
entries=("$@")
if [ ${#entries[@]} -eq 0 ]; then
  entries=($(Rscript -e "suppressMessages(source('$here/corpus.R')); cat(names(corpus), sep='\n')"))
fi

results="$out/results.tsv"
[ -f "$results" ] || printf 'entry\ttool\tformat\texit\tseconds\n' > "$results"

for entry in "${entries[@]}"; do
  for tool in ${TOOLS:-q1 q2}; do
    dir="$out/$tool/$entry"
    mkdir -p "$dir"
    cat > "$dir/doc.qmd" <<EOF
---
title: "$entry"
format:
  html: default
  typst:
    keep-typ: true
---

\`\`\`{r}
#| echo: false
suppressMessages(source("$here/corpus.R"))
options(gt.quarto_list_table = $( [ "$tool" = q2lt ] && echo TRUE || echo FALSE ))
corpus[["$entry"]]()
\`\`\`

\`\`\`{r}
#| echo: false
#| results: asis
cat("<!-- gt-version:", as.character(packageVersion("gt")), "-->\\n")
\`\`\`
EOF
    for fmt in html typst; do
      if [ "$tool" = q1 ]; then cmd=(quarto render doc.qmd --to "$fmt"); else cmd=(q2 render doc.qmd --to "$fmt"); fi
      start=$(date +%s)
      (cd "$dir" && "${cmd[@]}") > "$dir/render-$fmt.log" 2>&1
      status=$?
      end=$(date +%s)
      printf '%s\t%s\t%s\t%s\t%s\n' "$entry" "$tool" "$fmt" "$status" "$((end - start))" >> "$results"
    done
  done
done
