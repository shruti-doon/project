#!/usr/bin/env bash
set -euo pipefail

magic_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$magic_dir/.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
dff_file="$magic_dir/extracted/dff_characterization.txt"
[[ -f "$dff_file" ]] || bash "$magic_dir/run_dff_characterization.sh"
cp "$magic_dir"/cells/*.mag "$tmp_dir/"

for cell in simd_baseline_8bit_flat simd_cla_8bit_layout; do
  (cd "$tmp_dir" && printf 'extract all\next2spice lvs\next2spice\nquit -noprompt\n' |
    magic -dnull -nocons -T "$magic_dir/SCN6M_DEEP.09.tech27" "$cell.mag" >"$cell.magic.log" 2>&1)
  python3 "$magic_dir/add_extracted_caps.py" "$tmp_dir/$cell.spice" "$tmp_dir/$cell.ext" "$tmp_dir/${cell}_extcap.spice"
done
python3 - "$repo_root" "$tmp_dir" "$dff_file" <<'PY'
import re, subprocess, sys
from pathlib import Path

repo,tmp,dff_file=map(Path,sys.argv[1:])
dff=dict(re.findall(r"WORST (\w+)\s*=\s*([-0-9.]+) ps",dff_file.read_text()))
tcq,setup,hold=(float(dff[k])*1e-12 for k in ("tcq","setup","hold"))
names=["simd_baseline_8bit_flat","simd_cla_8bit_layout"]
blocks=[]
for name in names:
    source=(tmp/f"{name}_extcap.spice").read_text()
    source=re.sub(r"(?im)^\.global[^\n]*\n", "", source)
    source=re.sub(r"(?im)^\*[^\n]*\n", "", source)
    source=re.sub(r"\bnfet\b", "CMOSN", source, flags=re.I)
    source=re.sub(r"\bpfet\b", "CMOSP", source, flags=re.I)
    found=re.finditer(r"(?ims)^\.subckt\s+(\S+).*?^\.ends[^\n]*",source)
    for match in found:
        block=match.group(0)
        subname=match.group(1).lower()
        if subname=="nand2":
            if not any(x.lower().startswith(".subckt nand2 ") for x in blocks): blocks.append(block)
        else: blocks.append(block)
(tmp/"flat_models.sp").write_text("\n".join(blocks)+"\n")

outputs=[*(f"s{i}" for i in range(8)),"cout"]
def ports(prefix,mode=None):
    items=[*(f"a{i}" for i in range(8)),*(f"b{i}" for i in range(8)),"cin"]
    if mode is not None: items.append(mode)
    items += [f"{prefix}_{x}" for x in outputs]
    items += [f"vdd_{prefix}","0"]
    return " ".join(items)

def common_sources(tstop):
    out=["* Flat MAGIC extracted SIMD comparison",f".include {repo/'spice/models/TSMC_180nm.txt'}",f".include {tmp/'flat_models.sp'}",
         ".subckt inv_load in out vdd gnd", "MP out in vdd vdd CMOSP W=1.8u L=0.18u",
         "MN out in gnd gnd CMOSN W=0.9u L=0.18u", ".ends inv_load"]
    for i in range(8): out.append(f"VA{i} a{i} 0 {'1.8' if i else '1.8'}")
    for i in range(8): out.append(f"VB{i} b{i} 0 0")
    out += [f"VDDbase vdd_base 0 1.8", "VDDsimd vdd_simd 0 1.8", "VDDsimd1 vdd_simd1 0 1.8",
            "VMODE simd_mode 0 0", "VMODE1 simd_mode1 0 1.8",
            "VCIN cin 0 PULSE(0 1.8 2n 0.05n 0.05n 3n 8n)"]
    return out

def add_instances(deck):
    deck += ["XBASE "+ports("base")+" simd_baseline_8bit_flat",
             "XSIMD0 "+ports("simd", "simd_mode")+" simd_cla_8bit_layout",
             "XSIMD1 "+ports("simd1", "simd_mode1")+" simd_cla_8bit_layout"]
    for prefix,supply in (("base","vdd_base"),("simd","vdd_simd"),("simd1","vdd_simd1")):
        for bit in range(8): deck.append(f"XL_{prefix}_{bit} {prefix}_s{bit} load_{prefix}_{bit} {supply} 0 inv_load")
        deck.append(f"XL_{prefix}_cout {prefix}_cout load_{prefix}_cout {supply} 0 inv_load")

def measure(deck, tag, prefix, outputs_to_check):
    for out,edge in outputs_to_check:
        deck.append(f".measure tran {tag}_{out} trig v(cin) val=0.9 rise=1 targ v({prefix}_{out}) val=0.9 {edge}=1")

delay=common_sources("5n")
delay=[x for x in delay if not x.startswith("VB4 ")]
delay.append("VB4 b4 0 PULSE(0 1.8 6n 0.05n 0.05n 4n 12n)")
add_instances(delay)
delay += [".tran 5p 9n"]
measure(delay,"base","base",[(f"s{i}","fall") for i in range(8)]+[("cout","rise")])
measure(delay,"simd0","simd",[(f"s{i}","fall") for i in range(8)]+[("cout","rise")])
measure(delay,"simd1","simd1",[(f"s{i}","fall") for i in range(4)])
for tag,prefix in (("base","base"),("simd0","simd"),("simd1","simd1")):
    delay.append(f".measure tran {tag}_b4_s7 trig v(b4) val=0.9 rise=1 targ v({prefix}_s7) val=0.9 fall=1 td=5.5n")
delay.append(".end")
(tmp/"delay.sp").write_text("\n".join(delay)+"\n")
r=subprocess.run(["ngspice","-b",str(tmp/"delay.sp")],text=True,capture_output=True)
if r.returncode: raise SystemExit(f"ngspice delay simulation failed:\n{r.stdout}\n{r.stderr}")
log=r.stdout+r.stderr
vals={k.lower():float(v) for k,v in re.findall(r"^\s*((?:base|simd0|simd1)_[a-z0-9_]+)\s*=\s*([-+0-9.eE]+)",log,re.M|re.I)}
for req in ("base_s7","simd0_s7","simd1_s3","base_b4_s7","simd0_b4_s7","simd1_b4_s7"):
    if req not in vals: raise SystemExit(f"Missing expected delay {req}; ngspice output:\n{log[-3000:]}")
worst_base=max((v for k,v in vals.items() if k.startswith("base_")))
worst_simd0=max((v for k,v in vals.items() if k.startswith("simd0_")))
worst_simd1=max((v for k,v in vals.items() if k.startswith("simd1_")))
# fmax: the adder is assumed to sit between the same post-layout DFFs as Part I,
# Tclk = tcq + tpd,worst + tsetup + max(thold,0). The slowest of the three
# circuits sets one common clock so all see identical switching activity.
common_tpd=max(worst_base,worst_simd0,worst_simd1)
period=tcq+common_tpd+setup+max(hold,0.0)
frequency=1/period
start=2*period; end=start+10*period

power=common_sources(f"{end*1e9:g}n")
power=[x for x in power if not x.startswith("VCIN ")]
# Cin changes once per clock cycle (rises in odd cycles, falls in even ones), so every
# transition settles before the next edge: 10 cycles = 5 rising + 5 falling Cin edges.
power.append(f"VCIN cin 0 PULSE(0 1.8 {period*1e9:g}n 0.05n 0.05n {period*1e9-0.05:g}n {2*period*1e9:g}n)")
add_instances(power)
power += [f".tran 5p {end*1e9:g}n", ".control", "run",
          f"meas tran ib avg i(VDDbase) from={start*1e9:g}ns to={end*1e9:g}ns",
          f"meas tran is avg i(VDDsimd) from={start*1e9:g}ns to={end*1e9:g}ns",
          f"meas tran is1 avg i(VDDsimd1) from={start*1e9:g}ns to={end*1e9:g}ns",
          "let pb = -ib*1.8", "let ps = -is*1.8", "let ps1 = -is1*1.8",
          "print ib is is1 pb ps ps1", ".endc", ".end"]
(tmp/"power.sp").write_text("\n".join(power)+"\n")
r=subprocess.run(["ngspice","-b",str(tmp/"power.sp")],text=True,capture_output=True)
if r.returncode: raise SystemExit(f"ngspice power simulation failed:\n{r.stdout}\n{r.stderr}")
plog=r.stdout+r.stderr
pm={k.lower():float(v) for k,v in re.findall(r"^\s*(ib|is|is1|pb|ps|ps1)\s*=\s*([-+0-9.eE]+)",plog,re.M|re.I)}
if "pb" not in pm or "ps" not in pm or "ps1" not in pm: raise SystemExit(f"Missing power metrics:\n{plog[-3000:]}")
pb,ps,ps1=abs(pm["pb"]),abs(pm["ps"]),abs(pm["ps1"])
power_penalty=(ps-pb)/pb*100
# Spec II.4(a)/(c): EDP uses the Cin,0 -> S7 critical delay (mode 1: its own worst path).
tb_s7,ts_s7=vals["base_s7"],vals["simd0_s7"]
delay_penalty=(ts_s7-tb_s7)/tb_s7*100
edp_base=pb*tb_s7**2; edp_simd=ps*ts_s7**2
edp_simd1=ps1*worst_simd1**2
caps=[]
for name in names:
    ext=(tmp/f"{name}.ext").read_text()
    caps.append(sum(1 for a,b,val in re.findall(r'^cap "([^"]+)" "([^"]+)" ([-+0-9.eE]+)$',ext,re.M)
                   if "/" not in a and "/" not in b and float(val)>0))

ps_=lambda x:f"{x*1e12:.1f} ps"
out=["SIMD 8-bit CLA post-layout comparison (Part II)",
     "Netlists: fresh MAGIC extraction + wiring ground and coupling capacitance; no wire resistance.",
     "Both layouts use NAND2 gates only (baseline 180, SIMD 183 incl. 3-NAND carry gate); 20λ/10λ inverter on all 8 sums and Cout.",
     "",
     "Delays (50 % to 50 %):",
     "  Path                              Baseline     SIMD mode0   SIMD mode1",
     f"  Cin0 rise -> S7 (A=FF,B=00)     {ps_(vals['base_s7']):>12} {ps_(vals['simd0_s7']):>12}   (isolated)",
     f"  Cin0 rise -> Cout               {ps_(vals['base_cout']):>12} {ps_(vals['simd0_cout']):>12}   (isolated)",
     f"  Cin0 rise -> S3                 {ps_(vals['base_s3']):>12} {ps_(vals['simd0_s3']):>12} {ps_(vals['simd1_s3']):>12}",
     f"  B4 rise -> S7 (A=FF,B=10,Cin=0) {ps_(vals['base_b4_s7']):>12} {ps_(vals['simd0_b4_s7']):>12} {ps_(vals['simd1_b4_s7']):>12}",
     f"  Worst measured tpd              {ps_(worst_base):>12} {ps_(worst_simd0):>12} {ps_(worst_simd1):>12}",
     "",
     f"(a) Delay penalty, Cin0 -> S7, mode 0 vs baseline: {(ts_s7-tb_s7)*1e12:.1f} ps ({delay_penalty:.2f} %)",
     "",
     f"Clock for power: Tclk = tcq + tpd,worst + tsetup + max(thold,0) = {ps_(tcq)} + {ps_(common_tpd)} + {ps_(setup)} + {ps_(max(hold,0))}",
     f"               = {ps_(period)}  ->  fmax = {frequency/1e9:.4f} GHz (post-layout DFF values; slowest circuit sets a common clock)",
     "Stimulus: A=FF, B=00, Cin toggles once per cycle (identical for all three); average over 10 cycles.",
     f"(b) Pavg: baseline {pb*1e3:.4f} mW; SIMD mode 0 {ps*1e3:.4f} mW; SIMD mode 1 {ps1*1e3:.4f} mW",
     f"    Power penalty, mode 0 vs baseline: {(ps-pb)*1e6:.2f} uW ({power_penalty:.2f} %)",
     f"(c) EDP = Pavg x tpd^2 (tpd = Cin0 -> S7; mode 1 uses its worst path):",
     f"    baseline {edp_base:.4e} J*s; SIMD mode 0 {edp_simd:.4e} J*s ({(edp_simd/edp_base-1)*100:+.2f} %); SIMD mode 1 {edp_simd1:.4e} J*s",
     f"MAGIC named coupling capacitors: baseline {caps[0]}; SIMD {caps[1]}."]
result=repo/"magic/extracted/simd_postlayout_characterization.txt"
result.write_text("\n".join(out)+"\n")
print(result.read_text(),end="")
PY
