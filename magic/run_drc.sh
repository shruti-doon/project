#!/usr/bin/env bash
set -euo pipefail

magic_dir="$(cd "$(dirname "$0")" && pwd)"
cell_dir="$magic_dir/cells"
report_dir="$magic_dir/drc_reports"
mkdir -p "$report_dir"

if [[ "${1:-}" == "--all" ]]; then
  layouts=("$cell_dir"/*.mag)
else
  # These are the cells that make up the routed, functionally verified layouts.
  layouts=("$cell_dir/nand2.mag" "$cell_dir/dff.mag" "$cell_dir/pg_block.mag" \
           "$cell_dir/carry_block.mag" "$cell_dir/sum_block.mag" "$cell_dir/carry_gating_cell.mag" \
           "$cell_dir/cla_4bit_layout.mag" \
           "$cell_dir/cla_4bit_registered_layout.mag" "$cell_dir/simd_cla_8bit_layout.mag" \
           "$cell_dir/simd_baseline_8bit_flat.mag")
fi

for layout in "${layouts[@]}"; do
  cell="$(basename "$layout" .mag)"
  log="$report_dir/$cell.log"
  printf 'drc check\ndrc catchup\ndrc count total\nquit -noprompt\n' |
    magic -dnull -nocons -T "$magic_dir/SCN6M_DEEP.09.tech27" "$layout" \
      >"$log" 2>&1
  if ! grep -q 'Total DRC errors found: 0' "$log"; then
    cat "$log"
    echo "DRC failed for $cell" >&2
    exit 1
  fi
  echo "$cell: 0 DRC errors"
done
