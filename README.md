# VLSI Design Course Project: 4-bit CLA and SIMD-Reconfigurable 8-bit Adder

Shruti Dhasmana (2022102081), VLSI Design, Monsoon 2026, IIIT Hyderabad.

A 4-bit carry look-ahead adder (CLA) registered between D flip-flops, and an
8-bit adder built from two of these CLAs. It can run as one 8-bit adder
(`simd_mode = 0`) or as two independent 4-bit adders (`simd_mode = 1`), using a
carry-gating cell between the blocks. The design goes from RTL through
transistor-level SPICE and MAGIC layout to an FPGA implementation.

The full report is [`final_report/2022102081.pdf`](final_report/2022102081.pdf)
(LaTeX source in `final_report/`).

## Tools
- Icarus Verilog + GTKWave (RTL)
- NGSPICE with the supplied TSMC 180 nm models, VDD = 1.8 V, L = 0.18 µm
- MAGIC with `SCN6M_DEEP.09.tech27` (λ = 0.09 µm)
- AMD Vivado 2026.2 on a RealDigital Urbana board (Spartan-7 XC7S50)
- Python 3 (matplotlib and Pillow only for figures: `python3 -m venv .venv && .venv/bin/pip install matplotlib pillow`)

## Repository layout
| Path | Contents |
|---|---|
| `verilog/` | Behavioural RTL (`cla_4bit`, `cla_4bit_top`, `carry_gating_cell`, `simd_cla_8bit`), testbenches in `tb/`, GTKWave setups in `gtkwave/` |
| `spice/models/` | TSMC 180 nm device models |
| `spice/subcircuits/` | Standard cells (NAND2, DFF, …), carry-gating cell, complex-gate CLA core, SIMD top, and `nand2_schematics.sp`: schematics generated from the same gate lists as the layouts |
| `spice/simulations/` | Schematic decks (critical path, registered CLA at 1 GHz, DFF, SIMD delay/power), DFF timing, transistor-level functional checks |
| `spice/plots/` | `make_plot_decks.py` writes the interactive plotting decks used for the report figures |
| `magic/` | Layout generators (`build_*.py`), layouts in `cells/`, extraction and checking scripts, results in `extracted/` |
| `fpga/` | Board wrappers (`src/`), Urbana constraints, build/program Tcl scripts, bitstreams, Vivado reports, lab checklist and labelled board guides |
| `final_report/` | Report source, figures and PDF |

## Design summary
- **Logic style:** static CMOS. The laid-out design uses a single NAND2 cell
  (Wp = Wn = 1.8 µm, L = 0.18 µm). The DFF is a 10-NAND2 master-slave flip-flop.
- **4-bit CLA:** P/G block (24 NAND2), carry look-ahead block (50), sum block
  (16). Registered top: 9 input DFFs + core + 5 output DFFs, 230 NAND2.
- **SIMD adder:** two CLA cores and a three-NAND2 carry-gating cell
  (`cin_hi = cout_lo · ¬simd_mode`), 183 NAND2.

## Key results
| Quantity | Value |
|---|---|
| DFF t_cq / t_setup / t_hold (post-layout) | 199.3 / 179.4 / −21.2 ps |
| CLA critical path t_pd,max (post-layout, C0↓ → S3↑) | 983.2 ps |
| Registered CLA f_max (verified on the extracted layout) | 0.384 GHz |
| Registered CLA average power at f_max / PDP | 4.976 mW / 4.89 pJ |
| SIMD delay penalty, Cin0 → S7 (post-layout) | +154.8 ps (+12.4 %) |
| SIMD power penalty, mode 0 vs baseline (post-layout) | +5.2 % |
| FPGA (XC7S50) | 26 / 32 LUTs (CLA / SIMD), timing met at 100 MHz |

## Reproducing
```bash
bash verilog/run_all.sh                 # RTL: exhaustive CLA, registered pipeline, SIMD (262,144 cases)
bash spice/simulations/run_all.sh       # schematic decks, DFF timing, transistor-level functional checks
bash magic/run_all_checks.sh            # DRC, LVS-style audit, extracted functional checks, block comparison
bash magic/run_all_checks.sh --characterize   # + post-layout DFF timing, f_max/power, SIMD penalties (~25 min)
python3 spice/plots/make_plot_decks.py  # plotting decks for the report figures
```

Post-layout netlists include MAGIC-extracted wiring capacitance (ground and
coupling) via `magic/add_extracted_caps.py`. Wire resistance is not modelled.
`magic/lvs_audit.py` checks device sizing, connectivity against the generator
netlists, and exhaustive logic for all active layouts (netgen is not required).
Every layout in `magic/cells/` is reproduced byte-for-byte by its `build_*.py`
generator.

### FPGA
```bash
cd fpga
source <vivado-install>/settings64.sh
vivado -mode batch -source build.tcl   -tclargs cla4   # or simd
vivado -mode batch -source program.tcl -tclargs cla4   # board connected over PROG UART
```
`fpga/LAB_CHECKLIST.md` lists the switch settings, LED meanings and
oscilloscope hookup (PMOD A) for each test.
