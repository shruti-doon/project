#!/usr/bin/env bash
# Write the three VCD files used by the GTKWave figures into verilog/.
set -euo pipefail
cd "$(dirname "$0")"
b="$(mktemp -d)"; trap 'rm -rf "$b"' EXIT
iverilog -g2012 -o "$b/cla"  cla_4bit.v tb/tb_cla_4bit.v && vvp "$b/cla" | grep -E 'SUCCESS|FAIL'
iverilog -g2012 -o "$b/top"  cla_4bit.v cla_4bit_top.v tb/tb_cla_4bit_top.v && vvp "$b/top" | grep -E 'PASS|FAIL'
iverilog -g2012 -o "$b/simd" cla_4bit.v carry_gating_cell.v simd_cla_8bit.v tb/tb_simd_cla_8bit.v && vvp "$b/simd" | grep -E 'ALL|FAIL'
ls -1 tb_cla_4bit.vcd tb_cla_4bit_top.vcd tb_simd_cla_8bit.vcd
