#import "src.typ": *

The #jet.short has two Pratt & Whitney F100-PW-229 afterburning turbofans, side by side in the rear fuselage#wp-e. Each engine has its own intake, its own fuel feed, oil system and ignition, so one engine keeps running when the other fails#to[section I, "Engines", "Engine oil system", "Ignition system", "Fuel feed system"]. The F-15E's flight manual covers jets with the F100-PW-220 and jets with the -229; this section gives the -229’s figures.

=== Intakes

Each intake has three movable ramps, a movable diffuser ramp and a bypass door. An air inlet controller sets them for the speed, so that the air reaches the engine's fan at the right subsonic speed. The inlet ramp switches (AUTO, EMERG) are on the miscellaneous control panel (#row("RAMP_L"), #row("RAMP_R"))#to[section I, "Engine air induction system"].
The L INLET or R INLET caution means that the controller of that intake has failed#to[section I, "L/R INLET cautions"].

=== Engine control

A digital engine control on each engine, the #term("IDEEC"), schedules the fuel flow, the vanes and the exhaust nozzle from start to full afterburner. When it finds a fault it cannot control safely, a hydromechanical secondary control (SEC) takes over: the afterburner is off and the thrust is limited to about 70~% of military power. The pilot can select SEC with the engine's ENG CONTR switch (#row("ENG_CONTR_L"), #row("ENG_CONTR_R")) at OFF; cycling the switch brings the primary control back if the fault has cleared#to[section I, "Engine control system", -229 engines].
The L ENG CONTR or R ENG CONTR caution comes on with the control in SEC or its switch off#to[section I, "L/R engine control cautions"].

On the ground the -229 has a lower idle, for the same taxi speed as the older engine. From this ground idle the engine takes about 1 second longer to reach military power than from flight idle#to[section I, "Engine control system", IDEEC].

=== Afterburner and nozzle

The -229’s afterburner has 11 segments, which light one after another as the throttle moves from MIL to MAX. High up and slow, fewer segments light. If the afterburner fails to light or blows out, the control resets to MIL and tries twice more; bringing the throttle back to MIL or below resets it#to[section I, "Afterburner system"].

The exhaust nozzle opens and closes with the throttle and the gear handle. With the gear handle down and the throttle at IDLE it is 90 to 100~% open, which lowers the idle thrust for taxiing; with the gear handle up it stays near its smallest opening, about 10~%, up to MIL. At MIL it shows 6 to 20~% open, and it opens further through the afterburner range#to[section I, "Variable area exhaust nozzle", -229 engines].

=== Asymmetric thrust departure prevention <engine-atdps>

The #term("ATDPS") protects the jet when one afterburner fails at a high dynamic pressure: the sudden difference in thrust can yaw the jet out of control. When it senses a large loss of thrust on one engine in that part of the envelope, it puts both engines in SEC; once the jet leaves that part, it gives both engines their primary control back. The ATDP caution means that the system is not in the mode it was commanded to, or that its air data are bad#to[section I, "Asymmetric thrust departure prevention system (ATDPS)" and "ATDP caution"]. It is fitted to the jets with the -229 engines#to[section I, "Asymmetric thrust departure prevention system (ATDPS)"].

=== Engine controls

#table(
  columns: (auto, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  [#row("ENG_MASTER_L"), #row("ENG_MASTER_R")], [Two guarded switches. ON opens the engine's fuel shut-off valve in the airframe and powers the fuel transfer pumps. A master switch must be ON before its engine can be coupled to the jet fuel starter; OFF uncouples it#to[section I, "Engine master switches"].],
  [#row("throttle")], [One for each engine, with the positions OFF, IDLE, MIL and MAX. A finger lift on each throttle couples the jet fuel starter to that engine for the start; the lift must also be raised to move the throttle below IDLE, and released to reach OFF. OFF to IDLE opens the engine's main fuel valve and turns on its ignition; IDLE to OFF closes it and stops the engine. Forward of the afterburner detent the afterburner lights#to[section I, "Throttle quadrants", "Throttles"].],
)

The ignition has four igniter plugs on each engine, two for the engine and two for the afterburner. From IDLE it stays on while the engine runs, and it relights a flame-out up to three times by itself#to[section I, "Ignition system"].

=== Engine instruments

The engine monitor display on the front cockpit's lower main instrument panel shows each engine's values on its own liquid crystal display (the -229’s):

#table(
  columns: (auto, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  [*#term("RPM") %*], [The compressor's speed, 0 to 110~%.],
  [*TEMP °C*], [The #term("FTIT"), 100 to 1,375~°C.],
  [*FF PPH*], [The engine's fuel flow, 0 to 150,000 lb an hour.],
  [*NOZ POS %*], [How far the nozzle is open, 0 to 100~%.],
  [*OIL PSI*], [Oil pressure, 0 to 100 psi.],
)
The ranges are the flight manual's#to[section I, "Engine monitor display (EMD)" and "MPD/MPCD engine display", -229 engines]. During a start on the jet's own power, only the RPM and the temperature show until a main generator is on line. The display is #row("EMD"). The same values can be shown on a display's ENG page#to[section I, "Engine monitor display (EMD)"].

The ENGINE caution light comes on with the master caution light whenever one of the engine's cautions shows on the displays: L or R INLET, L or R ENG CONTR, L or R OIL PRESS (8 psi or less), INLET ICE, FIRE SENSOR, FUEL HOT, L or R BST PUMP, L or R BLEED AIR, ATDP#to[section I, "Engine caution lights"]. The cautions are in @warnings; the fire warnings in @fire.

=== Engine anti-ice

The engine ANTI-ICE switch (ON, OFF, TEST), #row("ANTI_ICE_ENG"), sends hot air to the engine's nose cone and inlet guide vanes. The engine control turns it off by itself above 30,000 ft or above 15~°C at the engine's inlet. An ice detector in the left intake lights INLET ICE while ice builds up, whatever the switch#to[section I, "Engine anti-ice"].

#in-sim[
  - *Two engines.* Each engine has its own start, spool, fuel flow and damage; at equal throttles they give the single model's thrust and fuel flow exactly. The right engine starts first, then the left by itself, using the F-16's times with the #jet.short's own speeds. The #term("JFS") turns an engine to 18~% #term("RPM") in about 13.5 seconds; with its throttle out of OFF it lights 5 seconds later and reaches idle about 15 seconds after that. Each generator comes on line at 57~% (speeds from the flight manual, times inferred).
  - *Power.* Above IDLE the throttles move together with the throttle keys or a throttle axis. Each throttle alone goes between OFF and IDLE: #key("Left throttle OFF / IDLE") and #key("Right throttle OFF / IDLE"). The afterburner has two steps on the keys, #key("Afterburner stage 1") and #key("Afterburner stage 2"), and the whole range on a throttle axis. The engines take about 3 seconds from idle to military power.
  - *Switches.* #row("ENG_MASTER_L") and #row("ENG_MASTER_R") open and cut each engine's fuel (#key("L ENG MASTER ON / OFF"), #key("R ENG MASTER ON / OFF")). #row("ENG_CONTR_L") or #row("ENG_CONTR_R") at OFF puts its engine in the secondary mode: no afterburner, about 70~% of military thrust. With the gear down its idle thrust is about twice the normal one (the factor is inferred): the jet taxis faster and slows less. The ATDPS puts both in it when one engine's thrust is lost with the other in afterburner at high speed (its region inferred: the flight manual gives no figure).
  - *One engine lost.* A hit or a cut-off stops one engine: #then[the jet keeps half its thrust and yaws toward the stopped engine.] In the air a stopped engine windmills: 12~% RPM at 350 kt, and the throttle relights it from there.
  - *Instruments.* #row("EMD") shows each engine's RPM, temperature, fuel flow, nozzle position and oil pressure. On a start without a generator or external power it shows the RPM and temperature only. The ENG format on the MPDs and the #term("MPCD") (Menu 1, button 18, @displays) shows the same values, boxes any value out of range, and offers ATDP TEST on the ground at taxi speed.
  - *Cautions.* An engine in the secondary mode lights its ENG CONTR caution, its oil pressure at 8~psi or less its OIL PRESS caution, and the ATDPS the ATDP caution; each lights the ENGINE light on the caution lights panel and MASTER CAUTION (@warnings).
  - *Intakes.* An inlet controller fails only as a set failure (@emergency-inlet): #then[that side's INLET caution and the ENGINE light.] #row("RAMP_L") or #row("RAMP_R") at EMERG puts the caution out and locks that intake's ramps: no harm below Mach 1.0; above it less thrust, and #then[a compressor stall] within about 2 seconds with that throttle below military power (the thrust lost and the time are inferred).
  - *#term("Not modelled").* The ground idle; the anti-ice and the inlet ice. The oil system's failure is in @emergency-oil.
  - *VMAX.* #row("VMAX") moves; the -229 engine does not respond to it, as in the real jet.
]
