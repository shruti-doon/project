#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
build_dir="$(mktemp -d)"
trap 'rm -rf "$build_dir"' EXIT
cd "$repo_root"

iverilog -g2012 -o "$build_dir/cla" \
  verilog/cla_4bit.v verilog/tb/tb_cla_4bit.v
vvp "$build_dir/cla"

iverilog -g2012 -o "$build_dir/cla_top" \
  verilog/cla_4bit.v verilog/cla_4bit_top.v verilog/tb/tb_cla_4bit_top.v
vvp "$build_dir/cla_top"

iverilog -g2012 -o "$build_dir/simd" \
  verilog/cla_4bit.v verilog/carry_gating_cell.v verilog/simd_cla_8bit.v \
  verilog/tb/tb_simd_exhaustive.v
vvp "$build_dir/simd"

iverilog -g2012 -o "$build_dir/simd_directed" \
  verilog/cla_4bit.v verilog/carry_gating_cell.v verilog/simd_cla_8bit.v \
  verilog/tb/tb_simd_cla_8bit.v
vvp "$build_dir/simd_directed" | grep -E 'PASS|FAIL' | tail -3
