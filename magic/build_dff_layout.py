#!/usr/bin/env python3
"""Build a routed positive-edge DFF from the DRC-clean NAND2 layout cell."""
from dataclasses import dataclass
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "cells" / "dff.mag"
PITCH, ESCAPE, TRACK, TRACK_PITCH = 64, 110, 140, 12


@dataclass(frozen=True)
class Gate:
    a: str
    b: str
    out: str


def build() -> tuple[list[Gate], dict[str, str]]:
    gates: list[Gate] = []

    def nand(a: str, b: str) -> str:
        net = f"n{len(gates)}"
        gates.append(Gate(a, b, net))
        return net

    clk_b = nand("clk", "clk")
    d_b = nand("d", "d")
    master_s_b = nand("d", clk_b)
    master_r_b = nand(d_b, clk_b)
    master_q = nand(master_s_b, "n5")
    master_qb = nand(master_r_b, master_q)
    slave_s_b = nand(master_q, "clk")
    slave_r_b = nand(master_qb, "clk")
    q = nand(slave_s_b, "n9")
    qb = nand(slave_r_b, q)
    # Repeated output nets are connected by name in the generated layout.
    assert q == "n8" and qb == "n9"
    top = {"clk": "clk", "d": "d", "q": q, "qb": qb}
    return gates, top


def write(gates: list[Gate], top: dict[str, str]) -> None:
    fanout: dict[str, list[tuple[int, str]]] = {}
    for i, gate in enumerate(gates):
        fanout.setdefault(gate.a, []).append((i, "a"))
        fanout.setdefault(gate.b, []).append((i, "b"))
    terms = {net: pins[:] for net, pins in fanout.items()}
    for i, gate in enumerate(gates):
        terms.setdefault(gate.out, []).append((i, "out"))
    for net in top.values():
        if net not in terms:
            raise ValueError(f"Missing top-level net {net}")
    xmax = (len(gates) - 1) * PITCH + 50
    lines = ["magic", "tech scmos"]
    for i in range(len(gates)):
        x = i * PITCH
        lines.extend([f"use nand2 I{i}", "timestamp 0",
                      f"transform 1 0 {x} 0 1 0",
                      f"box {x - 6} 0 {x + 50} 100"])
    lines.extend(["<< metal1 >>", f"rect -6 0 {xmax} 10",
                  f"rect -6 90 {xmax} 100"])
    pinxy = {"a": (16, 84), "b": (38, 84), "out": (28, 50)}
    for k, (net, pins) in enumerate(terms.items()):
        ty = TRACK + k * TRACK_PITCH
        xs = [i * PITCH + pinxy[pin][0] for i, pin in pins]
        lines.append("<< m345c >>")
        for x in xs:
            lines.append(f"rect {x-2} {ESCAPE-2} {x+3} {ESCAPE+3}")
            lines.append(f"rect {x-2} {ty-2} {x+3} {ty+3}")
        lines.append("<< metal3 >>")
        for i, pin in pins:
            x, y = i * PITCH + pinxy[pin][0], pinxy[pin][1]
            lines.append(f"rect {x-2} {min(y,ESCAPE)-2} {x+3} {max(y,ESCAPE)+3}")
            lines.append(f"rect {x-2} {ty-2} {x+3} {ty+3}")
        lines.append("<< metal5 >>")
        for x in xs:
            lines.append(f"rect {x-2} {ESCAPE-2} {x+3} {ty+3}")
        lines.append("<< metal4 >>")
        for x in xs:
            lines.append(f"rect {x-2} {ESCAPE-2} {x+3} {ESCAPE+3}")
        lines.append(f"rect {min(xs)-2} {ty-2} {max(xs)+3} {ty+3}")
    lines.extend(["<< labels >>"])
    port = 1
    for port_name in ("clk", "d"):
        net = top[port_name]
        i, pin = terms[net][0]
        x, y = i * PITCH + pinxy[pin][0], pinxy[pin][1]
        lines.extend([f"rlabel metal3 {x} {y} {x} {y} 3 {port_name}", f"port {port} w"])
        port += 1
    for port_name in ("q", "qb"):
        net = top[port_name]
        i = next(i for i, gate in enumerate(gates) if gate.out == net)
        x, y = i * PITCH + pinxy["out"][0], pinxy["out"][1]
        lines.extend([f"rlabel metal3 {x} {y} {x} {y} 3 {port_name}", f"port {port} e"])
        port += 1
    lines.extend([f"rlabel metal1 18 95 18 95 1 vdd", f"port {port} n"])
    port += 1
    lines.extend([f"rlabel metal1 18 5 18 5 5 gnd", f"port {port} s", "<< end >>"])
    OUT.write_text("\n".join(lines) + "\n")
    print(f"Wrote {OUT}: {len(gates)} NAND2 gates, {len(terms)} routed nets")


if __name__ == "__main__":
    g, t = build()
    write(g, t)
