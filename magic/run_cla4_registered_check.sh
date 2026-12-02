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
      cla_4bit_registered_layout.mag > magic.log 2>&1
)
cp "$tmp_dir/cla_4bit_registered_layout.ext" "$magic_dir/extracted/cla_4bit_registered_layout.ext"
cp "$tmp_dir/cla_4bit_registered_layout.spice" \
  "$magic_dir/extracted/cla_4bit_registered_layout_extracted.sp"
python3 "$magic_dir/add_extracted_caps.py" \
  "$tmp_dir/cla_4bit_registered_layout.spice" \
  "$tmp_dir/cla_4bit_registered_layout.ext" \
  "$tmp_dir/cla_4bit_registered_layout_with_extcap.spice"
sed 's/ nfet / CMOSN /g; s/ pfet / CMOSP /g' \
  "$tmp_dir/cla_4bit_registered_layout_with_extcap.spice" > "$tmp_dir/registered_models.sp"
python3 - "$repo_root" "$tmp_dir" <<'PY'
import sys
from pathlib import Path
repo,tmp=map(Path,sys.argv[1:])
vectors=[(1,2,0),(15,1,0),(9,5,1),(0,0,1)]
lines=[f".include {repo/'spice/models/TSMC_180nm.txt'}",
       f".include {tmp/'registered_models.sp'}","VDD vdd 0 1.8",
       "VCLK clk 0 PULSE(0 1.8 0.5n 0.05n 0.05n 1.95n 4n)"]
for prefix,idx in [("a",0),("b",1)]:
    for bit in range(4):
        pts=[]
        for k,v in enumerate(vectors):
            val=1.8 if (v[idx]>>bit)&1 else 0.0
            pts.extend((f"{4*k}n",f"{val:g}",f"{4*k+3.99:g}n",f"{val:g}"))
        lines.append(f"V{prefix.upper()}{bit} {prefix}{bit} 0 PWL("+" ".join(pts)+")")
pts=[]
for k,v in enumerate(vectors):
    val=1.8 if v[2] else 0.0
    pts.extend((f"{4*k}n",f"{val:g}",f"{4*k+3.99:g}n",f"{val:g}"))
lines.append("VCIN cin 0 PWL("+" ".join(pts)+")")
ports=" ".join([*(f"a{i}" for i in range(4)),*(f"b{i}" for i in range(4)),
                 "cin","clk",*(f"s{i}" for i in range(4)),"cout","vdd","0",
                 "cla_4bit_registered_layout"])
lines.append("XDUT "+ports)
lines += [".tran 2p 21n"]
expected=[]
for k,(a,b,c) in enumerate(vectors):
    total=a+b+c; expected.append((total&15,total>>4))
    # sample just before the next clock edge (edge at 4(k+1)+0.5 ns, next at +4 ns)
    t=f"{4*(k+1)+4.2:g}n"
    for bit in range(4): lines.append(f".measure tran s{bit}_{k} find v(s{bit}) at={t}")
    lines.append(f".measure tran co_{k} find v(cout) at={t}")
lines.append(".end")
(tmp/"check.sp").write_text("\n".join(lines)+"\n")
(tmp/"expected.txt").write_text("\n".join(f"{s:04b}{c}" for s,c in expected)+"\n")
PY
ngspice -b "$tmp_dir/check.sp" > "$tmp_dir/ngspice.log" 2>&1
python3 - "$tmp_dir" <<'PY'
import re,sys
from pathlib import Path
tmp=Path(sys.argv[1]); expected=(tmp/"expected.txt").read_text().splitlines()
log=(tmp/"ngspice.log").read_text()
m={n:float(v) for n,v in re.findall(r"^\s*([a-z][a-z0-9_]*)\s*=\s*([-+0-9.eE]+)",log,re.M)}
bad=[]
for k,bits in enumerate(expected):
    for bit in range(4):
        name=f"s{bit}_{k}"; value=m.get(name)
        if value is None or ((value>0.9)!=(bits[3-bit]=="1")): bad.append((name,bits[3-bit],value))
    name=f"co_{k}"; value=m.get(name)
    if value is None or ((value>0.9)!=(bits[4]=="1")): bad.append((name,bits[4],value))
if bad:
    print("Extracted registered CLA mismatches (name, expected, measured):",*bad,sep="\n")
    print(log[-3000:]); raise SystemExit(1)
print(f"PASS: freshly extracted registered MAGIC CLA produced all {len(expected)} pipelined results")
PY
