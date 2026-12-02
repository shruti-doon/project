#!/usr/bin/env python3
"""Write interactive NGSPICE decks for every figure in the report.

Run once:   python3 spice/plots/make_plot_decks.py
Then each:  cd spice/plots && ngspice <deck>.sp      (opens the plot window)
Every deck sets  curplottitle = Shruti-Dhasmana-2022102081-<question>-<part>
as required by the course instructions; screenshot the window and save it as
final_report/figures/<deck>.png.

Post-layout decks use fresh MAGIC extractions (wiring ground + coupling C)
written to spice/plots/netlists/.
"""
from __future__ import annotations

import re
import subprocess
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
MAGIC = REPO / "magic"
MODEL = REPO / "spice/models/TSMC_180nm.txt"
SUB = REPO / "spice/subcircuits"
NET = HERE / "netlists"
WHO = "Shruti-Dhasmana-2022102081"
CELLS = ["nand2", "dff", "carry_gating_cell", "pg_block", "carry_block", "sum_block",
         "cla_4bit_layout", "cla_4bit_registered_layout", "simd_baseline_8bit_flat",
         "simd_cla_8bit_layout"]
T_REG = 2.6047   # ns, post-layout registered fmax period (registered_cla4_characterization.txt)
T_SIMD = 1.7796  # ns, post-layout SIMD comparison clock (simd_postlayout_characterization.txt)


def extract_all() -> dict[str, list[str]]:
    NET.mkdir(exist_ok=True)
    ports = {}
    with tempfile.TemporaryDirectory() as t:
        tmp = Path(t)
        for mag in (MAGIC / "cells").glob("*.mag"):
            (tmp / mag.name).write_bytes(mag.read_bytes())
        for cell in CELLS:
            subprocess.run(["magic", "-dnull", "-nocons", "-T", str(MAGIC / "SCN6M_DEEP.09.tech27"),
                            f"{cell}.mag"], input="extract all\next2spice lvs\next2spice\nquit -noprompt\n",
                           text=True, cwd=tmp, capture_output=True, check=True)
            subprocess.run(["python3", str(MAGIC / "add_extracted_caps.py"), str(tmp / f"{cell}.spice"),
                            str(tmp / f"{cell}.ext"), str(tmp / "c.spice")], check=True, capture_output=True)
            text = (tmp / "c.spice").read_text()
            text = re.sub(r"\bnfet\b", "CMOSN", text)
            text = re.sub(r"\bpfet\b", "CMOSP", text)
            text = re.sub(r"(?im)^\.global[^\n]*\n", "", text)
            if cell != "nand2":  # every file carries the same nand2; keep one copy (nand2_post.sp)
                text = re.sub(r"(?ims)^\.subckt nand2 .*?^\.ends[^\n]*\n", "", text)
            (NET / f"{cell}_post.sp").write_text(f"* MAGIC extracted {cell} + wiring C (no wire R)\n" + text)
            m = re.search(rf"(?im)^\.subckt\s+{cell}\s+([^\n]*(?:\n\+[^\n]*)*)", text)
            ports[cell] = re.sub(r"\n\+", " ", m.group(1)).split()
    return ports


def inst(name: str, ports: list[str], conn: dict[str, str], subckt: str) -> str:
    def node(p):
        p = p.lower()
        return "0" if p in ("gnd", "vss") else conn.get(p, p)
    return f"{name} {' '.join(node(p) for p in ports)} {subckt}"


LOAD = [".subckt ldinv in out vdd gnd", "MP out in vdd vdd CMOSP W=1.8u L=0.18u",
        "MN out in gnd gnd CMOSN W=0.9u L=0.18u", ".ends ldinv"]


def deck(name: str, title: str, includes: list[Path], body: list[str], tran: str,
         plots: list[str], extra: list[str] = ()) -> None:
    lines = [f"* {name}: {title}", f'.include "{MODEL}"']
    lines += [f'.include "{p}"' for p in includes] + LOAD + ["VDD vdd 0 1.8"] + body
    lines += [f".tran {tran}", ".control", "run",
              f'set curplottitle= "{WHO}-{title}"']
    lines += [*extra, *(f"plot {p}" for p in plots), ".endc", ".end"]
    (HERE / f"{name}.sp").write_text("\n".join(lines) + "\n")


def counter(names: list[str], base: float = 2.0) -> list[str]:
    """Binary-counter PULSE sources: bit k toggles every base*2^k ns."""
    out = []
    for k, n in enumerate(names):
        half = base * 2 ** k
        out.append(f"V_{n} {n} 0 PULSE(0 1.8 {half}n 0.05n 0.05n {half - 0.05:g}n {2 * half}n)")
    return out


def stacked(signals: list[str]) -> str:
    """Stack digital waveforms 2.2 V apart so every signal is readable."""
    return " ".join(f"v({s})+{2.2 * i:.1f}" for i, s in enumerate(reversed(signals)))


def main() -> None:
    ports = extract_all()
    sch = SUB / "nand2_schematics.sp"
    subprocess.run(["python3", str(SUB / "gen_nand2_schematics.py")], check=True, capture_output=True)
    nand_post = NET / "nand2_post.sp"
    sch_ports = {}
    for m in re.finditer(r"(?im)^\.subckt\s+(\S+)\s+([^\n]*)", sch.read_text()):
        sch_ports[m.group(1).lower()] = m.group(2).split()

    # ---- block truth-table / functional waveforms (schematic and post-layout) ----
    blocks = {
        # cell: (counted inputs, static {pin: 0/1}, outputs, question tag)
        "nand2": (["a", "b"], {}, ["out"], "PartI-Q3-NAND2"),
        "carry_gating_cell": (["cout_in", "simd_mode"], {}, ["cin_out"], "PartII-Q2-carry-gate"),
        "pg_block": (["a0", "b0", "a1", "b1"], {"a2": 0, "a3": 0, "b2": 0, "b3": 0},
                     ["p0", "g0", "p1", "g1"], "PartI-Q3-PG-block"),
        "carry_block": (["cin", "p0", "g0", "p1"], {"g1": 0, "p2": 1, "g2": 0, "p3": 1, "g3": 0},
                        ["c1", "c2", "c3", "c4"], "PartI-Q3-carry-block"),
        "sum_block": (["p0", "cin", "p1", "c1"], {"p2": 1, "c2": 0, "p3": 0, "c3": 1},
                      ["s0", "s1", "s2", "s3"], "PartI-Q3-sum-block"),
    }
    for cell, (cnt, static, outs, tag) in blocks.items():
        n = len(cnt)
        stop = f"{2.0 * 2 ** (n + 1):g}n"
        body = counter(cnt) + [f"V_{p} {p} 0 {1.8 * v:g}" for p, v in static.items()]
        body += [f"XL_{o} {o} l_{o} vdd 0 ldinv" for o in outs]
        for kind in ("sch", "post"):
            if cell == "nand2":
                incl = [SUB / "standard_cells.sp"] if kind == "sch" else [nand_post]
                x = "XDUT a b out vdd 0 nand2"
            else:
                incl = [sch] if kind == "sch" else [nand_post, NET / f"{cell}_post.sp"]
                p = sch_ports[f"{cell}_sch"] if kind == "sch" else ports[cell]
                x = inst("XDUT", p, {}, f"{cell}_sch" if kind == "sch" else cell)
            q = tag.replace("Q3", "Q5") if kind == "post" else tag
            deck(f"{cell}_{kind}", f"{q}-{'postlayout' if kind == 'post' else 'schematic'}",
                 incl, body + [x], f"5p {stop}", [stacked(cnt + outs)])

    # ---- 4-bit CLA critical path, NAND2 schematic vs post-layout ----
    for kind in ("sch", "post"):
        body = [f"V_a{i} a{i} 0 1.8" for i in range(4)] + [f"V_b{i} b{i} 0 0" for i in range(4)]
        body += ["V_cin cin 0 PULSE(0 1.8 1n 0.05n 0.05n 3n 8n)"]
        body += [f"XL_{o} {o} l_{o} vdd 0 ldinv" for o in ["s0", "s1", "s2", "s3", "cout"]]
        if kind == "sch":
            incl, x = [sch], inst("XDUT", sch_ports["cla_4bit_layout_sch"], {}, "cla_4bit_layout_sch")
        else:
            incl, x = [nand_post, NET / "cla_4bit_layout_post.sp"], inst("XDUT", ports["cla_4bit_layout"], {}, "cla_4bit_layout")
        meas = [f"meas tran tp_{o}_{e} trig v(cin) val=0.9 {e}=1 targ v({o}) val=0.9 cross=1 td={td}"
                for o in ["s0", "s1", "s2", "s3", "cout"] for e, td in (("rise", "1n"), ("fall", "4.05n"))]
        deck(f"cla4_crit_{kind}", f"PartI-Q{'9' if kind == 'post' else '6'}-CLA4-critical-path-{'postlayout' if kind == 'post' else 'schematic'}",
             incl, body + [x], "2p 8n", ["v(cin) v(s0) v(s1) v(s2) v(s3) v(cout)"], meas)

    # ---- post-layout DFF ----
    deck("dff_post", "PartI-Q5-DFF-postlayout", [nand_post, NET / "dff_post.sp"],
         ["VCLK clk 0 PULSE(0 1.8 2n 50p 50p 2n 4n)", "VD d 0 PULSE(0 1.8 5.2n 50p 50p 8n 16n)",
          inst("XDUT", ports["dff"], {}, "dff"), "XL q ql vdd 0 ldinv"], "1p 16n",
         ["v(clk)+4 v(d)+2 v(q)"],
         ["meas tran tcq_lh trig v(clk) val=0.9 rise=2 targ v(q) val=0.9 rise=1",
          "meas tran tcq_hl trig v(clk) val=0.9 rise=4 targ v(q) val=0.9 fall=1 td=14.03n"])

    # ---- registered CLA post-layout at fmax: function + supply current ----
    vec = [(15, 0, 0), (15, 0, 1), (15, 0, 0), (15, 0, 1), (9, 5, 1), (0, 0, 0), (15, 15, 1),
           (10, 5, 0), (15, 0, 1), (15, 0, 0), (7, 8, 1), (15, 0, 0)]
    P = T_REG

    def pwl(name, bits):
        pts = [f"0 {1.8 * bits[0]:g}"]
        for k in range(1, len(bits)):
            t = (k + 1) * P - P / 2
            pts += [f"{t - 0.025:.5g}n {1.8 * bits[k - 1]:g}", f"{t + 0.025:.5g}n {1.8 * bits[k]:g}"]
        return f"V{name} {name} 0 PWL({' '.join(pts)})"
    body = [f"VCLK clk 0 PULSE(0 1.8 {P - 0.025:.5g}n 0.05n 0.05n {P / 2 - 0.05:.5g}n {P:.5g}n)"]
    for i in range(4):
        body.append(pwl(f"a{i}", [(v[0] >> i) & 1 for v in vec]))
        body.append(pwl(f"b{i}", [(v[1] >> i) & 1 for v in vec]))
    body.append(pwl("cin", [v[2] for v in vec]))
    body.append(inst("XDUT", ports["cla_4bit_registered_layout"], {}, "cla_4bit_registered_layout"))
    body += [f"XL_{o} {o} l_{o} vdd 0 ldinv" for o in ["s0", "s1", "s2", "s3", "cout"]]
    deck("registered_fmax_post", "PartI-Q10-registered-CLA-at-fmax-0.384GHz-postlayout",
         [nand_post, NET / "cla_4bit_registered_layout_post.sp"], body,
         f"5p {(len(vec) + 2) * P:.5g}n", [stacked(["clk", "cin", "a0", "b0", "s0", "s1", "s2", "s3", "cout"])],
         ["* expected (A+B+Cin) of vector k appears after clock edge k+1"])
    deck("registered_power_post", "PartI-Q11-registered-CLA-supply-current-postlayout",
         [nand_post, NET / "cla_4bit_registered_layout_post.sp"],
         [f"VCLK clk 0 PULSE(0 1.8 {P - 0.025:.5g}n 0.05n 0.05n {P / 2 - 0.05:.5g}n {P:.5g}n)",
          *(f"V_a{i} a{i} 0 1.8" for i in range(4)), *(f"V_b{i} b{i} 0 0" for i in range(4)),
          f"VCIN cin 0 PULSE(0 1.8 {1.5 * P - 0.025:.5g}n 0.05n 0.05n {P - 0.05:.5g}n {2 * P:.5g}n)",
          inst("XDUT", ports["cla_4bit_registered_layout"], {}, "cla_4bit_registered_layout"),
          *(f"XL_{o} {o} l_{o} vdd 0 ldinv" for o in ["s0", "s1", "s2", "s3", "cout"])],
         f"5p {13 * P:.5g}n", ["-i(VDD)"],
         [f"meas tran iavg avg i(VDD) from={3 * P:.5g}n to={13 * P:.5g}n", "let pavg = -iavg*1.8", "print pavg"])

    # ---- SIMD post-layout: delay (baseline, mode 0, mode 1) and power ----
    both = NET / "simd_both_post.sp"
    both.write_text((NET / "simd_baseline_8bit_flat_post.sp").read_text() +
                    (NET / "simd_cla_8bit_layout_post.sp").read_text())
    common = [*(f"V_a{i} a{i} 0 1.8" for i in range(8)), *(f"V_b{i} b{i} 0 0" for i in range(8)),
              "VM0 m0 0 0", "VM1 m1 0 1.8", "VDDB vddb 0 1.8", "VDDS vdds 0 1.8", "VDDS1 vdds1 0 1.8"]

    def simd_insts():
        out = []
        for tag, sub, mode, sup in (("base", "simd_baseline_8bit_flat", None, "vddb"),
                                    ("m0", "simd_cla_8bit_layout", "m0", "vdds"),
                                    ("m1", "simd_cla_8bit_layout", "m1", "vdds1")):
            conn = {"vdd": sup, **{f"s{i}": f"{tag}_s{i}" for i in range(8)}, "cout": f"{tag}_cout"}
            if mode:
                conn["simd_mode"] = mode
            out.append(inst(f"X{tag}", ports[sub], conn, sub))
            out += [f"XL_{tag}_{o} {tag}_{o} l_{tag}_{o} {sup} 0 ldinv" for o in [*(f"s{i}" for i in range(8)), "cout"]]
        return out
    deck("simd_delay_post", "PartII-Q3-Q4a-SIMD-delay-postlayout", [nand_post, both],
         common + ["VCIN cin 0 PULSE(0 1.8 1n 0.05n 0.05n 3n 8n)"] + simd_insts(), "5p 4n",
         ["v(cin) v(base_s7) v(m0_s7) v(m1_s7) v(m1_s3)", "v(cin) v(base_cout) v(m0_cout) v(m1_cout)"],
         ["meas tran tpd_base trig v(cin) val=0.9 rise=1 targ v(base_s7) val=0.9 fall=1",
          "meas tran tpd_mode0 trig v(cin) val=0.9 rise=1 targ v(m0_s7) val=0.9 fall=1",
          "let penalty_pct = (tpd_mode0 - tpd_base)/tpd_base*100", "print penalty_pct"])
    P = T_SIMD
    deck("simd_power_post", "PartII-Q4b-SIMD-supply-current-postlayout", [nand_post, both],
         common + [f"VCIN cin 0 PULSE(0 1.8 {P:.5g}n 0.05n 0.05n {P - 0.05:.5g}n {2 * P:.5g}n)"] + simd_insts(),
         f"5p {12 * P:.5g}n", ["i_baseline_mA i_simd_mode0_mA i_simd_mode1_mA"],
         ["let i_baseline_mA = -1000*i(VDDB)", "let i_simd_mode0_mA = -1000*i(VDDS)",
          "let i_simd_mode1_mA = -1000*i(VDDS1)",
          f"meas tran ib avg i(VDDB) from={2 * P:.5g}n to={12 * P:.5g}n",
          f"meas tran is0 avg i(VDDS) from={2 * P:.5g}n to={12 * P:.5g}n",
          f"meas tran is1 avg i(VDDS1) from={2 * P:.5g}n to={12 * P:.5g}n",
          "let p_base=-ib*1.8", "let p_mode0=-is0*1.8", "let p_mode1=-is1*1.8", "print p_base p_mode0 p_mode1"])
    print("Wrote decks:", ", ".join(sorted(p.stem for p in HERE.glob("*.sp"))))


if __name__ == "__main__":
    main()
