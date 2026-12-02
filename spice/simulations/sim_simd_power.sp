* ==============================================================================
* Simulation: Power Consumption Comparison (10 Cycles at schematic fmax)
* Tclk = tcq + tpd,worst + tsetup + max(thold,0)
*      = 128.6 ps + 711.4 ps (SIMD mode 0 Cin->S7) + 130.9 ps + 0 = 0.971 ns (1.030 GHz)
* (DFF values from dff_schematic_timing.txt, delay from sim_simd_comparison.sp)
* Compares:
*   1. P_baseline (Direct 8-bit CLA)
*   2. P_simd_mode0 (SIMD 8-bit mode)
*   3. P_simd_mode1 (SIMD dual 4-bit mode)
* ==============================================================================
.include "../models/TSMC_180nm.txt"
.include "../subcircuits/cla_4bit_core.sp"
.include "../subcircuits/carry_gating_cell.sp"

* Individual power supplies for each circuit to measure current separately
Vdd1 vdd1 0 DC 1.8
Vdd2 vdd2 0 DC 1.8
Vdd3 vdd3 0 DC 1.8
Rgnd gnd 0 0.001

* Inputs A = 0xFF, B = 0x00
Va0 a0 0 DC 1.8
Va1 a1 0 DC 1.8
Va2 a2 0 DC 1.8
Va3 a3 0 DC 1.8
Va4 a4 0 DC 1.8
Va5 a5 0 DC 1.8
Va6 a6 0 DC 1.8
Va7 a7 0 DC 1.8

Vb0 b0 0 DC 0.0
Vb1 b1 0 DC 0.0
Vb2 b2 0 DC 0.0
Vb3 b3 0 DC 0.0
Vb4 b4 0 DC 0.0
Vb5 b5 0 DC 0.0
Vb6 b6 0 DC 0.0
Vb7 b7 0 DC 0.0

* Cin changes once per clock cycle (rise, fall, rise, ...) so every transition
* settles inside the cycle; identical activity for all three circuits.
Vcin cin 0 PULSE(0 1.8 0.971ns 0.05ns 0.05ns 0.921ns 1.942ns)

* SIMD mode 0 (0V) and mode 1 (1.8V)
Vm0 mode0 0 DC 0.0
Vm1 mode1 0 DC 1.8

* 1. Baseline Adder
Xb_cla0 a0 a1 a2 a3 b0 b1 b2 b3 cin b_s0 b_s1 b_s2 b_s3 b_cout0 vdd1 gnd cla_4bit_core
Xb_cla1 a4 a5 a6 a7 b4 b5 b6 b7 b_cout0 b_s4 b_s5 b_s6 b_s7 b_cout1 vdd1 gnd cla_4bit_core
Xb_lds0 b_s0 b_bufs0 vdd1 gnd inv
Xb_lds1 b_s1 b_bufs1 vdd1 gnd inv
Xb_lds2 b_s2 b_bufs2 vdd1 gnd inv
Xb_lds3 b_s3 b_bufs3 vdd1 gnd inv
Xb_lds4 b_s4 b_bufs4 vdd1 gnd inv
Xb_lds5 b_s5 b_bufs5 vdd1 gnd inv
Xb_lds6 b_s6 b_bufs6 vdd1 gnd inv
Xb_lds7 b_s7 b_bufs7 vdd1 gnd inv
Xb_ldc b_cout1 b_bufc vdd1 gnd inv

* 2. SIMD Adder Mode 0 (8-bit)
Xs0_cla0 a0 a1 a2 a3 b0 b1 b2 b3 cin s0_s0 s0_s1 s0_s2 s0_s3 s0_cout0 vdd2 gnd cla_4bit_core
Xs0_gate s0_cout0 mode0 s0_cin1 vdd2 gnd carry_gating_cell
Xs0_cla1 a4 a5 a6 a7 b4 b5 b6 b7 s0_cin1 s0_s4 s0_s5 s0_s6 s0_s7 s0_cout1 vdd2 gnd cla_4bit_core
Xs0_lds0 s0_s0 s0_bufs0 vdd2 gnd inv
Xs0_lds1 s0_s1 s0_bufs1 vdd2 gnd inv
Xs0_lds2 s0_s2 s0_bufs2 vdd2 gnd inv
Xs0_lds3 s0_s3 s0_bufs3 vdd2 gnd inv
Xs0_lds4 s0_s4 s0_bufs4 vdd2 gnd inv
Xs0_lds5 s0_s5 s0_bufs5 vdd2 gnd inv
Xs0_lds6 s0_s6 s0_bufs6 vdd2 gnd inv
Xs0_lds7 s0_s7 s0_bufs7 vdd2 gnd inv
Xs0_ldc s0_cout1 s0_bufc vdd2 gnd inv

* 3. SIMD Adder Mode 1 (Dual 4-bit)
Xs1_cla0 a0 a1 a2 a3 b0 b1 b2 b3 cin s1_s0 s1_s1 s1_s2 s1_s3 s1_cout0 vdd3 gnd cla_4bit_core
Xs1_gate s1_cout0 mode1 s1_cin1 vdd3 gnd carry_gating_cell
Xs1_cla1 a4 a5 a6 a7 b4 b5 b6 b7 s1_cin1 s1_s4 s1_s5 s1_s6 s1_s7 s1_cout1 vdd3 gnd cla_4bit_core
Xs1_lds0 s1_s0 s1_bufs0 vdd3 gnd inv
Xs1_lds1 s1_s1 s1_bufs1 vdd3 gnd inv
Xs1_lds2 s1_s2 s1_bufs2 vdd3 gnd inv
Xs1_lds3 s1_s3 s1_bufs3 vdd3 gnd inv
Xs1_lds4 s1_s4 s1_bufs4 vdd3 gnd inv
Xs1_lds5 s1_s5 s1_bufs5 vdd3 gnd inv
Xs1_lds6 s1_s6 s1_bufs6 vdd3 gnd inv
Xs1_lds7 s1_s7 s1_bufs7 vdd3 gnd inv
Xs1_ldc s1_cout1 s1_bufc vdd3 gnd inv

.tran 0.005ns 11.652ns
.control
run
set curplottitle= "Shruti-Dhasmana-2022102081-PartII-Q4b-supply-current"
plot i(vdd1) i(vdd2) i(vdd3)
* 10 clock cycles: 2T .. 12T
meas tran i_base avg i(vdd1) from=1.942ns to=11.652ns
meas tran i_simd0 avg i(vdd2) from=1.942ns to=11.652ns
meas tran i_simd1 avg i(vdd3) from=1.942ns to=11.652ns
let p_base = -i_base * 1.8
let p_simd0 = -i_simd0 * 1.8
let p_simd1 = -i_simd1 * 1.8

let penalty_pct = (p_simd0 - p_base) / p_base * 100
print i_base i_simd0 i_simd1 p_base p_simd0 p_simd1 penalty_pct
.endc
.end
