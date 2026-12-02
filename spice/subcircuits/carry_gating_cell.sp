* ==============================================================================
* Module: carry_gating_cell.sp
* Description: Inter-block carry gating logic for SIMD operation
* Ports: cout_in simd_mode cin_out vdd gnd
*
* Function:
*   simd_mode = 0 => cin_out = cout_in  (8-bit mode)
*   simd_mode = 1 => cin_out = 0        (dual 4-bit SIMD mode)
*   cin_out = cout_in AND (NOT simd_mode)
*
* Static CMOS implementation with three NAND2 gates (12 transistors),
* identical to the MAGIC layouts magic/cells/carry_gating_cell.mag and the
* gate embedded in magic/cells/simd_cla_8bit_layout.mag:
*   mode_n  = NAND(simd_mode, simd_mode)   = NOT simd_mode
*   carry_n = NAND(cout_in, mode_n)
*   cin_out = NAND(carry_n, carry_n)       = cout_in AND NOT simd_mode
* NAND2 sizing (standard_cells.sp): Wp = Wn = 1.8 um (20 lambda), L = 0.18 um.
* The carry path cout_in -> cin_out is two gate delays; simd_mode is static
* during an addition, so its extra stage is off the critical path.
* ==============================================================================

.include "standard_cells.sp"

.subckt carry_gating_cell cout_in simd_mode cin_out vdd gnd
Xmode simd_mode simd_mode mode_n vdd gnd nand2
Xgate cout_in mode_n carry_n vdd gnd nand2
Xbuf carry_n carry_n cin_out vdd gnd nand2
.ends carry_gating_cell
