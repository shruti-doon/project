#!/usr/bin/env bash
# Run every MAGIC check. Add --characterize for the (slow, ~25 min) post-layout
# timing/power characterizations.
set -euo pipefail
cd "$(dirname "$0")"
python3 build_block_layouts.py
bash run_drc.sh
python3 lvs_audit.py
bash run_extract.sh
bash run_dff_check.sh
bash run_cla4_check.sh
bash run_cla4_registered_check.sh
bash run_simd_check.sh
python3 run_block_comparison.py
if [[ "${1:-}" == "--characterize" ]]; then
  bash run_dff_characterization.sh
  bash run_simd_postlayout_characterization.sh
  bash run_registered_characterization.sh
fi
echo "ALL MAGIC CHECKS PASSED"
