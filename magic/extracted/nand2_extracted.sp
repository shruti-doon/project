* NGSPICE file created from nand2.ext - technology: scmos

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

