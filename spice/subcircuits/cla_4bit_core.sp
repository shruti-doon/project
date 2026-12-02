* ==============================================================================
* Module: cla_4bit_core.sp
* Description: 4-bit Carry Lookahead Adder core (combinational)
* Ports: a0 a1 a2 a3 b0 b1 b2 b3 cin s0 s1 s2 s3 cout vdd gnd
* ==============================================================================

.include "standard_cells.sp"

.subckt cla_4bit_core a0 a1 a2 a3 b0 b1 b2 b3 cin s0 s1 s2 s3 cout vdd gnd

* ------------------------------------------------------------------------------
* 1. Propagate and Generate generation
*    pi = ai ^ bi
*    gi = ai & bi
* ------------------------------------------------------------------------------
Xxor_p0 a0 b0 p0 vdd gnd xor2
Xand_g0 a0 b0 g0 vdd gnd and2

Xxor_p1 a1 b1 p1 vdd gnd xor2
Xand_g1 a1 b1 g1 vdd gnd and2

Xxor_p2 a2 b2 p2 vdd gnd xor2
Xand_g2 a2 b2 g2 vdd gnd and2

Xxor_p3 a3 b3 p3 vdd gnd xor2
Xand_g3 a3 b3 g3 vdd gnd and2

* ------------------------------------------------------------------------------
* 2. Carry Lookahead Generator Logic
* ------------------------------------------------------------------------------

* --- Carry c1: c1 = g0 | (p0 & cin) ---
Xand_c1_t1 p0 cin c1_t1 vdd gnd and2
Xnor_c1 g0 c1_t1 c1_bar vdd gnd nor2
Xinv_c1 c1_bar c1 vdd gnd inv

* --- Carry c2: c2 = g1 | (p1 & g0) | (p1 & p0 & cin) ---
Xand_c2_t1 p1 g0 c2_t1 vdd gnd and2
Xand_c2_t2 p1 p0 cin c2_t2 vdd gnd and3
* 3-input OR: nor3 + inv
Mnor_c2_1 int_c2 g1 vdd vdd CMOSP W=5.40u L=0.18u
Mnor_c2_2 int2_c2 c2_t1 int_c2 vdd CMOSP W=5.40u L=0.18u
Mnor_c2_3 c2_bar c2_t2 int2_c2 vdd CMOSP W=5.40u L=0.18u
Mnor_c2_4 c2_bar g1 gnd gnd CMOSN W=0.90u L=0.18u
Mnor_c2_5 c2_bar c2_t1 gnd gnd CMOSN W=0.90u L=0.18u
Mnor_c2_6 c2_bar c2_t2 gnd gnd CMOSN W=0.90u L=0.18u
Xinv_c2 c2_bar c2 vdd gnd inv

* --- Carry c3: c3 = g2 | (p2 & g1) | (p2 & p1 & g0) | (p2 & p1 & p0 & cin) ---
Xand_c3_t1 p2 g1 c3_t1 vdd gnd and2
Xand_c3_t2 p2 p1 g0 c3_t2 vdd gnd and3
Xand_c3_t3 p2 p1 p0 cin c3_t3 vdd gnd and4

* 4-input OR: nor4 + inv
Mnor_c3_1 int_c3 g2 vdd vdd CMOSP W=7.20u L=0.18u
Mnor_c3_2 int2_c3 c3_t1 int_c3 vdd CMOSP W=7.20u L=0.18u
Mnor_c3_3 int3_c3 c3_t2 int2_c3 vdd CMOSP W=7.20u L=0.18u
Mnor_c3_4 c3_bar c3_t3 int3_c3 vdd CMOSP W=7.20u L=0.18u
Mnor_c3_5 c3_bar g2 gnd gnd CMOSN W=0.90u L=0.18u
Mnor_c3_6 c3_bar c3_t1 gnd gnd CMOSN W=0.90u L=0.18u
Mnor_c3_7 c3_bar c3_t2 gnd gnd CMOSN W=0.90u L=0.18u
Mnor_c3_8 c3_bar c3_t3 gnd gnd CMOSN W=0.90u L=0.18u
Xinv_c3 c3_bar c3 vdd gnd inv

* --- Carry c4 (cout): c4 = g3 | (p3 & g2) | (p3 & p2 & g1) | (p3 & p2 & p1 & g0) | (p3 & p2 & p1 & p0 & cin) ---
Xand_c4_t1 p3 g2 c4_t1 vdd gnd and2
Xand_c4_t2 p3 p2 g1 c4_t2 vdd gnd and3
Xand_c4_t3 p3 p2 p1 g0 c4_t3 vdd gnd and4
Xand_c4_t4 p3 p2 p1 p0 cin c4_t4 vdd gnd and5

* 5-input OR: nor5 + inv
Mnor_c4_1 int_c4 g3 vdd vdd CMOSP W=9.00u L=0.18u
Mnor_c4_2 int2_c4 c4_t1 int_c4 vdd CMOSP W=9.00u L=0.18u
Mnor_c4_3 int3_c4 c4_t2 int2_c4 vdd CMOSP W=9.00u L=0.18u
Mnor_c4_4 int4_c4 c4_t3 int3_c4 vdd CMOSP W=9.00u L=0.18u
Mnor_c4_5 c4_bar c4_t4 int4_c4 vdd CMOSP W=9.00u L=0.18u
Mnor_c4_6 c4_bar g3 gnd gnd CMOSN W=0.90u L=0.18u
Mnor_c4_7 c4_bar c4_t1 gnd gnd CMOSN W=0.90u L=0.18u
Mnor_c4_8 c4_bar c4_t2 gnd gnd CMOSN W=0.90u L=0.18u
Mnor_c4_9 c4_bar c4_t3 gnd gnd CMOSN W=0.90u L=0.18u
Mnor_c4_10 c4_bar c4_t4 gnd gnd CMOSN W=0.90u L=0.18u
Xinv_c4 c4_bar cout vdd gnd inv

* ------------------------------------------------------------------------------
* 3. Sum Bit Generation
*    si = pi ^ ci
* ------------------------------------------------------------------------------
Xxor_s0 p0 cin s0 vdd gnd xor2
Xxor_s1 p1 c1  s1 vdd gnd xor2
Xxor_s2 p2 c2  s2 vdd gnd xor2
Xxor_s3 p3 c3  s3 vdd gnd xor2

.ends cla_4bit_core
