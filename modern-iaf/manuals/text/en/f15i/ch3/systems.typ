#import "src.typ": *

The #jet.short has two generators and an emergency generator, two flight-control hydraulic systems and a utility system, each with its pumps on both engines' gearboxes (@electrical, @hydraulic). A single failure therefore seldom costs a system; this section gives the signs and the steps for each, in the order of the manual.

=== Smoke, fumes or fire in the cockpit <emergency-smoke>
#state("part")

Treat any odour you cannot name as toxic, and do not take the air conditioning's mist for smoke. The likeliest smoke is blue-grey with a sharp smell that stings the eyes: oil from an engine or the air conditioning's ducts, through the centre pedestal's outlet or the demist outlets, at run-up, on the take-off roll or now and then supersonic. Electrical smoke is white or grey; the cockpit's equipment draws little current and no fuel or hydraulic line runs through the cockpit, so an open fire there is unlikely#to[section III, "Smoke, fumes, or fire in cockpit", page 3-19].

+ Oxygen regulator: 100~% and EMERGENCY, for pure oxygen under pressure that keeps smoke out of a leaking mask.
+ If required: emergency vent handle turn and pull, below 25,000 ft.
+ Electrical smoke: non-essential electrical equipment OFF, and land as soon as practical.
+ If you cannot see: jettison the canopy. If the smoke comes from the cockpit, a jettisoned canopy can draw flames round you.
+ If the electrical smoke goes on: emergency generator switch MAN (EMER BST ON on, BST SYS MAL off), both main generator switches OFF.
+ If it still goes on: emergency generator switch ISOLATE. The rear cockpit then loses its power and the intercom: tell the #term("WSO") first.
+ If the fire is more than you can bear: eject#to[section III, "Smoke, fumes, or fire in cockpit", pages 3-19 and 3-20].

#in-sim[Smoke, from the air conditioning or electrical, fills the cockpit in about 25 seconds and hides more and more of the view; no caution light goes with it. #row("EMER_VENT") clears it in about 15 seconds, #row("CANOPY_JETT") at once. Smoke from the air conditioning also ends with the air source or the cabin temperature switch OFF, electrical smoke with both main generators OFF; what is left then thins out in a minute and a half. With the vent closed or the generators ON again, the smoke comes back while its source lasts. Without 100~% or EMERGENCY oxygen the smoke slowly dims your sight and makes you pass out (all times inferred). #term("Not modelled"): fire in the cockpit, and flames drawn by a jettisoned canopy.]

=== Canopy unlocked or lost <emergency-canopy>
#state("part")

The CANOPY UNLOCKED caution means the lock has moved to unlocked, or the canopy's initiator lanyard has come off: slow below 250 kt, turn the emergency vent handle below 25,000 ft, and move the canopy control handle fully forward. With the canopy gone the radio may still work up to about 400 kt, but slow as much as you can and keep inside the cockpit's shelter; the rear seat has the worst of the wind. Slow to 200 kt at most, descend as low as practical, and land as soon as practical#to[section III, "Canopy unlocked inflight/loss of canopy", page 3-20].

#in-sim[The CAN UNLKD light is on while the canopy is not closed and locked; #row("CANOPY_JETT") throws the canopy off, only while it is closed and locked (@canopy-seat). #term("Not modelled"): a canopy lost by itself.]

=== Air conditioning and bleed air <emergency-ecs>
#state("full")

- *Cockpit temperature.* If the temperature cannot be held in AUTO, set MANUAL; if it still runs away, pull the emergency vent handle#to[section III, "Extreme cockpit temperature", page 3-20].
- *Bleed air.* A leak of the engines' hot air can show in many ways and needs action at once. One BLEED AIR caution: air source knob to the other engine; if it stays on, that throttle IDLE. Both: air source knob OFF, below 25,000 ft#to[section III, "Bleed air caution", page 3-20].
- *#term("ECS") caution.* Low flow or high temperature of the avionics' cooling air: the avionics can be damaged by heat. Hold 250 to 450 kt (75 to 85~% #term("RPM")); if it stays on, non-essential avionics OFF and the emergency vent handle turned and pulled below 25,000 ft; if it still stays on, cabin temperature switch OFF. The radar suffers first. With this caution on at the landing, the avionics may shut themselves down on the roll: the #term("HUD") and the displays go blank#to[section III, "ECS caution", pages 3-20 and 3-20A].

#in-sim[*A simulated bleed air leak* of either engine #then[its BLEED AIR caution.] The opposite engine's air ends it; left for 3 minutes it spreads to both sides, and only AIR SOURCE at OFF ends it. *A simulated cooling failure* #then[the ECS caution.] Ram air at 250 to 450~kt ends it; left for 5 minutes the radar fails. The times are inferred. The air conditioning's controls work (@ecs).]

=== Fuel boost pumps <emergency-boost-pumps>
#state("full")

The EMER BST ON and BST SYS MAL cautions together tell how the emergency boost pump and the emergency generator are doing. EMER BST ON alone: a generator or a boost pump has failed (follow that procedure). BST SYS MAL alone: a boost pump has failed. Both: do not turn the main generators OFF or the emergency generator to ISOLATE, which may stop the emergency boost pump#to[section III, "EMER BST ON and/or BST SYS MAL caution", page 3-20B].

With every boost pump out, the engines get fuel by gravity only, the fuel can boil, and one or both engines are likely to flame out, most of all in the first 30 seconds, above 15,000 ft and at low power. Cooler fuel and a lower height help; more fuel flow cools it fastest. With one boost pump left, fly as low as practical below 30,000 ft at a high power short of afterburner, and land as soon as practical. With none: if possible, hold high power for 3 minutes, descend with both throttles at military, then keep one at military and bring the other back toward IDLE as the descent needs; reduce the electrical load; keep the throttles split until the landing pattern#to[section III, "Fuel boost pumps inoperative", pages 3-20B and 3-20C].

#in-sim[*A simulated boost pump failure* #then[L or R BST PUMP and EMER BST ON, and no afterburner.] With all three pumps failed #then[BST SYS MAL:] the engines flame out above 15,000~ft in the first 30 seconds, at low power in the first 3 minutes, and at any time above 30,000~ft (how soon is inferred). EMER BST ON and BST SYS MAL come on with the emergency generator (@electrical).]

=== Fuel transfer and fuel leaks <emergency-fuel>
#state("part")

- *An internal tank does not transfer.* The fuel gauge shows it first; a FUEL LOW or BINGO caution too early, a wing low, and voice warnings follow. Fuel trapped in tank 1 moves the centre of gravity aft as the wing tanks empty. A tank whose pump has failed feeds the feed tanks by gravity once they are lower, perhaps only after FUEL LOW is on and the feed tanks are down to 300 to 400 lb each, and above 3,500 lb an hour an engine gravity cannot keep up. Throttles back below 3,500 lb an hour an engine; for tank 1, check the slipway switch closed; cruise at about 250 kt with a descent on the least fuel, and land as soon as practical#to[section III, "Fuel transfer system malfunction", pages 3-20C and 3-21].
- *An external tank does not transfer.* A part-full external tank can move the centre of gravity past its aft limit as the internal fuel falls. Set the external transfer switch to WING/CTR, cycle the external tanks' switches and the slipway switch, check the gear circuit breaker in, throttles MIL. If it still does not transfer: use small pitch angles, jettison the tanks if needed, and fly 18 units #term("AOA") on final with them aboard#to[section III, "External tank fails to transfer", page 3-21].
- *A conformal tank does not transfer.* The voice "Warning, transfer pump" and the FUEL PUMP caution; the fuel gauge confirms it. If both pumps of one tank fail, its fuel stays there: consider stopping the other tank's transfer for balance. With both main generators failed every conformal tank's pump stops; if the fuel is critical, the conformal tank emergency transfer switch moves it, with the gear handle up, about 1,000 lb at a time from each side in turn#to[section III, "CFT fails to transfer", page 3-21].
- *Fuel venting by itself.* Fuel from the dump masts that you did not select comes from a fault of the transfer or the tanks' pressure. Do not select DUMP: the internal tanks could burst. Fuel dump switch NORM; external and conformal tanks' switches STOP TRANSFER; slipway switch OPEN; air source knob OFF below 25,000 ft. If the venting goes on and the flight needs more than the feed tanks' fuel, the generators off stop the transfer pumps; watch the feed tanks and turn a generator on to refill them#to[section III, "Uncommanded fuel venting", page 3-22].
- *A fuel leak.* Act at once, to save fuel and to avoid a fire; the afterburner can light leaking fuel. If the leak belongs to one engine bay, push that engine's fire light (it closes the fuel shut-off valve) and its throttle OFF. If the source is unknown, do so with either engine; if the leak goes on, reset that light, restart the engine, and try the other side. If it goes on still and the landing field is not sure: stop the external and conformal tanks' transfer and turn both main generators OFF, which slows the leak; turn them on as needed to refill the feed tanks and to land. Some failures empty the tanks in minutes: a higher speed, short of afterburner, turns fuel that would be lost into range#to[section III, "Inflight fuel leak", pages 3-22 and 3-23].

#in-sim[
  - A leak after a hit #then[the console says "Fuel leak - reduce throttle", and the jet loses a quarter of its full-afterburner fuel flow on top of what the engines burn,] with the engines running or not.
  - The tanks transfer in the F-15E's order, and the fuel switches work (@fuel). #row("FUEL_QTY") shows the internal fuel; the voice says "Bingo fuel", "Warning, fuel low" and "Warning, transfer pump" with their cautions (@warnings). FUEL LOW lights its light; FUEL LOW and #term("Bingo fuel", shown: "BINGO FUEL") light MASTER CAUTION (@fuel).
  - A course's check ride can fail a wing tank's transfer pump #sym.arrow.r *the XFER PUMP caution and the voice "Warning, transfer pump"; the left wing tank feeds by gravity alone.* Watch the fuel and land. It can fail tank 1's pump in the same way.
  - #term("Not modelled"): an external or conformal tank that will not transfer, the venting.
]

=== Generator failure <emergency-generator>
#state("full")

#idx("Generator failure")A failed generator shows as the L GEN or R GEN caution. The emergency generator comes on and drives the emergency boost pump (EMER BST ON); with BST SYS MAL as well, the emergency generator has probably failed too. One generator carries the jet's normal flight load. Check the hydraulic lights and gauges for a failed #term("AMAD"), and the engine's figures for a stall or a flame-out#to[section III, "Generator failure", page 3-23].

+ Generator switch: cycle.
+ If it is still failed: generator switch OFF.

*Both generators.* The emergency generator powers the essential buses by itself (unless it is at ISOLATE). The HYDRAULIC caution and the gear handle's light come on and the gear tone sounds, because the air data computer is off; the gear still works. The vertical speed, the angle of attack, the nozzles, the oil pressure, the fuel flow, the oxygen quantity and the hydraulic pressures fail; the front #term("MPCD") is the only display left, with the attitude format and the cautions. At night the instrument and console lights fail: use the flood lights#to[section III, "Double generator failure", pages 3-23 and 3-24].

+ EMER BST ON caution: check on. If not, cycle the emergency generator switch to ISOLATE and back to MAN (ISOLATE cuts the rear cockpit's power and intercom: tell the WSO). With the emergency generator off too, the RPM and #term("FTIT") go blank; the throttle's thrust shows the engines run.
+ Main generator switches: cycle.
+ If both are still failed and the emergency generator does not work: the procedure for every boost pump out (@emergency-boost-pumps). The internal transfer pumps stop, the nozzles stay closed with the gear down (more idle thrust), and the feed tanks cannot be read. The standby attitude indicator shows its OFF flag but stays good for 9 minutes#to[section III, "Double generator failure", page 3-24].

#in-sim[
  - Damage to the main generator #then[the console says "Main generator failure"; the radar and the warning receiver are lost.]
  - Damage to both #then["Total generator failure": the radar, the weapons, the warning receiver, the instruments and the HUD are lost.] The engines and the flight controls keep working.
  - #row("GEN_L") and #row("GEN_R") each bring their own engine's generator on line; #row("EMER_GEN") runs the emergency generator as @electrical describes.
  - A generator off line lights its L GEN or R GEN light, the emergency generator running EMER BST ON, with MASTER CAUTION (@electrical).
  - With both main generators off line in the air, only the front MPCD (ADI and cautions) and the engine monitor display stay lit; the MPDs, the UFC and the #term("HUD") go dark until a generator is back.
  - Simulated electrical emergencies take the left generator, both, or both with the emergency generator's automatic start failed: #row("EMER_GEN") through ISOLATE to MAN brings it.
]

=== AMAD failure <emergency-amad>
#state("none")

A failed AMAD shows as the loss, at once, of one flight-control hydraulic system, the utility pump and the generator of the same side: throttle of that engine IDLE, and the electrical and hydraulic procedures. With both AMADs failed every hydraulic and electrical power is lost and the jet cannot be controlled: eject#to[section III, "AMAD failure", page 3-24].

#in-sim[#term("Not modelled"): the AMADs.]

=== Hydraulic failures <emergency-hydraulic>
#state("part")

#idx("Hydraulic failure")One failed hydraulic system is no critical item: the systems are doubled and the reservoir level sensing (#term("RLS")) shuts off a leaking branch. With more than one failure, the hydraulic flow diagram (the manual's figure 3-2) tells what is lost#to[section III, "Hydraulic failure", page 3-32].

- *Utility A*, the only single failure that needs action: lower the gear with the emergency extension (@emergency-gear-extension); consider an approach-end arrestment; pull the emergency brake/steering handle once the nose wheel is down (above 70 kt a tyre may blow).
- *Utility A and PC2 A*: control is much reduced, with the PITCH RATIO and ROLL RATIO cautions. Slow below Mach 1, make a controllability check (@emergency-controllability), then as for utility A.
- *The whole utility system*: the UTL B caution and a falling utility pressure come first, and the pitch ratio may swing as its control moves to PC2 A (pitch ratio switch to EMERG if it disturbs the flight). Lower the gear normally before utility A fails, if you can; land as soon as possible; consider an approach-end arrestment; after landing shut the engines down as soon as the arrestment allows#to[section III, "UTL A failure", "UTL A and PC2 A failure" and "Total utility system failure", pages 3-32 and 3-33].

#in-sim[
  - Damage to the hydraulics #then[the console says "Hydraulic control"; the stick moves the jet a quarter as much in pitch and roll.] The rudder pedals keep their effect.
  - #row("HYD_PC1"), #row("HYD_PC2") and #row("HYD_UTL") read their own systems' pressures, each on its engine's pump; the damage empties #term("PC1").
  - A utility pump low lights L PUMP or R PUMP, and a pump low the HYD light, with MASTER CAUTION (@hydraulic).
  - A simulated hydraulic emergency takes PC1, or shuts utility circuit A: the gear by #row("ALT_GEAR"), the brakes and steering by #row("EMER_BRAKE").
  - *A simulated loss of the whole utility system* leaves the brakes on what the #term("JFS") accumulators hold (@emergency-brakes).
  - A course's check ride can give a hydraulic leak in PC1 A or B, PC2 A or B, or UTL B #sym.arrow.r *the reservoir level sensing shuts the circuit and its caution lights; no action.* A leak in a B circuit shuts its A circuit first, for a few seconds.
  - #term("Not modelled"): circuit A of the utility system and circuit A of PC2 lost together, with the ratio cautions.
]

=== Flight control failures <emergency-flight-controls>
#state("part")

#idx("Flight control failure")The #term("CAS") is a three-channel system that checks itself all the time; when two channels of one axis fail it drops off line. If the controls act oddly but the jet can be held, *do not turn the CAS off*: it may be what keeps the jet under control, and it may not engage again. If it fails and cannot be reset, the handling is good enough for most tasks; supersonic above 600 kt a pitch CAS failure can bring pilot-induced oscillations. With the CAS and the mechanical system both at fault, the handling can be badly degraded: make a controllability check before landing. With a pitch or roll ratio fault, try the approach speed with the ratio switch at AUTO and at EMERG, and land with EMERG only if it is clearly better; with pitch ratio at EMERG and pitch CAS off, fly a flat 18-unit approach#to[section III, "Flight control system malfunction", page 3-24]. Either ratio switch at EMERG cuts the aileron-rudder interconnect (#term("ARI")) and the ratio changer's compensation#to[section III, "Flight control system malfunction", the note, page 3-25].

+ *Pitch.* Slow below 250 kt. If the pitch ratio is below 0.4 or the jet is still hard to control: pitch ratio switch EMERG and its indicator at 0.3 to 0.5. With the conformal tanks, a pitch CAS that drops off with the ratio at EMERG, or a switch to EMERG with the pitch CAS off, gives a nose-up jolt of 3 g or more. At EMERG the stabilator cannot hold the nose up after the touchdown: lower it and brake early.
+ *Roll.* Roll ratio switch EMERG. Until then, with the ROLL RATIO light on at Mach 1.5 or above, avoid fast rolls at negative or high g: the loads can break the structure.
+ *Rudder.* A broken or jammed rudder cable leaves a rudder deflected, and more rudder makes it worse; a failed actuator can drive one rudder to full deflection. The jet stays controllable while the CAS is on: do not turn it off. With the CAS off, avoid needless turns and g, use the engines' thrust against the yaw, and turn toward the failed rudder#to[section III, "Pitch system malfunction", "Roll system malfunction" and "Rudder system malfunctions", page 3-25].
+ *LAT STK LMT caution.* The angle of attack, the static or pitot pressure, or a rudder CAS servo has failed: more than half lateral stick can depart the jet or break its structure. Stay within half lateral stick until the #term("BIT") display is checked#to[section III, "LAT STK LMT caution", pages 3-25 and 3-26].
+ *Runaway trim.* There is enough control to land with a runaway trim in any direction. Leave the ratio switches in AUTO; the take-off trim button may bring the trim back near neutral; the AFCS ESS AC circuit breakers cut the trim's power and leave the rest#to[section III, "Runaway trim", page 3-24].

#in-sim[
  - #row("CAS_PITCH"), #row("CAS_ROLL"), #row("CAS_YAW"), #row("PITCH_RATIO") and #row("TO_TRIM") work as in @flight-controls.
  - Damage to the flight controls #sym.arrow.r *the console says "Total flight control": the control surfaces stay where they are, and the stick does nothing.* Eject.
  - A course's check ride can give a trim runaway #sym.arrow.r *the roll trim runs to its stop and the trim switch has no effect.* Hold the stick against the roll and land.
  - *A simulated CAS failure* #sym.arrow.r *the axis drops off, a pitch or yaw axis with the roll, with its caution*; the yaw axis lights LAT STK LMT too. Slow below 250 kt. Set the axis's switch to OFF, then ON, roll last: it holds once the fault is over, after about 30 seconds (inferred). Fly a straight-in approach.
  - *A simulated ratio failure* #sym.arrow.r *the pitch or roll ratio falls to 0.2 (inferred), with its caution.* Slow below 250 kt and set the ratio's switch to EMERG.
  - #term("Not modelled"): the CAS's three channels, the rudder cables.
]

=== Speed brake and boarding steps <emergency-speed-brake>
#state("part")

With a hydraulic or electrical failure the air closes the speed brake. If it will not close, pull the SPD BK circuit breaker#to[section III, "Speed brake failure", page 3-26]. The boarding steps can come down in flight if their lock fails; the only sign is the indicator at DOWN and perhaps some buffet. They have come down at Mach 2 without harm, but pieces of them would go into the left intake: slow down as soon as practical#to[section III, "Boarding steps extended", page 3-26].

#in-sim[
  - Damage to the brakes #sym.arrow.r *the brakes key does nothing: no speed brake and no wheel brakes.*
  - #term("Not modelled"): the boarding steps.
]

=== Air data, attitude and computer failures <emergency-air-data>
#state("part")

- *The air data computer.* The vertical speed indicator freezes or shows OFF, the gear handle's warning light comes on, and in the air the gear's warning tone. The inlets, the pitch ratio, the altitude hold, the total temperature, mode C, the lead computing gyro, the steering and the HUD, all but its pitch ladder and heading scale, can be wrong. Fly by the standby instruments#to[section III, "ADC failure", pages 3-26 and 3-27].
- *The #term("INS").* The ATTITUDE caution shows. With the INS as the attitude source, OFF stands beside INS and an X on the ADI. Select the source that is still good and watch the standby attitude indicator. The central computer goes to the air data mode (A/D) for the present position#to[section III, "INS failure" and "Air data (A/D) mode", page 3-27].
- *The central computer.* The displays and the HUD change to their backup formats. The radios, the TACAN, the ILS and the IFF stay. Of the weapons, the AIM-9 at the boresight, the AIM-7 on the flood antenna and the gun's fixed cross stay#to[section III, "Display format changes with CC failure", pages 3-28 to 3-28B].

#in-sim[
  - *A simulated central computer failure* #then[the left #term("MPD") shows the air-to-air radar, the MPCD the ADI and the right MPD the TEWS (@displays); the HUD draws its back-up mode (@hud).] Fly by the standby instruments and press #row("CC_RESET") after 30 seconds (inferred): the computer starts again.
  - *A simulated attitude failure* #then[the ATTITUDE caution, an X on the ADI format, OFF beside INS, and no velocity vector on the HUD.] The attitude, the heading and the HUD's ladder come from the AHRS, and the present position goes on with the air data (A/D, @navigation). The attitude hold lets go.
  - *A simulated air data computer failure* #then[the main airspeed indicator, the altimeter and the vertical speed indicator stand still with their OFF flags, the gear handle's light and tone come on, and the HUD keeps the ladder and the heading scale.] The standby instruments are right.
  - *Simulated blocked pitot probes* #then[every airspeed goes on as if the pressure had not changed: too high in a climb, too low in a descent.] Fly attitude and power (the failure's form is inferred).
  - A hit can take the instruments or the HUD.
  - *#term("Not modelled").* The effect on the inlets, the cabin air and the altitude hold's own error.
]
