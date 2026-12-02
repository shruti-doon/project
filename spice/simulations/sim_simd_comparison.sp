* ==============================================================================
* Simulation: Baseline 8-bit CLA vs SIMD-Reconfigurable 8-bit CLA
* Compares critical path delay from Cin,0 to S7 under A=0xFF, B=0x00, Cin toggling 0->1
* ==============================================================================
.include "../models/TSMC_180nm.txt"
.include "../subcircuits/cla_4bit_core.sp"
.include "../subcircuits/carry_gating_cell.sp"

Vdd vdd 0 DC 1.8
Rgnd gnd 0 0.001

* Inputs A = 0xFF (all 8 bits high), B = 0x00 (all 8 bits low)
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

* Cin toggles 0 -> 1 at 2.0ns
Vcin cin 0 PULSE(0 1.8 2.0ns 0.05ns 0.05ns 3.0ns 8.0ns)

* SIMD Control: mode 0 for 8-bit mode
Vmode simd_mode 0 DC 0.0

* ------------------------------------------------------------------------------
* CIRCUIT 1: Baseline 8-bit CLA (Direct connection between CLA0 cout and CLA1 cin)
* ------------------------------------------------------------------------------
Xbase_cla0 a0 a1 a2 a3 b0 b1 b2 b3 cin b_s0 b_s1 b_s2 b_s3 b_cout0 vdd gnd cla_4bit_core
Xbase_cla1 a4 a5 a6 a7 b4 b5 b6 b7 b_cout0 b_s4 b_s5 b_s6 b_s7 b_cout1 vdd gnd cla_4bit_core

* Load inverters on baseline outputs
* 20λ/10λ inverter load on every output
Xb_ld_s0 b_s0 b_buf_s0 vdd gnd inv
Xb_ld_s1 b_s1 b_buf_s1 vdd gnd inv
Xb_ld_s2 b_s2 b_buf_s2 vdd gnd inv
Xb_ld_s3 b_s3 b_buf_s3 vdd gnd inv
Xb_ld_s4 b_s4 b_buf_s4 vdd gnd inv
Xb_ld_s5 b_s5 b_buf_s5 vdd gnd inv
Xb_ld_s6 b_s6 b_buf_s6 vdd gnd inv
Xb_ld_s7 b_s7 b_buf_s7 vdd gnd inv
Xb_ldc b_cout1 b_bufc vdd gnd inv

* ------------------------------------------------------------------------------
* CIRCUIT 2: SIMD-Reconfigurable 8-bit CLA (Inter-block carry-gating cell inserted)
* ------------------------------------------------------------------------------
Xsimd_cla0 a0 a1 a2 a3 b0 b1 b2 b3 cin s_s0 s_s1 s_s2 s_s3 s_cout0 vdd gnd cla_4bit_core
Xsimd_gate s_cout0 simd_mode s_cin1 vdd gnd carry_gating_cell
Xsimd_cla1 a4 a5 a6 a7 b4 b5 b6 b7 s_cin1 s_s4 s_s5 s_s6 s_s7 s_cout1 vdd gnd cla_4bit_core

* Load inverters on SIMD outputs
* 20λ/10λ inverter load on every output
Xs_ld_s0 s_s0 s_buf_s0 vdd gnd inv
Xs_ld_s1 s_s1 s_buf_s1 vdd gnd inv
Xs_ld_s2 s_s2 s_buf_s2 vdd gnd inv
Xs_ld_s3 s_s3 s_buf_s3 vdd gnd inv
Xs_ld_s4 s_s4 s_buf_s4 vdd gnd inv
Xs_ld_s5 s_s5 s_buf_s5 vdd gnd inv
Xs_ld_s6 s_s6 s_buf_s6 vdd gnd inv
Xs_ld_s7 s_s7 s_buf_s7 vdd gnd inv
Xs_ldc s_cout1 s_bufc vdd gnd inv

.tran 0.005ns 5ns
.control
run
set curplottitle= "Shruti-Dhasmana-2022102081-PartII-Q4a-baseline-vs-SIMD-delay"
plot v(cin) v(b_s7) v(s_s7) v(b_cout1) v(s_cout1)
wrdata simd_comparison.dat v(cin) v(b_s7) v(s_s7) v(b_cout1) v(s_cout1)

* Baseline Delays
meas tran tpd_base_s7 trig v(cin) val=0.9 rise=1 targ v(b_s7) val=0.9 fall=1
meas tran tpd_base_cout trig v(cin) val=0.9 rise=1 targ v(b_cout1) val=0.9 rise=1

* SIMD Reconfigurable Delays
meas tran tpd_simd_s7 trig v(cin) val=0.9 rise=1 targ v(s_s7) val=0.9 fall=1
meas tran tpd_simd_cout trig v(cin) val=0.9 rise=1 targ v(s_cout1) val=0.9 rise=1

print tpd_base_s7 tpd_simd_s7 tpd_base_cout tpd_simd_cout
.endc
.end
