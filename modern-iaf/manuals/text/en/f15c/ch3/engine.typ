#import "src.typ": *

One engine flies the jet. The first aim is to keep one engine giving normal power, and with it the electricity and the hydraulics.

=== Engine stall and stagnation <emergency-stall>
#state("full")

#idx("Engine stall")A stall is a break of the airflow in the engine. Most stalls come with the afterburner; flight high and slow and hard manoeuvres make one more likely. It sounds as a pop, a bang or a thud, or makes no sound. The #term("RPM") falls, the #term("FTIT") rises and the nozzle opens#to[pages 3-10 and 3-11].

A stall that does not clear can become a *stagnation*: the RPM stays below 60~% with the FTIT rising and the throttle unmoved. Above 1,000~°C the engine is damaged. A plume of fire may trail from it. The first signs may be GEN OUT and EMER BST ON#to[page 3-11].

+ Throttle: chop to IDLE (to MIL if in afterburner; if the stall does not clear there, to IDLE).
+ If the FTIT goes on rising: throttle OFF, and restart (@emergency-restart).
+ If the FTIT passed 1,000~°C: leave the engine at IDLE if practical#to[page 3-11].

#in-sim[
  - *A simulated compressor stall* of either engine #then[bangs, and no thrust from that engine.] Chop its throttle to IDLE: after 1.5 seconds it is clear. Left for 8 seconds it stagnates: the RPM falls to 40~%, its generator drops off and the FTIT climbs to 1,150~°C.
  - *A simulated stagnation or overtemperature.* Throttle to OFF, then the restart; for an overtemperature alone IDLE brings the FTIT back. Left for 90 seconds, the engine is lost.
  - The times, the RPM and the FTIT of a stagnated engine are inferred. A stall comes as a simulated failure, from a failed intake (@emergency-inlet), or out of control in afterburner (@handling-high-aoa).
]

=== Flight on one engine <emergency-single-engine>
#state("full")

#idx("Single-engine flight")If the dead engine does not start, climb at 250~kt until the climb stops, then accelerate to Mach 0.7 at MIL and climb slowly as the fuel burns#to[page 3-11]. The landing is in @emergency-single-engine-landing.

#in-sim[One engine lost #then[it gives no thrust, and the other's thrust yaws the jet toward it.] The rudder holds it. A simulated flame-out stops the right engine.]

=== Both engines fail <emergency-double-engine>
#state("full")

#idx("Double engine failure")Both engines stop when every boost pump is off, when the feed tanks are empty, or when both fail. Lower the nose at once to hold 350~kt: the engines then turn at 12~% RPM or more. Both engines at 12~%, or one at about 18~%, drive the flight controls and the emergency generator. A dive of 10° or less holds the speed#to[pages 3-11 and 3-12].

+ Both throttles: chop to IDLE (MIL if in afterburner).
+ If both FTITs go on rising: right throttle OFF while you set up 350~kt. If one engine is over 1,000~°C, shut down the one with the lower FTIT.
+ Restart it (@emergency-restart): throttle to midrange by 30~% RPM, whatever the other conditions.
+ When its RPM rises, or its restart fails: shut down the other engine.
+ The other engine: restart.
+ If these fail: @emergency-jfs-restart#to[page 3-12].

If the emergency generator drops to its ISOLATE functions, gain speed and cycle its switch to ISOLATE and back to MAN. Leave one engine stagnated while you restart the other: it still turns its pumps#to[page 3-12].

#warning[Eject while the jet can still be controlled. The emergency generator dropping off line, and jerks of the controls as the first flight control system falls to zero, show that the end is near#to[page 3-12].]

#in-sim[
  - *Both engines lost*, or every tank dry #then[no thrust:] the jet glides.
  - *The hydraulics* fall with the RPM. The windmilling engines keep the emergency generator running from 12~% RPM.
  - *The flight controls* work on the windmilling engines' pumps. As the jet slows below about 240 KCAS the emergency generator drops off, and the controls answer slower and slower; the stick kicks once as the first PC system falls to nothing, and by about 135 KCAS the surfaces stand still. Keep the speed up, or eject before (the speeds follow the pumps; the last one is inferred).
]

=== Restart <emergency-restart>
#state("part")

#idx("Air start")A restart is possible down to 12~% RPM. The best conditions are 30 to 50~% RPM with the FTIT below 800~°C#to[page 3-12].

+ Throttle: OFF.
+ As the RPM falls, at 30~% or more: throttle to midrange. This spool-down restart is the fastest.
+ Below 350~kt: accelerate. Up to 450~kt may be needed to win back 12~%#to[pages 3-12 and 3-13].
+ When the engine has settled at idle: throttle as required.

A #term("hot start") is likely below 250~kt, or below 275~kt in the secondary mode. The gauges move as in a start on the ground, and at about 55~% RPM the engine accelerates. The restart has failed if the RPM falls again, or if the FTIT passes 800~°C with the RPM hanging. Then consider a start with ENG CONTR at OFF. It takes 30 seconds at sea level and 60 seconds above 30,000~ft#to[pages 3-12 and 3-13].

#in-sim[
  - *An engine without fuel*, by its throttle, its master switch or a flame-out, relights when its throttle comes out of OFF at 12~% RPM or more. 350~kt keeps 12~%.
  - *A simulated flame-out* asks for the steps above: throttle OFF, then #key("Throttle idle") and midrange as the RPM falls.
  - *Below 12~%* the engine stays in the secondary mode until the jet has landed and the engine is started again.
  - *An engine destroyed* by a hit stays dead.
  - *#term("Not modelled").* A hot or hung start in the air.
]

=== Restart with the JFS <emergency-jfs-restart>
#state("full")

#idx("JFS, in flight")The #term("JFS") can turn an engine in flight when the other ways have failed. Up to 10,000~ft it starts at any speed to 450~kt. Above that it needs about 120~kt or more; its limit is 20,000~ft up to about 325~kt, and falls to 15,000~ft at 450~kt. With the centreline pylon on, the limit falls from about 20,000~ft at 120~kt to about 6,000~ft at 450~kt. Below 200~kt an engine start with the JFS is not recommended: it can be hot#to[figure 3-1, page 3-15].

+ Throttle: OFF.
+ Centreline stores and pylon: jettison, if needed. Below about 45~% RPM, or with both generators out, only the emergency button works.
+ #row("JFS"): check ON.
+ With one engine below 45~% RPM, #row("JFS_HANDLE"): pull and release.
+ #row("lamp_jfs_ready_0"): on within 10 seconds.
+ With the engine below 30~% RPM: finger lift, raise and release. Above 30~% the gearbox's shaft can shear.
+ Speed: about 210~kt in the glide.
+ Throttle: midrange, once the engine turns steadily at 26 to 29~% RPM.
+ The other engine: start.
+ JFS: confirm off#to[pages 3-13 and 3-14].

#caution[Let go of the finger lift before the throttle reaches cut-off#to[page 3-14].]

Keep one engine at 18~% RPM or more for the flight controls#to[page 3-13].

#in-sim[The JFS turns an engine in flight as on the ground, inside the limits above.]

=== Air inlet malfunction <emergency-inlet>
#state("full")

An INLET light means that an intake's ramps do not follow the Mach number#to[page 3-14].

+ Inlet ramp switch: EMERG.
+ Above Mach 1.0: throttle not below MIL.
+ Above Mach 0.95: hold +4.0 to −1.0~g.
+ Slow below Mach 1.0#to[page 3-14].

#in-sim[The controller of one intake fails: #then[its INLET light and MASTER CAUTION light.] Below Mach 1.0 the jet flies as before. Above it that engine loses up to a third of its thrust per Mach number, and #then[stalls] about 2 seconds after its throttle goes below military power (inferred). Above Mach 0.95 past +4.0 or −1.0 g the over-g is counted, and further past it #then[the structure is damaged] (@limits-g). #row("RAMP_L") or #row("RAMP_R") at EMERG is the first step and puts the light out; the failure has passed once the jet is below Mach 1.0.]

=== Engine control malfunction <emergency-engine-control>
#state("part")

The ENG CONTR light shows a lost Mach signal, a fault of the afterburner's signal, or an engine in its secondary mode. A nozzle below 5~% open is the sign of the secondary mode: no afterburner, and about 80~% of the military thrust#to[page 3-16].

+ Supersonic: throttle MIL, and slow below Mach 1.
+ Subsonic: throttle at 80 to 85~% RPM, and the ENG CONTR switch ON, OFF, ON.
+ If the engine still runs abnormally: the switch OFF#to[page 3-16].

*Nozzle failure.* The gauge shows the position commanded, which can differ from the nozzle's. Leave the ENG CONTR switch ON, and use MIL and the afterburner only if you need them. The idle thrust with the gear down is higher#to[page 3-17].

#in-sim[#row("ENG_CONTR_L") or #row("ENG_CONTR_R") at OFF #then[that engine in the secondary mode: no afterburner and about 80~% of military thrust.] ON gives the primary mode back. #term("Not modelled"): the faults themselves, the nozzle's faults.]

=== Engine fire in flight <emergency-fire>
#state("part")

#idx("Engine fire")The engine's fire light and the voice warning show a fire in the engine bay. A fire in the afterburner or at the nozzle gives no light: the throttle at IDLE should put it out within 30 seconds#to[page 3-17].

+ Throttle: IDLE.
+ If the light stays on: fire light push, throttle OFF, #row("FIRE_EXT") to DISCH.
+ If the fire goes on: eject (@ejection).
+ If the light goes out: test the fire warning system and watch the engine#to[page 3-17].

Do not press the light again unless the engine must be restarted: it opens the fuel again#to[page 3-17].

#in-sim[
  - *A fire after a hit* #then[the engine's light, #row("lamp_eng_fire_0") or #row("lamp_eng_fire_1"), the voice "Warning, engine fire left" or "right", and no thrust from that engine.] #key("Extinguish engine fire") or #row("FIRE_EXT") at DISCH puts it out, once a flight. The thrust comes back; the afterburner stays lost.
  - *A simulated engine fire* burns in the right engine. It goes out 15 seconds after the throttle comes back to a quarter of its travel or less, or after the fuel is cut by the light, the throttle or the master switch. Kept above that for 60 seconds, the fire takes #term("PC1"); after 120 seconds the engine is destroyed.
  - *#term("Not modelled").* A fire in the afterburner.
]

=== AMAD fire in flight <emergency-amad-flight>
#state("full")

The likeliest cause of the #term("AMAD") FIRE light is a generator#to[page 3-17].

+ Throttles: reduce, and end the flight.
+ If the light stays on steady: AMAD FIRE light push, fire extinguisher discharge.
+ If it is still on: emergency generator switch MAN. Check EMER BST ON on and BST SYS MAL out. Then both main generator switches OFF.
+ If the fire goes on: eject.
+ If the light goes out: test the fire warning system and watch for other signs#to[page 3-17].

#in-sim[
  - *A simulated AMAD fire* #then[#row("lamp_amad_fire") and the voice.] Press the light, then #row("FIRE_EXT") at DISCH or #key("Extinguish engine fire"): the one bottle puts it out in 3 seconds. A fire that the left generator feeds comes back after 10 seconds, until its switch is OFF.
  - Left alone, it takes the left generator and the gearbox's hydraulic pumps after 90 seconds and the left engine after 240. The times, and that the fire is on the left side, are inferred.
]

=== Oil system malfunction <emergency-oil>
#state("full")

+ Oil pressure out of its range (@limits-engine): throttle IDLE.
+ Below 8~psi, or fixed at 100~psi: throttle OFF#to[page 3-19].

At 0 to 8~psi consider a shutdown; at 0~psi or above 100~psi shut the engine down#to[page 3-19].

#in-sim[*A simulated oil failure* of either engine #then[its pressure falls by 1.5~psi a second to 4~psi.] Above 65~% RPM without oil pressure the engine seizes after 150 seconds (inferred); at IDLE it lasts four times as long. An oil pressure at 8~psi or less lights OIL PRESS (@engine).]
