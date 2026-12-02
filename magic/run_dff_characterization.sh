#!/usr/bin/env bash
# Extract the MAGIC DFF with wiring capacitance and measure tcq/setup/hold.
# Writes magic/extracted/dff_characterization.txt (read by
# run_registered_characterization.sh and run_simd_postlayout_characterization.sh).
set -euo pipefail

magic_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$magic_dir/.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
cp "$magic_dir"/cells/*.mag "$tmp_dir/"
(
  cd "$tmp_dir"
  printf 'extract all\next2spice lvs\next2spice\nquit -noprompt\n' |
    magic -dnull -nocons -T "$magic_dir/SCN6M_DEEP.09.tech27" dff.mag > magic.log 2>&1
)
python3 "$magic_dir/add_extracted_caps.py" "$tmp_dir/dff.spice" "$tmp_dir/dff.ext" \
  "$tmp_dir/dff_extcap.spice"
python3 "$repo_root/spice/simulations/dff_timing.py" "$tmp_dir/dff_extcap.spice" \
  --extracted --label "Post-layout DFF (MAGIC extracted, wiring C included, no wire R)" \
  --out "$magic_dir/extracted/dff_characterization.txt"
