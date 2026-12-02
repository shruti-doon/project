#!/usr/bin/env python3
"""DFF clock-to-Q, setup and hold characterization (schematic or extracted).

Criterion (standard 10 % push-out definition):
  * clock-to-Q (tcq) is measured 50 % CLK -> 50 % Q with data settled long
    before the edge (500 ps setup, 500 ps hold).
  * setup time = smallest data-to-clock separation (50 % to 50 %) for which
    the new value is captured AND tcq <= 1.10 x nominal tcq.
  * hold time = smallest clock-to-data separation for which the captured value
    is held AND tcq <= 1.10 x nominal. Negative hold means data may change
    before the clock edge.
Both data polarities are swept; the worst one is reported. Bisection
resolution is 1 ps. Q drives the specified 20λ/10λ inverter.

Usage:
  dff_timing.py NETLIST [--extracted] [--label TEXT] [--out FILE]
The netlist must define ".subckt dff clk d q qb vdd gnd".
"""
from __future__ import annotations

import argparse
import re
import subprocess
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
MODEL = (HERE.parent / "models" / "TSMC_180nm.txt").resolve()
T_EDGE = 3.0e-9          # 50 % point of the clock edge under test
TR = 50e-12              # clock and data 10-90-ish ramp used in PULSE/PWL
PUSHOUT = 1.10


def run(netlist: Path, d_pwl: str) -> tuple[float | None, float]:
    """Return (tcq at the test edge or None, final Q voltage)."""
    deck = f"""* DFF timing trial
.include "{MODEL}"
.include "{netlist}"
VDD vdd 0 1.8
VCLK clk 0 PULSE(0 1.8 {1e-9 - TR/2:.6e} {TR:.3e} {TR:.3e} 0.95n 2n)
VD d 0 PWL({d_pwl})
XDFF clk d q qb vdd 0 dff
XLOAD q ql vdd 0 dffload
.subckt dffload in out vdd gnd
MP out in vdd vdd CMOSP W=1.8u L=0.18u
MN out in gnd gnd CMOSN W=0.9u L=0.18u
.ends dffload
.tran 1p 4.6n
.measure tran qend find v(q) at=4.5n
.measure tran tq when v(q)=0.9 cross=last
.end
"""
    with tempfile.NamedTemporaryFile("w", suffix=".sp", delete=False) as f:
        f.write(deck)
        path = Path(f.name)
    try:
        r = subprocess.run(["ngspice", "-b", str(path)], capture_output=True, text=True)
    finally:
        path.unlink(missing_ok=True)
    log = r.stdout + r.stderr
    m = re.search(r"^\s*qend\s*=\s*([-+0-9.eE]+)", log, re.M)
    if not m:
        raise RuntimeError("ngspice failed:\n" + log[-2000:])
    t = re.search(r"^\s*tq\s*=\s*([-+0-9.eE]+)", log, re.M)
    tq = float(t.group(1)) - T_EDGE if t else None
    if tq is not None and tq < 0:
        tq = None  # last Q crossing happened before the test edge
    return tq, float(m.group(1))


def pwl(points: list[tuple[float, float]]) -> str:
    return " ".join(f"{t:.6e} {v:g}" for t, v in points)


def data_step(v0: float, v1: float, t50: float) -> str:
    """Data starts at v0 and switches to v1 with its 50 % point at t50."""
    return pwl([(0, v0), (t50 - TR / 2, v0), (t50 + TR / 2, v1), (5e-9, v1)])


def data_pulse(v_old: float, v_new: float, t_start: float, t_end50: float) -> str:
    """v_old, switch to v_new at t_start, back to v_old at t_end50 (50 %)."""
    return pwl([(0, v_old), (t_start, v_old), (t_start + TR, v_new),
                (t_end50 - TR / 2, v_new), (t_end50 + TR / 2, v_old), (5e-9, v_old)])


def bisect(ok, lo: float, hi: float) -> float:
    """Smallest x in [lo, hi] with ok(x) True, assuming ok is monotone."""
    if not ok(hi):
        raise RuntimeError("upper search bound does not pass")
    if ok(lo):
        return lo
    while hi - lo > 1e-12:
        mid = (lo + hi) / 2
        lo, hi = (lo, mid) if ok(mid) else (mid, hi)
    return hi


def characterize(netlist: Path) -> dict[str, float]:
    res: dict[str, float] = {}
    for name, v1 in (("rise", 1.8), ("fall", 0.0)):
        v0 = 1.8 - v1
        hi_ok = (lambda q: q > 0.9) if v1 > 0.9 else (lambda q: q < 0.9)
        nominal, q = run(netlist, data_step(v0, v1, T_EDGE - 500e-12))
        if nominal is None or not hi_ok(q):
            raise RuntimeError(f"DFF did not capture nominal {name} data")
        res[f"tcq_{name}"] = nominal
        limit = PUSHOUT * nominal

        def setup_ok(s: float) -> bool:
            tq, q = run(netlist, data_step(v0, v1, T_EDGE - s))
            return hi_ok(q) and tq is not None and tq <= limit

        def hold_ok(h: float) -> bool:
            tq, q = run(netlist, data_pulse(v0, v1, 2.2e-9, T_EDGE + h))
            return hi_ok(q) and tq is not None and tq <= limit

        res[f"setup_{name}"] = bisect(setup_ok, -200e-12, 500e-12)
        res[f"hold_{name}"] = bisect(hold_ok, -400e-12, 500e-12)
    res["tcq"] = max(res["tcq_rise"], res["tcq_fall"])
    res["setup"] = max(res["setup_rise"], res["setup_fall"])
    res["hold"] = max(res["hold_rise"], res["hold_fall"])
    return res


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("netlist", type=Path)
    ap.add_argument("--extracted", action="store_true",
                    help="rename MAGIC nfet/pfet models to CMOSN/CMOSP")
    ap.add_argument("--label", default="DFF")
    ap.add_argument("--out", type=Path)
    args = ap.parse_args()
    netlist = args.netlist.resolve()
    tmp = None
    if args.extracted:
        text = re.sub(r"\bnfet\b", "CMOSN", netlist.read_text())
        text = re.sub(r"\bpfet\b", "CMOSP", text)
        tmp = tempfile.NamedTemporaryFile("w", suffix=".sp", delete=False)
        tmp.write(text)
        tmp.close()
        netlist = Path(tmp.name)
    try:
        r = characterize(netlist)
    finally:
        if tmp:
            Path(tmp.name).unlink(missing_ok=True)
    ps = lambda x: f"{x * 1e12:8.1f} ps"
    lines = [f"{args.label}: setup/hold with 10 % clock-to-Q push-out criterion, 1 ps resolution",
             "Q drives a 20λ/10λ inverter; VDD = 1.8 V; 50 ps clock/data ramps.",
             f"tcq (D=1, Q rises)       {ps(r['tcq_rise'])}",
             f"tcq (D=0, Q falls)       {ps(r['tcq_fall'])}",
             f"setup (D rising)         {ps(r['setup_rise'])}",
             f"setup (D falling)        {ps(r['setup_fall'])}",
             f"hold  (hold a 1)         {ps(r['hold_rise'])}",
             f"hold  (hold a 0)         {ps(r['hold_fall'])}",
             f"WORST tcq   = {ps(r['tcq'])}",
             f"WORST setup = {ps(r['setup'])}",
             f"WORST hold  = {ps(r['hold'])}"]
    text = "\n".join(lines) + "\n"
    if args.out:
        args.out.write_text(text)
    print(text, end="")


if __name__ == "__main__":
    main()
