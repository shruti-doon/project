#!/usr/bin/env python3
"""Attach MAGIC extracted interconnect capacitance to an ext2spice deck.

Two kinds of capacitance are read from the MAGIC .ext files:

* ``node`` lines: each net's wiring/poly capacitance to substrate (ground).
  The SCN6M_DEEP tech file comments out diffusion and gate-overlap rules
  ("MODEL HANDLES THIS"), so this value is wiring only and does not double
  count the BSIM junction/overlap parasitics derived from ad/as/pd/ps.
* ``cap`` lines: coupling capacitance between two named nets.

Supply nets (vdd/gnd) are skipped because they are ideal sources in the
testbenches. Hierarchical names containing "/" are skipped in the parent
because the same net is covered by the child cell's own .ext file, which is
applied inside that child's .subckt (so every instance gets it).

Usage: add_extracted_caps.py top.spice top.ext output.spice
Child cell .ext files are looked up next to top.ext as <subckt>.ext.
"""
import re
import sys
from pathlib import Path

SUPPLIES = {"vdd", "gnd", "vss", "0"}
NODE_RE = re.compile(r'^node "([^"]+)" \S+ ([-+0-9.eE]+)', re.M)
CAP_RE = re.compile(r'^cap "([^"]+)" "([^"]+)" ([-+0-9.eE]+)$', re.M)


def cap_lines(ext_text: str, prefix: str) -> tuple[list[str], float, float]:
    lines: list[str] = []
    ground_af = coupling_af = 0.0
    for net, value in NODE_RE.findall(ext_text):
        c = float(value)
        if "/" in net or net.lower() in SUPPLIES or c <= 0:
            continue
        lines.append(f"C{prefix}G{len(lines)} {net} 0 {c / 1000:g}fF")
        ground_af += c
    for a, b, value in CAP_RE.findall(ext_text):
        c = float(value)
        if "/" in a or "/" in b or c <= 0:
            continue
        # Coupling to a supply rail is an AC ground; tie it to node 0.
        na = "0" if a.lower() in SUPPLIES else a
        nb = "0" if b.lower() in SUPPLIES else b
        if na == nb:
            continue
        lines.append(f"C{prefix}C{len(lines)} {na} {nb} {c / 1000:g}fF")
        coupling_af += c
    return lines, ground_af, coupling_af


def main() -> None:
    spice_path, ext_path, output_path = map(Path, sys.argv[1:4])
    spice = spice_path.read_text()
    top_name = ext_path.stem
    report = []

    def patch(match: re.Match) -> str:
        block, name = match.group(0), match.group(1)
        ext_file = ext_path if name == top_name else ext_path.with_name(f"{name}.ext")
        if not ext_file.exists():
            return block
        lines, g, c = cap_lines(ext_file.read_text(), re.sub(r"\W", "_", name).upper())
        report.append(f"{name}: {len(lines)} caps, ground {g / 1000:.1f} fF, coupling {c / 1000:.1f} fF")
        head, tail = block.rsplit("\n.ends", 1)
        return head + "\n" + "\n".join(lines) + "\n.ends" + tail

    patched, count = re.subn(r"(?ims)^\.subckt\s+(\S+).*?^\.ends[^\n]*", patch, spice)
    if not count or not report:
        raise SystemExit("No subcircuits with matching MAGIC .ext capacitance found")
    output_path.write_text(patched)
    print("Attached MAGIC extracted capacitance -> " + "; ".join(report))


if __name__ == "__main__":
    main()
