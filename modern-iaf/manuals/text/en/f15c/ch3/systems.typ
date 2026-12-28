#import "src.typ": *

The #jet.short has two generators and an emergency generator, two flight control hydraulic systems and a utility system, each with its pumps on the engines' gearboxes (@electrical, @hydraulic). This section gives the signs and the steps for each failure, in the order of the flight manual.

=== Smoke, fumes or fire in the cockpit <emergency-smoke>
#state("part")

Treat an odour you cannot name as toxic. Blue-grey smoke with a sharp smell is oil from an engine or the air conditioning. White or grey smoke is electrical#to[page 3-18].

+ Oxygen: 100~%. The emergency supply lasts about 10 minutes.
+ Emergency vent handle: turn and pull, below 25,000~ft.
+ Electrical smoke: electrical equipment you can spare OFF, and land as soon as practical.
+ If you cannot see: jettison the canopy.
+ If electrical smoke goes on: emergency generator switch MAN, both main generator switches OFF; then, if it still goes on, ISOLATE.
+ If you cannot bear it: eject#to[page 3-18].

#warning[With a fire in the cockpit, a jettisoned canopy can draw flames round the pilot#to[page 3-18].]

#in-sim[Smoke, from the air conditioning or electrical, fills the cockpit in about 25 seconds and hides more and more of the view; no light goes with it. #row("EMER_VENT") clears it in about 15 seconds, #row("CANOPY_JETT") at once. Smoke from the air conditioning also ends with its air off (@ecs), electrical smoke with both main generators OFF; what is left then thins out in a minute and a half. With the vent closed or the generators ON again, the smoke comes back while its source lasts. Without 100~% or EMERGENCY oxygen the smoke slowly dims your sight and makes you pass out (all times inferred). #term("Not modelled"): fire in the cockpit.]

=== Canopy unlocked or lost <emergency-canopy>
#state("part")

+ Airspeed: below 250~kt.
+ Emergency vent handle: turn, below 25,000~ft.
+ Canopy handle: fully forward#to[page 3-18].

With the canopy gone, fly at the lowest practical speed and height, stay inside the cockpit's shelter, and land. The radio may be heard up to about 400~kt#to[pages 3-18 and 3-18A].

#in-sim[#row("lamp_canopy") is on while the canopy is not closed and locked. It closes in flight as on the ground. #term("Not modelled"): a canopy lost by itself.]

=== Air conditioning and bleed air <emergency-ecs>
#state("full")

- *Cockpit temperature.* If AUTO does not hold it, set MANUAL. If that fails, pull the emergency vent handle#to[page 3-18A].
- *Bleed air.* One BLEED AIR light: set the air source to the other engine; if the light stays on, that engine's throttle to IDLE. Both lights: air source OFF#to[page 3-19].
- *#term("ECS") light.* Hold 250 to 450~kt (75 to 85~% #term("RPM")). If it stays on: avionics you can spare OFF, the radar first; the emergency vent handle turned and pulled below 25,000~ft; the temperature switch OFF. The outside air cools best at 400~kt and 15,000~ft#to[page 3-19].

#in-sim[*A simulated bleed air leak* of either engine #then[its BLEED AIR caution.] The opposite engine's air ends it; left for 3 minutes it spreads to both sides, and only AIR SOURCE at OFF ends it. *A simulated cooling failure* #then[the ECS caution.] Ram air at 250 to 450~kt ends it; left for 5 minutes the radar fails. The times are inferred. The air conditioning's controls work (@ecs).]

=== Fuel boost pumps <emergency-boost-pumps>
#state("full")

Two lights together tell how the emergency boost pump runs#to[pages 3-19 and 3-20]:

#facts(
  [EMER BST ON alone], [The pump runs normally on the emergency generator: a generator or a boost pump has failed.],
  [BST SYS MAL alone], [The emergency boost pump has failed.],
  [Both], [The pump runs on an abnormal source. Do not turn the generators OFF or select ISOLATE.],
)

- *One pump left.* Fly lower and at a higher power#to[page 3-20].
- *No pump left.* The fuel comes by gravity. A flame-out is likely in the first 30 seconds, above 15,000~ft and at low power. Descend with the most practical power on at least one engine, without the afterburner. Hold a high power for 3 minutes or more, then split the throttles and keep them split until the landing pattern. Reduce the electrical load#to[page 3-20].

#in-sim[A failed generator #then[EMER BST ON, or both lights,] as the table says (@electrical). *A simulated boost pump failure* #then[L or R BST PMP and EMER BST ON, and no afterburner.] With all three pumps failed #then[BST SYS MAL:] the engines flame out above 15,000~ft in the first 30 seconds, at low power in the first 3 minutes, and at any time above 30,000~ft (how soon is inferred).]

=== Fuel transfer and leaks <emergency-fuel>
#state("part")

- *An internal tank does not transfer.* Throttles back, below 3,500~lb an hour an engine. For tank 1 check the slipway switch at CLOSE. Fly at about 250~kt. The fuel comes by gravity after FUEL LOW is on, with 300 to 400~lb left in each feed tank#to[page 3-21].
- *An external tank does not transfer.* Set the external transfer switch to WING/CTR, cycle the tanks' switches and the slipway switch, and set MIL. If it still does not transfer: 250~kt or more, small changes of pitch, and jettison the tanks if required. Fly 18 units on final with them on#to[page 3-21].
- *A conformal tank does not transfer.* Only the fuel gauge shows it. If both pumps of one side fail, its fuel stays there: consider stopping the other side. With both generators out, select L or R on the emergency transfer switch with the gear handle up, about 1,000~lb a side in turn#to[pages 3-21 and 3-22].
- *Fuel vents by itself.* Do not select DUMP. Dump switch NORM, external and conformal tanks STOP TRANS, slipway OPEN, air source OFF below 25,000~ft#to[page 3-22]. If it goes on: emergency generator MAN and both generators OFF; watch the feed tanks, and turn the generators ON to fill them#to[page 3-23].
- *A fuel leak.* If one engine's bay leaks, push its fire light and put its throttle OFF. If the source is unknown, try either engine; if the leak goes on, reset the light, restart that engine and try the other. If it still goes on: restart the second engine too, external transfer STOP TRANS, emergency generator MAN, both generators OFF, and ON as the feed tanks need#to[page 3-23].

#warning[The afterburner may light leaking fuel#to[page 3-23].]

#in-sim[
  - *A leak after a hit* #then[the fuel runs out faster.] Land soon.
  - *A simulated failure* can stop the left wing tank's transfer pump #then[XFER PUMP and MASTER CAUTION; the tank feeds by gravity alone.] Watch the fuel and land. Tank 1's pump can fail in the same way.
  - *#term("Not modelled").* An external or conformal tank that does not transfer, the venting.
]

=== Generator failure <emergency-generator>
#state("full")

#idx("Generator failure")*One generator.* L GEN OUT or R GEN OUT comes on, and EMER BST ON as the emergency generator starts. With BST SYS MAL on too, the emergency generator has probably failed. One generator carries the normal load. Check the hydraulic gauges for a failed gearbox#to[page 3-23].

+ Generator switch: cycle.
+ If it is still failed: OFF#to[page 3-23].

*Both generators.* The emergency generator powers the essential buses, unless its switch is at ISOLATE. HYDRAULIC, the gear handle's light and the gear tone come on, though the gear still works. The #term("HUD") goes blank. The airspeed and Mach, the altimeter, the vertical speed, the angle of attack, the nozzles, the oil pressure, the fuel flow, the oxygen and the hydraulic gauges freeze: use the standby instruments. At night only the storm and utility floods light the cockpit#to[page 3-24].

+ EMER BST ON: check on. If not, #row("EMER_GEN") to ISOLATE, then MAN.
+ Generator switches: cycle, the left first.
+ If the emergency generator does not work either: follow the loss of every boost pump (@emergency-boost-pumps). The standby attitude indicator shows its OFF flag but stays good for 9 minutes#to[page 3-24].

With both out, the nozzles stay closed at idle with the gear down: expect more thrust#to[page 3-24].

#in-sim[
  - *A simulated failure* takes the left generator, or both. With both off line in the air #then[only the up-front display stays lit; the HUD, the scopes and the colour display go dark.] It can also take the emergency generator's automatic start: #row("EMER_GEN") through ISOLATE to MAN then brings the up-front display back.
  - *The switches.* A failed generator comes back when its switch is cycled 30 seconds or more after the failure (inferred); sooner, it stays failed.
  - *Lights.* L GEN OUT, R GEN OUT and EMER BST ON, with MASTER CAUTION.
  - *A hit* can stop one generator or both (@electrical). The engines and the flight controls keep working.
]

=== AMAD failure <emergency-amad>
#state("none")

A failed gearbox shows as the loss of one flight control system, one utility pump and one generator, all of the same side: that engine's throttle to IDLE, and reduce the electrical load. With both gearboxes failed, eject#to[page 3-24].

#in-sim[#term("Not modelled"): the gearboxes' failures.]

=== Hydraulic failure <emergency-hydraulic>
#state("part")

#idx("Hydraulic failure")The systems back each other up, and the reservoir level sensing (#term("RLS")) shuts off a leaking circuit (@hydraulic). The loss of the utility system's circuit A is the only single failure that needs action#to[page 3-30].

- *Circuit A of the utility system.* Consider an approach-end arrestment. Lower the gear with @emergency-gear-extension. Pull the emergency brake and steering handle once the nose wheel is on the runway; above 70~kt a tyre may blow#to[page 3-30].
- *Circuit A of the utility system and circuit A of PC2.* PITCH RATIO and ROLL RATIO come on. Slow below Mach 1, make a controllability check (@emergency-controllability), and go on as above#to[page 3-30].

What each circuit drives is on the flow diagram#to[figure 3-2, page 3-31]:

#facts(
  [#term("PC1") A, PC1 B], [A: the right stabilator. B: the left aileron, the left flap, the left rudder and the left stabilator.],
  [PC2 A, PC2 B], [A: the left stabilator and the stick's booster. B: the right aileron, the right flap, the right rudder and the right stabilator.],
  [Utility A], [The gear, the nose wheel steering, the brakes and the anti-skid, the speed brake, the slipway door, the radar's antenna, the canopy, the left intake.],
  [Utility B], [The gun, the hook's retraction, the starter's accumulators, the right intake.],
  [Utility, third circuit], [The emergency generator.],
)

#in-sim[
  - *A simulated failure* takes PC1 (its gauge falls to 0 and the jet flies on), or circuit A of the utility system: the gear by #row("ALT_GEAR"), the brakes and the steering by #row("EMER_BRAKE"). The speed brake closes.
  - *A simulated leak* in PC1, PC2 or the utility system's circuit B #then[the level sensing shuts the circuit and HYDRAULIC comes on.] Take no action, and land.
  - *A hit* on the hydraulics #then[the stick moves the jet a quarter as much in pitch and roll.] The pedals keep their effect.
  - #term("Not modelled"): circuit A of the utility system and circuit A of PC2 lost together, with the ratio cautions.
]

=== Flight control failures <emergency-flight-controls>
#state("part")

#idx("Flight control failure")If the controls act oddly but the jet can be held, do not turn the #term("CAS") off: it may be what holds the jet. Try the approach speed at a safe height with the ratio switches at AUTO and at EMERG#to[page 3-25].

- *Pitch.* Slow below 250~kt. If the pitch ratio is below 0.4, or the jet is hard to control: #row("PITCH_RATIO") to EMERG, and see the gauge go to 0.4. The stabilators then move too little for aerobraking: lower the nose and brake with the wheels early#to[page 3-26]. With the pitch CAS off as well, fly a flat approach at 18 units. Without the pitch CAS, supersonic flight above 600~kt can bring swings that the pilot's corrections make worse#to[page 3-25].
- *Roll.* #row("ROLL_RATIO") to EMERG#to[page 3-25]. With ROLL RATIO on at Mach 1.5 or more, avoid fast rolls at negative or high g until the switch is at EMERG#to[page 3-26].
- *Either ratio switch at EMERG* takes the aileron-rudder interconnect (#term("ARI")) off#to[page 3-26].
- *Rudder.* A broken cable or a failed actuator can hold a rudder over. Do not turn the CAS off; avoid turns and g, and use the engines' thrust against the yaw#to[page 3-26].
- *Runaway trim.* The controls are strong enough to land with it. Leave the ratio switches at AUTO#to[page 3-25].

#warning[On jets before the change TO 1F-15-881, with conformal tanks, between Mach 0.75 and 1.0 below 20,000~ft: a pitch CAS that drops off throws the nose up. Slow below Mach 0.75 before you trim again#to[page 3-25].]

#in-sim[
  - *A hit* on the flight controls #then[the surfaces stay where they are and the stick does nothing.] Eject.
  - *A simulated trim runaway* #then[the roll trim runs to its stop and the trim switch has no effect.] Hold the stick against the roll and land.
  - *A simulated CAS failure* #then[the axis drops off, a pitch or yaw axis with the roll, with its caution.] Slow below 250 kt. Set the axis's switch to OFF, then ON, roll last: it holds once the fault is over, after about 30 seconds (inferred). Fly a straight-in approach.
  - *A simulated ratio failure* #then[the pitch or roll ratio falls to 0.2 (inferred), with its caution.] Slow below 250 kt and set the ratio's switch to EMERG.
  - *#term("Not modelled").* The CAS's three channels, the rudders' cables and actuators.
]

=== Speed brake and boarding steps <emergency-speed-brake>
#state("part")

Without hydraulic or electrical power the air closes the speed brake. If it stays out, pull its circuit breaker. The boarding steps can come down in flight; the sign is their indicator. They have done no harm up to Mach 2, but a piece of them could enter the left intake#to[page 3-26].

#in-sim[A hit on the speed brake #then[it closes and stays closed.] #term("Not modelled"): the boarding steps, the circuit breaker.]

=== Air data, attitude and computer failures <emergency-air-data>
#state("part")

- *The air data computer.* OFF flags show on the airspeed indicator, the altimeter and the vertical speed indicator, and the gear's light and tone come on. Fly by the standby instruments#to[pages 3-26 and 3-27].
- *The central computer.* The HUD keeps the pitch ladder, the aircraft symbol and the gun's reticle. The raw ILS and TACAN indications stay good#to[page 3-28].

#in-sim[
  - *A simulated central computer failure* #then[the HUD keeps the pitch ladder, the aircraft symbol and, in the gun mode, the reticle.] Fly by the instruments and press #row("BAZ_BIT_INIT") after 30 seconds (the button and the time are inferred): the computer starts again.
  - *A simulated attitude failure* #then[the ATTITUDE caution and no velocity vector on the HUD.] The attitude and the heading come from the AHRS. The attitude hold lets go.
  - *A simulated air data computer failure* #then[the main airspeed indicator, the altimeter and the vertical speed indicator stand still with their OFF flags, the gear handle's light and tone come on, and the HUD keeps the ladder and the heading scale.] The standby instruments are right.
  - *Simulated blocked pitot probes* #then[every airspeed goes on as if the pressure had not changed: too high in a climb, too low in a descent.] Fly attitude and power (the failure's form is inferred).
  - A hit can take the instruments or the HUD.
  - *#term("Not modelled").* The effect on the inlets, the cabin air and the altitude hold's own error.
]

