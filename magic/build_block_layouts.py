#!/usr/bin/env python3
"""Generate the individual adder-module layouts of Fig. 1(ii) and the carry gate.

Each block is the exact slice of the NAND2-only CLA produced by
build_cla_nand.Builder, so the blocks compose into cla_4bit_layout:

  pg_block           a0-3, b0-3            -> p0-3 (XOR, 4 NAND2 each), g0-3 (AND, 2 NAND2 each)
  carry_block        p0-3, g0-3, cin       -> c1-c4 (lookahead sum-of-products)
  sum_block          p0-3, cin, c1-c3      -> s0-3  (XOR, 4 NAND2 each)
  carry_gating_cell  cout_in, simd_mode    -> cin_out = cout_in & ~simd_mode
                     (NAND(m,m) -> NAND(cout_in, m_b) -> NAND(x,x): the same three
                      gates used inside simd_cla_8bit_layout)

Routing is the same DRC-clean scheme as the other generated layouts: NAND2
cells on a 64-lambda pitch, one metal4 track per net (12-lambda pitch), metal5
drops to metal3 pins, metal1 power rails. Every net gets a metal4 label.
"""
from __future__ import annotations

from collections import defaultdict
from pathlib import Path

from build_cla_nand import Builder, Gate

CELL_DIR = Path(__file__).resolve().parent / "cells"
PITCH, TRACK_START, TRACK_PITCH, PIN_ESCAPE_Y = 64, 140, 12, 110
PIN_LOCAL = {"a": (16, 84), "b": (38, 84), "out": (28, 50)}


def pg_block():
    b = Builder()
    p = {f"p{i}": b.xor2(f"a{i}", f"b{i}") for i in range(4)}
    g = {f"g{i}": b.and2(f"a{i}", f"b{i}") for i in range(4)}
    return b.gates, [*(f"a{i}" for i in range(4)), *(f"b{i}" for i in range(4))], {**p, **g}


def carry_block():
    b = Builder()
    p = [f"p{i}" for i in range(4)]
    g = [f"g{i}" for i in range(4)]
    out = {}
    for bit in range(4):  # identical expansion to Builder.build()
        terms = [[g[bit]]]
        for k in range(bit - 1, -1, -1):
            terms.append([*p[k + 1: bit + 1], g[k]])
        terms.append([*p[: bit + 1], "cin"])
        out[f"c{bit + 1}"] = b.or_products(terms)
    return b.gates, [*p, *g, "cin"], out


def sum_block():
    b = Builder()
    c = ["cin", "c1", "c2", "c3"]
    out = {f"s{i}": b.xor2(f"p{i}", c[i]) for i in range(4)}
    return b.gates, [*(f"p{i}" for i in range(4)), *c], out


def carry_gating_cell():
    gates = [Gate("simd_mode", "simd_mode", "mode_n"),
             Gate("cout_in", "mode_n", "carry_n"),
             Gate("carry_n", "carry_n", "cin_out")]
    return gates, ["cout_in", "simd_mode"], {"cin_out": "cin_out"}


BLOCKS = {"pg_block": pg_block, "carry_block": carry_block,
          "sum_block": sum_block, "carry_gating_cell": carry_gating_cell}


def write_layout(path: Path, gates, inputs, outputs) -> int:
    nets = defaultdict(list)
    for i, g in enumerate(gates):
        nets[g.a].append((i, "a"))
        if g.b != g.a:
            nets[g.b].append((i, "b"))
        else:
            nets[g.b].append((i, "b"))
    for i, g in enumerate(gates):
        nets[g.out].append((i, "out"))
    for port, net in {**{n: n for n in inputs}, **outputs}.items():
        if net not in nets:
            raise ValueError(f"missing net for port {port}: {net}")
    body = ["magic", "tech scmos"]
    max_x = (len(gates) - 1) * PITCH + 50
    for i in range(len(gates)):
        x = i * PITCH
        body += [f"use nand2 I{i}", "timestamp 0", f"transform 1 0 {x} 0 1 0",
                 f"box {x - 6} 0 {x + 50} 100"]
    body += ["<< metal1 >>", f"rect -6 0 {max_x} 10", f"rect -6 90 {max_x} 100"]
    labels = []
    for k, (net, terms) in enumerate(nets.items()):
        track = TRACK_START + k * TRACK_PITCH
        xs = [i * PITCH + PIN_LOCAL[pin][0] for i, pin in terms]
        body.append("<< m345c >>")
        for x in xs:
            body += [f"rect {x-2} {PIN_ESCAPE_Y-2} {x+3} {PIN_ESCAPE_Y+3}",
                     f"rect {x-2} {track-2} {x+3} {track+3}"]
        body.append("<< metal3 >>")
        for (i, pin), x in zip(terms, xs):
            ly = PIN_LOCAL[pin][1]
            body.append(f"rect {x-2} {min(ly, PIN_ESCAPE_Y)-2} {x+3} {max(ly, PIN_ESCAPE_Y)+3}")
        for x in xs:
            body.append(f"rect {x-2} {track-2} {x+3} {track+3}")
        body.append("<< metal5 >>")
        body += [f"rect {x-2} {PIN_ESCAPE_Y-2} {x+3} {track+3}" for x in xs]
        body.append("<< metal4 >>")
        body += [f"rect {x-2} {PIN_ESCAPE_Y-2} {x+3} {PIN_ESCAPE_Y+3}" for x in xs]
        body.append(f"rect {min(xs)-2} {track-2} {max(xs)+3} {track+3}")
        labels.append((net, min(xs), track))
    body.append("<< labels >>")
    port_nets = set(inputs) | set(outputs.values())
    for net, x, y in labels:
        if net not in port_nets:
            body.append(f"rlabel metal4 {x} {y} {x} {y} 3 {net}")
    p = 1
    for name in inputs:
        i, pin = nets[name][0]
        x, y = i * PITCH + PIN_LOCAL[pin][0], PIN_LOCAL[pin][1]
        body += [f"rlabel metal3 {x} {y} {x} {y} 3 {name}", f"port {p} w"]
        p += 1
    for name, net in outputs.items():
        i = next(i for i, g in enumerate(gates) if g.out == net)
        x = i * PITCH + 28
        body += [f"rlabel metal3 {x} 50 {x} 50 3 {name}", f"port {p} e"]
        p += 1
    body += ["rlabel metal1 18 95 18 95 1 vdd", f"port {p} n"]
    body += ["rlabel metal1 18 5 18 5 5 gnd", f"port {p + 1} s", "<< end >>"]
    path.write_text("\n".join(body) + "\n")
    return len(nets)


def main() -> None:
    for name, fn in BLOCKS.items():
        gates, inputs, outputs = fn()
        n = write_layout(CELL_DIR / f"{name}.mag", gates, inputs, outputs)
        w = (len(gates) - 1) * PITCH + 56
        h = TRACK_START + (n - 1) * TRACK_PITCH + 3
        print(f"{name:18s}: {len(gates):3d} NAND2, {n:3d} nets, "
              f"{w}λ x {h}λ ({w*0.09:.1f} µm x {h*0.09:.1f} µm)")


if __name__ == "__main__":
    main()
