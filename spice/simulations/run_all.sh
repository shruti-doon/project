#!/usr/bin/env bash
# Schematic (pre-layout) SPICE runs. Post-layout runs live in ../../magic/.
set -euo pipefail

cd "$(dirname "$0")"
for deck in \
  sim_cla4_crit \
  sim_cla4_top_1ghz \
  sim_dff_characterization \
  sim_simd_comparison \
  sim_simd_power
do
  ngspice -b "$deck.sp" > "$deck.run.log" 2>&1
done

# DFF tcq / setup / hold with the 10 % clock-to-Q push-out criterion.
python3 dff_timing.py ../subcircuits/standard_cells.sp \
  --label "Schematic DFF (standard_cells.sp)" --out dff_schematic_timing.txt
# Schematic CLA + hand-estimated lumped wire loads (not an extracted layout).
python3 characterize_lumped_cla4.py
# Transistor-level functional checks: CLA (512 vectors), carry gate, SIMD top.
python3 check_schematic_functional.py
