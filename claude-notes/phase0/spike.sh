#!/usr/bin/env bash
# Phase 0 SPIKE (throwaway): render each corpus table as a list-table made
# by spike_html2lt.py from gt's inline-CSS HTML, with q2, to HTML and Typst.
#
#   spike.sh <out-dir> [entry ...]
#
# Writes <out-dir>/lt/<entry>/{gt.html,doc.qmd,doc.html,doc.typ,...} and
# appends rows to <out-dir>/results.tsv with tool "lt". Run analyze.py on
# the same <out-dir> to compare with the q1/q2 baseline rows.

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
  dir="$out/lt/$entry"
  mkdir -p "$dir"
  Rscript -e "suppressMessages(source('$here/corpus.R')); writeLines(as.character(gt::as_raw_html(corpus[['$entry']](), inline_css = TRUE)), '$dir/gt.html')"
  {
    printf -- '---\ntitle: "%s"\nformat:\n  html: default\n  typst:\n    keep-typ: true\n---\n\n' "$entry"
    python3 -I "$here/spike_html2lt.py" < "$dir/gt.html"
  } > "$dir/doc.qmd"
  for fmt in html typst; do
    start=$(date +%s)
    (cd "$dir" && q2 render doc.qmd --to "$fmt") > "$dir/render-$fmt.log" 2>&1
    status=$?
    end=$(date +%s)
    printf '%s\t%s\t%s\t%s\t%s\n' "$entry" "lt" "$fmt" "$status" "$((end - start))" >> "$results"
  done
done
