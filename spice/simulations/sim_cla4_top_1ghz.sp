* ==============================================================================
* Simulation: Full Registered 4-bit CLA Adder (Fig 1(i))
* Checks registered operation at 1 GHz and measures average supply power
* ==============================================================================
.include "../models/TSMC_180nm.txt"
.include "../subcircuits/cla_4bit_core.sp"

Vdd vdd 0 DC 1.8
Rgnd gnd 0 0.001

* Clock at 1.0 GHz (Period = 1.0ns, High=0.5ns, tr=tf=50ps)
Vclk clk 0 PULSE(0 1.8 0.5ns 0.05ns 0.05ns 0.45ns 1.0ns)

* Inputs A = 4'b1111, B = 4'b0000
Va0 a0 0 DC 1.8
Va1 a1 0 DC 1.8
Va2 a2 0 DC 1.8
Va3 a3 0 DC 1.8

Vb0 b0 0 DC 0.0
Vb1 b1 0 DC 0.0
Vb2 b2 0 DC 0.0
Vb3 b3 0 DC 0.0

* Cin toggles every 2 cycles (Period 2ns)
Vcin cin 0 PULSE(0 1.8 1.2ns 0.05ns 0.05ns 0.95ns 2.0ns)

* Input Registers (DFFs)
Xdff_a0 clk a0 a0_reg a0_regb vdd gnd dff
Xdff_a1 clk a1 a1_reg a1_regb vdd gnd dff
Xdff_a2 clk a2 a2_reg a2_regb vdd gnd dff
Xdff_a3 clk a3 a3_reg a3_regb vdd gnd dff

Xdff_b0 clk b0 b0_reg b0_regb vdd gnd dff
Xdff_b1 clk b1 b1_reg b1_regb vdd gnd dff
Xdff_b2 clk b2 b2_reg b2_regb vdd gnd dff
Xdff_b3 clk b3 b3_reg b3_regb vdd gnd dff

Xdff_cin clk cin cin_reg cin_regb vdd gnd dff

* Combinational CLA Core
Xcla a0_reg a1_reg a2_reg a3_reg b0_reg b1_reg b2_reg b3_reg cin_reg s0_comb s1_comb s2_comb s3_comb c4_comb vdd gnd cla_4bit_core

* Output Registers (DFFs)
Xdff_s0 clk s0_comb s0_out s0_outb vdd gnd dff
Xdff_s1 clk s1_comb s1_out s1_outb vdd gnd dff
Xdff_s2 clk s2_comb s2_out s2_outb vdd gnd dff
Xdff_s3 clk s3_comb s3_out s3_outb vdd gnd dff
Xdff_c4 clk c4_comb c4_out c4_outb vdd gnd dff

* Load inverters driving specified loads
Xload_s0 s0_out s0_buf vdd gnd inv
Xload_s1 s1_out s1_buf vdd gnd inv
Xload_s2 s2_out s2_buf vdd gnd inv
Xload_s3 s3_out s3_buf vdd gnd inv
Xload_c4 c4_out c4_buf vdd gnd inv

* Schematic timing budget: tcq 128.6 ps + Cin->S3 (falling Cin) 337.8 ps + tsetup 130.9 ps
* = 597 ps (1.67 GHz), so 1 GHz checks function with margin.
* Registered Cin alternates 1,0,1,... from the 1.525 ns edge, so the output registers
* must alternate S=0000/C4=1 and S=1111/C4=0 every cycle.
.tran 0.005ns 6ns
.control
run
set curplottitle= "Shruti-Dhasmana-2022102081-PartI-Q6-registered-CLA-1GHz"
plot v(clk) v(cin)+2 v(s0_out)+4 v(s3_out)+6 v(c4_out)+8
wrdata cla4_top_1ghz.dat v(clk) v(cin) v(s0_out) v(s3_out) v(c4_out) i(vdd)

* Functional samples just before the following clock edge
meas tran s3_a find v(s3_out) at=3.4ns
meas tran c4_a find v(c4_out) at=3.4ns
meas tran s3_b find v(s3_out) at=4.4ns
meas tran c4_b find v(c4_out) at=4.4ns
meas tran s3_c find v(s3_out) at=5.4ns
meas tran c4_c find v(c4_out) at=5.4ns
let func_ok = (s3_a lt 0.9) and (c4_a gt 0.9) and (s3_b gt 0.9) and (c4_b lt 0.9) and (s3_c lt 0.9) and (c4_c gt 0.9)
print func_ok

* Measure average current over 4 full clock cycles (2ns to 6ns)
meas tran i_avg avg i(vdd) from=2ns to=6ns
let p_avg = -i_avg * 1.8
print i_avg p_avg
.endc
.end
