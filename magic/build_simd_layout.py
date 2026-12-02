#!/usr/bin/env python3
"""Build the active flat, NAND2-only SIMD 8-bit CLA layout."""

from build_simd_flat_layout import circuit, write_layout, CELL_DIR


if __name__ == "__main__":
    baseline, baseline_outputs = circuit(False)
    count = write_layout(CELL_DIR / "simd_baseline_8bit_flat.mag", baseline, baseline_outputs, False)
    print(f"Direct baseline: {len(baseline)} NAND2 gates; {count} routed signals")
    gates, outputs = circuit(True)
    count = write_layout(CELL_DIR / "simd_cla_8bit_layout.mag", gates, outputs, True)
    print(f"Active SIMD: {len(gates)} NAND2 gates; {count} routed signals")
