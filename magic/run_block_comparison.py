#!/usr/bin/env python3
"""Schematic vs post-layout delay of every block (spec Part I.5 / I.8, Part II.2).

For each layout the pre-layout schematic is the identical NAND2 gate list
(spice/subcircuits/nand2_schematics.sp, standard_cells.sp NAND2 = layout NAND2
sizing); the post-layout netlist is a fresh MAGIC extraction with wiring
ground + coupling capacitance (add_extracted_caps.py, no wire resistance).
Both are driven by the same stimulus and every output drives the specified
20λ/10λ inverter. Delays are 50 % -> 50 % for the input rising and falling.
DFF rows are read from the dff_timing.py results of both netlists.

Writes magic/extracted/block_comparison.txt.
"""
from __future__ import annotations

import re
import subprocess
import tempfile
from pathlib import Path

MAGIC = Path(__file__).resolve().parent
REPO = MAGIC.parent
MODEL = REPO / "spice/models/TSMC_180nm.txt"
SUB = REPO / "spice/subcircuits"
TECH = MAGIC / "SCN6M_DEEP.09.tech27"

# cell: (schematic subckt, static inputs, toggled inputs, [(label, output)])
CASES = {
    "nand2": ("nand2", {"a": 1}, ["b"], [("B -> OUT (A=1)", "out")]),
    "carry_gating_cell": ("carry_gating_cell_sch", {"simd_mode": 0}, ["cout_in"],
                          [("COUT_IN -> CIN_OUT (mode 0)", "cin_out")]),
    "carry_gating_cell ": ("carry_gating_cell_sch", {"cout_in": 1}, ["simd_mode"],
                           [("SIMD_MODE -> CIN_OUT (cout_in=1)", "cin_out")]),
    "pg_block": ("pg_block_sch", {"a2": 0, "a3": 0, "b0": 0, "b1": 1, "b2": 0, "b3": 0},
                 ["a0", "a1"], [("A0 -> P0 (B0=0)", "p0"), ("A1 -> G1 (B1=1)", "g1")]),
    "carry_block": ("carry_block_sch", {**{f"p{i}": 1 for i in range(4)}, **{f"g{i}": 0 for i in range(4)}},
                    ["cin"], [("CIN -> C1 (P=1111,G=0)", "c1"), ("CIN -> C4 (P=1111,G=0)", "c4")]),
    "sum_block": ("sum_block_sch", {**{f"p{i}": 1 for i in range(4)}, "c1": 0, "c2": 0},
                  ["cin", "c3"], [("CIN -> S0 (P0=1)", "s0"), ("C3 -> S3 (P3=1)", "s3")]),
    "cla_4bit_layout": ("cla_4bit_layout_sch", {**{f"a{i}": 1 for i in range(4)}, **{f"b{i}": 0 for i in range(4)}},
                        ["cin"], [("C0 -> S3 (A=1111,B=0000)", "s3"), ("C0 -> C4", "cout")]),
    "simd_cla_8bit_layout": ("simd_cla_8bit_layout_sch",
                             {**{f"a{i}": 1 for i in range(8)}, **{f"b{i}": 0 for i in range(8)}, "simd_mode": 0},
                             ["cin"], [("CIN0 -> S7 (mode 0, A=FF,B=00)", "s7"), ("CIN0 -> COUT", "cout")]),
}


def ports_of(text: str, name: str) -> list[str]:
    t = re.sub(r"\n\+", " ", text)
    m = re.search(rf"(?im)^\.subckt\s+{re.escape(name)}\s+([^\n]*)", t)
    if not m:
        raise SystemExit(f"subckt {name} not found")
    return [p.lower() for p in m.group(1).split()]


def measure(include: str, subckt: str, ports: list[str], static, toggled, outs, tmp: Path, tag: str):
    lines = [f'.include "{MODEL}"', include, "VDD vdd 0 1.8",
             "VT tog 0 PULSE(0 1.8 1n 0.05n 0.05n 3n 8n)"]
    conn = []
    for p in ports:
        if p == "vdd":
            conn.append("vdd")
        elif p in ("gnd", "vss"):
            conn.append("0")
        elif p in toggled:
            conn.append("tog")
        elif p in static:
            lines.append(f"V_{p} n_{p} 0 {1.8 * static[p]:g}")
            conn.append(f"n_{p}")
        else:
            conn.append(f"o_{p}")
    lines.append(f"XDUT {' '.join(conn)} {subckt}")
    lines += [".subckt ldinv in out vdd gnd", "MP out in vdd vdd CMOSP W=1.8u L=0.18u",
              "MN out in gnd gnd CMOSN W=0.9u L=0.18u", ".ends ldinv"]
    lines += [f"XL_{o} o_{o} l_{o} vdd 0 ldinv" for _, o in outs]
    lines.append(".tran 2p 7.5n")
    for k, (_, o) in enumerate(outs):
        lines.append(f".measure tran r{k} trig v(tog) val=0.9 rise=1 targ v(o_{o}) val=0.9 cross=1 td=1n")
        lines.append(f".measure tran f{k} trig v(tog) val=0.9 fall=1 targ v(o_{o}) val=0.9 cross=1 td=4.05n")
    lines.append(".end")
    deck = tmp / f"{tag}.sp"
    deck.write_text("\n".join(lines) + "\n")
    r = subprocess.run(["ngspice", "-b", str(deck)], capture_output=True, text=True)
    log = r.stdout + r.stderr
    vals = {k.lower(): float(v) for k, v in re.findall(r"^\s*([rf]\d+)\s*=\s*([-+0-9.eE]+)", log, re.M)}
    res = []
    for k in range(len(outs)):
        if f"r{k}" not in vals or f"f{k}" not in vals:
            raise SystemExit(f"{tag}: missing measurement for {outs[k]}\n{log[-1500:]}")
        res.append((vals[f"r{k}"], vals[f"f{k}"]))
    return res


def dff_row(path: Path) -> dict[str, float]:
    return {k: float(v) for k, v in re.findall(r"WORST (\w+)\s*=\s*([-0-9.]+) ps", path.read_text())}


def main() -> None:
    sch_lib = SUB / "nand2_schematics.sp"
    subprocess.run(["python3", str(SUB / "gen_nand2_schematics.py")], check=True, capture_output=True)
    rows = []
    with tempfile.TemporaryDirectory() as t:
        tmp = Path(t)
        for mag in (MAGIC / "cells").glob("*.mag"):
            (tmp / mag.name).write_bytes(mag.read_bytes())
        extracted = {}
        for cell in sorted({c.strip() for c in CASES}):
            subprocess.run(["magic", "-dnull", "-nocons", "-T", str(TECH), f"{cell}.mag"],
                           input="extract all\next2spice lvs\next2spice\nquit -noprompt\n",
                           text=True, cwd=tmp, capture_output=True, check=True)
            subprocess.run(["python3", str(MAGIC / "add_extracted_caps.py"), str(tmp / f"{cell}.spice"),
                            str(tmp / f"{cell}.ext"), str(tmp / f"{cell}_cap.spice")],
                           check=True, capture_output=True)
            text = (tmp / f"{cell}_cap.spice").read_text()
            text = re.sub(r"\bnfet\b", "CMOSN", text)
            text = re.sub(r"\bpfet\b", "CMOSP", text)
            text = re.sub(r"(?im)^\.global[^\n]*\n", "", text)
            (tmp / f"{cell}_post.sp").write_text(text)
            extracted[cell] = text
        sch_text = sch_lib.read_text() + (SUB / "standard_cells.sp").read_text()
        for key, (sch_name, static, toggled, outs) in CASES.items():
            cell = key.strip()
            sch = measure(f'.include "{sch_lib}"', sch_name, ports_of(sch_text, sch_name),
                          static, toggled, outs, tmp, f"{cell}_sch_{len(rows)}")
            post = measure(f'.include "{tmp / (cell + "_post.sp")}"', cell, ports_of(extracted[cell], cell),
                           static, toggled, outs, tmp, f"{cell}_post_{len(rows)}")
            for (label, _), (sr, sf), (pr, pf) in zip(outs, sch, post):
                rows.append((cell, label + ", input rise", sr, pr))
                rows.append((cell, label + ", input fall", sf, pf))
    ds = dff_row(REPO / "spice/simulations/dff_schematic_timing.txt")
    dp = dff_row(MAGIC / "extracted/dff_characterization.txt")
    for k, lab in (("tcq", "clock-to-Q (worst)"), ("setup", "setup time (worst)"), ("hold", "hold time (worst)")):
        rows.append(("dff", lab, ds[k] * 1e-12, dp[k] * 1e-12))

    out = ["Schematic vs post-layout, per block (identical NAND2 topology on both sides)",
           "Post-layout = fresh MAGIC extraction + wiring ground/coupling C (no wire R).",
           "Every block output drives a 20λ/10λ inverter; delays 50 % -> 50 %.", "",
           f"{'Block':22s}{'Path':44s}{'Schematic':>11s}{'Post-layout':>13s}{'Change':>9s}"]
    for cell, lab, s, p in rows:
        ch = f"{(p - s) * 1e12:+.1f}ps" if "hold" in lab else f"{(p - s) / abs(s) * 100:+.1f}%"
        out.append(f"{cell:22s}{lab:44s}{s * 1e12:9.1f}ps{p * 1e12:11.1f}ps{ch:>9s}")
    dest = MAGIC / "extracted/block_comparison.txt"
    dest.write_text("\n".join(out) + "\n")
    print(dest.read_text(), end="")


if __name__ == "__main__":
    main()
