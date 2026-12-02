* ==============================================================================
* Simulation: Test 4-bit CLA Combinational Core
* Vector 1: A = 1111 (1.8V), B = 0000 (0V), Cin transitions 0 -> 1 at 2.0ns
* Spec Critical Path Check: Sum flips from 1111 to 0000, Cout flips from 0 to 1
* ==============================================================================
.include "../models/TSMC_180nm.txt"
.include "../subcircuits/cla_4bit_core.sp"

Vdd vdd 0 DC 1.8
Rgnd gnd 0 0.001

* Inputs A = 4'b1111 (all high)
Va0 a0 0 DC 1.8
Va1 a1 0 DC 1.8
Va2 a2 0 DC 1.8
Va3 a3 0 DC 1.8

* Inputs B = 4'b0000 (all low)
Vb0 b0 0 DC 0.0
Vb1 b1 0 DC 0.0
Vb2 b2 0 DC 0.0
Vb3 b3 0 DC 0.0

* Cin toggles 0 -> 1 at 2.0ns (tr = tf = 50ps)
Vcin cin 0 PULSE(0 1.8 2.0ns 0.05ns 0.05ns 3.0ns 8.0ns)

* Instantiate CLA core
Xcla a0 a1 a2 a3 b0 b1 b2 b3 cin s0 s1 s2 s3 cout vdd gnd cla_4bit_core

* Load inverters on each output bit (Spec requirement: Wp/Wn = 20lambda/10lambda = 1.8u/0.9u)
Xload_s0 s0 s0_buf vdd gnd inv
Xload_s1 s1 s1_buf vdd gnd inv
Xload_s2 s2 s2_buf vdd gnd inv
Xload_s3 s3 s3_buf vdd gnd inv
Xload_c4 cout cout_buf vdd gnd inv

* Cin rises at 2.0 ns (S 1111->0000, C4 0->1) and falls at 5.05 ns (reverse).
.tran 0.005ns 8ns
.control
run
set curplottitle= "Shruti-Dhasmana-2022102081-PartI-Q6-CLA4-critical-path-designA-schematic"
wrdata cla4_crit.dat v(cin) v(s0) v(s1) v(s2) v(s3) v(cout)
plot v(cin) v(s0) v(s1) v(s2) v(s3) v(cout)

* tpHL of sums / tpLH of C4: Cin rising edge (0.9 V) to outputs (0.9 V)
meas tran tpd_s0 trig v(cin) val=0.9 rise=1 targ v(s0) val=0.9 fall=1
meas tran tpd_s1 trig v(cin) val=0.9 rise=1 targ v(s1) val=0.9 fall=1
meas tran tpd_s2 trig v(cin) val=0.9 rise=1 targ v(s2) val=0.9 fall=1
meas tran tpd_s3 trig v(cin) val=0.9 rise=1 targ v(s3) val=0.9 fall=1
meas tran tpd_cout trig v(cin) val=0.9 rise=1 targ v(cout) val=0.9 rise=1
* tpLH of sums / tpHL of C4: Cin falling edge
meas tran tpd_s0_r trig v(cin) val=0.9 fall=1 targ v(s0) val=0.9 rise=1
meas tran tpd_s1_r trig v(cin) val=0.9 fall=1 targ v(s1) val=0.9 rise=1
meas tran tpd_s2_r trig v(cin) val=0.9 fall=1 targ v(s2) val=0.9 rise=1
meas tran tpd_s3_r trig v(cin) val=0.9 fall=1 targ v(s3) val=0.9 rise=1
meas tran tpd_cout_f trig v(cin) val=0.9 fall=1 targ v(cout) val=0.9 fall=1

print tpd_s0 tpd_s1 tpd_s2 tpd_s3 tpd_cout
print tpd_s0_r tpd_s1_r tpd_s2_r tpd_s3_r tpd_cout_f
.endc
.end
