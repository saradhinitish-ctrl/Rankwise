from questions_physics_maths import q, Q  # same registry
# ---------------- Chemistry (computed where a number exists; conceptual items are flagged manual) ----------------
q("chem-basic-concepts","num",1,r"Find the number of moles in $5.6\ \text{L}$ of a gas at STP.","5.6/22.4",["$n=\\frac{V}{22.4}=\\frac{5.6}{22.4}=0.25$ mol."],"mol")
q("chem-basic-concepts","num",2,r"$4\ \text{g}$ of NaOH ($M=40$) is dissolved to make $500\ \text{mL}$ of solution. Find its molarity.","(4/40)/0.5",["$n=0.1$ mol, $V=0.5$ L.","$M=0.1/0.5=0.2$ mol L$^{-1}$."],"M")
q("chem-basic-concepts","num",3,r"Find the mass of $\text{CO}_2$ (in g) produced on complete combustion of $12\ \text{g}$ of carbon.","12/12*44",["$C+O_2\\to CO_2$.","$12$ g C $=1$ mol gives $1$ mol CO$_2=44$ g."],"g")

q("chem-atomic-structure","num",1,r"Find the radius of the second Bohr orbit of hydrogen in $\text{\AA}$. ($a_0=0.529\ \text{\AA}$)","0.529*2**2/1",["$r_n=a_0\\frac{n^2}{Z}=0.529\\times4=2.116\\ \\text{\\AA}$."],"Å")
q("chem-atomic-structure","num",2,r"Find the spin-only magnetic moment of $\text{Fe}^{3+}$ ($\text{Z}=26$) in BM.","sqrt(5*(5+2))",["$Fe^{3+}:[Ar]3d^5$, five unpaired electrons.","$\\mu=\\sqrt{n(n+2)}=\\sqrt{35}=5.92$ BM."],"BM")
q("chem-atomic-structure","mcq",2,r"The number of radial nodes in a $3p$ orbital is","3-1-1",["Radial nodes $=n-l-1=3-1-1=1$."],distract=["v+1","v+2","v*0+0"])

q("chem-bonding","num",1,r"Find the bond order of $\text{O}_2^+$ (valence-shell MO count: $10$ bonding, $5$ antibonding electrons).","(10-5)/2",["Bond order $=\\frac{N_b-N_a}{2}=\\frac{10-5}{2}=2.5$."])
q("chem-bonding","mcq",2,r"The shape of $\text{XeF}_4$ is","",["Xe has $4$ bond pairs and $2$ lone pairs: $sp^3d^2$, lone pairs trans."],correct="square planar",wrong=["tetrahedral","see-saw","octahedral"])
q("chem-bonding","mcq",2,r"Which of the following has the highest lattice energy?","",["Lattice energy increases with charge and decreases with ionic size: $MgO$ ($2+,2-$, small ions) is highest."],correct="MgO",wrong=["NaCl","KBr","CsI"])

q("chem-thermodynamics","num",1,r"For a reaction at $300\ \text{K}$, $\Delta U=-5.0\ \text{kJ}$ and $\Delta n_g=-1$. Find $\Delta H$ in kJ. ($R=8.3\ \text{J K}^{-1}\text{mol}^{-1}$)","-5.0+(-1)*8.3*300/1000",["$\\Delta H=\\Delta U+\\Delta n_gRT=-5.0-2.49=-7.49$ kJ."],"kJ")
q("chem-thermodynamics","num",2,r"A reaction has $\Delta H=-40\ \text{kJ}$ and $\Delta S=-100\ \text{J K}^{-1}$ at $300\ \text{K}$. Find $\Delta G$ in kJ.","-40-300*(-100)/1000",["$\\Delta G=\\Delta H-T\\Delta S=-40-300(-0.1)=-10$ kJ."],"kJ")
q("chem-thermodynamics","num",3,r"Given $\text{C(s)}+\text{O}_2\to\text{CO}_2$, $\Delta H=-394$ and $\text{CO}+\tfrac12\text{O}_2\to\text{CO}_2$, $\Delta H=-283$ (kJ). Find $\Delta H$ for $\text{C(s)}+\tfrac12\text{O}_2\to\text{CO}$ in kJ.","-394-(-283)",["Subtract the second equation from the first (Hess's law).","$\\Delta H=-394+283=-111$ kJ."],"kJ")

q("chem-solutions","num",1,r"$6\ \text{g}$ of urea ($M=60$) is dissolved in $200\ \text{g}$ of water. Find the elevation in boiling point in K. ($K_b=0.52$)","0.52*(6/60)/0.2",["$m=\\frac{0.1}{0.2}=0.5$ mol kg$^{-1}$.","$\\Delta T_b=K_bm=0.26$ K."],"K")
q("chem-solutions","num",2,r"Pure liquids A and B have vapour pressures $80$ and $40\ \text{mmHg}$. Find the total vapour pressure of an ideal solution with $0.25$ mole fraction of A, in mmHg.","0.25*80+0.75*40",["$P=x_AP_A^\\circ+x_BP_B^\\circ=20+30=50$ mmHg."],"mmHg")
q("chem-solutions","num",3,r"Find the van't Hoff factor if $\text{NaCl}$ is $90\%$ dissociated.","1+0.9",["$i=1+\\alpha(n-1)=1+0.9(2-1)=1.9$."])

q("chem-equilibrium","num",1,r"Find the pH of $0.01\ \text{M}$ HCl.","2",["$[H^+]=10^{-2}$, $pH=2$."])
q("chem-equilibrium","num",2,r"Find the pH of $0.1\ \text{M}$ acetic acid ($K_a=1.8\times10^{-5}$). ($\log1.34=0.127$)","3-0.127",["$[H^+]=\\sqrt{K_aC}=\\sqrt{1.8\\times10^{-6}}=1.34\\times10^{-3}$.","$pH=3-0.127=2.87$."])
q("chem-equilibrium","num",3,r"For $N_2+3H_2\rightleftharpoons2NH_3$, $K_c=4\ \text{(mol/L)}^{-2}$ at $T=\frac{100}{R}$ K with $R$ in L atm. Find $K_p$ in atm$^{-2}$ ($K_p=K_c(RT)^{\Delta n_g}$).","4*(100)**(-2)",["$\\Delta n_g=2-4=-2$, $RT=100$.","$K_p=4\\times100^{-2}=4\\times10^{-4}$."])

q("chem-redox-electrochem","num",1,r"Find the mass of copper deposited (g) when $2\ \text{A}$ flows for $965\ \text{s}$ through $\text{CuSO}_4$. ($M=63.5$, $F=96500$)","63.5*2*965/(2*96500)",["$m=\\frac{MIt}{nF}=\\frac{63.5\\times2\\times965}{2\\times96500}=0.635$ g."],"g")
q("chem-redox-electrochem","num",2,r"Find $E_{cell}$ in V for $\text{Zn}|\text{Zn}^{2+}(0.01\ \text{M})\|\text{Cu}^{2+}(1\ \text{M})|\text{Cu}$ with $E^\circ=1.10\ \text{V}$. ($\log10^{2}=2$)","1.10-0.0591/2*log(0.01/1,10)",["$E=E^\\circ-\\frac{0.0591}{2}\\log\\frac{[Zn^{2+}]}{[Cu^{2+}]}=1.10-0.02955(-2)$.","$=1.159$ V."],"V")
q("chem-redox-electrochem","num",2,r"Find the oxidation number of Cr in $\text{K}_2\text{Cr}_2\text{O}_7$.","(7*2-2)/2",["$2(+1)+2x+7(-2)=0\\Rightarrow x=+6$."])

q("chem-kinetics","num",1,r"A first-order reaction has $k=0.0693\ \text{min}^{-1}$. Find the half-life in min.","0.693/0.0693",["$t_{1/2}=\\frac{0.693}{k}=10$ min."],"min")
q("chem-kinetics","num",2,r"For a first-order reaction with $t_{1/2}=20\ \text{min}$, find the time for $75\%$ completion in min.","2*20",["$75\\%$ completion needs two half-lives.","$t=40$ min."],"min")
q("chem-kinetics","num",3,r"The rate of a reaction doubles when $T$ rises from $300$ to $310\ \text{K}$. Find $E_a$ in kJ mol$^{-1}$. ($R=8.3$, $\ln2=0.693$)","8.3*0.693*(300*310)/(10)/1000",["$\\ln\\frac{k_2}{k_1}=\\frac{E_a}{R}\\frac{T_2-T_1}{T_1T_2}$.","$E_a=\\frac{8.3\\times0.693\\times300\\times310}{10}=53.5$ kJ mol$^{-1}$."],"kJ/mol")

q("chem-periodicity","mcq",1,r"Which has the largest atomic radius?","",["Radius increases down a group and decreases across a period; Cs is lowest-left among the options."],correct="Cs",wrong=["Na","K","Li"])
q("chem-periodicity","mcq",2,r"The correct order of first ionisation enthalpy is","",["Be ($2s^2$, full) is higher than B ($2p^1$); N ($2p^3$, half full) is higher than O."],correct="Li < B < Be < C < O < N",wrong=["Li < Be < B < C < N < O","B < Li < Be < C < O < N","Li < B < Be < C < N < O"])
q("chem-periodicity","mcq",2,r"Which of the following isoelectronic ions has the smallest radius?","",["For isoelectronic species radius falls as nuclear charge rises: $Al^{3+}$ has $Z=13$."],correct=r"$\text{Al}^{3+}$",wrong=[r"$\text{Mg}^{2+}$",r"$\text{Na}^{+}$",r"$\text{O}^{2-}$"])

q("chem-p-block","mcq",1,r"The most acidic oxoacid among the following is","",["Acid strength rises with the number of terminal oxygens on the central halogen."],correct=r"$\text{HClO}_4$",wrong=[r"$\text{HClO}_3$",r"$\text{HClO}_2$",r"$\text{HClO}$"])
q("chem-p-block","mcq",2,r"Which noble gas forms the most compounds?","",["Xenon has the lowest ionisation enthalpy among the common noble gases that form stable compounds."],correct="Xe",wrong=["He","Ne","Ar"])
q("chem-p-block","mcq",2,r"Ozone is produced by the action of silent electric discharge on","",["$3O_2\\xrightarrow{\\text{silent discharge}}2O_3$."],correct=r"$\text{O}_2$",wrong=[r"$\text{N}_2$",r"$\text{H}_2\text{O}$",r"$\text{CO}_2$"])

q("chem-d-f-block","mcq",1,r"Which of these ions is colourless in aqueous solution?","",["$Zn^{2+}$ is $3d^{10}$: no d-d transitions."],correct=r"$\text{Zn}^{2+}$",wrong=[r"$\text{Cu}^{2+}$",r"$\text{Fe}^{3+}$",r"$\text{Ni}^{2+}$"])
q("chem-d-f-block","num",2,r"Find the oxidation number of Mn in $\text{KMnO}_4$.","7",["$+1+x+4(-2)=0\\Rightarrow x=+7$."])
q("chem-d-f-block","mcq",2,r"Lanthanoid contraction is caused by the poor shielding of the nuclear charge by electrons in","",["4f electrons shield poorly, so the effective nuclear charge rises across the series."],correct=r"$4f$ orbitals",wrong=[r"$5d$ orbitals",r"$6s$ orbitals",r"$4d$ orbitals"])

q("chem-coordination","num",1,r"Find the oxidation state of cobalt in $[\text{Co}(\text{NH}_3)_5\text{Cl}]\text{Cl}_2$.","3",["$x+0+(-1)=+2\\Rightarrow x=+3$ (the complex ion carries charge $+2$)."])
q("chem-coordination","num",2,r"Find the number of unpaired electrons in the high-spin octahedral complex $[\text{Fe}(\text{H}_2\text{O})_6]^{2+}$.","4",["$Fe^{2+}$ is $d^6$; $H_2O$ is a weak-field ligand.","High spin: $t_{2g}^4e_g^2$ has $4$ unpaired electrons."])
q("chem-coordination","mcq",2,r"The IUPAC name of $\text{K}_3[\text{Fe}(\text{CN})_6]$ is","",["Cation first, then the complex anion ending in -ate with the metal oxidation state."],correct="potassium hexacyanidoferrate(III)",wrong=["potassium hexacyanoferrate(II)","tripotassium iron hexacyanide","potassium ferricyanide(II)"])

q("chem-purification","num",1,r"$0.3\ \text{g}$ of an organic compound gives $0.44\ \text{g}$ of $\text{CO}_2$ on combustion. Find the percentage of carbon.","12/44*0.44/0.3*100",["$\\%C=\\frac{12}{44}\\times\\frac{0.44}{0.3}\\times100=40\\%$."],"%")
q("chem-purification","mcq",1,r"The Lassaigne test turns Prussian blue when the compound contains","",["Sodium extract with $Fe^{2+}$/$Fe^{3+}$ gives Prussian blue with nitrogen (as cyanide)."],correct="nitrogen",wrong=["sulfur","halogen","phosphorus"])
q("chem-purification","num",2,r"In Kjeldahl's method $0.5\ \text{g}$ of a compound neutralised $20\ \text{mL}$ of $0.5\ \text{N}$ $\text{H}_2\text{SO}_4$. Find the percentage of nitrogen.","1.4*0.5*20/0.5",["$\\%N=\\frac{1.4NV}{m}=\\frac{1.4\\times0.5\\times20}{0.5}=28\\%$."],"%")

q("chem-organic-principles","num",1,r"Find the degree of unsaturation of $\text{C}_6\text{H}_6$.","(2*6+2-6)/2",["$\\frac{2C+2-H}{2}=\\frac{14-6}{2}=4$."])
q("chem-organic-principles","mcq",2,r"The most stable carbocation among the following is","",["Hyperconjugation and the +I effect stabilise the tertiary carbocation most."],correct=r"$(\text{CH}_3)_3\text{C}^+$",wrong=[r"$(\text{CH}_3)_2\text{CH}^+$",r"$\text{CH}_3\text{CH}_2^+$",r"$\text{CH}_3^+$"])
q("chem-organic-principles","num",2,r"How many stereoisomers does a compound with $3$ different chiral centres (no symmetry) have?","2**3",["$2^n=8$."])

q("chem-hydrocarbons","mcq",1,r"The addition of HBr to propene in the absence of peroxide gives mainly","",["Markovnikov: H goes to the carbon already carrying more hydrogens."],correct="2-bromopropane",wrong=["1-bromopropane","propane","2,2-dibromopropane"])
q("chem-hydrocarbons","mcq",2,r"Which of the following is aromatic?","",["Aromatic: cyclic, planar, fully conjugated, $(4n+2)\\pi$ electrons. Cyclopentadienyl anion has $6$."],correct="Cyclopentadienyl anion",wrong=["Cyclooctatetraene","Cyclobutadiene","Cyclopentadienyl cation"])
q("chem-hydrocarbons","num",2,r"Find the number of moles of $\text{O}_2$ needed to burn $1$ mol of propane completely.","3+4/1",["$C_3H_8+5O_2\\to3CO_2+4H_2O$.","$5$ mol."],"mol")

q("chem-haloalkanes","mcq",1,r"Which halide reacts fastest by the SN2 mechanism with $\text{OH}^-$?","",["SN2 is fastest for unhindered primary halides with the best leaving group."],correct=r"$\text{CH}_3\text{CH}_2\text{Br}$",wrong=[r"$(\text{CH}_3)_3\text{CBr}$",r"$(\text{CH}_3)_2\text{CHBr}$",r"$\text{C}_6\text{H}_5\text{Br}$"])
q("chem-haloalkanes","mcq",2,r"SN1 reactions of an optically active halide typically give","",["The planar carbocation is attacked from both faces."],correct="a racemic mixture",wrong=["complete inversion","complete retention","an optically pure product"])
q("chem-haloalkanes","mcq",2,r"The major product of dehydrohalogenation of 2-bromobutane with alcoholic KOH is","",["Saytzeff: the more substituted alkene predominates."],correct="but-2-ene",wrong=["but-1-ene","butan-2-ol","butane"])

q("chem-oxygen-compounds","mcq",1,r"Which reagent distinguishes aldehydes from ketones?","",["Tollens' reagent is reduced by aldehydes (silver mirror) but not ketones."],correct="Tollens' reagent",wrong=["2,4-DNP","Sodium bisulfite","Iodine in alkali"])
q("chem-oxygen-compounds","mcq",2,r"Which compound gives a positive iodoform test?","",["Needs $CH_3CO-$ or $CH_3CH(OH)-$."],correct="Ethanol",wrong=["Methanol","Propan-1-ol","Benzaldehyde"])
q("chem-oxygen-compounds","mcq",2,r"The correct order of acidic strength is","",["Carboxylic acids > phenol > water > alcohol."],correct=r"$\text{CH}_3\text{COOH}>\text{C}_6\text{H}_5\text{OH}>\text{H}_2\text{O}>\text{C}_2\text{H}_5\text{OH}$",wrong=[r"$\text{C}_6\text{H}_5\text{OH}>\text{CH}_3\text{COOH}>\text{H}_2\text{O}>\text{C}_2\text{H}_5\text{OH}$",r"$\text{CH}_3\text{COOH}>\text{H}_2\text{O}>\text{C}_6\text{H}_5\text{OH}>\text{C}_2\text{H}_5\text{OH}$",r"$\text{H}_2\text{O}>\text{CH}_3\text{COOH}>\text{C}_6\text{H}_5\text{OH}>\text{C}_2\text{H}_5\text{OH}$"])

q("chem-nitrogen-compounds","mcq",1,r"Which amine is the strongest base in aqueous solution?","",["Secondary aliphatic amines balance +I effect and solvation best in water."],correct=r"$(\text{CH}_3)_2\text{NH}$",wrong=[r"$\text{CH}_3\text{NH}_2$",r"$(\text{CH}_3)_3\text{N}$",r"$\text{C}_6\text{H}_5\text{NH}_2$"])
q("chem-nitrogen-compounds","mcq",2,r"The Hoffmann bromamide reaction of $\text{CH}_3\text{CONH}_2$ gives","",["The amine has one carbon fewer than the amide."],correct=r"$\text{CH}_3\text{NH}_2$",wrong=[r"$\text{CH}_3\text{CH}_2\text{NH}_2$",r"$\text{CH}_3\text{COOH}$",r"$\text{CH}_3\text{CN}$"])
q("chem-nitrogen-compounds","mcq",2,r"Benzenediazonium chloride on heating with CuCN gives","",["Sandmeyer reaction replaces the diazo group by CN."],correct="benzonitrile",wrong=["phenol","chlorobenzene","aniline"])

q("chem-biomolecules","mcq",1,r"Glucose is classified as","",["It has an aldehyde group and six carbons."],correct="an aldohexose",wrong=["a ketohexose","an aldopentose","a disaccharide"])
q("chem-biomolecules","mcq",1,r"The linkage joining two amino acids in a protein is","",["Condensation between $-COOH$ and $-NH_2$."],correct="a peptide bond",wrong=["a glycosidic bond","an ester bond","a phosphodiester bond"])
q("chem-biomolecules","mcq",2,r"On hydrolysis, sucrose gives","",["Invert sugar: glucose and fructose in equal amounts."],correct="glucose and fructose",wrong=["glucose and galactose","two glucose units","fructose and mannose"])

q("chem-practical","num",1,r"$25\ \text{mL}$ of $0.1\ \text{N}$ NaOH is neutralised by $20\ \text{mL}$ of HCl. Find the normality of HCl.","25*0.1/20",["$N_1V_1=N_2V_2$.","$N_2=\\frac{25\\times0.1}{20}=0.125$ N."],"N")
q("chem-practical","mcq",1,r"The indicator generally used for strong acid-strong base titrations is","",["Phenolphthalein or methyl orange both work since the pH jump at equivalence is large."],correct="phenolphthalein",wrong=["starch","diphenylamine","eriochrome black T"])
q("chem-practical","num",2,r"Find the equivalent mass of $\text{KMnO}_4$ ($M=158$) in acidic medium.","158/5",["$MnO_4^-\\to Mn^{2+}$ involves $5$ electrons.","$E=158/5=31.6$."])
