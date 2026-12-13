# Original Rankwise questions. Q(unit, kind, difficulty, stem, expr, steps, unit="", distract=[...], correct=None, wrong=None)
#  kind "num": answer = value of `expr` (sympy-evaluable; `g` = 10). kind "mcq": computed (expr + distract expressions using v)
#  or conceptual (correct= and wrong= given as text; flagged manual). g = 10 m/s^2 unless a stem says otherwise.
Q = []
def q(unit, kind, d, stem, expr, steps, unit_label="", distract=None, correct=None, wrong=None): Q.append(dict(unit=unit, kind=kind, d=d, stem=stem, expr=expr, steps=steps, ul=unit_label, distract=distract, correct=correct, wrong=wrong))

# ---------------- Physics ----------------
q("phy-units","num",1,r"The period of a simple pendulum is measured as $T=2.00\ \text{s}$ with an error of $0.02\ \text{s}$ and its length as $l=1.00\ \text{m}$ with an error of $0.01\ \text{m}$. Find the percentage error in $g=4\pi^2 l/T^2$.","(0.01/1.00 + 2*0.02/2.00)*100",["$g\\propto l\\,T^{-2}$, so $\\frac{\\Delta g}{g}=\\frac{\\Delta l}{l}+2\\frac{\\Delta T}{T}$.","$=\\frac{0.01}{1.00}+2\\times\\frac{0.02}{2.00}=0.01+0.02=0.03$.","Percentage error $=3\\%$."],"%")
q("phy-units","mcq",1,r"The dimensional formula of $\dfrac{\text{pressure}\times\text{volume}}{\text{time}^2}$ is","",["Pressure $\\times$ volume has the dimensions of energy, $ML^2T^{-2}$.","Dividing by $T^2$ gives $ML^2T^{-4}$."],correct=r"$ML^2T^{-4}$",wrong=[r"$ML^2T^{-2}$",r"$ML^{-1}T^{-4}$",r"$M^2L^2T^{-4}$"])
q("phy-units","num",2,r"A screw gauge has pitch $0.5\ \text{mm}$ and $100$ divisions on its circular scale. A wire reads $4$ main-scale divisions and $37$ circular divisions, with zero error $+3$ divisions. Find the diameter in mm.","4*0.5 + (37-3)*0.5/100",["Least count $=0.5/100=0.005$ mm.","Reading $=4\\times0.5+37\\times0.005=2.185$ mm.","Correct for zero error: $2.185-3\\times0.005=2.170$ mm."],"mm")

q("phy-kinematics","num",1,r"A stone is dropped from the top of a tower and hits the ground after $4\ \text{s}$. Find the height of the tower in m ($g=10\ \text{m s}^{-2}$).","0.5*g*4**2",["$h=\\tfrac12 g t^2=\\tfrac12\\times10\\times16=80$ m."],"m")
q("phy-kinematics","mcq",2,r"A projectile is launched at $30^\circ$ above the horizontal with speed $40\ \text{m s}^{-1}$. Its range ($g=10$) in m is","40**2*sin(pi/3)/g",["$R=\\frac{u^2\\sin2\\theta}{g}=\\frac{1600\\sin60^\\circ}{10}=80\\sqrt3\\approx138.6$ m."],"m",distract=["v*0.5","v*1.5","v*0.8"])
q("phy-kinematics","num",3,r"A car moving at $20\ \text{m s}^{-1}$ brakes with constant deceleration and stops in $40\ \text{m}$. Find the time to stop in s.","2*40/20",["$v^2=u^2+2as\\Rightarrow a=-\\frac{400}{80}=-5$ m s$^{-2}$.","$t=\\frac{u}{|a|}=\\frac{20}{5}=4$ s.","(Average speed method: $t=\\frac{2s}{u}=\\frac{80}{20}=4$ s.)"],"s")

q("phy-laws-of-motion","num",1,r"A $5\ \text{kg}$ block on a smooth horizontal table is pulled by a $20\ \text{N}$ force. Find its acceleration in m s$^{-2}$.","20/5",["$a=F/m=20/5=4$ m s$^{-2}$."],"m/s²")
q("phy-laws-of-motion","num",2,r"A block rests on a rough incline. It just starts to slide when the incline reaches $37^\circ$. Take $\tan37^\circ=0.75$. Find the coefficient of static friction.","0.75",["At the point of slipping $\\mu_s=\\tan\\theta=\\tan37^\\circ=0.75$."])
q("phy-laws-of-motion","mcq",2,r"Two blocks of masses $2\ \text{kg}$ and $3\ \text{kg}$ are connected by a light string over a smooth pulley. The acceleration of the system ($g=10$) in m s$^{-2}$ is","(3-2)*g/(3+2)",["$a=\\frac{(m_2-m_1)g}{m_1+m_2}=\\frac{1\\times10}{5}=2$ m s$^{-2}$."],"m/s²",distract=["v*2","v*0.5","v*3"])

q("phy-work-energy-power","num",1,r"A force $F=(3x^2+2)\ \text{N}$ acts on a particle along $x$. Find the work done from $x=0$ to $x=2\ \text{m}$ in J.","integrate(3*x**2+2,(x,0,2))",["$W=\\int_0^2(3x^2+2)dx=[x^3+2x]_0^2=8+4=12$ J."],"J")
q("phy-work-energy-power","num",2,r"A pump lifts $600\ \text{kg}$ of water per minute through $20\ \text{m}$. Its power output in W ($g=10$) is","600*g*20/60",["Work per minute $=mgh=600\\times10\\times20=1.2\\times10^5$ J.","$P=1.2\\times10^5/60=2000$ W."],"W")
q("phy-work-energy-power","num",3,r"A ball of mass $1\ \text{kg}$ moving at $6\ \text{m s}^{-1}$ collides head-on with an identical stationary ball. The collision is perfectly inelastic. Find the loss in kinetic energy in J.","0.5*1*6**2 - 0.5*2*3**2",["Common speed $=6/2=3$ m s$^{-1}$.","$K_i=\\tfrac12(1)(36)=18$ J, $K_f=\\tfrac12(2)(9)=9$ J.","Loss $=9$ J."],"J")

q("phy-rotational-motion","num",2,r"A uniform disc of mass $4\ \text{kg}$ and radius $0.5\ \text{m}$ rotates about its axis at $10\ \text{rad s}^{-1}$. Find its angular momentum in kg m$^2$ s$^{-1}$.","0.5*4*0.5**2*10",["$I=\\tfrac12MR^2=\\tfrac12(4)(0.25)=0.5$ kg m$^2$.","$L=I\\omega=0.5\\times10=5$."],"kg m²/s")
q("phy-rotational-motion","num",3,r"A solid sphere of mass $M$ and radius $R$ rolls without slipping. What fraction of its total kinetic energy is rotational? (answer as a decimal)","(Rational(1,2)*Rational(2,5))/(Rational(1,2)+Rational(1,2)*Rational(2,5))",["$K_{trans}=\\tfrac12Mv^2$, $K_{rot}=\\tfrac12\\cdot\\tfrac25MR^2\\cdot\\frac{v^2}{R^2}=\\tfrac15Mv^2$.","Fraction $=\\frac{1/5}{1/2+1/5}=\\frac{2}{7}\\approx0.286$."])
q("phy-rotational-motion","mcq",2,r"The moment of inertia of a uniform ring of mass $M$ and radius $R$ about a tangent in its plane is","",["About a diameter $I=\\tfrac12MR^2$.","Parallel axis theorem: $I=\\tfrac12MR^2+MR^2=\\tfrac32MR^2$."],correct=r"$\frac32MR^2$",wrong=[r"$MR^2$",r"$2MR^2$",r"$\frac12MR^2$"])

q("phy-gravitation","num",1,r"The mass of a planet is $8$ times that of the Earth and its radius is $2$ times. If $g$ on Earth is $10\ \text{m s}^{-2}$, find $g$ on the planet in m s$^{-2}$.","10*8/2**2",["$g\\propto M/R^2$, so $g_p=10\\times\\frac{8}{4}=20$ m s$^{-2}$."],"m/s²")
q("phy-gravitation","mcq",2,r"A satellite orbits the Earth at a height equal to the Earth's radius $R$. Its orbital speed in terms of $v_0=\sqrt{gR}$ is","1/sqrt(2)",["$v=\\sqrt{\\frac{GM}{2R}}=\\sqrt{\\frac{gR}{2}}=\\frac{v_0}{\\sqrt2}$."],distract=["v*sqrt(2)","v*2","v/2"])
q("phy-gravitation","num",3,r"Find the escape speed from a planet whose $g=5\ \text{m s}^{-2}$ and radius $R=3.2\times10^6\ \text{m}$, in km s$^{-1}$.","sqrt(2*5*3.2e6)/1000",["$v_e=\\sqrt{2gR}=\\sqrt{2\\times5\\times3.2\\times10^6}=\\sqrt{3.2\\times10^7}\\approx5657$ m s$^{-1}$.","$\\approx5.66$ km s$^{-1}$."],"km/s")

q("phy-properties-solids-liquids","num",2,r"A steel wire of length $2\ \text{m}$ and cross-section $1\ \text{mm}^2$ is stretched by a $200\ \text{N}$ force. $Y=2\times10^{11}\ \text{Pa}$. Find the extension in mm.","200*2/(1e-6*2e11)*1000",["$\\Delta L=\\frac{FL}{AY}=\\frac{200\\times2}{10^{-6}\\times2\\times10^{11}}=2\\times10^{-3}$ m.","$=2$ mm."],"mm")
q("phy-properties-solids-liquids","num",2,r"Water flows at $2\ \text{m s}^{-1}$ in a pipe of cross-section $10\ \text{cm}^2$ that narrows to $2.5\ \text{cm}^2$. Find the speed in the narrow part in m s$^{-1}$.","2*10/2.5",["Continuity: $A_1v_1=A_2v_2$.","$v_2=2\\times\\frac{10}{2.5}=8$ m s$^{-1}$."],"m/s")
q("phy-properties-solids-liquids","num",3,r"A metal ball at $100^\circ\text{C}$ is dropped into $0.5\ \text{kg}$ of water at $20^\circ\text{C}$. Ball: $m=0.2\ \text{kg}$, $c=0.4\ \text{kcal kg}^{-1}\text{K}^{-1}$; water $c=1$. Find the final temperature in $^\circ$C.","(0.2*0.4*100+0.5*1*20)/(0.2*0.4+0.5*1)",["Heat lost = heat gained: $0.08(100-T)=0.5(T-20)$.","$8-0.08T=0.5T-10\\Rightarrow18=0.58T$.","$T=31.03^\\circ$C."],"°C")

q("phy-thermodynamics","num",1,r"A gas absorbs $500\ \text{J}$ of heat and does $200\ \text{J}$ of work. Find the change in its internal energy in J.","500-200",["$\\Delta U=Q-W=500-200=300$ J."],"J")
q("phy-thermodynamics","num",2,r"A Carnot engine works between $500\ \text{K}$ and $300\ \text{K}$. If it absorbs $1000\ \text{J}$ per cycle, find the work done per cycle in J.","1000*(1-300/500)",["$\\eta=1-\\frac{300}{500}=0.4$.","$W=\\eta Q_1=400$ J."],"J")
q("phy-thermodynamics","num",3,r"One mole of an ideal gas expands isothermally at $300\ \text{K}$ to double its volume. Find the work done by the gas in J. ($R=8.3\ \text{J mol}^{-1}\text{K}^{-1}$, $\ln2=0.693$)","8.3*300*0.693",["$W=nRT\\ln\\frac{V_2}{V_1}=8.3\\times300\\times0.693\\approx1726$ J."],"J")

q("phy-kinetic-theory","num",1,r"Find the rms speed of oxygen molecules ($M=32\ \text{g mol}^{-1}$) at $300\ \text{K}$ in m s$^{-1}$. ($R=8.3$)","sqrt(3*8.3*300/0.032)",["$v_{rms}=\\sqrt{\\frac{3RT}{M}}=\\sqrt{\\frac{3\\times8.3\\times300}{0.032}}\\approx483$ m s$^{-1}$."],"m/s")
q("phy-kinetic-theory","mcq",2,r"The ratio $C_p/C_v$ for a diatomic gas with all translational and rotational degrees of freedom is","1+2/5",["$f=5\\Rightarrow\\gamma=1+\\frac2f=\\frac75=1.4$."],distract=["5/3","4/3","v+0.1"])
q("phy-kinetic-theory","num",2,r"The temperature of an ideal gas is raised from $27^\circ\text{C}$ to $927^\circ\text{C}$. By what factor does the rms speed increase?","sqrt((927+273)/(27+273))",["$v_{rms}\\propto\\sqrt T$.","$\\sqrt{1200/300}=2$."])

q("phy-oscillations-waves","num",1,r"A $0.5\ \text{kg}$ mass attached to a spring of constant $50\ \text{N m}^{-1}$ oscillates. Find the time period in s. ($\pi=3.14$)","2*3.14*sqrt(0.5/50)",["$T=2\\pi\\sqrt{m/k}=2\\pi\\sqrt{0.01}=0.628$ s."],"s")
q("phy-oscillations-waves","num",2,r"A wave $y=0.02\sin(10\pi x-200\pi t)$ (SI) travels on a string. Find its speed in m s$^{-1}$.","200/10",["$v=\\omega/k=\\frac{200\\pi}{10\\pi}=20$ m s$^{-1}$."],"m/s")
q("phy-oscillations-waves","num",3,r"A source of frequency $500\ \text{Hz}$ moves towards a stationary observer at $30\ \text{m s}^{-1}$. Speed of sound $330\ \text{m s}^{-1}$. Find the observed frequency in Hz.","500*330/(330-30)",["$f'=f\\frac{v}{v-v_s}=500\\times\\frac{330}{300}=550$ Hz."],"Hz")

q("phy-electrostatics","num",1,r"Two point charges $2\ \mu\text{C}$ and $3\ \mu\text{C}$ are $30\ \text{cm}$ apart in air. Find the force between them in N. ($k=9\times10^9$)","9e9*2e-6*3e-6/0.3**2",["$F=\\frac{kq_1q_2}{r^2}=\\frac{9\\times10^9\\times6\\times10^{-12}}{0.09}=0.6$ N."],"N")
q("phy-electrostatics","num",2,r"Capacitors of $2\ \mu\text{F}$ and $4\ \mu\text{F}$ are connected in series across $60\ \text{V}$. Find the charge on each in $\mu$C.","(2*4/(2+4))*60",["$C_{eq}=\\frac{2\\times4}{6}=\\frac43\\ \\mu$F.","$Q=C_{eq}V=\\frac43\\times60=80\\ \\mu$C."],"µC")
q("phy-electrostatics","num",3,r"A parallel plate capacitor ($C=10\ \mu\text{F}$) is charged to $100\ \text{V}$ and disconnected from the battery. A dielectric of $K=5$ is then inserted fully. Find the new energy in mJ.","0.5*10e-6*100**2/5*1000",["Charge stays constant: $U=\\frac{Q^2}{2C}$ and $C\\to KC$.","$U_i=\\tfrac12(10^{-5})(10^4)=50$ mJ.","$U_f=U_i/K=10$ mJ."],"mJ")

q("phy-current-electricity","num",1,r"A $12\ \text{V}$ battery of internal resistance $1\ \Omega$ is connected to a $5\ \Omega$ resistor. Find the current in A.","12/(5+1)",["$I=\\frac{\\varepsilon}{R+r}=\\frac{12}{6}=2$ A."],"A")
q("phy-current-electricity","num",2,r"Three resistors $6\ \Omega$, $3\ \Omega$ and $2\ \Omega$ are connected in parallel. Find the equivalent resistance in $\Omega$.","1/(1/6+1/3+1/2)",["$\\frac1R=\\frac16+\\frac13+\\frac12=1$.","$R=1\\ \\Omega$."],"Ω")
q("phy-current-electricity","num",3,r"A copper wire has $n=8.5\times10^{28}\ \text{m}^{-3}$ free electrons and cross-section $1\ \text{mm}^2$. It carries $2\ \text{A}$. Find the drift speed in mm s$^{-1}$. ($e=1.6\times10^{-19}$)","2/(8.5e28*1e-6*1.6e-19)*1000",["$v_d=\\frac{I}{neA}=\\frac{2}{8.5\\times10^{28}\\times1.6\\times10^{-19}\\times10^{-6}}$.","$=1.47\\times10^{-4}$ m s$^{-1}=0.147$ mm s$^{-1}$."],"mm/s")

q("phy-magnetism","num",1,r"Find the magnetic field at $10\ \text{cm}$ from a long straight wire carrying $5\ \text{A}$, in $\mu$T. ($\mu_0=4\pi\times10^{-7}$)","2e-7*5/0.1*1e6",["$B=\\frac{\\mu_0I}{2\\pi r}=\\frac{2\\times10^{-7}\\times5}{0.1}=10^{-5}$ T $=10\\ \\mu$T."],"µT")
q("phy-magnetism","num",2,r"A proton ($m=1.67\times10^{-27}$ kg, $q=1.6\times10^{-19}$ C) moves at $10^6\ \text{m s}^{-1}$ perpendicular to a $0.1\ \text{T}$ field. Find the radius of its path in cm.","1.67e-27*1e6/(1.6e-19*0.1)*100",["$r=\\frac{mv}{qB}=\\frac{1.67\\times10^{-27}\\times10^6}{1.6\\times10^{-19}\\times0.1}=0.104$ m.","$=10.4$ cm."],"cm")
q("phy-magnetism","num",3,r"A circular loop of radius $5\ \text{cm}$ with $100$ turns carries $0.5\ \text{A}$. Find the magnetic field at its centre in mT. ($\mu_0=4\pi\times10^{-7}$, $\pi=3.14$)","4*3.14e-7*100*0.5/(2*0.05)*1000",["$B=\\frac{\\mu_0NI}{2R}=\\frac{4\\pi\\times10^{-7}\\times100\\times0.5}{0.1}$.","$=6.28\\times10^{-4}$ T $=0.628$ mT."],"mT")

q("phy-emi-ac","num",1,r"The flux through a coil changes from $0.04\ \text{Wb}$ to $0.01\ \text{Wb}$ in $0.1\ \text{s}$. Find the magnitude of the induced emf in V.","(0.04-0.01)/0.1",["$|\\varepsilon|=\\left|\\frac{\\Delta\\Phi}{\\Delta t}\\right|=\\frac{0.03}{0.1}=0.3$ V."],"V")
q("phy-emi-ac","num",2,r"In a series LCR circuit $R=30\ \Omega$, $X_L=60\ \Omega$ and $X_C=20\ \Omega$. Find the impedance in $\Omega$.","sqrt(30**2+(60-20)**2)",["$Z=\\sqrt{R^2+(X_L-X_C)^2}=\\sqrt{900+1600}=50\\ \\Omega$."],"Ω")
q("phy-emi-ac","num",2,r"An ideal transformer has $200$ primary turns and $1000$ secondary turns. The primary is connected to $220\ \text{V}$. Find the secondary voltage in V.","220*1000/200",["$V_s=V_p\\frac{N_s}{N_p}=220\\times5=1100$ V."],"V")

q("phy-em-waves","num",1,r"An electromagnetic wave has $E_0=60\ \text{V m}^{-1}$. Find $B_0$ in nT. ($c=3\times10^8$)","60/3e8*1e9",["$B_0=E_0/c=\\frac{60}{3\\times10^8}=2\\times10^{-7}$ T $=200$ nT."],"nT")
q("phy-em-waves","mcq",1,r"Which part of the electromagnetic spectrum has the shortest wavelength among the following?","",["Order of increasing wavelength: gamma rays, X-rays, ultraviolet, visible, infrared, microwaves, radio."],correct="Gamma rays",wrong=["Ultraviolet","Microwaves","Visible light"])
q("phy-em-waves","num",2,r"A radio station broadcasts at $90\ \text{MHz}$. Find the wavelength in m. ($c=3\times10^8$)","3e8/90e6",["$\\lambda=c/f=\\frac{3\\times10^8}{9\\times10^7}=3.33$ m."],"m")

q("phy-optics","num",1,r"A convex lens of focal length $20\ \text{cm}$ forms a real image of an object placed $30\ \text{cm}$ away. Find the image distance in cm.","30*20/(30-20)",["$\\frac1v=\\frac1f+\\frac1u$ with $u=-30$: $\\frac1v=\\frac1{20}-\\frac1{30}=\\frac1{60}$.","$v=60$ cm."],"cm")
q("phy-optics","num",2,r"In Young's experiment $d=0.5\ \text{mm}$, $D=1\ \text{m}$ and $\lambda=600\ \text{nm}$. Find the fringe width in mm.","600e-9*1/0.5e-3*1000",["$\\beta=\\frac{\\lambda D}{d}=\\frac{6\\times10^{-7}\\times1}{5\\times10^{-4}}=1.2\\times10^{-3}$ m.","$=1.2$ mm."],"mm")
q("phy-optics","num",3,r"Light travels from glass ($n=1.5$) to air. Find the critical angle in degrees.","asin(1/1.5)*180/pi",["$\\sin\\theta_c=\\frac1n=\\frac1{1.5}=0.667$.","$\\theta_c=41.8^\\circ$."],"°")

q("phy-dual-nature","num",1,r"Light of frequency $1.2\times10^{15}\ \text{Hz}$ falls on a metal of work function $2\ \text{eV}$. Find the maximum kinetic energy of photoelectrons in eV. ($h=4.14\times10^{-15}\ \text{eV s}$)","4.14e-15*1.2e15-2",["$E=hf=4.14\\times10^{-15}\\times1.2\\times10^{15}=4.968$ eV.","$K_{max}=4.968-2=2.97$ eV."],"eV")
q("phy-dual-nature","num",2,r"Find the de Broglie wavelength of an electron accelerated through $150\ \text{V}$ in $\text{\AA}$.","12.27/sqrt(150)",["$\\lambda=\\frac{12.27}{\\sqrt V}\\ \\text{\\AA}=\\frac{12.27}{12.25}\\approx1.00\\ \\text{\\AA}$."],"Å")
q("phy-dual-nature","num",2,r"The stopping potential for a metal is $1.5\ \text{V}$ when light of energy $3.5\ \text{eV}$ is used. Find the work function in eV.","3.5-1.5",["$eV_0=hf-\\phi\\Rightarrow\\phi=3.5-1.5=2$ eV."],"eV")

q("phy-atoms-nuclei","num",1,r"Find the energy of the photon emitted when a hydrogen electron falls from $n=3$ to $n=2$, in eV.","13.6*(1/4-1/9)",["$\\Delta E=13.6\\left(\\frac1{2^2}-\\frac1{3^2}\\right)=13.6\\times\\frac5{36}=1.89$ eV."],"eV")
q("phy-atoms-nuclei","num",2,r"A radioactive sample has a half-life of $20\ \text{min}$. What fraction remains after $1$ hour? (answer as a decimal)","(1/2)**(60/20)",["$60/20=3$ half-lives.","Fraction $=\\left(\\tfrac12\\right)^3=0.125$."])
q("phy-atoms-nuclei","num",3,r"The mass defect of a nucleus is $0.03\ \text{u}$. Find its binding energy in MeV. ($1\ \text{u}=931.5\ \text{MeV}/c^2$)","0.03*931.5",["$E=\\Delta m\\times931.5=0.03\\times931.5=27.9$ MeV."],"MeV")

q("phy-electronic-devices","mcq",1,r"In a p-n junction under forward bias the width of the depletion layer","",["Forward bias pushes majority carriers toward the junction, reducing the depletion region."],correct="decreases",wrong=["increases","remains the same","first increases then decreases"])
q("phy-electronic-devices","mcq",2,r"The output of a NAND gate is $0$ only when","",["NAND $=\\overline{A\\cdot B}$, zero only when $A\\cdot B=1$."],correct=r"both inputs are $1$",wrong=[r"both inputs are $0$",r"inputs differ",r"either input is $1$"])
q("phy-electronic-devices","num",2,r"A transistor has $I_B=40\ \mu\text{A}$ and current gain $\beta=100$. Find the collector current in mA.","40e-6*100*1000",["$I_C=\\beta I_B=100\\times40\\ \\mu\\text{A}=4000\\ \\mu\\text{A}=4$ mA."],"mA")

q("phy-experimental-skills","num",1,r"A vernier calliper has $10$ vernier divisions equal to $9$ main-scale divisions ($1\ \text{MSD}=1\ \text{mm}$). Find the least count in mm.","1-0.9",["$1$ VSD $=0.9$ mm.","LC $=1-0.9=0.1$ mm."],"mm")
q("phy-experimental-skills","num",2,r"In an experiment on a simple pendulum $l=100.0\ \text{cm}$ and $20$ oscillations take $40.0\ \text{s}$. Find $g$ in m s$^{-2}$. ($\pi^2=9.87$)","4*9.87*1.0/2.0**2",["$T=40/20=2.0$ s.","$g=\\frac{4\\pi^2l}{T^2}=\\frac{4\\times9.87\\times1.0}{4}=9.87$ m s$^{-2}$."],"m/s²")
q("phy-experimental-skills","mcq",2,r"A screw gauge shows a zero error of $-0.04$ mm. If a reading of $2.50$ mm is observed, the true diameter is","2.54",["Zero error is negative, so the true value is larger: $2.50-(-0.04)=2.54$ mm."],"mm",distract=["v-0.08","v+0.08","v-0.04"])

# ---------------- Maths ----------------
q("math-sets-relations-functions","num",1,r"In a class $60$ students study maths, $45$ study physics and $30$ study both. Every student studies at least one. Find the class size.","60+45-30",["$n(M\\cup P)=60+45-30=75$."])
q("math-sets-relations-functions","num",2,r"How many relations on the set $\{1,2,3\}$ are both reflexive and symmetric?","2**3",["A reflexive relation contains all $3$ diagonal pairs.","Symmetric choices for the $3$ unordered off-diagonal pairs: each in or out, $2^3=8$."])
q("math-sets-relations-functions","num",2,r"If $f(x)=2x+3$ and $g(x)=x^2$, find $(f\circ g)(2)$.","2*2**2+3",["$g(2)=4$.","$f(4)=2(4)+3=11$."])

q("math-complex-quadratic","num",1,r"Find $|3+4i|$.","sqrt(3**2+4**2)",["$|z|=\\sqrt{9+16}=5$."])
q("math-complex-quadratic","num",2,r"If $\alpha,\beta$ are the roots of $x^2-5x+6=0$, find $\alpha^2+\beta^2$.","5**2-2*6",["$\\alpha+\\beta=5$, $\\alpha\\beta=6$.","$\\alpha^2+\\beta^2=(\\alpha+\\beta)^2-2\\alpha\\beta=25-12=13$."])
q("math-complex-quadratic","num",3,r"If $\omega$ is a non-real cube root of unity, find $(1+\omega)^3$.","-1",["$1+\\omega=-\\omega^2$.","$(-\\omega^2)^3=-\\omega^6=-1$."])

q("math-matrices-determinants","num",1,r"Find $\begin{vmatrix}2&3\\4&5\end{vmatrix}$.","2*5-3*4",["$2\\times5-3\\times4=10-12=-2$."])
q("math-matrices-determinants","num",2,r"If $A$ is a $3\times3$ matrix with $|A|=4$, find $|2A|$.","2**3*4",["$|kA|=k^n|A|=2^3\\times4=32$."])
q("math-matrices-determinants","num",2,r"For which value of $k$ does the system $x+2y=3$, $2x+ky=6$ have infinitely many solutions?","4",["Coefficients must be proportional: $\\frac12=\\frac2k=\\frac36\\Rightarrow k=4$."])

q("math-permutations","num",1,r"In how many ways can the letters of the word MATHS be arranged?","factorial(5)",["All $5$ letters are distinct: $5!=120$."])
q("math-permutations","num",2,r"A committee of $3$ is chosen from $5$ men and $4$ women with at least one woman. How many ways?","binomial(9,3)-binomial(5,3)",["Total $={}^9C_3=84$. All men $={}^5C_3=10$.","$84-10=74$."])
q("math-permutations","num",3,r"How many $4$-digit numbers can be formed from $1,2,3,4,5$ (no repetition) that are even?","2*4*3*2",["Last digit $2$ or $4$: $2$ ways.","Remaining three places from $4$ digits: $4\\times3\\times2=24$.","Total $=48$."])

q("math-binomial","num",1,r"Find the coefficient of $x^2$ in $(1+x)^6$.","binomial(6,2)",["$T_3={}^6C_2x^2=15x^2$."])
q("math-binomial","num",2,r"Find the term independent of $x$ in $\left(x+\dfrac1x\right)^6$.","binomial(6,3)",["$T_{r+1}={}^6C_rx^{6-2r}$; independent when $r=3$.","${}^6C_3=20$."])
q("math-binomial","num",2,r"Find the sum $\ {}^{10}C_0+{}^{10}C_1+\dots+{}^{10}C_{10}$.","2**10",["$\\sum{}^nC_r=2^n=1024$."])

q("math-sequences-series","num",1,r"The $5$th term of an AP is $17$ and the $9$th term is $29$. Find the first term.","17-4*3",["$d=\\frac{29-17}{4}=3$.","$a=a_5-4d=17-12=5$."])
q("math-sequences-series","num",2,r"Find the sum of the infinite series $8+4+2+1+\dots$","8/(1-Rational(1,2))",["$a=8$, $r=\\tfrac12$.","$S_\\infty=\\frac{8}{1/2}=16$."])
q("math-sequences-series","num",2,r"Find the sum $1^2+2^2+\dots+10^2$.","10*11*21/6",["$\\frac{n(n+1)(2n+1)}6=\\frac{10\\times11\\times21}6=385$."])

q("math-limits-continuity-differentiability","num",1,r"Evaluate $\displaystyle\lim_{x\to0}\frac{\sin5x}{x}$.","5",["$\\frac{\\sin5x}{x}=5\\cdot\\frac{\\sin5x}{5x}\\to5$."])
q("math-limits-continuity-differentiability","num",2,r"Evaluate $\displaystyle\lim_{x\to2}\frac{x^2-4}{x-2}$.","4",["$\\frac{(x-2)(x+2)}{x-2}=x+2\\to4$."])
q("math-limits-continuity-differentiability","num",2,r"If $f(x)=x^3-3x$, find the value of $x>0$ where $f'(x)=0$.","1",["$f'(x)=3x^2-3=0\\Rightarrow x=\\pm1$.","Positive root: $1$."])

q("math-integral-calculus","num",1,r"Evaluate $\displaystyle\int_0^1(2x+3)\,dx$.","integrate(2*x+3,(x,0,1))",["$[x^2+3x]_0^1=1+3=4$."])
q("math-integral-calculus","num",2,r"Evaluate $\displaystyle\int_0^{\pi/2}\sin x\cos x\,dx$.","integrate(sin(x)*cos(x),(x,0,pi/2))",["Put $t=\\sin x$: $\\int_0^1t\\,dt=\\tfrac12$."])
q("math-integral-calculus","num",3,r"Find the area enclosed by $y=x^2$ and $y=x$.","integrate(x-x**2,(x,0,1))",["Intersections at $x=0,1$.","Area $=\\int_0^1(x-x^2)dx=\\tfrac12-\\tfrac13=\\tfrac16$."])

q("math-differential-equations","num",1,r"Find the order of $\left(\dfrac{d^3y}{dx^3}\right)^2+\left(\dfrac{dy}{dx}\right)^4=0$.","3",["Highest derivative is of order $3$."])
q("math-differential-equations","num",2,r"Solve $\dfrac{dy}{dx}=2y$ with $y(0)=1$. Find $y(\ln2)$.","exp(2*log(2))",["$y=e^{2x}$.","$y(\\ln2)=e^{2\\ln2}=4$."])
q("math-differential-equations","num",3,r"Solve $\dfrac{dy}{dx}+y=1$ with $y(0)=3$. Find $y(0)$'s limit as $x\to\infty$.","1",["Solution $y=1+2e^{-x}$.","As $x\\to\\infty$, $y\\to1$."])

q("math-coordinate-geometry","num",1,r"Find the distance of the point $(3,4)$ from the line $3x+4y-25=0$.","abs(3*3+4*4-25)/sqrt(3**2+4**2)",["$d=\\frac{|9+16-25|}{5}=0$. The point lies on the line."])
q("math-coordinate-geometry","num",2,r"Find the radius of the circle $x^2+y^2-6x+8y=0$.","sqrt(9+16)",["Centre $(3,-4)$.","$r=\\sqrt{9+16-0}=5$."])
q("math-coordinate-geometry","num",2,r"Find the eccentricity of $\dfrac{x^2}{25}+\dfrac{y^2}{16}=1$.","sqrt(1-16/25)",["$e=\\sqrt{1-\\frac{b^2}{a^2}}=\\sqrt{1-\\frac{16}{25}}=\\frac35=0.6$."])

q("math-3d-geometry","num",1,r"Find the distance between the points $(1,2,3)$ and $(4,6,15)$.","sqrt(3**2+4**2+12**2)",["$\\sqrt{9+16+144}=13$."])
q("math-3d-geometry","num",2,r"Find the distance of $(1,2,3)$ from the plane $2x+3y+6z=4$.","abs(2+6+18-4)/sqrt(4+9+36)",["$d=\\frac{|2+6+18-4|}{\\sqrt{49}}=\\frac{22}{7}\\approx3.14$."])
q("math-3d-geometry","num",2,r"Find $\cos\theta$ between the lines with direction ratios $(1,2,2)$ and $(2,3,6)$.","(1*2+2*3+2*6)/(3*7)",["$\\cos\\theta=\\frac{2+6+12}{3\\times7}=\\frac{20}{21}$."])

q("math-vectors","num",1,r"Find $\vec a\cdot\vec b$ for $\vec a=2\hat i+3\hat j-\hat k$ and $\vec b=\hat i-\hat j+4\hat k$.","2*1+3*(-1)+(-1)*4",["$2-3-4=-5$."])
q("math-vectors","num",2,r"Find $|\vec a\times\vec b|$ for $\vec a=\hat i+\hat j$ and $\vec b=\hat j+\hat k$.","sqrt(1+1+1)",["$\\vec a\\times\\vec b=\\hat i-\\hat j+\\hat k$.","Magnitude $=\\sqrt3$."])
q("math-vectors","num",3,r"Find the volume of the parallelepiped with edges $\hat i$, $\hat i+\hat j$, $\hat i+\hat j+\hat k$.","1",["Triple product $=\\begin{vmatrix}1&0&0\\\\1&1&0\\\\1&1&1\\end{vmatrix}=1$."])

q("math-statistics-probability","num",1,r"Find the variance of the data $2,4,6,8$.","(2**2+4**2+6**2+8**2)/4-5**2",["Mean $=5$.","$\\frac{\\sum x^2}{n}-\\bar x^2=\\frac{120}4-25=5$."])
q("math-statistics-probability","num",2,r"Two fair dice are thrown. Find the probability that the sum is $8$. (decimal)","5/36",["Favourable: $(2,6),(3,5),(4,4),(5,3),(6,2)=5$.","$P=5/36\\approx0.139$."])
q("math-statistics-probability","num",3,r"A fair coin is tossed $4$ times. Find the probability of exactly $2$ heads. (decimal)","binomial(4,2)/2**4",["$P={}^4C_2\\left(\\tfrac12\\right)^4=\\frac6{16}=0.375$."])

q("math-trigonometry","num",1,r"Find $\sin75^\circ\cos15^\circ+\cos75^\circ\sin15^\circ$.","1",["$=\\sin(75^\\circ+15^\\circ)=\\sin90^\\circ=1$."])
q("math-trigonometry","num",2,r"If $\tan\theta=\frac34$ ($\theta$ acute), find $\sin2\theta$. (decimal)","2*(Rational(3,5))*(Rational(4,5))",["$\\sin\\theta=\\frac35$, $\\cos\\theta=\\frac45$.","$\\sin2\\theta=2\\cdot\\frac35\\cdot\\frac45=\\frac{24}{25}=0.96$."])
q("math-trigonometry","num",2,r"Find $\tan^{-1}1+\tan^{-1}2+\tan^{-1}3$ in units of $\pi$.","1",["$\\tan^{-1}1+\\tan^{-1}2=\\pi+\\tan^{-1}\\frac{3}{1-2}=\\pi-\\tan^{-1}3$.","Adding $\\tan^{-1}3$ gives $\\pi$."])
