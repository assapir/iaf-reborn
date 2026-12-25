#import "../src.typ": *

The jet has three hydraulic systems: two power control systems, #term("PC1") and PC2, for the flight controls, and the utility system for everything else. PC1 and PC2 run at 3,000 psi. The utility system has a left pump at 3,000 psi and a right pump at 2,775 psi. Each system is split into two circuits, A and B, and the utility system has a third#to[page 1-22]. Each engine's accessory gearbox drives one PC pump and one utility pump (@secondary-power).

=== Reservoir level sensing

#term("RLS") isolates a leak. When a system's reservoir level drops, its circuit A is shut off. If the level keeps dropping, the leak is in circuit B: circuit A comes back and circuit B is shut off. So as many circuits as possible keep working. A leak in the utility system's third circuit, which has no such valve, empties the whole utility system in the end#to[page 1-22].

What each circuit drives, and what its loss costs, is in @emergency-hydraulic.

=== Gauges and light

Three gauges, #row("HYD_PC1"), #row("HYD_PC2") and #row("HYD_UTL"), show the pressure of each system. The amber HYDRAULIC light on the caution light panel comes on with MASTER CAUTION when a circuit is shut off or a pump's pressure is low. Pressing MASTER CAUTION puts out both#to[page 1-22].

#in-sim[
  - *Systems.* PC1 runs on the left engine's pump, PC2 on the right's, the utility system on both. With the right engine alone, #row("HYD_PC1") reads 0 and #row("HYD_UTL") 2,775~psi.
  - *A hit.* It can damage the hydraulics: #then[the stick moves the controls a quarter as far.]
  - *Light.* A pump's low pressure lights HYDRAULIC and MASTER CAUTION. Pressing MASTER CAUTION puts both out, until another pump or circuit fails (@warnings).
  - *Failures.* A failure can take PC1, or shut the utility system's circuit A: the gear then comes down only by #row("ALT_GEAR") (@gear), and the brakes and the steering work by #row("EMER_BRAKE").
]
