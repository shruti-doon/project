#!/usr/bin/env python3
"""Generate a routed, NAND2-only four-bit CLA MAGIC cell.

Every signal uses one dedicated metal4 horizontal trunk. Metal5 drops connect
the trunk to each metal3 NAND2 pin. This avoids same-layer wire crossings and
keeps the standard-cell implementation and routes in a single extracted cell.
"""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path


MAGIC_DIR = Path(__file__).resolve().parent
CELL_DIR = MAGIC_DIR / "cells"
OUTPUT = CELL_DIR / "cla_4bit_layout.mag"
PITCH = 64
PIN_ESCAPE_Y = 110
TRACK_START = 140
TRACK_PITCH = 12


@dataclass
class Gate:
    a: str
    b: str
    out: str


class Builder:
    def __init__(self) -> None:
        self.gates: list[Gate] = []
        self.counter = 0

    def nand(self, a: str, b: str) -> str:
        out = f"n{self.counter}"
        self.counter += 1
        self.gates.append(Gate(a, b, out))
        return out

    def inv(self, a: str) -> str:
        return self.nand(a, a)

    def and2(self, a: str, b: str) -> str:
        return self.inv(self.nand(a, b))

    def and_many(self, factors: list[str]) -> str:
        result = factors[0]
        for factor in factors[1:]:
            result = self.and2(result, factor)
        return result

    def xor2(self, a: str, b: str) -> str:
        t0 = self.nand(a, b)
        t1 = self.nand(a, t0)
        t2 = self.nand(b, t0)
        return self.nand(t1, t2)

    def or_products(self, products: list[list[str]]) -> str:
        # A NAND of the factors gives each product term in complemented form.
        negated_terms = []
        for factors in products:
            if len(factors) == 1:
                negated_terms.append(self.inv(factors[0]))
            else:
                prefix = self.and_many(factors[:-1])
                negated_terms.append(self.nand(prefix, factors[-1]))

        if len(negated_terms) == 1:
            return self.inv(negated_terms[0])
        result = self.nand(negated_terms[0], negated_terms[1])
        for term in negated_terms[2:]:
            result = self.nand(self.inv(result), term)
        return result

    def build(self) -> tuple[list[Gate], dict[str, str]]:
        a = [f"a{i}" for i in range(4)]
        b = [f"b{i}" for i in range(4)]
        p = [self.xor2(a[i], b[i]) for i in range(4)]
        g = [self.and2(a[i], b[i]) for i in range(4)]

        c = ["cin"]
        for bit in range(4):
            terms = [[g[bit]]]
            for k in range(bit - 1, -1, -1):
                terms.append([*p[k + 1 : bit + 1], g[k]])
            terms.append([*p[: bit + 1], "cin"])
            c.append(self.or_products(terms))

        outputs = {f"s{i}": self.xor2(p[i], c[i]) for i in range(4)}
        outputs["cout"] = c[4]
        return self.gates, outputs


def write_layout(gates: list[Gate], outputs: dict[str, str]) -> None:
    if not gates:
        raise RuntimeError("empty gate list")

    fanout: dict[str, list[tuple[int, str]]] = {}
    for index, gate in enumerate(gates):
        fanout.setdefault(gate.a, []).append((index, "a"))
        fanout.setdefault(gate.b, []).append((index, "b"))

    signal_terms: dict[str, list[tuple[int, str]]] = {
        name: terminals for name, terminals in fanout.items()
    }
    for index, gate in enumerate(gates):
        signal_terms.setdefault(gate.out, []).append((index, "out"))

    top_inputs = [f"a{i}" for i in range(4)] + [f"b{i}" for i in range(4)] + ["cin"]
    top_outputs = [f"s{i}" for i in range(4)] + ["cout"]
    port_nets = {name: name for name in top_inputs}
    port_nets.update(outputs)
    for port, net in port_nets.items():
        if net not in signal_terms:
            raise RuntimeError(f"top-level signal {port} maps to missing net {net}")

    max_x = (len(gates) - 1) * PITCH + 50
    top_y = TRACK_START + (len(signal_terms) - 1) * TRACK_PITCH + 4
    body = ["magic", "tech scmos"]

    for index in range(len(gates)):
        x = index * PITCH
        body.extend(
            [
                f"use nand2 I{index}",
                "timestamp 0",
                f"transform 1 0 {x} 0 1 0",
                f"box {x - 6} 0 {x + 50} 100",
            ]
        )

    # Join the repeated cell power rails on metal1.
    body.extend(
        [
            "<< metal1 >>",
            f"rect -6 0 {max_x} 10",
            f"rect -6 90 {max_x} 100",
        ]
    )

    # Route one M4 trunk per signal and M5 vertical drops to its terminals.
    for net_index, (net, terminals) in enumerate(signal_terms.items()):
        track_y = TRACK_START + net_index * TRACK_PITCH
        xs: list[int] = []
        body.append("<< m345c >>")
        for gate_index, pin in terminals:
            local_x, local_y = {"a": (16, 84), "b": (38, 84), "out": (28, 50)}[pin]
            x = gate_index * PITCH + local_x
            y = local_y
            xs.append(x)
            body.append(
                f"rect {x - 2} {PIN_ESCAPE_Y - 2} {x + 3} {PIN_ESCAPE_Y + 3}"
            )
            body.append(f"rect {x - 2} {track_y - 2} {x + 3} {track_y + 3}")

        body.append("<< metal3 >>")
        for gate_index, pin in terminals:
            local_x, local_y = {"a": (16, 84), "b": (38, 84), "out": (28, 50)}[pin]
            x = gate_index * PITCH + local_x
            y = local_y
            body.append(
                f"rect {x - 2} {min(y, PIN_ESCAPE_Y) - 2} "
                f"{x + 3} {max(y, PIN_ESCAPE_Y) + 3}"
            )
        for gate_index, pin in terminals:
            local_x, _ = {"a": (16, 84), "b": (38, 84), "out": (28, 50)}[pin]
            x = gate_index * PITCH + local_x
            body.append(
                f"rect {x - 2} {track_y - 2} {x + 3} {track_y + 3}"
            )

        body.append("<< metal5 >>")
        for gate_index, pin in terminals:
            local_x, local_y = {"a": (16, 84), "b": (38, 84), "out": (28, 50)}[pin]
            x = gate_index * PITCH + local_x
            body.append(
                f"rect {x - 2} {PIN_ESCAPE_Y - 2} {x + 3} {track_y + 3}"
            )

        body.append("<< metal4 >>")
        for gate_index, pin in terminals:
            local_x, _ = {"a": (16, 84), "b": (38, 84), "out": (28, 50)}[pin]
            x = gate_index * PITCH + local_x
            body.append(
                f"rect {x - 2} {PIN_ESCAPE_Y - 2} {x + 3} {PIN_ESCAPE_Y + 3}"
            )
        body.append(
            f"rect {min(xs) - 2} {track_y - 2} {max(xs) + 3} {track_y + 3}"
        )

    # Put externally visible ports on the first matching child-cell pin.
    body.append("<< labels >>")
    next_port = 1
    for name in top_inputs:
        gate_index, pin = signal_terms[port_nets[name]][0]
        local_x, local_y = {"a": (16, 84), "b": (38, 84), "out": (28, 50)}[pin]
        x, y = gate_index * PITCH + local_x, local_y
        body.extend([f"rlabel metal3 {x} {y} {x} {y} 3 {name}", f"port {next_port} w"])
        next_port += 1
    for name in top_outputs:
        net = port_nets[name]
        gate_index = next(i for i, gate in enumerate(gates) if gate.out == net)
        pin = "out"
        local_x, local_y = {"a": (16, 84), "b": (38, 84), "out": (28, 50)}[pin]
        x, y = gate_index * PITCH + local_x, local_y
        body.extend([f"rlabel metal3 {x} {y} {x} {y} 3 {name}", f"port {next_port} e"])
        next_port += 1
    body.extend(
        [
            f"rlabel metal1 18 95 18 95 1 vdd",
            f"port {next_port} n",
        ]
    )
    next_port += 1
    body.extend(["rlabel metal1 18 5 18 5 5 gnd", f"port {next_port} s", "<< end >>"])
    OUTPUT.write_text("\n".join(body) + "\n")
    print(f"Wrote {OUTPUT} with {len(gates)} NAND2 gates and {len(signal_terms)} routed nets; height {top_y} lambda")


def main() -> None:
    gates, outputs = Builder().build()
    write_layout(gates, outputs)


if __name__ == "__main__":
    main()
