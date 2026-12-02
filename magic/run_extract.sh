#!/usr/bin/env bash
set -euo pipefail

magic_dir="$(cd "$(dirname "$0")" && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
cp "$magic_dir"/cells/*.mag "$tmp_dir/"

(
  cd "$tmp_dir"
  printf 'extract all\next2spice lvs\next2spice\nquit -noprompt\n' |
    magic -dnull -nocons -T "$magic_dir/SCN6M_DEEP.09.tech27" \
      simd_cla_8bit_layout.mag > extract.log 2>&1
)

cp "$tmp_dir"/*.ext "$magic_dir/extracted/"
cp "$tmp_dir/simd_cla_8bit_layout.spice" \
  "$magic_dir/extracted/simd_cla_8bit_layout_extracted.sp"
"$magic_dir/run_nand2_check.sh"
echo "Refreshed MAGIC extraction under magic/extracted/"
echo "The NAND2 cell was freshly extracted and passed its transistor-level truth-table check."
echo "The routed CLA and SIMD layouts are freshly extracted; run run_cla4_check.sh and run_simd_check.sh for transistor-level checks."
