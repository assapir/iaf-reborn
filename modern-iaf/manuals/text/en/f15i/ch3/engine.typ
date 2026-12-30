#import "src.typ": *

The procedures of this section are the F100-PW-229’s, the #jet.short's engine; where the manual gives a step for the -229 alone, this section follows it. One engine flies the jet, so the first aim is to keep one engine giving normal power and both generators' and hydraulic systems' work covered (inferred from @emergency-double-engine).

=== Engine stall and stagnation <emergency-stall>
#state("full")

#idx("Engine stall")A stall is a break in the airflow over the fan or compressor blades. Most come from the afterburner: a nozzle out of position sends pressure pulses forward through the fan's bypass duct to the fan. Flight high and slow, and hard manoeuvring, make a stall more likely; so does a change of the engine control mode (PRI to SEC or back) while the throttle moves or at idle high up. The -229’s engine control finds and clears most stalls by itself. A stall sounds as a pop, a bang or a thud, or makes no sound; a hard one at MIL or above shows as falling #term("RPM"), rising #term("FTIT") and an opening nozzle#to[section III, "Engine stall/stagnation", page 3-11].

A stall that does not clear can become a *stagnation*: unstable burning that holds the engine below idle (less than 60~% #term("RPM")) with the FTIT rising and the throttle unmoved. Above 1,070~°C FTIT the engine is damaged. A stagnated engine may trail a plume of fire until its throttle goes to OFF. The first sign may be the GEN OUT and EMER BST ON cautions#to[section III, "Engine stall/stagnation", page 3-11]. If height permits, lower the nose to hold 350 kt.

+ Throttle: chop to IDLE (to MIL if in afterburner; if the stall does not clear at MIL, to IDLE).
+ If the RPM is below 60~% and does not answer the throttle, or the FTIT keeps rising: throttle OFF, and restart (@emergency-restart).
+ If the engine's overtemperature warning came on (1,107~°C): set that engine at 80~% RPM or less, if practical#to[section III, "Single engine stall/stagnation (-229 engines)", page 3-12].

After a stagnation the engine's figures at MIL are lower until its control has trimmed it again.

#in-sim[
  - *A simulated compressor stall* of either engine #then[bangs, and no thrust from that engine.] Chop its throttle to IDLE: after 1.5 seconds it is clear. Left for 8 seconds it stagnates: the RPM falls to 48~%, its generator drops off and the FTIT climbs to 1,150~°C.
  - *A simulated stagnation or overtemperature.* Throttle to OFF, then the restart; for an overtemperature alone 80~% RPM or less brings the FTIT back. Left for 90 seconds, the engine is lost.
  - The times, the RPM and the FTIT of a stagnated engine are inferred. A stall comes as a simulated failure, from a failed intake (@emergency-inlet), or out of control in afterburner (@handling-high-aoa).
]

=== Flight on one engine <emergency-single-engine>
#state("full")

#idx("Single-engine flight")If the dead engine will not start, the best cruise is about a climb at 250 kt until the climb stops, then an acceleration to Mach 0.7 at MIL, and a cruise climb as the fuel burns off#to[section III, "Single engine operation", page 3-12]. The landing on one engine is in @emergency-single-engine-landing.

#in-sim[
  - One engine lost to damage #then[that engine gives no thrust and burns no fuel; the other's thrust yaws the jet toward the dead engine.] The rudder holds it.
  - On one engine the jet keeps half its thrust. At 50,000 lb it climbs at 100 ft a minute up to 45,900 ft in afterburner and 33,500 ft at MIL. It holds level Mach 0.98 at 1,000 ft in afterburner (Mach 0.74 at MIL) and Mach 1.01 at 20,000 ft (Mach 0.86 at MIL): flight model figures on the -229 with CFTs, standard day.
]

=== Both engines: stall, stagnation or failure <emergency-double-engine>
#state("full")

#idx("Double engine failure")Three things flame out both engines: every boost pump off, empty feed tanks, or both engines failing. With both main boost pumps and the emergency boost pump off, a restart works only in a small part of the envelope. If height permits, lower the nose at once to hold 350 kt, and read the RPM and FTIT: flamed out or stagnated. A flame-out from a short loss of fuel may relight; a stagnated engine must be shut down and started again. Shut down the right engine first, unless one engine's overtemperature warning is on: then the one with the lower FTIT#to[section III, "Double engine stall/stagnation/failure", page 3-12].

The first task is to keep enough hydraulic power to fly while one engine is brought back. One engine at about 18~% RPM, or both at 12~%, drives the flight controls and the emergency generator; 350 kt normally holds 12~% or more, and a shallow dive of 10° or less holds 350 kt. Too much speed or too steep a dive shortens the time for the restart. If the emergency generator drops to its ISOLATE functions, gain speed for more RPM and cycle its switch to ISOLATE and back to MAN. With the #term("JFS") engaged, the hydraulics and the emergency generator hold at a glide of 210 kt. In a double stagnation, keep one engine stagnated while the other is restarted, and shut the second down as soon as the first shows a restart. *Eject while the jet can still be controlled*: the emergency generator going off line, or the control jerking as the first flight-control hydraulic system falls to 0, show that this is near#to[section III, "Double engine stall/stagnation/failure", pages 3-12 and 3-13].

+ Both throttles: chop to IDLE (MIL if in afterburner; if the stall does not clear at MIL, IDLE).
+ If both engines are below 60~% RPM with no answer to the throttle, or both FTITs keep rising: right throttle OFF while you set up 350 kt. If one FTIT passes 1,107~°C, shut down the engine with the lower FTIT.
+ Restart (@emergency-restart). If its best conditions are not met when the RPM falls through 30~%, put the throttle to midrange whatever the FTIT, speed and height.
+ When the engine being started gains RPM, or the restart fails: shut down the other engine.
+ The other engine: restart.
+ If these fail: the JFS assisted restart (@emergency-jfs-restart), if conditions permit#to[section III, "Double engine stall/stagnation (-229 engines)", page 3-13].

#in-sim[
  - Both engines lost to damage, or both tanks dry #then[no thrust:] the jet glides. At 45,000 lb, clean, the best glide is at 240 KCAS: a glide ratio of about 8.4 (1.4 NM for each 1,000 ft of height), sinking 3,400 ft a minute at 10,000 ft (the flight model's figures; the windmilling engines' drag is #term("not modelled")).
  - The flight controls work on the windmilling engines' pumps. As the jet slows below about 240 KCAS the emergency generator drops off, and the controls answer slower and slower; the stick kicks once as the first PC system falls to nothing, and by about 135 KCAS the surfaces stand still. Keep the speed up, or eject before (the speeds follow the pumps; the last one is inferred).
  - The hydraulic pressures fall with the RPM; the windmilling engines keep the emergency generator running from 12~% RPM.
]

=== Restart <emergency-restart>
#state("part")

#idx("Air start")An engine that flames out with its throttle at IDLE or above relights by itself. If it does not, cycling the throttle through OFF does not reset its ignition or its fuel, so a start is unlikely: a restart is needed mostly for an engine that was shut down. A restart is possible down to 12~% RPM (below about 12~% fuel and ignition may be missing). Its best conditions#to[section III, "Restart (-229 engines)", page 3-14]:

+ RPM between 30 and 50~%.
+ FTIT below 800~°C.

The fastest restart is a *spool-down restart*: the throttle to midrange while the RPM unwinds, at 30~% at the latest, so the engine lights before it falls to 12~%. Waiting for a steady RPM (a windmill restart) or a #term("JFS") assisted restart is slower. Below 275 kt, and at or above 30,000 ft, hot starts, hung starts and no-lights are likely; up to 450 kt may be needed to regain 12~%. An engine allowed to stop at 0~% may seize from the heat, and then it does not turn at any speed or with the JFS: keep the RPM above 0~% when a restart is planned#to[section III, "Restart (-229 engines)", page 3-14].

During the restart the engine does not answer the throttle above IDLE until it has settled at idle. A steady or rising RPM is the first sign of a light, normally within 5 seconds of the throttle to midrange; the RPM and FTIT turn slowly, so the light is easy to miss. Below 30,000 ft in the primary mode, with no light after 20 seconds: throttle OFF and a start in SEC. The engine's control holds the FTIT near 870~°C in the start; a hung start (RPM steady below 60~%, FTIT steady at 870~°C or less) below 30,000 ft calls for more speed, up to 400 kt or Mach 0.9, and then a start in SEC. Above 30,000 ft: throttle to midrange at 50~% RPM whatever the FTIT and speed, 400 kt or Mach 0.9, and a quick descent below 30,000 ft. A start in SEC takes 60 to 70 seconds from the throttle out of OFF to midrange#to[section III, "Restart (-229 engines)", pages 3-14 and 3-15].

#in-sim[
  - An engine stopped by the fuel, its throttle or its #row("ENG_MASTER_L") / #row("ENG_MASTER_R") relights: windmilling at 12~% RPM or more (350 kt keeps 12~%), its throttle out of OFF lights it again; slower, the JFS turns it as on the ground.
  - Below 12~% RPM in the air the engine's control stays in the secondary mode (SEC) until a restart on the ground.
  - An engine lost to damage stays dead.
  - #term("Not modelled"): a hot or hung start in the air.
]

=== JFS assisted restart <emergency-jfs-restart>
#state("full")

The JFS can be started in flight to help a restart, after the other options have failed or been rejected after a stall or stagnation. It works best inside the in-flight JFS starting envelope (the manual's figure 3-1), with the centreline pylon jettisoned if possible; with the pylon on, a lower height may be needed. Keep the ejection envelope in mind, and keep at least one engine turning at 18~% RPM or more for the flight controls and the emergency generator#to[section III, "JFS assisted restart", page 3-15]. The engine displays may freeze if the engine's control loses power; the engine monitor display stays right.

#caution[Do not move the engine control switch before the engine reaches idle, and when an engine is shut down with the JFS running, let go of the finger lift before the throttle reaches cut-off: the gearbox's shear section can fail#to[section III, "JFS assisted restart", page 3-17].]

+ Throttle: OFF.
+ Centreline pylon: jettison, if required. With both engines below the generators' RPM (about 56~%) or both main generators failed, only the emergency jettison button drops it.
+ JFS switch (#row("JFS")): check ON.
+ With at least one engine below 40~% RPM: #row("JFS_HANDLE") pull and release. Use one accumulator: with both, the JFS may spin up too fast and fail to start.
+ #row("lamp_jfs_ready_0") light: check on within 10 seconds.
+ With the engine below 30~% RPM: finger lift raise and release. Above 30~% the engagement may shear the gearbox shaft. Once the JFS is engaged, the hydraulics hold a glide of about 210 kt.
+ Throttle: midrange, once the engine turns steadily at 26 to 29~% RPM.
+ The other engine: start, if applicable.
+ JFS: confirm OFF#to[section III, "JFS assisted restart", pages 3-15 to 3-17].

#in-sim[The JFS turns an engine in flight as on the ground, inside the limits of figure 3-1: up to 450~kt below 15,000~ft, 325~kt at 20,000~ft, and below 120~kt only up to 10,000~ft. With a pylon on the centreline the limit is lower above 120~kt: it falls evenly from 20,000~ft at 120~kt to 6,000~ft at 450~kt.]

=== Air inlet malfunction <emergency-inlet>
#state("part")

Each engine's intake has ramps that its air inlet controller moves with the Mach number. An INLET caution means a controller failure, a ramp out of position, or a ramp that did not lock or unlock at its Mach number. Above Mach 0.95 the load factor is then limited to +4.0 to −1.0 g#to[section III, "Air inlet system malfunction", page 3-17].

+ Inlet ramp switch: EMERG.
+ Throttle: MIL, if above Mach 1.0.
+ Above Mach 0.95: hold the load factor between +4.0 and −1.0 g.
+ Slow below Mach 1.0 and stay there.

An engine whose RPM does not fall as its throttle goes to idle, with the ROLL RATIO (and perhaps the RUDR LMTR) caution, probably gets a false high Mach from its inlet controller. If the RPM does not answer the throttle, engine control switch OFF; in both cases follow the engine control malfunction procedure#to[section III, "Air inlet system malfunction", pages 3-17 and 3-18].

#in-sim[The controller of one intake fails: its INLET caution, the ENGINE light and MASTER CAUTION. Below Mach 1.0 the jet flies as before. Above it that engine loses up to a third of its thrust per Mach number, and #then[stalls] about 2 seconds after its throttle goes below military power (inferred). Above Mach 0.95 past +4.0 or −1.0 g the over-g is counted, and further past it #then[the structure is damaged] (@limits-g). #row("RAMP_L") or #row("RAMP_R") at EMERG puts the caution out; the failure has passed once the jet is below Mach 1.0. #term("Not modelled"): the false Mach number.]

=== Engine control malfunction <emergency-engine-control>
#state("part")

The ENG CONTR caution comes on with a failed electrical signal of the afterburner's control, or when the engine's digital control has gone to its secondary mode after a fault. With the INLET caution of the same side also on, a failed Mach signal is the likely cause; with the INLET caution off and that nozzle above 5~%, a fault that blocks part or all of the afterburner; with both INLET cautions off and the nozzle below 5~%, the engine is probably in its secondary mode. In the secondary mode the nozzle is closed, the afterburner is out, 70 to 80~% of the military thrust is left, and the ground and approach idle are lost, so the jet taxis faster. Cycling the ENG CONTR switch may bring the engine back#to[section III, "Engine control malfunction (-229 engines)", pages 3-17 and 3-18].

+ Supersonic: throttles MIL, and slow below Mach 1.
+ Above 30,000 ft: move the throttle as little as possible, and descend below 30,000 ft.
+ Subsonic and below 30,000 ft: throttle to 80 to 85~% RPM; ENG CONTR switch ON, OFF, ON. Above 30,000 ft the switch from OFF to ON can stall the engine.
+ If the engine still runs wrongly, or the ENGINE light and the ENG CONTR caution stay on: ENG CONTR switch OFF, and land as soon as practical. The idle thrust with the gear down is higher than normal.
+ After landing: shut that engine down if needed, to slow the taxi#to[section III, "Engine control malfunction (-229 engines)", page 3-18].

*Nozzle failure.* The cockpit shows the nozzle's command, not its position: a nozzle can fail open or closed with normal readings. A stall when the afterburner is selected may mean a nozzle failed closed; less thrust and a low FTIT at MIL, a nozzle failed open. Leave the ENG CONTR switch ON, and use MIL or afterburner only to stay in the air#to[section III, "Nozzle failure", pages 3-18 and 3-19].

#in-sim[#row("ENG_CONTR_L") or #row("ENG_CONTR_R") at OFF: that engine in the secondary mode, no afterburner and about 70~% of military thrust. #term("Not modelled"): the nozzle's faults.]

=== Engine fire in flight <emergency-fire>
#state("full")

#idx("Engine fire")A fire shows as *that engine's fire light* (#row("lamp_eng_fire_0"), #row("lamp_eng_fire_1"))
with the voice "Warning, engine fire, left" (or right), or as signs of a fire seen in the engine bay or the rear fuselage. A fire in the afterburner section or by the nozzle does not light the FIRE light: it lights the BURN THRU light of its side, with the voice "AB burn thru, left" (or right), and the throttle to IDLE should put it out within 30 seconds (@emergency-burn-thru). If the first throttle reduction puts the light out or ends the signs, and the fire detector tests good, keep that engine's thrust low. If the light comes with other signs (smoke, control difficulties, a bleed air light, hydraulic or electrical faults), complete the procedure; with an explosion or a failing engine, shut it down at once, so the fuel stops before the fire feeds itself. Once the light is pushed and the fuel cut off, do not press it again unless the engine must be restarted; after the extinguisher has worked, restart the engine only if there is no other way#to[section III, "Engine fire inflight", page 3-19].

Pushing an engine's fire light cuts that engine's bleed air and fuel and arms the extinguisher bottle for its bay; the engine may run below idle for up to 120 seconds on the fuel past the shut-off valve#to[section I, "Fire warning/extinguishing system", pages 1-8A and 1-8B].

+ Throttle: IDLE.
+ If the light goes out or the fire is out: test the fire warning system and watch for other signs.
+ If the light stays on or the fire goes on: fire light push, throttle OFF, fire extinguisher discharge.
+ If the fire goes on: eject (@ejection)#to[section III, "Engine fire inflight", page 3-19].

#in-sim[
  - A fire after a hit #then[that engine's fire light, the master caution, and the voice "Warning, engine fire left" or "right".] The burning engine gives no thrust: the jet flies on the other.
  - #key("Extinguish engine fire") or #row("FIRE_EXT") at DISCH puts out the fires of both engines, once a flight. #then[The fire lights go out and the engine's thrust comes back.] Its afterburner stays lost. The extinguisher's single charge is the sim's own.
  - Pressing the fire light shuts off that engine's fuel and bleed air: the engine winds down. An engine fire started as a failure goes out with it; a fire from a hit needs the extinguisher (@fire).
  - An engine fire started as a failure goes out about 15 seconds after its throttle comes back to a quarter of its travel or less, or its fuel is cut. Kept above that, after 60 seconds it takes #term("PC1"), and after 120 seconds the engine fails for good.
  - #term("Not modelled"): a fire from a hit that spreads.
]

=== Afterburner burn-through <emergency-burn-thru>
#state("full")

A fire in the afterburner section lights that side's BURN THRU light with its voice warning.

+ Throttles: back to MIL or below#to[section III, "Afterburner burn thru", page 3-19].

#in-sim[*A simulated burn-through* of either engine #then[its BURN THRU light and the voice.] IDLE puts it out in 30 seconds, military power or below in 60 (inferred); the afterburner lights it again. In afterburner the engine is lost after 60 seconds (inferred).]

=== AMAD fire in flight <emergency-amad-flight>
#state("full")

In flight the likeliest cause of the #term("AMAD") FIRE light is a generator, so read the electrical signs too; turning a generator off may end it#to[section III, "AMAD fire inflight", page 3-19].

+ Throttles: reduce.
+ If the light goes out: test the fire warning system, watch for other signs, and end the flight.
+ If the light stays on: AMAD FIRE PUSH light push, fire extinguisher discharge.
+ If it is still on: emergency generator switch MAN. Check EMER BST ON on and BST SYS MAL off: with BST SYS MAL on, both generator switches OFF can flame out both engines for lack of boost pump pressure.
+ The generator of the fire's side: OFF. If you cannot tell which, both generator switches OFF, one at a time, to find it.
+ If the fire goes on: eject#to[section III, "AMAD fire inflight", page 3-19].

#in-sim[
  - *A simulated AMAD fire* #then[AMAD FIRE and the voice.] Press the light, then #row("FIRE_EXT") at DISCH or #key("Extinguish engine fire"): the one bottle puts it out in 3 seconds. A fire that the left generator feeds comes back after 10 seconds, until its switch is OFF.
  - Left alone, it takes the left generator and the gearbox's hydraulic pumps after 90 seconds and the left engine after 240. The times, and that the fire is on the left side, are inferred.
]

=== Oil system malfunction <emergency-oil>
#state("full")

An engine's oil pressure can be too low, too high or swinging. Between 0 and 8 psi, with a long time at height ahead, consider shutting the engine down. At 0 psi, or above 100 psi, shut the engine down without delay, with the other engine running normally. If an engine left running vibrates or shows other signs of seizing, shut it down and land on one engine#to[section III, "Oil system malfunction", page 3-20B].

+ Oil pressure out of its normal range: throttle IDLE.
+ Below 8 psi, or stuck at 100 psi: throttle OFF, if conditions permit.

#in-sim[*A simulated oil failure* of either engine #then[its pressure falls by 1.5~psi a second to 4~psi.] Above 65~% RPM without oil pressure the engine seizes after 150 seconds (inferred); at IDLE it lasts four times as long. Oil pressure shows on #row("EMD") and the ENG page, and 8 psi or less lights OIL PRESS (@engine).]
