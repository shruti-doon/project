* ==============================================================================
* Module: simd_cla_8bit_top.sp
* Description: 8-bit SIMD-Reconfigurable CLA Adder
* ==============================================================================

.include "cla_4bit_core.sp"
.include "carry_gating_cell.sp"

.subckt simd_cla_8bit_top a0 a1 a2 a3 a4 a5 a6 a7 b0 b1 b2 b3 b4 b5 b6 b7 cin simd_mode s0 s1 s2 s3 s4 s5 s6 s7 cout_lo cout_hi vdd gnd

* Instance 0: Lower 4-bit CLA (CLA0)
Xcla0 a0 a1 a2 a3 b0 b1 b2 b3 cin s0 s1 s2 s3 cout_cla0 vdd gnd cla_4bit_core

* Carry-gating cell
Xgate cout_cla0 simd_mode cin_cla1 vdd gnd carry_gating_cell

* Instance 1: Upper 4-bit CLA (CLA1)
Xcla1 a4 a5 a6 a7 b4 b5 b6 b7 cin_cla1 s4 s5 s6 s7 cout_hi vdd gnd cla_4bit_core

* Lower carry out: 1-ohm link exposes CLA0's carry as the cout_lo port
R_cout_lo cout_cla0 cout_lo 1
.ends simd_cla_8bit_top
