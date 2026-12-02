#!/usr/bin/env bash
set -euo pipefail

magic_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$magic_dir/.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
sed 's/ nfet / CMOSN /g; s/ pfet / CMOSP /g' \
  "$magic_dir/extracted/simd_cla_8bit_layout_extracted.sp" \
  > "$tmp_dir/simd_models.sp"
python3 - "$repo_root" "$tmp_dir" <<'PY'
import sys
from pathlib import Path

repo, tmp = map(Path, sys.argv[1:])
# Explicit boundary cases plus deterministic coverage across both modes.
vectors = [
    (0x0f, 0x01, 0, 0), (0x0f, 0x01, 0, 1),
    (0x0f, 0x00, 1, 0), (0x0f, 0x00, 1, 1),
    (0xff, 0x00, 1, 0), (0xff, 0x00, 1, 1),
    (0x55, 0xaa, 0, 0), (0x55, 0xaa, 0, 1),
    (0x00, 0xff, 1, 0), (0x00, 0xff, 1, 1),
]
for mode in range(2):
    for a, b, cin in [(0, 0, 0), (0x13, 0x2d, 1), (0x7e, 0x81, 0), (0xe7, 0x39, 1)]:
        vectors.append((a, b, cin, mode))
lines = [f".include {repo/'spice/models/TSMC_180nm.txt'}",
         f".include {tmp/'simd_models.sp'}", "VDD vdd 0 1.8"]
for prefix, getbit in [("a", lambda a,b,c,m,i:(a>>i)&1),
                       ("b", lambda a,b,c,m,i:(b>>i)&1)]:
    for i in range(8):
        pts=[]
        for k,v in enumerate(vectors):
            val=1.8 if getbit(*v,i) else 0.0
            pts.extend((f"{2*k}n",f"{val:g}",f"{2*k+1.9:g}n",f"{val:g}"))
        lines.append(f"V{prefix.upper()}{i} {prefix}{i} 0 PWL("+" ".join(pts)+")")
for name, getter in [("cin", lambda a,b,c,m:c), ("simd_mode", lambda a,b,c,m:m)]:
    pts=[]
    for k,v in enumerate(vectors):
        val=1.8 if getter(*v) else 0.0
        pts.extend((f"{2*k}n",f"{val:g}",f"{2*k+1.9:g}n",f"{val:g}"))
    lines.append(f"V{name.upper()} {name} 0 PWL("+" ".join(pts)+")")
lines.append("XTOP a0 a1 a2 a3 a4 a5 a6 a7 b0 b1 b2 b3 b4 b5 b6 b7 cin simd_mode s0 s1 s2 s3 s4 s5 s6 s7 cout vdd 0 simd_cla_8bit_layout")
for i in range(8): lines.append(f"CLOAD{i} s{i} 0 10f")
lines += ["CLOADC cout 0 10f", f".tran 10p {2*len(vectors)}n"]
for k in range(len(vectors)):
    t=f"{2*k+1.5:g}n"
    for i in range(8): lines.append(f".measure tran ms{i}_{k} find v(s{i}) at={t}")
    lines.append(f".measure tran mc_{k} find v(cout) at={t}")
lines.append(".end")
(tmp/"check.sp").write_text("\n".join(lines)+"\n")
expected=[]
for a,b,cin,mode in vectors:
    lo=a&15; hi=(a>>4)&15; blo=b&15; bhi=(b>>4)&15
    low=lo+blo+cin
    high=hi+bhi+((low>>4) if not mode else 0)
    total=(low&15) | ((high&15)<<4)
    expected.append((total, high>>4))
(tmp/"expected.txt").write_text("\n".join(f"{s:08b} {c}" for s,c in expected)+"\n")
PY
ngspice -b "$tmp_dir/check.sp" > "$tmp_dir/ngspice.log" 2>&1
python3 - "$tmp_dir" <<'PY'
import re,sys
from pathlib import Path
tmp=Path(sys.argv[1]); expected=(tmp/"expected.txt").read_text().splitlines()
meas={n:float(v) for n,v in re.findall(r"^([a-zA-Z0-9_]+)\s*=\s*([-+0-9.eE]+)", (tmp/"ngspice.log").read_text(), re.M)}
bad=[]
for k,line in enumerate(expected):
    bits,cout=line.split()
    for i in range(8):
        n=f"ms{i}_{k}"; x=meas.get(n)
        if x is None or (x>0.9)!=(bits[7-i]=="1"): bad.append((n,bits[7-i],x))
    n=f"mc_{k}"; x=meas.get(n)
    if x is None or (x>0.9)!=(cout=="1"): bad.append((n,cout,x))
if bad:
    print("Extracted SIMD failures (measurement, expected, measured):", *bad[:25], sep="\n")
    print((tmp/"ngspice.log").read_text()[-3000:]); raise SystemExit(1)
print(f"PASS: freshly extracted MAGIC SIMD matched all {len(expected)} input vectors")
PY
