* NGSPICE file created from cla_4bit_layout.ext - technology: scmos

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

.subckt cla_4bit_layout a0 a1 a2 a3 b0 b1 b2 b3 cin s0 s1 s2 s3 cout vdd gnd
XI80 I80/a I80/b I81/b vdd gnd nand2
XI81 I81/a I81/b s1 vdd gnd nand2
XI70 I70/b I70/b I71/a vdd gnd nand2
XI82 I83/a I84/a I84/b vdd gnd nand2
XI71 I71/a I71/b I72/b vdd gnd nand2
XI60 I75/a I79/a I61/b vdd gnd nand2
XI83 I83/a I84/b I85/a vdd gnd nand2
XI72 I72/b I72/b I73/a vdd gnd nand2
XI61 I61/b I61/b I62/a vdd gnd nand2
XI50 I50/b I50/b I67/a vdd gnd nand2
XI84 I84/a I84/b I85/b vdd gnd nand2
XI73 I73/a I73/b cout vdd gnd nand2
XI62 I62/a I83/a I63/b vdd gnd nand2
XI51 I87/a I51/b I67/b vdd gnd nand2
XI40 I75/a I79/a I41/b vdd gnd nand2
XI85 I85/a I85/b s2 vdd gnd nand2
XI74 I75/a cin I76/b vdd gnd nand2
XI63 I63/b I63/b I64/a vdd gnd nand2
XI52 I83/a I87/a I53/b vdd gnd nand2
XI41 I41/b I41/b I42/a vdd gnd nand2
XI30 I30/b I30/b I31/a vdd gnd nand2
XI87 I87/a I88/b I89/a vdd gnd nand2
XI86 I87/a I88/a I88/b vdd gnd nand2
XI76 cin I76/b I77/b vdd gnd nand2
XI75 I75/a I76/b I77/a vdd gnd nand2
XI65 I65/b I65/b I66/a vdd gnd nand2
XI64 I64/a I87/a I65/b vdd gnd nand2
XI54 I54/a I54/b I69/b vdd gnd nand2
XI53 I53/b I53/b I54/a vdd gnd nand2
XI43 I43/b I43/b I44/a vdd gnd nand2
XI42 I42/a I83/a I43/b vdd gnd nand2
XI32 I32/a I32/b I33/b vdd gnd nand2
XI31 I31/a cin I34/b vdd gnd nand2
XI21 I21/b I21/b I51/b vdd gnd nand2
XI20 a2 b2 I21/b vdd gnd nand2
XI10 b2 I9/b I11/b vdd gnd nand2
XI88 I88/a I88/b I89/b vdd gnd nand2
XI77 I77/a I77/b s0 vdd gnd nand2
XI66 I66/a cin I73/b vdd gnd nand2
XI55 I79/a I83/a I56/b vdd gnd nand2
XI44 I44/a cin I49/b vdd gnd nand2
XI33 I33/b I33/b I34/a vdd gnd nand2
XI22 a3 b3 I23/b vdd gnd nand2
XI11 I11/a I11/b I83/a vdd gnd nand2
XI89 I89/a I89/b s3 vdd gnd nand2
XI78 I79/a I80/a I80/b vdd gnd nand2
XI67 I67/a I67/b I68/b vdd gnd nand2
XI56 I56/b I56/b I57/a vdd gnd nand2
XI45 I45/a I45/b I46/b vdd gnd nand2
XI34 I34/a I34/b I84/a vdd gnd nand2
XI23 I23/b I23/b I50/b vdd gnd nand2
XI12 a3 b3 I14/b vdd gnd nand2
XI0 a0 b0 I2/b vdd gnd nand2
XI79 I79/a I80/b I81/a vdd gnd nand2
XI68 I68/b I68/b I69/a vdd gnd nand2
XI57 I57/a I87/a I58/b vdd gnd nand2
XI46 I46/b I46/b I47/a vdd gnd nand2
XI35 I51/b I51/b I45/a vdd gnd nand2
XI24 I59/b I59/b I26/a vdd gnd nand2
XI13 a3 I14/b I15/a vdd gnd nand2
XI1 a0 I2/b I3/a vdd gnd nand2
XI69 I69/a I69/b I70/b vdd gnd nand2
XI58 I58/b I58/b I59/a vdd gnd nand2
XI47 I47/a I47/b I48/b vdd gnd nand2
XI36 I83/a I54/b I45/b vdd gnd nand2
XI25 I75/a cin I26/b vdd gnd nand2
XI14 b3 I14/b I15/b vdd gnd nand2
XI2 b0 I2/b I3/b vdd gnd nand2
XI59 I59/a I59/b I71/b vdd gnd nand2
XI48 I48/b I48/b I49/a vdd gnd nand2
XI37 I79/a I83/a I38/b vdd gnd nand2
XI26 I26/a I26/b I80/a vdd gnd nand2
XI15 I15/a I15/b I87/a vdd gnd nand2
XI3 I3/a I3/b I75/a vdd gnd nand2
XI49 I49/a I49/b I88/a vdd gnd nand2
XI38 I38/b I38/b I39/a vdd gnd nand2
XI27 I54/b I54/b I32/a vdd gnd nand2
XI16 a0 b0 I17/b vdd gnd nand2
XI4 a1 b1 I6/b vdd gnd nand2
XI39 I39/a I59/b I47/b vdd gnd nand2
XI28 I79/a I59/b I32/b vdd gnd nand2
XI17 I17/b I17/b I59/b vdd gnd nand2
XI5 a1 I6/b I7/a vdd gnd nand2
XI29 I75/a I79/a I30/b vdd gnd nand2
XI19 I19/b I19/b I54/b vdd gnd nand2
XI18 a1 b1 I19/b vdd gnd nand2
XI6 b1 I6/b I7/b vdd gnd nand2
XI7 I7/a I7/b I79/a vdd gnd nand2
XI9 a2 I9/b I11/a vdd gnd nand2
XI8 a2 b2 I9/b vdd gnd nand2
.ends

