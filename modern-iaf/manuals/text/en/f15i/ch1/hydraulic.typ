#import "src.typ": *

The jet has three hydraulic systems: two power control systems, #term("PC1") and PC2, for the flight controls, and the utility system for everything else. PC1 and PC2 run at 3,000 psi; the utility system has a left pump at 3,000 psi and a right pump at 2,775 psi. Each system is split into two or more circuits, A and B, and the utility system has a third#to[section I, "Hydraulic power supply system", "PC systems" and "Utility system"]. Each engine's accessory gearbox drives one PC pump and one utility pump (@secondary-power).

=== Reservoir level sensing

#term("RLS") isolates a leak. When a system's reservoir level drops, its circuit A is shut off. If the level keeps dropping, the leak is in circuit B: circuit A comes back and circuit B is shut off. So as many circuits as possible keep working. A leak in the utility system's third circuit, which has no such valve, empties the whole utility system in the end#to[section I, "Reservoir level sensing (RLS)"].

=== Gauges and cautions

Three gauges on the upper right of the instrument panel, #row("HYD_PC1"), #row("HYD_PC2") and #row("HYD_UTL"), show the pressure of PC1, PC2 and the utility system#to[section I, "Hydraulic pressure indicators"].
The amber HYD caution light comes on with the master caution light for any hydraulic caution: PC1 A, PC1 B, PC2 A, PC2 B, UTL A or UTL B (that circuit is shut off), and L PUMP or R PUMP (that utility pump's pressure is low). Pressing MASTER CAUTION does not put out HYD or its caution#to[section I, "Hydraulic systems caution lights"].

What each system powers, and what its loss costs, is in @emergency-systems.

#in-sim[
  - *Systems.* PC1 runs on the left engine's pump, PC2 on the right's, the utility system on both. #row("HYD_PC1"), #row("HYD_PC2") and #row("HYD_UTL") read their own systems: with the right engine alone, PC1 reads 0 and the utility system 2,775~psi.
  - *A hit.* It can damage the hydraulics: #sym.arrow.r *the stick moves the controls a quarter as far.*
  - *Cautions.* A utility pump's output low lights L PUMP or R PUMP; that or a PC pump low lights the HYD light on the caution lights panel and MASTER CAUTION (@warnings).
  - *Failures.* The course's hydraulic emergency takes PC1, or shuts the utility system's circuit A by its reservoir level sensing: the gear comes down only by #row("ALT_GEAR") (@gear), and the brakes and steering work by #row("EMER_BRAKE").
  - *Leaks.* Any level-sensing circuit can leak: it is shut off and its caution comes on; a circuit B leak shuts A first and gives it back. A shut utility circuit A takes its users with it, as the hydraulic emergency does; in the other systems the second circuit keeps them working.
]
