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
    magic -dnull -nocons -T "$magic_dir/SCN6M_DEEP.09.tech27" \
      cla_4bit_layout.mag > magic.log 2>&1
)
cp "$tmp_dir/cla_4bit_layout.ext" "$magic_dir/extracted/cla_4bit_layout.ext"
cp "$tmp_dir/cla_4bit_layout.spice" \
  "$magic_dir/extracted/cla_4bit_layout_extracted.sp"
sed 's/ nfet / CMOSN /g; s/ pfet / CMOSP /g' \
  "$tmp_dir/cla_4bit_layout.spice" > "$tmp_dir/cla_models.sp"

python3 - "$repo_root" "$tmp_dir" <<'PY'
import sys
from pathlib import Path

repo = Path(sys.argv[1])
tmp = Path(sys.argv[2])
vectors = [(a, b, cin) for cin in range(2) for b in range(16) for a in range(16)]
lines = [
    f".include {repo / 'spice/models/TSMC_180nm.txt'}",
    f".include {tmp / 'cla_models.sp'}",
    "VDD vdd 0 1.8",
]
for name, getter in [
    *((f"VA{i}", lambda a, b, cin, i=i: (a >> i) & 1) for i in range(4)),
    *((f"VB{i}", lambda a, b, cin, i=i: (b >> i) & 1) for i in range(4)),
    ("VCIN", lambda a, b, cin: cin),
]:
    points = []
    for k, vector in enumerate(vectors):
        value = 1.8 if getter(*vector) else 0.0
        points.extend(
            (f"{2 * k}n", f"{value:g}", f"{2 * k + 1.9:g}n", f"{value:g}")
        )
    lines.append(f"{name} {name[1:].lower()} 0 PWL(" + " ".join(points) + ")")
lines.append("XCLA a0 a1 a2 a3 b0 b1 b2 b3 cin s0 s1 s2 s3 cout vdd 0 cla_4bit_layout")
for i in range(4):
    lines.append(f"CLOAD{i} s{i} 0 10f")
lines += ["CLOADC cout 0 10f", ".tran 10p 1024n"]
for k in range(len(vectors)):
    time = f"{2 * k + 1.5:g}n"
    for bit in range(4):
        lines.append(f".measure tran ms{bit}_{k} find v(s{bit}) at={time}")
    lines.append(f".measure tran mc_{k} find v(cout) at={time}")
lines.append(".end")
(tmp / "check.sp").write_text("\n".join(lines) + "\n")

expected = []
for a, b, cin in vectors:
    total = a + b + cin
    expected.append(([(total >> bit) & 1 for bit in range(4)], (total >> 4) & 1))
(tmp / "expected.txt").write_text("\n".join(
    "".join(map(str, sums)) + str(cout) for sums, cout in expected
) + "\n")
PY

ngspice -b "$tmp_dir/check.sp" > "$tmp_dir/ngspice.log" 2>&1
python3 - "$tmp_dir" <<'PY'
import re
import sys
from pathlib import Path

tmp = Path(sys.argv[1])
expected = (tmp / "expected.txt").read_text().splitlines()
log = (tmp / "ngspice.log").read_text()
measurements = {
    name: float(value)
    for name, value in re.findall(r"^([a-zA-Z0-9_]+)\s*=\s*([-+0-9.eE]+)", log, re.M)
}
failures = []
for k, bits in enumerate(expected):
    for bit in range(4):
        name = f"ms{bit}_{k}"
        value = measurements.get(name)
        if value is None or (value > 0.9) != (bits[bit] == "1"):
            failures.append((k, name, bits[bit], value))
    name = f"mc_{k}"
    value = measurements.get(name)
    if value is None or (value > 0.9) != (bits[4] == "1"):
        failures.append((k, name, bits[4], value))
if failures:
    print("Extracted CLA failures (vector, signal, expected, measured):")
    print(*failures[:20], sep="\n")
    print(f"Total failures: {len(failures)}")
    print((tmp / "ngspice.log").read_text()[-4000:])
    raise SystemExit(1)
print("PASS: freshly extracted MAGIC CLA matched all 512 input vectors")
PY
