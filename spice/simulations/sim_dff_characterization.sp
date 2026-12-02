* DFF clock-to-Q measurement (schematic, NAND2 master-slave DFF from standard_cells.sp)
* Setup and hold are measured separately by dff_timing.py.
.include "../models/TSMC_180nm.txt"
.include "../subcircuits/standard_cells.sp"
Vdd vdd 0 DC 1.8
Rgnd gnd 0 0.001
* CLK: period=4ns, HIGH from (2+4k)ns to (4+4k)ns
Vclk clk 0 PULSE(0 1.8 2.0ns 50ps 50ps 2.0ns 4.0ns)
* D pattern: starts LOW
*   goes HIGH at 5.80ns (before CLK#2 at 6.0ns) => Q rises: tcq_lh
*   goes LOW  at 13.80ns (before CLK#4 at 14.0ns) => Q falls: tcq_hl
Vd d 0 PULSE(0 1.8 5.80ns 50ps 50ps 8.0ns 16.0ns)
Xdff clk d q qb vdd gnd dff
Xload q q_inv vdd gnd inv
.tran 1ps 16ns
.control
run
set curplottitle= "Shruti-Dhasmana-2022102081-PartI-Q4-DFF-schematic"
plot v(clk)+4 v(d)+2 v(q)
* tcq_lh: CLK rise#2 (at ~6.025ns) -> Q rise#1 (at ~6.138ns)
meas tran tcq_lh trig v(clk) val=0.9 rise=2 targ v(q) val=0.9 rise=1
* tcq_hl: CLK rise#4 (at ~14.025ns) -> Q fall. Q was held at 1.8V.
*   Use td= to search for Q fall AFTER the trigger window
meas tran tcq_hl trig v(clk) val=0.9 rise=4 targ v(q) val=0.9 fall=1 td=14.05e-9
print tcq_lh tcq_hl
.endc
.end
