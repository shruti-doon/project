* NGSPICE file created from dff.ext - technology: scmos

.global Vdd Gnd 

.subckt nand2 a b out vdd gnd
M1000 gnd b a_12_16# Gnd nfet w=1.8u l=0.18u
+  ad=1.296p pd=5.04u as=1.296p ps=5.04u
M1001 out b vdd vdd pfet w=1.8u l=0.18u
+  ad=2.592p pd=10.08u as=2.592p ps=10.08u
M1002 out a vdd vdd pfet w=1.8u l=0.18u
+  ad=0p pd=0u as=0p ps=0u
M1003 a_12_16# a out Gnd nfet w=1.8u l=0.18u
+  ad=0p pd=0u as=1.296p ps=5.04u
.ends

.subckt dff clk d q qb vdd gnd
XI0 clk clk I3/b vdd gnd nand2
XI1 d d I3/a vdd gnd nand2
XI2 d I3/b I4/a vdd gnd nand2
XI3 I3/a I3/b I5/a vdd gnd nand2
XI4 I4/a I7/a I6/a vdd gnd nand2
XI5 I5/a I6/a I7/a vdd gnd nand2
XI6 I6/a clk I8/a vdd gnd nand2
XI7 I7/a clk I9/a vdd gnd nand2
XI9 I9/a q qb vdd gnd nand2
XI8 I8/a qb q vdd gnd nand2
.ends

