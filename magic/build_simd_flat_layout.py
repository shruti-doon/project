#!/usr/bin/env python3
"""Build flat NAND2 layouts for direct 8-bit and SIMD CLA comparison."""
from __future__ import annotations

from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path

from build_cla_nand import Builder as ClaBuilder

MAGIC_DIR = Path(__file__).resolve().parent
CELL_DIR = MAGIC_DIR / "cells"
PITCH = 64
TRACK_START = 140
TRACK_PITCH = 12
PIN_ESCAPE_Y = 110
PIN_LOCAL = {"a": (16, 84), "b": (38, 84), "out": (28, 50)}


@dataclass
class Gate:
    a: str
    b: str
    out: str


def cla(prefix: str, a_base: int) -> tuple[list[Gate], dict[str, str]]:
    gates, outputs = ClaBuilder().build()
    names = {f"n{i}": f"{prefix}n{i}" for i in range(len(gates))}
    def rename(n: str) -> str:
        if n in names:
            return names[n]
        if n.startswith("a") and n[1:].isdigit():
            return f"a{a_base + int(n[1:])}"
        if n.startswith("b") and n[1:].isdigit():
            return f"b{a_base + int(n[1:])}"
        if n == "cin":
            return f"cin{prefix}"
        return n
    return [Gate(rename(g.a), rename(g.b), rename(g.out)) for g in gates], {
        k: rename(v) for k, v in outputs.items()
    }


def circuit(simd: bool) -> tuple[list[Gate], dict[str, str]]:
    lo, lo_out = cla("l", 0)
    hi, hi_out = cla("h", 4)
    gates = lo + hi
    outputs = {f"s{i}": lo_out[f"s{i}"] for i in range(4)}
    outputs.update({f"s{i+4}": hi_out[f"s{i}"] for i in range(4)})
    outputs["cout"] = hi_out["cout"]
    if simd:
        # NAND inversion and two NANDs implement carry_low & !simd_mode.
        gates += [Gate("simd_mode", "simd_mode", "mode_n"),
                  Gate(lo_out["cout"], "mode_n", "carry_n"),
                  Gate("carry_n", "carry_n", "carry_high")]
        gates = [Gate("cin", g.b, g.out) if g.a == "cinl" else
                 Gate("cin", g.a, g.out) if g.b == "cinl" else g for g in gates]
        gates = [Gate("carry_high", g.b, g.out) if g.a == "cinh" else
                 Gate("carry_high", g.a, g.out) if g.b == "cinh" else g for g in gates]
    else:
        gates = [Gate("cin", g.b, g.out) if g.a == "cinl" else
                 Gate("cin", g.a, g.out) if g.b == "cinl" else g for g in gates]
        gates = [Gate(lo_out["cout"], g.b, g.out) if g.a == "cinh" else
                 Gate(lo_out["cout"], g.a, g.out) if g.b == "cinh" else g for g in gates]
    return gates, outputs


def write_layout(path: Path, gates: list[Gate], outputs: dict[str, str], simd: bool) -> int:
    fanout: dict[str, list[tuple[int, str]]] = defaultdict(list)
    for i, g in enumerate(gates):
        fanout[g.a].append((i, "a")); fanout[g.b].append((i, "b"))
    nets = dict(fanout)
    for i, g in enumerate(gates):
        nets.setdefault(g.out, []).append((i, "out"))
    inputs = [*(f"a{i}" for i in range(8)), *(f"b{i}" for i in range(8)), "cin"]
    if simd:
        inputs.append("simd_mode")
    all_outputs = [*(f"s{i}" for i in range(8)), "cout"]
    for port, net in {**{n:n for n in inputs}, **outputs}.items():
        if net not in nets:
            raise ValueError(f"missing net for port {port}: {net}")
    body = ["magic", "tech scmos"]
    max_x = (len(gates)-1)*PITCH+50
    for i in range(len(gates)):
        x=i*PITCH
        body += [f"use nand2 I{i}", "timestamp 0", f"transform 1 0 {x} 0 1 0", f"box {x-6} 0 {x+50} 100"]
    body += ["<< metal1 >>", f"rect -6 0 {max_x} 10", f"rect -6 90 {max_x} 100"]
    route_labels=[]
    for net_index,(net,terms) in enumerate(nets.items()):
        track=TRACK_START+net_index*TRACK_PITCH
        xs=[]
        body.append("<< m345c >>")
        for i,pin in terms:
            lx,ly=PIN_LOCAL[pin]; x=i*PITCH+lx; xs.append(x)
            body += [f"rect {x-2} {PIN_ESCAPE_Y-2} {x+3} {PIN_ESCAPE_Y+3}", f"rect {x-2} {track-2} {x+3} {track+3}"]
        body.append("<< metal3 >>")
        for i,pin in terms:
            lx,ly=PIN_LOCAL[pin]; x=i*PITCH+lx
            body.append(f"rect {x-2} {min(ly,PIN_ESCAPE_Y)-2} {x+3} {max(ly,PIN_ESCAPE_Y)+3}")
        for x in xs: body.append(f"rect {x-2} {track-2} {x+3} {track+3}")
        body.append("<< metal5 >>")
        for x in xs: body.append(f"rect {x-2} {PIN_ESCAPE_Y-2} {x+3} {track+3}")
        body.append("<< metal4 >>")
        for x in xs: body.append(f"rect {x-2} {PIN_ESCAPE_Y-2} {x+3} {PIN_ESCAPE_Y+3}")
        body.append(f"rect {min(xs)-2} {track-2} {max(xs)+3} {track+3}")
        route_labels.append((net,min(xs),track))
    body.append("<< labels >>")
    for net,x,y in route_labels:
        body.append(f"rlabel metal4 {x} {y} {x} {y} 3 {net}")
    p=1
    for name in inputs:
        terms=nets[name]; i,pin=terms[0]; x=i*PITCH+PIN_LOCAL[pin][0]; y=PIN_LOCAL[pin][1]
        body += [f"rlabel metal3 {x} {y} {x} {y} 3 {name}",f"port {p} w"]; p+=1
    for name in all_outputs:
        net=outputs[name]; i=next(i for i,g in enumerate(gates) if g.out==net); x=i*PITCH+28
        body += [f"rlabel metal3 {x} 50 {x} 50 3 {name}",f"port {p} e"]; p+=1
    body += ["rlabel metal1 18 95 18 95 1 vdd",f"port {p} n"];p+=1
    body += ["rlabel metal1 18 5 18 5 5 gnd",f"port {p} s","<< end >>"]
    path.write_text("\n".join(body)+"\n")
    return len(nets)


def main() -> None:
    for name, simd in (("simd_baseline_8bit_flat.mag",False),("simd_cla_8bit_layout.mag",True)):
        gates,outputs=circuit(simd)
        nets=write_layout(CELL_DIR/name,gates,outputs,simd)
        print(f"{name}: {len(gates)} NAND2 gates; {nets} routed signals")

if __name__ == "__main__":
    main()
