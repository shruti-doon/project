#!/usr/bin/env python3
"""Transistor-level functional checks of the schematic SPICE subcircuits.

* cla_4bit_core     : all 512 (A, B, Cin) vectors, 20λ/10λ inverter on each output
* carry_gating_cell : full truth table (4 vectors)
* simd_cla_8bit_top : boundary + 48 pseudo-random vectors in both SIMD modes
Each vector is held for PERIOD and sampled at 90 % of it.
"""
from __future__ import annotations

import random
import re
import subprocess
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
MODEL = (HERE.parent / "models" / "TSMC_180nm.txt").resolve()
SUB = (HERE.parent / "subcircuits").resolve()
PERIOD = 2.0  # ns per vector (critical path < 0.8 ns)


def pwl(name: str, bits: list[int]) -> str:
    pts = [f"0 {1.8 * bits[0]:g}"]
    for k in range(1, len(bits)):
        t = k * PERIOD
        pts += [f"{t - 0.03:.4f}n {1.8 * bits[k - 1]:g}", f"{t + 0.03:.4f}n {1.8 * bits[k]:g}"]
    return f"V{name} {name} 0 PWL({' '.join(pts)})"


def run(include: str, inst: str, inputs: dict[str, list[int]], outputs: list[str],
        loads: bool = True) -> dict[str, list[float]]:
    n = len(next(iter(inputs.values())))
    lines = [f'.include "{MODEL}"', f'.include "{SUB / include}"', "VDD vdd 0 1.8"]
    lines += [pwl(k, v) for k, v in inputs.items()]
    lines.append(inst)
    if loads:
        lines += [f"XL_{o} {o} lb_{o} vdd 0 inv" for o in outputs]
    lines.append(f".tran 10p {n * PERIOD:.3f}n")
    lines.append(".control\nrun")
    for k in range(n):
        t = (k + 0.9) * PERIOD
        for o in outputs:
            lines.append(f"meas tran m_{o}_{k} find v({o}) at={t:.4f}n")
    lines += [".endc", ".end"]
    with tempfile.NamedTemporaryFile("w", suffix=".sp", delete=False, dir=HERE) as f:
        f.write("\n".join(lines) + "\n")
        path = Path(f.name)
    try:
        r = subprocess.run(["ngspice", "-b", path.name], cwd=HERE, capture_output=True, text=True)
    finally:
        path.unlink(missing_ok=True)
    log = r.stdout + r.stderr
    vals = {k.lower(): float(v) for k, v in re.findall(r"^\s*(m_\w+)\s*=\s*([-+0-9.eE]+)", log, re.M)}
    res = {}
    for o in outputs:
        try:
            res[o] = [vals[f"m_{o}_{k}".lower()] for k in range(n)]
        except KeyError:
            raise SystemExit(f"ngspice did not report {o}:\n{log[-2000:]}")
    return res


def compare(name, res, expected) -> bool:
    bad = []
    for o, exp in expected.items():
        for k, e in enumerate(exp):
            v = res[o][k]
            if (v > 0.9) != bool(e) or 0.2 < v < 1.6:  # wrong level or not full swing
                bad.append((o, k, e, round(v, 3)))
    print(f"{name:20s} {len(next(iter(expected.values())))} vectors: " +
          ("PASS (full-swing, correct)" if not bad else f"FAIL {len(bad)} samples, first {bad[:4]}"))
    return not bad


def main() -> int:
    ok = True
    # ---------------------------------------------------- 4-bit CLA core ----
    vec = [(a, b, c) for c in (0, 1) for a in range(16) for b in range(16)]
    ins = {f"a{i}": [(a >> i) & 1 for a, _, _ in vec] for i in range(4)}
    ins.update({f"b{i}": [(b >> i) & 1 for _, b, _ in vec] for i in range(4)})
    ins["cin"] = [c for _, _, c in vec]
    outs = ["s0", "s1", "s2", "s3", "cout"]
    res = run("cla_4bit_core.sp",
              "XDUT a0 a1 a2 a3 b0 b1 b2 b3 cin s0 s1 s2 s3 cout vdd 0 cla_4bit_core", ins, outs)
    exp = {f"s{i}": [((a + b + c) >> i) & 1 for a, b, c in vec] for i in range(4)}
    exp["cout"] = [(a + b + c) >> 4 for a, b, c in vec]
    ok &= compare("cla_4bit_core", res, exp)

    # --------------------------------------------------- carry gate cell ----
    tt = [(0, 0), (1, 0), (0, 1), (1, 1)]
    res = run("carry_gating_cell.sp", "XDUT cout_in simd_mode cin_out vdd 0 carry_gating_cell",
              {"cout_in": [x for x, _ in tt], "simd_mode": [m for _, m in tt]}, ["cin_out"])
    ok &= compare("carry_gating_cell", res, {"cin_out": [x & (1 - m) for x, m in tt]})

    # ------------------------------------------------------ SIMD 8-bit top ----
    rng = random.Random(2022102081)
    base = [(0x0F, 0x01, 0), (0xFF, 0x00, 1), (0xFF, 0xFF, 1), (0x55, 0xAA, 1),
            (0x00, 0x00, 0), (0x88, 0x88, 0), (0x7F, 0x01, 0), (0xF0, 0x10, 1)]
    base += [(rng.randrange(256), rng.randrange(256), rng.randrange(2)) for _ in range(48)]
    vec = [(a, b, c, m) for m in (0, 1) for a, b, c in base]
    ins = {f"a{i}": [(v[0] >> i) & 1 for v in vec] for i in range(8)}
    ins.update({f"b{i}": [(v[1] >> i) & 1 for v in vec] for i in range(8)})
    ins["cin"] = [v[2] for v in vec]
    ins["simd_mode"] = [v[3] for v in vec]
    outs = [f"s{i}" for i in range(8)] + ["cout_lo", "cout_hi"]
    port = " ".join([*(f"a{i}" for i in range(8)), *(f"b{i}" for i in range(8)), "cin", "simd_mode",
                     *outs, "vdd", "0", "simd_cla_8bit_top"])
    res = run("simd_cla_8bit_top.sp", "XDUT " + port, ins, outs)
    exp = {o: [] for o in outs}
    for a, b, c, m in vec:
        lo = (a & 15) + (b & 15) + c
        hi = (a >> 4) + (b >> 4) + (0 if m else lo >> 4)
        s = (lo & 15) | ((hi & 15) << 4)
        for i in range(8):
            exp[f"s{i}"].append((s >> i) & 1)
        exp["cout_lo"].append(lo >> 4)
        exp["cout_hi"].append(hi >> 4)
    ok &= compare("simd_cla_8bit_top", res, exp)
    print("RESULT:", "PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
