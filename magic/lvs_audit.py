#!/usr/bin/env python3
"""LVS-style audit of the active MAGIC layouts (no netgen required).

For every active layout this script extracts a fresh netlist with MAGIC and checks:

1. Devices: the NAND2 leaf cell is exactly 2 parallel PMOS (out-vdd) and a
   2-high series NMOS stack (out-x-gnd) with gates a/b, bulks tied to the
   rails, and L = 0.18 um (2 lambda) for every transistor (Ln = Lp).
   No stray transistors exist outside the NAND2 instances.
2. Connectivity (layout vs schematic): the extracted net partition of all
   instance pins (I<k>.a / .b / .out) must equal the partition implied by the
   generator's gate list, so any short (two nets merged) or open (one net
   split) is reported. Every instance's vdd/gnd pins must reach the rails, and
   every named port must land on the intended net.
3. Electrical sanity: every net has exactly one driver (or is a primary input),
   no gate input floats, and no output is left without a load or port.
4. Function: the *extracted* gate network is evaluated bit-parallel for every
   input combination and compared with the adder specification
   (CLA: 512 vectors; baseline 8-bit: 131,072; SIMD: 262,144 incl. both modes;
   registered CLA: the core between input and output registers, 512 vectors).
"""
from __future__ import annotations

import re
import subprocess
import sys
import tempfile
from collections import defaultdict
from pathlib import Path

MAGIC_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(MAGIC_DIR))
TECH = MAGIC_DIR / "SCN6M_DEEP.09.tech27"


# ------------------------------------------------------------ extraction ----
def extract(cell: str, work: Path) -> str:
    script = "extract all\next2spice lvs\next2spice\nquit -noprompt\n"
    subprocess.run(["magic", "-dnull", "-nocons", "-T", str(TECH), f"{cell}.mag"],
                   input=script, text=True, cwd=work, capture_output=True, check=True)
    return (work / f"{cell}.spice").read_text()


def subckts(spice: str) -> dict[str, tuple[list[str], list[list[str]]]]:
    text = re.sub(r"\n\+", " ", spice)
    out = {}
    for m in re.finditer(r"(?ims)^\.subckt\s+(\S+)([^\n]*)\n(.*?)^\.ends", text):
        lines = [l.split() for l in m.group(3).splitlines() if l.strip() and not l.startswith("*")]
        out[m.group(1)] = (m.group(2).split(), lines)
    return out


# ------------------------------------------------------------ 1. devices ----
def check_nand2(cells) -> list[str]:
    errs = []
    ports, body = cells["nand2"]
    if ports != ["a", "b", "out", "vdd", "gnd"]:
        errs.append(f"nand2 ports {ports}")
    devs = [l for l in body if l[0].upper().startswith("M")]
    params = lambda l: dict(p.lower().split("=") for p in l[6:] if "=" in p)
    for l in devs:
        if params(l).get("l") != "0.18u":
            errs.append(f"nand2 {l[0]} L={params(l).get('l')} (expected 0.18u)")
    p = [l for l in devs if l[5] == "pfet"]
    n = [l for l in devs if l[5] == "nfet"]
    if len(p) != 2 or len(n) != 2 or len(devs) != 4:
        return errs + [f"nand2 has {len(p)} pfet / {len(n)} nfet"]
    lo = lambda s: s.lower()
    if sorted(lo(l[2]) for l in p) != ["a", "b"] or any({lo(l[1]), lo(l[3])} != {"out", "vdd"} or lo(l[4]) != "vdd" for l in p):
        errs.append("nand2 PMOS are not two parallel devices out->vdd gated by a and b")
    ends = [{lo(l[1]), lo(l[3])} for l in n]
    mids = (ends[0] & ends[1]) - {"out", "gnd"}
    if (sorted(lo(l[2]) for l in n) != ["a", "b"] or len(mids) != 1
            or (ends[0] | ends[1]) != {"out", "gnd"} | mids or any(lo(l[4]) != "gnd" for l in n)):
        errs.append("nand2 NMOS are not a 2-high series stack out-x-gnd gated by a and b")
    w = {f"{l[5]}({lo(l[2])})": params(l)["w"] for l in devs}
    return errs, w


# ---------------------------------------------------- 2./3. connectivity ----
def instance_pins(cells, top):
    ports, body = cells[top]
    errs, pins = [], {}
    for l in body:
        tag = l[0].upper()
        if tag.startswith("M"):
            errs.append(f"stray transistor {l[0]} outside NAND2 cells")
        elif tag.startswith("C") or tag.startswith("R"):
            continue
        elif tag.startswith("X"):
            if l[-1] != "nand2":
                errs.append(f"unexpected subcell {l[-1]}")
                continue
            k = int(re.sub(r"\D", "", l[0]))
            a, b, out, vdd, gnd = (x.lower() for x in l[1:6])
            if vdd != "vdd" or gnd != "gnd":
                errs.append(f"I{k} supply pins on {vdd}/{gnd}")
            pins[k] = {"a": a, "b": b, "out": out}
    return [p.lower() for p in ports], pins, errs


def partition(pins: dict[int, dict[str, str]]) -> dict[str, frozenset]:
    nets = defaultdict(set)
    for k, pp in pins.items():
        for pin, net in pp.items():
            nets[net].add((k, pin))
    return {n: frozenset(t) for n, t in nets.items()}


def compare(ext_pins, gen_gates, port_map, ext_ports) -> list[str]:
    errs = []
    gen_pins = {k: {"a": g.a.lower(), "b": g.b.lower(), "out": g.out.lower()} for k, g in enumerate(gen_gates)}
    if set(ext_pins) != set(gen_pins):
        return [f"instance sets differ: layout {len(ext_pins)}, generator {len(gen_pins)}"]
    ep, gp = partition(ext_pins), partition(gen_pins)
    e_sets, g_sets = set(ep.values()), set(gp.values())
    for t in g_sets - e_sets:
        name = next(n for n, v in gp.items() if v == t)
        hits = {n for n, v in ep.items() if v & t}
        kind = "SHORT/merged with other net" if any(not ep[h] <= t for h in hits) else "OPEN/split"
        errs.append(f"net {name} ({len(t)} pins): {kind} -> layout nets {sorted(hits)[:4]}")
    for port, gnet in port_map.items():
        port = port.lower()
        if port not in ext_ports:
            errs.append(f"port {port} missing from extracted subckt")
        elif ep.get(port) != gp.get(gnet.lower()):
            errs.append(f"port {port} is not on generator net {gnet}")
    return errs


def sanity(pins, inputs, outputs) -> list[str]:
    errs = []
    drivers, loads = defaultdict(list), defaultdict(list)
    for k, pp in pins.items():
        drivers[pp["out"]].append(k)
        loads[pp["a"]].append(k); loads[pp["b"]].append(k)
    for net, d in drivers.items():
        if len(d) > 1:
            errs.append(f"net {net} has {len(d)} drivers (contention)")
        if net in inputs:
            errs.append(f"primary input {net} is also driven by I{d[0]}")
    for net in loads:
        if net not in drivers and net not in inputs:
            errs.append(f"floating gate input net {net} (no driver)")
    for net in drivers:
        if net not in loads and net not in outputs:
            errs.append(f"net {net} driven by I{drivers[net][0]} but unused")
    return errs


# ------------------------------------------------------------ 4. function ----
def evaluate(pins, assign: dict[str, int], mask: int) -> dict[str, int]:
    val = dict(assign)
    pending = dict(pins)
    while pending:
        ready = [k for k, p in pending.items() if p["a"] in val and p["b"] in val]
        if not ready:
            break  # remaining gates are sequential loops (registers)
        for k in ready:
            p = pending.pop(k)
            val[p["out"]] = ~(val[p["a"]] & val[p["b"]]) & mask
    return val


def vectors(nbits: int):
    """Bit-parallel patterns: variable i is the i-th bit of the vector index."""
    n = 1 << nbits
    mask = (1 << n) - 1
    pats = []
    for i in range(nbits):
        block = ((1 << (1 << i)) - 1) << (1 << i)  # 0..0 1..1 of length 2^(i+1)
        period = 1 << (i + 1)
        p = 0
        for start in range(0, n, period):
            p |= block << start
        pats.append(p & mask)
    return pats, n, mask


def check_function(pins, inmap: dict[str, int], outnets: dict[str, str], spec, nbits) -> list[str]:
    pats, n, mask = vectors(nbits)
    val = evaluate(pins, {net: pats[i] for net, i in inmap.items()}, mask)
    missing = [o for o, net in outnets.items() if net not in val]
    if missing:
        return [f"outputs not combinationally computable: {missing}"]
    bad = 0
    first = None
    for v in range(n):
        x = [(v >> i) & 1 for i in range(nbits)]
        exp = spec(x)
        got = {o: (val[net] >> v) & 1 for o, net in outnets.items()}
        if got != exp:
            bad += 1
            first = first or (x, exp, got)
    return [] if not bad else [f"{bad}/{n} vectors wrong, first {first}"]


def word(x, start, width):
    return sum(x[start + i] << i for i in range(width))


def cla_spec(a0, b0, c0, prefix_out="s", cout="cout"):
    def f(x):
        t = word(x, a0, 4) + word(x, b0, 4) + x[c0]
        r = {f"{prefix_out}{i}": (t >> i) & 1 for i in range(4)}
        r[cout] = t >> 4
        return r
    return f


def simd_spec(simd: bool):
    def f(x):
        a, b, c = word(x, 0, 8), word(x, 8, 8), x[16]
        mode = x[17] if simd else 0
        if mode:
            lo = (a & 15) + (b & 15) + c
            hi = (a >> 4) + (b >> 4)
            t = (lo & 15) | ((hi & 15) << 4)
            co = hi >> 4
        else:
            t = a + b + c
            co = t >> 8
        r = {f"s{i}": (t >> i) & 1 for i in range(8)}
        r["cout"] = co
        return r
    return f


# ------------------------------------------------------------------ main ----
def main() -> int:
    import build_cla_nand
    import build_dff_layout
    import build_simd_flat_layout
    import build_cla4_registered_layout as reg

    cla_gates, cla_out = build_cla_nand.Builder().build()
    dff_gates, dff_top = build_dff_layout.build()
    reg.gates.clear()
    reg.build_logic()
    reg_gates = list(reg.gates)
    simd_gates, simd_out = build_simd_flat_layout.circuit(True)
    base_gates, base_out = build_simd_flat_layout.circuit(False)

    cla_in = [*(f"a{i}" for i in range(4)), *(f"b{i}" for i in range(4)), "cin"]
    in8 = [*(f"a{i}" for i in range(8)), *(f"b{i}" for i in range(8)), "cin"]
    reg_core_out = {o: f"CLA_{cla_out[o]}".lower() for o in ["s0", "s1", "s2", "s3", "cout"]}
    reg_ports = {n: n for n in [*cla_in, "clk", "s0", "s1", "s2", "s3", "cout"]}
    cases = [
        # cell, generator gates, port map, primary inputs, outputs, function check
        ("dff", dff_gates, dff_top, ["clk", "d"], ["n8", "n9"], None),
        ("cla_4bit_layout", cla_gates, {**{n: n for n in cla_in}, **cla_out}, cla_in,
         list(cla_out),
         (dict(zip(cla_in, range(9))), {o: o for o in cla_out}, cla_spec(0, 4, 8), 9)),
        ("cla_4bit_registered_layout", reg_gates, reg_ports, [*cla_in, "clk"],
         ["s0", "s1", "s2", "s3", "cout"],
         ({f"r_{n}": i for i, n in enumerate(cla_in)}, reg_core_out, cla_spec(0, 4, 8), 9)),
        ("simd_baseline_8bit_flat", base_gates, {**{n: n for n in in8}, **base_out}, in8,
         list(base_out),
         (dict(zip(in8, range(17))), {o: o for o in base_out}, simd_spec(False), 17)),
        ("simd_cla_8bit_layout", simd_gates, {**{n: n for n in [*in8, "simd_mode"]}, **simd_out},
         [*in8, "simd_mode"], list(simd_out),
         (dict(zip([*in8, "simd_mode"], range(18))), {o: o for o in simd_out}, simd_spec(True), 18)),
    ]

    # Individual adder modules of Fig. 1(ii) and the stand-alone carry gate.
    from build_block_layouts import BLOCKS

    def pg_spec(x):
        r = {f"p{i}": x[i] ^ x[4 + i] for i in range(4)}
        r.update({f"g{i}": x[i] & x[4 + i] for i in range(4)})
        return r

    def carry_spec(x):
        p, g, c = x[0:4], x[4:8], x[8]
        r = {}
        for i in range(4):
            c = g[i] | (p[i] & c)
            r[f"c{i + 1}"] = c
        return r

    def sum_spec(x):
        c = [x[4], x[5], x[6], x[7]]
        return {f"s{i}": x[i] ^ c[i] for i in range(4)}

    def gate_spec(x):
        return {"cin_out": x[0] & (1 - x[1])}

    block_specs = {"pg_block": pg_spec, "carry_block": carry_spec,
                   "sum_block": sum_spec, "carry_gating_cell": gate_spec}
    for name, fn in BLOCKS.items():
        gates, ins, outs = fn()
        cases.insert(1, (name, gates, {**{n: n for n in ins}, **outs}, ins, list(outs),
                         (dict(zip(ins, range(len(ins)))), {o: o for o in outs},
                          block_specs[name], len(ins))))

    failed = False
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        for mag in (MAGIC_DIR / "cells").glob("*.mag"):
            (work / mag.name).write_bytes(mag.read_bytes())
        for cell, gates, port_map, inputs, outputs, func in cases:
            cells = subckts(extract(cell, work))
            res = check_nand2(cells)
            errs, widths = (res if isinstance(res, tuple) else (res, {}))
            ports, pins, e = instance_pins(cells, cell)
            errs += e
            errs += compare(pins, gates, port_map, ports)
            ins = {n.lower() for n in inputs}
            outs = {n.lower() for n in outputs}
            if cell == "cla_4bit_registered_layout":
                # register q/qb pairs are cross-coupled; unused qb outputs are expected
                outs |= {p["out"] for p in pins.values() if re.search(r"_(rb|ob)_|^(rb|ob)_", p["out"])}
            if cell == "dff":
                outs |= {"n8", "n9"}
            errs += [x for x in sanity(pins, ins, outs) if not (cell != "dff" and "unused" in x and re.search(r"(rb_|ob_)", x))]
            ftxt = "n/a (sequential; see run_dff_check.sh)"
            if func:
                inmap, outnets, spec, nbits = func
                inmap = {k.lower(): v for k, v in inmap.items()}
                outnets = {k: v.lower() for k, v in outnets.items()}
                ferr = check_function(pins, inmap, outnets, spec, nbits)
                errs += ferr
                ftxt = f"{1 << nbits} vectors " + ("PASS" if not ferr else "FAIL")
            status = "PASS" if not errs else "FAIL"
            failed |= bool(errs)
            print(f"{cell:28s} {status}  instances={len(pins):3d}  devices={4*len(pins):4d}  function: {ftxt}")
            for x in errs[:12]:
                print(f"    - {x}")
        print(f"NAND2 leaf: L=0.18u on all devices; widths {widths}")
    print("RESULT:", "FAIL" if failed else "PASS (all layouts match their netlists and the adder spec)")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
