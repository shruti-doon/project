#!/usr/bin/env bash
# Post-layout characterization of the full registered 4-bit CLA (Fig. 1(i)).
#   * MAGIC extraction with wiring ground + coupling capacitance (no wire R)
#   * worst-case delay, both Cin edges, measured two ways:
#       tpd,comb : 50 % registered Cin (DFF Q) -> 50 % CLA output   (spec item 9)
#       t_c2out  : 50 % CLK -> 50 % CLA output (adds launching DFF tcq)
#   * Tmin = t_c2out,max + tsetup + max(thold, 0)   (fmax = 1/Tmin)
#   * functional check of the extracted layout at fmax and at 0.85 x Tmin
#   * average power over 10 cycles at fmax, PDP = Pavg x tpd,max
# Requires magic/extracted/dff_characterization.txt (run_dff_characterization.sh).
set -euo pipefail

magic_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$magic_dir/.." && pwd)"
dff_file="$magic_dir/extracted/dff_characterization.txt"
[[ -f "$dff_file" ]] || bash "$magic_dir/run_dff_characterization.sh"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
cp "$magic_dir"/cells/*.mag "$tmp_dir/"
(
  cd "$tmp_dir"
  printf 'extract all\next2spice lvs\next2spice\nquit -noprompt\n' |
    magic -dnull -nocons -T "$magic_dir/SCN6M_DEEP.09.tech27" \
      cla_4bit_registered_layout.mag > magic.log 2>&1
)
cp "$tmp_dir/cla_4bit_registered_layout.ext" \
  "$magic_dir/extracted/cla_4bit_registered_layout.ext"
cp "$tmp_dir/cla_4bit_registered_layout.spice" \
  "$magic_dir/extracted/cla_4bit_registered_layout_extracted.sp"
python3 "$magic_dir/add_extracted_caps.py" \
  "$tmp_dir/cla_4bit_registered_layout.spice" \
  "$tmp_dir/cla_4bit_registered_layout.ext" \
  "$tmp_dir/registered_with_extcap.spice"
sed 's/ nfet / CMOSN /g; s/ pfet / CMOSP /g' \
  "$tmp_dir/registered_with_extcap.spice" > "$tmp_dir/registered_models.sp"
python3 - "$repo_root" "$tmp_dir" "$dff_file" <<'PY'
import re, subprocess, sys
from pathlib import Path
repo, tmp, dff_file = map(Path, sys.argv[1:])

dff = dict(re.findall(r"WORST (\w+)\s*=\s*([-0-9.]+) ps", dff_file.read_text()))
tcq, setup, hold = (float(dff[k]) * 1e-12 for k in ("tcq", "setup", "hold"))

def ngspice(name, lines):
    path = tmp / name
    path.write_text("\n".join(lines) + "\n")
    r = subprocess.run(["ngspice", "-b", str(path)], text=True, capture_output=True)
    log = r.stdout + r.stderr
    if r.returncode:
        raise SystemExit(f"ngspice failed on {name}:\n{log[-3000:]}")
    return {k.lower(): float(v) for k, v in
            re.findall(r"^\s*([a-z][a-z0-9_]*)\s*=\s*([-+0-9.eE]+)", log, re.M | re.I)}

HEADER = [f".include {repo/'spice/models/TSMC_180nm.txt'}",
          f".include {tmp/'registered_models.sp'}",
          ".subckt inv_load in out vdd gnd",
          "MP out in vdd vdd CMOSP W=1.8u L=0.18u",
          "MN out in gnd gnd CMOSN W=0.9u L=0.18u",
          ".ends inv_load", "VDD vdd 0 1.8"]
PORTS = " ".join([*(f"a{i}" for i in range(4)), *(f"b{i}" for i in range(4)),
                  "cin", "clk", *(f"s{i}" for i in range(4)), "cout", "vdd", "0",
                  "cla_4bit_registered_layout"])
OUTS = [*(f"s{i}" for i in range(4)), "cout"]
LOADS = [f"XLOAD_{n} {n} load_{n} vdd 0 inv_load" for n in OUTS]
CLA_OUT = {"s0": "n77", "s1": "n81", "s2": "n85", "s3": "n89", "cout": "n73"}

# ---------------------------------------------------------------- delay ----
# CLK 50 % edges at 2.025, 6.025, 10.025 ns. Cin = 1 is captured at the second
# edge and Cin = 0 at the third, with A = 1111, B = 0000 (worst-case vector).
delay = HEADER + [f"VA{i} a{i} 0 1.8" for i in range(4)] + \
        [f"VB{i} b{i} 0 0" for i in range(4)] + [
        "VCLK clk 0 PULSE(0 1.8 2n 0.05n 0.05n 1.95n 4n)",
        "VCIN cin 0 PULSE(0 1.8 4n 0.05n 0.05n 4n 8n)",
        "XDUT " + PORTS] + LOADS + [".tran 2p 13n"]
names = []
for out in OUTS:
    node = f"XDUT.CLA_{CLA_OUT[out]}"
    # Cin 0->1 makes S fall and Cout rise; Cin 1->0 the opposite.
    e1, e2 = ("rise", "fall") if out == "cout" else ("fall", "rise")
    for edge_in, edge_out, clk_n, td in (("rise", e1, 2, "5n"), ("fall", e2, 3, "9n")):
        tag = f"{out}_{edge_out}"
        names.append(tag)
        delay.append(f".measure tran tp_{tag} trig v(XDUT.r_cin) val=0.9 {edge_in}=1 td={td} "
                     f"targ v({node}) val=0.9 {edge_out}=1 td={td}")
        delay.append(f".measure tran tc_{tag} trig v(clk) val=0.9 rise={clk_n} "
                     f"targ v({node}) val=0.9 {edge_out}=1 td={td}")
delay.append(".end")
vals = ngspice("delay.sp", delay)
missing = [n for n in names if f"tp_{n}" not in vals or f"tc_{n}" not in vals]
if missing:
    raise SystemExit(f"Missing delay measurements: {missing}")
worst = max(names, key=lambda n: vals[f"tp_{n}"])
worst_c = max(names, key=lambda n: vals[f"tc_{n}"])
tpd, tc2out = vals[f"tp_{worst}"], vals[f"tc_{worst_c}"]
T = tc2out + setup + max(hold, 0.0)
fmax = 1 / T

# ----------------------------------------------------- functional check ----
def functional(period):
    """Apply vectors at mid-cycle; check registered outputs one cycle later."""
    # C0-only worst case (spec), then vectors that launch long A/B -> P/G -> carry
    # paths and full-swing sum flips, so the check is not limited to Cin.
    vectors = [(15, 0, 0), (15, 0, 1), (15, 0, 0), (15, 0, 1), (9, 5, 1), (0, 0, 0),
               (15, 15, 1), (10, 5, 0), (15, 0, 1), (15, 0, 0), (7, 8, 1), (15, 0, 0),
               (15, 1, 0), (14, 1, 1), (0, 15, 0), (1, 15, 0), (0, 0, 1), (15, 1, 0)]
    P = period * 1e9
    edge = lambda k: (k + 1) * P          # 50 % of clock edge k
    lines = HEADER + [f"VCLK clk 0 PULSE(0 1.8 {P - 0.025:.6g}n 0.05n 0.05n "
                      f"{P/2 - 0.05:.6g}n {P:.6g}n)"]
    def source(name, bits):
        pts = [f"0 {1.8*bits[0]:g}"]
        for k in range(1, len(bits)):
            t = edge(k) - P / 2
            pts += [f"{t - 0.025:.6g}n {1.8*bits[k-1]:g}", f"{t + 0.025:.6g}n {1.8*bits[k]:g}"]
        return f"V{name} {name} 0 PWL({' '.join(pts)})"
    for i in range(4):
        lines.append(source(f"a{i}", [(v[0] >> i) & 1 for v in vectors]))
        lines.append(source(f"b{i}", [(v[1] >> i) & 1 for v in vectors]))
    lines.append(source("cin", [v[2] for v in vectors]))
    lines += ["XDUT " + PORTS] + LOADS + [f".tran 2p {edge(len(vectors) + 1):.6g}n"]
    expected = {}
    for k, (a, b, c) in enumerate(vectors):
        total = a + b + c
        t = edge(k + 1) + 0.95 * P        # just before the next output update
        for i in range(4):
            lines.append(f".measure tran s{i}_{k} find v(s{i}) at={t:.6g}n")
            expected[f"s{i}_{k}"] = (total >> i) & 1
        lines.append(f".measure tran co_{k} find v(cout) at={t:.6g}n")
        expected[f"co_{k}"] = total >> 4
    lines.append(".end")
    m = ngspice(f"func_{period*1e12:.0f}.sp", lines)
    bad = [n for n, e in expected.items() if n not in m or (m[n] > 0.9) != bool(e)]
    return len(vectors), bad

nvec, bad_est = functional(T)
# Bisect the shortest clock period at which the extracted layout still
# produces every pipelined result (10 ps resolution).
lo, hi = 0.85 * T, T
if not bad_est:
    while not functional(lo)[1]:
        lo, hi = 0.85 * lo, lo
else:
    while functional(hi)[1]:
        lo, hi = hi, 1.15 * hi
while hi - lo > 10e-12:
    mid = (lo + hi) / 2
    lo, hi = (mid, hi) if functional(mid)[1] else (lo, mid)
Tsim = hi
bad_fast = functional(lo)[1]
Top = max(T, Tsim)          # reported operating point: both criteria satisfied
fop = 1 / Top

# ---------------------------------------------------------------- power ----
P = Top * 1e9
power = HEADER + [f"VA{i} a{i} 0 1.8" for i in range(4)] + \
        [f"VB{i} b{i} 0 0" for i in range(4)] + [
        f"VCLK clk 0 PULSE(0 1.8 {P - 0.025:.6g}n 0.05n 0.05n {P/2 - 0.05:.6g}n {P:.6g}n)",
        # Cin toggles once per cycle, switching at mid-cycle (A=F, B=0 worst case).
        f"VCIN cin 0 PULSE(0 1.8 {1.5*P - 0.025:.6g}n 0.05n 0.05n {P - 0.05:.6g}n {2*P:.6g}n)",
        "XDUT " + PORTS] + LOADS + [
        f".tran 2p {13*P:.6g}n", ".control", "run",
        f"meas tran i_avg avg i(VDD) from={3*P:.6g}n to={13*P:.6g}n",
        "let p_avg = -i_avg*1.8", "print p_avg", ".endc", ".end"]
pavg = abs(ngspice("power.sp", power)["p_avg"])

ps = lambda x: f"{x*1e12:.1f} ps"
out = ["Registered 4-bit CLA (Fig. 1(i)) - post-layout characterization",
       "Netlist: fresh MAGIC extraction + wiring ground and coupling capacitance (no wire resistance).",
       "Worst-case vector: A=1111, B=0000, registered Cin toggling; 20λ/10λ inverter on every output.",
       f"Post-layout DFF (from {dff_file.name}): tcq={ps(tcq)}, tsetup={ps(setup)}, thold={ps(hold)}",
       "",
       "Delay per output transition   Cin-reg Q -> out   CLK -> out"]
out += [f"  {n:<26}{ps(vals['tp_'+n]):>16}{ps(vals['tc_'+n]):>14}" for n in names]
out += ["",
        f"Critical path (spec item 9): tpd,max = {ps(tpd)}  ({worst}, C0 -> output)",
        f"Register-to-register: CLK -> slowest output = {ps(tc2out)}  ({worst_c})",
        "",
        "(a) Timing-equation estimate",
        f"    Spec form 1/(tpd,max + tsetup + thold) with tpd,max taken CLK -> output (includes tcq),",
        f"    thold clamped at 0 (a negative hold does not shorten the cycle; shortest path > thold):",
        f"    Tmin = {ps(tc2out)} + {ps(setup)} + {ps(max(hold,0))} = {ps(T)}  ->  {fmax/1e9:.4f} GHz",
        f"    Extracted layout at this period: " + ("PASS" if not bad_est else f"FAIL ({len(bad_est)} bad samples)"),
        "(b) Simulated limit (bisection on the extracted layout, 10 ps resolution,",
        f"    {nvec} pipelined vectors incl. C0-only and A/B-launched worst paths)",
        f"    shortest passing period = {ps(Tsim)}  ->  {1/Tsim/1e9:.4f} GHz",
        f"    at {ps(lo)}: FAIL ({len(bad_fast)} bad samples: {', '.join(bad_fast[:6])})",
        "",
        f"Reported fmax (period meeting both a and b) = {fop/1e9:.4f} GHz  (Tclk = {ps(Top)})",
        f"Average power over 10 clock cycles at fmax (clock + registers + CLA + loads): {pavg*1e3:.4f} mW",
        f"PDP = Pavg x tpd,max = {pavg*tpd:.4e} J"]
result = repo / "magic/extracted/registered_cla4_characterization.txt"
result.write_text("\n".join(out) + "\n")
print(result.read_text(), end="")
if functional(Top)[1]:
    raise SystemExit("Extracted layout failed at the reported fmax")
PY
