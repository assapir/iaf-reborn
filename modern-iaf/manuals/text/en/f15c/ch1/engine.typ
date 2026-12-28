#import "../src.typ": *

The #jet.short has two Pratt & Whitney F100 afterburning turbofans, side by side in the rear fuselage. Each engine has its own intake, fuel feed and ignition, so one engine keeps running when the other fails. The flight manual covers the F100-PW-100 and the F100-PW-220; this section gives the figures of the F100-PW-220#to[pages 1-2 to 1-6B].

=== Intakes

Each intake has three movable ramps, a movable diffuser ramp and a bypass door. An air inlet controller sets them for the speed, so that the air reaches the engine's fan at the right subsonic speed. The inlet ramp switches (AUTO, EMERG) are on the miscellaneous panel (#row("RAMP_L"), #row("RAMP_R"))#to[page 1-2]. The L INLET or R INLET caution light means that the controller of that intake has failed or a ramp is out of place#to[page 1-6B].

=== Engine control

A digital control on each engine, the #term("DEEC"), schedules the fuel flow and the exhaust nozzle from start to full afterburner. When it finds a fault it cannot control safely, a hydromechanical secondary mode takes over: the afterburner is off, the engine turns at 80~% #term("RPM") at most, and the nozzle stays closed. The pilot selects this mode with the engine's ENG CONTR switch (#row("ENG_CONTR_L"), #row("ENG_CONTR_R")) at OFF#to[pages 1-4A and 1-6A].

The L ENG CONTR or R ENG CONTR caution light comes on in the secondary mode, with the switch at OFF, and when the Mach number's signal is lost or the afterburner is held off#to[page 1-6B].

=== Afterburner and nozzle

The afterburner lights as the throttle passes the detent beyond MIL. A detector tells the control whether it has lit; after a failed light or a blowout the control tries again by itself#to[page 1-4A].

The nozzle opens and closes with the throttle and the gear handle. With the gear handle down and the throttle at IDLE it is about 80~% open, which lowers the thrust for taxiing. With the gear handle up it stays near its smallest opening below MIL. At MIL it shows 5 to 10~% open, and it opens further through the afterburner range#to[page 1-4A].

=== Engine controls

#facts(
  [#row("ENG_MASTER_L"), #row("ENG_MASTER_R")], [Two guarded switches. ON opens the engine's fuel shut-off valve and powers the fuel transfer pumps. A master switch must be ON before its engine can be coupled to the jet fuel starter#to[page 1-4A].],
  [#row("throttle_l"), #row("throttle")], [One for each engine: OFF, IDLE, MIL, MAX. A finger lift on each throttle couples the jet fuel starter to that engine for the start, and frees the throttle to go below IDLE. OFF to IDLE opens the engine's main fuel valve and turns on its ignition; IDLE to OFF closes the valve and stops the engine#to[page 1-6A].],
)

=== Engine instruments

The engine instruments are round dials on the right side of the main instrument panel, the left engine's on the left and the right engine's on the right:

#facts(
  [#row("RPM_L"), #row("RPM_R")], [The speed of the engine's core, in percent.],
  [#row("FTIT_L"), #row("FTIT_R")], [The #term("FTIT"), in degrees Celsius.],
  [#row("FF_L"), #row("FF_R")], [The fuel flow in pounds an hour, the afterburner included.],
  [#row("NOZ_L"), #row("NOZ_R")], [How far the nozzle is open, in percent.],
  [#row("OIL_L"), #row("OIL_R")], [The oil pressure, 0 to 100 psi.],
)
One light, OIL PRESS, serves both engines: it comes on with a low oil pressure in either, and the dials show which#to[pages 1-6A and 1-6B]. The limits of each dial are in @limits-engine. A failed engine is in @emergency-engine.

=== Engine anti-ice

#row("ANTI_ICE_ENG") on the right console sends warm air to the engine's nose cone and inlet guide vanes. The engine control turns it off by itself above 30,000 ft or above 15~°C at the engine's inlet. The INLET ICE light comes on while ice builds up in the left inlet#to[pages 1-41 and 1-42].

#in-sim[
  - *Two engines.* Each engine has its own start, spool, fuel flow and damage. The thrust of the F100-PW-220 is 14,370 lb at military power and 23,450 lb with full afterburner, at sea level and standing still. An engine takes about 3 seconds from idle to military power.
  - *Power.* Above IDLE the throttles move together, with the throttle keys or a throttle axis. Each throttle alone goes between OFF and IDLE: #key("Left throttle OFF / IDLE") and #key("Right throttle OFF / IDLE"). The afterburner has two steps on the keys, #key("Afterburner stage 1") and #key("Afterburner stage 2"), and its whole range on a throttle axis.
  - *Switches.* #row("ENG_MASTER_L") and #row("ENG_MASTER_R") open and cut each engine's fuel (#key("L ENG MASTER ON / OFF"), #key("R ENG MASTER ON / OFF")). #row("ENG_CONTR_L") or #row("ENG_CONTR_R") at OFF: #then[no afterburner, about 80~% of military thrust, the nozzle closed and that engine's ENG CONTR light.] With the gear down its idle thrust is about twice the normal one (the factor is inferred): the jet taxis faster and slows less. Hold it with the brakes on the ground.
  - *One engine lost.* A hit or a cut-off stops one engine: #then[the jet keeps half its thrust and yaws toward the stopped engine.] In the air a stopped engine windmills: 12~% RPM at 350 kt. Its throttle relights it from there. Below 12~% RPM the engine stays in the secondary mode until the jet has landed and the engine is started again.
  - *Lights.* An engine in the secondary mode lights its ENG CONTR light. An oil pressure at 8~psi or less lights OIL PRESS. Each lights MASTER CAUTION (@warnings).
  - *Intakes.* An inlet controller fails only as a set failure (@emergency-inlet): #then[its INLET light and MASTER CAUTION.] #row("RAMP_L") or #row("RAMP_R") at EMERG puts the light out and locks that intake's ramps: no harm below Mach 1.0; above it less thrust, and #then[a compressor stall] within about 2 seconds with that throttle below military power (the thrust lost and the time are inferred).
  - *#term("Not modelled").* The anti-ice and the inlet ice. The oil system's failure is in @emergency-oil.
]
