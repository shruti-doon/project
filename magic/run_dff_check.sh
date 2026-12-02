#!/usr/bin/env bash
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
cp "$tmp_dir/dff.ext" "$magic_dir/extracted/dff.ext"
cp "$tmp_dir/dff.spice" "$magic_dir/extracted/dff_extracted.sp"
sed 's/ nfet / CMOSN /g; s/ pfet / CMOSP /g' "$tmp_dir/dff.spice" > "$tmp_dir/dff_models.sp"
cat > "$tmp_dir/check.sp" <<EOF
.include $repo_root/spice/models/TSMC_180nm.txt
.include $tmp_dir/dff_models.sp
VDD vdd 0 1.8
VCLK clk 0 PULSE(0 1.8 0.5n 0.05n 0.05n 0.45n 1n)
VD d 0 PWL(0n 0 0.9n 0 1n 1.8 1.9n 1.8 2n 0 2.9n 0 3n 1.8 3.9n 1.8 4n 0 8n 0)
XDFF clk d q qb vdd 0 dff
.tran 2p 5n
.measure tran q0 find v(q) at=0.8n
.measure tran q1 find v(q) at=1.8n
.measure tran q2 find v(q) at=2.8n
.measure tran q3 find v(q) at=3.8n
.measure tran qb3 find v(qb) at=3.8n
.end
EOF
ngspice -b "$tmp_dir/check.sp" > "$tmp_dir/ngspice.log" 2>&1
python3 - "$tmp_dir/ngspice.log" <<'PY'
import re, sys
from pathlib import Path
log=Path(sys.argv[1]).read_text()
values={n:float(v) for n,v in re.findall(r"^\s*(q[0-3]|qb3)\s*=\s*([-+0-9.eE]+)",log,re.M)}
expected={"q0":0,"q1":1,"q2":0,"q3":1,"qb3":0}
bad={n:(expected[n],values.get(n)) for n in expected if n not in values or ((values[n]>0.9)!=(expected[n]==1))}
if bad:
    print("Extracted DFF capture failures:",bad)
    print(log[-3000:])
    raise SystemExit(1)
print("PASS: freshly extracted MAGIC DFF captured four rising-edge data values")
for name in expected: print(f"{name}={values[name]:.6g} V")
PY
