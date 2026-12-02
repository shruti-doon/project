#!/usr/bin/env python3
"""Generate a flat, routed 4-bit registered CLA from NAND2 geometry."""
from dataclasses import dataclass
from pathlib import Path

from build_cla_nand import Builder as ClaBuilder

HERE = Path(__file__).resolve().parent
OUT = HERE / "cells" / "cla_4bit_registered_layout.mag"
PITCH, ESCAPE, TRACK_START, TRACK_PITCH = 64, 110, 140, 12


@dataclass(frozen=True)
class Gate:
    a: str
    b: str
    out: str


gates: list[Gate] = []


def nand(a: str, b: str, out: str | None = None, prefix: str = "N") -> str:
    net = out or f"{prefix}{len(gates)}"
    gates.append(Gate(a, b, net))
    return net


def add_dff(prefix: str, d: str, clk: str, q: str, qb: str) -> None:
    """Positive-edge master/slave DFF using complementary NAND latch equations."""
    clkb = nand(clk, clk, f"{prefix}_clkb")
    db = nand(d, d, f"{prefix}_db")
    ms = nand(d, clkb, f"{prefix}_ms")
    mr = nand(db, clkb, f"{prefix}_mr")
    mq = nand(ms, f"{prefix}_mqb", q if False else f"{prefix}_mq")
    mqb = nand(mr, mq, f"{prefix}_mqb")
    ss = nand(mq, clk, f"{prefix}_ss")
    sr = nand(mqb, clk, f"{prefix}_sr")
    # q/qb names are predeclared on the final cross-coupled NAND pair.
    nand(ss, qb, q)
    nand(sr, q, qb)


def build_logic() -> tuple[list[str], list[str]]:
    input_names = [f"a{i}" for i in range(4)] + [f"b{i}" for i in range(4)] + ["cin"]
    output_names = [f"s{i}" for i in range(4)] + ["cout"]
    for name in input_names:
        add_dff(f"IR_{name}", name, "clk", f"r_{name}", f"rb_{name}")

    cla_gates, cla_outputs = ClaBuilder().build()
    rename = {f"a{i}": f"r_a{i}" for i in range(4)}
    rename.update({f"b{i}": f"r_b{i}" for i in range(4)})
    rename["cin"] = "r_cin"
    for gate in cla_gates:
        a, b = rename.get(gate.a, f"CLA_{gate.a}"), rename.get(gate.b, f"CLA_{gate.b}")
        out = f"CLA_{gate.out}"
        gates.append(Gate(a, b, out))
    for name in output_names:
        core = f"CLA_{cla_outputs[name]}"
        add_dff(f"OR_{name}", core, "clk", name, f"ob_{name}")
    return input_names, output_names


def write_layout(inputs: list[str], outputs: list[str]) -> None:
    fanout: dict[str, list[tuple[int, str]]] = {}
    for i, gate in enumerate(gates):
        fanout.setdefault(gate.a, []).append((i, "a"))
        fanout.setdefault(gate.b, []).append((i, "b"))
    terms = {net: pins[:] for net, pins in fanout.items()}
    for i, gate in enumerate(gates):
        terms.setdefault(gate.out, []).append((i, "out"))

    pinxy = {"a": (16, 84), "b": (38, 84), "out": (28, 50)}
    xmax = (len(gates) - 1) * PITCH + 50
    lines = ["magic", "tech scmos"]
    for i in range(len(gates)):
        x = i * PITCH
        lines.extend([f"use nand2 I{i}", "timestamp 0", f"transform 1 0 {x} 0 1 0",
                      f"box {x-6} 0 {x+50} 100"])
    lines.extend(["<< metal1 >>", f"rect -6 0 {xmax} 10", f"rect -6 90 {xmax} 100"])

    # Each signal has one M4 trunk; M5 drops avoid crossing unrelated nets.
    for k, (net, pins) in enumerate(terms.items()):
        ty = TRACK_START + k * TRACK_PITCH
        xs = [i * PITCH + pinxy[pin][0] for i, pin in pins]
        lines.append("<< m345c >>")
        for x in xs:
            lines.extend([f"rect {x-2} {ESCAPE-2} {x+3} {ESCAPE+3}",
                          f"rect {x-2} {ty-2} {x+3} {ty+3}"])
        lines.append("<< metal3 >>")
        for i, pin in pins:
            x, y = i * PITCH + pinxy[pin][0], pinxy[pin][1]
            lines.extend([f"rect {x-2} {min(y,ESCAPE)-2} {x+3} {max(y,ESCAPE)+3}",
                          f"rect {x-2} {ty-2} {x+3} {ty+3}"])
        lines.append("<< metal5 >>")
        for x in xs: lines.append(f"rect {x-2} {ESCAPE-2} {x+3} {ty+3}")
        lines.append("<< metal4 >>")
        for x in xs: lines.append(f"rect {x-2} {ESCAPE-2} {x+3} {ESCAPE+3}")
        lines.append(f"rect {min(xs)-2} {ty-2} {max(xs)+3} {ty+3}")

    # Internal net labels make the extracted hierarchy inspectable in SPICE.
    lines.append("<< labels >>")
    for k, (net, pins) in enumerate(terms.items()):
        ty = TRACK_START + k * TRACK_PITCH
        x = min(i * PITCH + pinxy[pin][0] for i, pin in pins)
        lines.append(f"rlabel metal4 {x} {ty} {x} {ty} 4 {net}")

    # External pins attach directly to NAND2 transistor terminals.
    port = 1
    for name in inputs + ["clk"]:
        i, pin = next((i,p) for i,g in enumerate(gates) for p,n in (("a",g.a),("b",g.b)) if n == name)
        x,y = i*PITCH+pinxy[pin][0], pinxy[pin][1]
        lines.extend([f"rlabel metal3 {x} {y} {x} {y} 3 {name}", f"port {port} w"])
        port += 1
    for name in outputs:
        i = next(i for i,g in enumerate(gates) if g.out == name)
        x,y = i*PITCH+pinxy["out"][0], pinxy["out"][1]
        lines.extend([f"rlabel metal3 {x} {y} {x} {y} 3 {name}", f"port {port} e"])
        port += 1
    lines.extend([f"rlabel metal1 18 95 18 95 1 vdd", f"port {port} n"])
    port += 1
    lines.extend([f"rlabel metal1 18 5 18 5 5 gnd", f"port {port} s", "<< end >>"])
    OUT.write_text("\n".join(lines) + "\n")
    print(f"Wrote {OUT}: {len(gates)} NAND2 gates, {len(terms)} routed nets")


if __name__ == "__main__":
    inputs, outputs = build_logic()
    write_layout(inputs, outputs)
