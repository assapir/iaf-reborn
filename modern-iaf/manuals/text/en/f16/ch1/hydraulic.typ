#import "src.typ": *

The real jet has two hydraulic systems, A and B, each at 3,000 psi from its own engine-driven pump. Both move the flight control surfaces, so the jet flies on either one. System A also drives the speedbrakes and the fuel flow proportioner. System B also drives the landing gear, the wheel brakes, the nosewheel steering, the gun and the refuelling door, and recharges the accumulators of the #term("JFS")#fm[pages 1-36 and 1-98].

#row("anim118") and #row("anim119") show each system's pressure. The red #row("lamp_hyd_oil_press_0") warning light comes on when a system falls below 1,000 psi, or when the engine's oil pressure stays under 10 psi for 30 seconds#fm[pages 1-39 and 1-98]. It is on before the start and goes out as the engine speeds up (inferred). In flight it means a lost system or failing oil pressure; the procedures are in @emergency-systems.

=== The emergency power unit

The #term("EPU") is a small turbine that starts by itself when both generators or both hydraulic systems are lost. It gives hydraulic pressure to system A and electrical power for the essential systems. It runs on engine bleed air, and on hydrazine, a fuel of its own, when the engine gives too little air#fm[pages 1-98 and 1-99].

#row("SW_EPU") has three positions under its guard: OFF, NORM (it starts when needed) and ON (it runs now). The #row("lamp_epu_run_0") is on while the EPU gives pressure#fm[page 1-99]\; #row("lamp_epu_hydrazine_0") and #row("lamp_epu_air_0") show what it runs on, and #row("anim108") how much hydrazine is left.

#in-sim[
  The hydraulic system is modelled in part: pressure is there while the engine runs, and a set failure takes system A or B (@emergency-hydraulic). The pumps and the fluid are #term("not modelled").
  - HYD PRESS A and B rise with the #term("RPM") to 3,000 psi.
  - #sym.arrow.r *HYD/OIL PRESS is on while the engine is stopped or turns slowly*, and after battle damage to the hydraulics; that damage also weakens the stick's authority.
  - #row("SW_EPU") at ON #sym.arrow.r *the EPU runs: EPU run and AIR light; below 80~% #term("RPM") HYDRAZN lights too and EPU FUEL falls* (10 minutes from full). At NORM it starts by itself when the generators are off line in flight. Shutting the guard puts the switch at NORM.
  - In flight the running EPU keeps the displays and the avionics up with the generators off line (@electrical, @emergency-flameout). Its hydraulic pressure is not a separate source: the hydraulics work as above with it or without it (80~% inferred).
]
