#import "src.typ": *

The engines are started one at a time: the #term("JFS") turns the central gearbox, and the gearbox turns one engine through its #term("AMAD") (@secondary-power). A fault in this chain shows during the start. The first part of this section is the start's emergencies, the second the ones on the ground with the engines running.

=== AMAD fire during start <emergency-amad-start>
#state("full")

#idx("AMAD fire")The AMAD bay holds each engine's gearbox, generator and hydraulic pumps, and the JFS beside them. A fire there shows as *the AMAD FIRE PUSH light*
and the voice "Warning, AMAD fire", or a call from the ground crew. The extinguisher's discharge into the bay also shuts the JFS down#to[section III, "AMAD fire during start", page 3-2A]. With the light on steady:

+ *AMAD FIRE PUSH* light: push.
+ Fire extinguisher: discharge.
+ Throttles: OFF.

If the fire goes on, the ground crew's extinguishers are needed.

#in-sim[*A simulated AMAD fire* can come once the first engine runs #then[AMAD FIRE lights and the voice calls it.] #row("lamp_amad_fire") pressed and the extinguisher at DISCHARGE put it out in 3 seconds and stop the JFS; the left generator feeds half of them, so set #row("GEN_L") to OFF if it comes back. One in flight is in @emergency-amad-flight.]

=== JFS faults <emergency-jfs>
#state("part")

- *The JFS READY light does not come on within 10 seconds.* If the JFS sounds normal and the AMAD fire light tests good, only the light has failed and the start goes on; the light is needed for a JFS start in flight. If not, or if the JFS did not start on the first accumulator, cycle the JFS switch and have the ground crew check the JFS. After 30 seconds, with no fault found, a second JFS start may be tried#to[section III, "JFS READY light does not come on", page 3-2A].
- *The JFS does not engage.* The JFS's whine does not drop when the finger lift is raised: the throttle not fully off, a fault in the switches or the wiring, the engine master switch off, or too little oil in the gearbox. Throttle fully OFF, cycle the engine master switch, raise and release the finger lift; with still no engagement, engine master switch OFF and no further start#to[section III, "JFS fails to engage or abnormal engagement/disengagement", page 3-2A].
- *The engagement or disengagement is abnormal.* Once engaged, any odd sound or sign (no rise of the whine, no engine rotation, an #term("RPM") that hangs, the JFS letting go) needs the JFS shut down at once: throttle OFF, engine master switch OFF, JFS switch OFF, and no further start. A JFS that does not slow down after an engine's start may mean a failed AMAD oil pump: shut down the JFS and both engines#to[section III, "JFS fails to engage or abnormal engagement/disengagement", pages 3-2A and 3-3].

#in-sim[
  - *The accumulators.* Each start of the JFS empties one, and JFS LOW comes on. With both empty #then[the JFS does not start.] The ground crew fills one with the hand pump in 3 minutes (inferred); a running engine fills both.
  - *A simulated fault of the READY light* #then[the JFS runs with #row("lamp_jfs_ready_0") dark.] Go on with the start.
  - *A simulated JFS that does not start* #then[the handle does nothing.] Set #row("JFS") to OFF, wait 30 seconds, set it to ON and pull #row("JFS_HANDLE") again.
  - *A simulated JFS that does not engage* #then[it runs and the engine stands still.] Set the throttle to OFF, the engine master switch to OFF and ON, and pull #row("JFS_HANDLE") again.
  - *#term("Not modelled").* The AMAD oil pump, an odd engagement.
]


=== Emergency generator not on line <emergency-emer-gen-start>
#state("part")

On a start from the jet's own power, the emergency generator comes on line within 30 seconds of raising the finger lift for the first engine: the RPM starts to show on the engine display. It stays on line for 30 seconds after the first main generator. If it is not on line in 30 seconds: cycle the emergency generator switch through ISOLATE; if it still does not come on line, engine master switches OFF, JFS OFF, and abort the start. If it drops off line early, the RPM and #term("FTIT") go blank: throttles OFF and engine master switches OFF#to[section III, "Emergency generator not on line on start", page 3-3].

#in-sim[#row("EMER_GEN") at AUTO runs the emergency generator in the start until 30 seconds after the first main generator comes on line (@electrical). #term("Not modelled"): an emergency generator that does not come on line in the start.]

=== Abnormal engine start <emergency-abnormal-start>
#state("part")

- *No light-off.* No sign of light-off 20 seconds after the throttle reaches IDLE (30 seconds for the -220 engine): throttle OFF. For another try, let the engine windmill for 10 seconds, then throttle to IDLE. Without another try: engine master switch OFF, JFS OFF, and the shutdown procedure#to[section III, "Abnormal engine start", page 3-3].
- *The engine does not accelerate.* RPM and FTIT both stop rising: throttle OFF, engine master switch OFF, JFS switch OFF, and the shutdown procedure#to[section III, "Engine fails to accelerate normally", page 3-3].
- *Auto-acceleration above idle.* The engine runs up past idle by itself: throttle OFF, then the engine's fire warning light pushed and the engine master switch OFF#to[section III, "Auto-acceleration above idle", page 3-3].

#in-sim[
  - The start's times are the F-16’s, taken as the #jet.short's (inferred): the JFS cranks the engine to 18~% #term("RPM") in about 13.5 seconds; the throttle to idle at 18~% lights it 5 seconds later, and it reaches idle about 15 seconds after that. Each engine starts on its own, the right first.
  - *A simulated no light-off* #then[the RPM stays at the JFS's speed and the FTIT does not rise.] Throttle OFF for 10 seconds while the JFS turns the engine, then IDLE: it lights.
  - *A simulated hung start* #then[the RPM stops at 40~% (inferred).] Throttle OFF and the engine master switch OFF. The next start is good (inferred).
  - *#term("Not modelled").* The auto-acceleration.
]


=== Hot start <emergency-hot-start>
#state("full")

#idx("Hot start")A #term("hot start") is a start in which the turbine's temperature passes its starting limit, 680~°C FTIT. It is likely when the RPM starts to rise only with or after the FTIT, when the FTIT passes 500~°C below 40~% RPM, or when the FTIT rises fast through 580~°C#to[section III, "Hot start", page 3-3]. Letting the engine windmill after the shutdown helps to cool it.

+ Throttle: OFF.
+ If the limit was not passed: let the engine windmill until 10 seconds after the FTIT shows 200~°C (the JFS can engage below 30~% RPM); air source knob to the engine to be started; throttle to IDLE; air source knob to BOTH at idle.
+ If the limit was passed: let the engine windmill if practical, engine master switch OFF, JFS switch OFF, and the shutdown procedure#to[section III, "Hot start", pages 3-3 and 3-4].

#in-sim[
  - *A throttle moved out of OFF before the engine reaches 18~% RPM* #then[a hot start: the engine is shut down.] Start again from the beginning.
  - *A simulated hot start* #then[the FTIT climbs through 580~°C with the throttle moved at the right moment.] Throttle OFF. Once the FTIT has been under 200~°C for 10 seconds, set IDLE again. Left past 680~°C for 30 seconds the engine fails for good (the time is inferred).
]


=== Engine fire during start <emergency-fire-start>
#state("full")

+ Fire warning light (#row("lamp_eng_fire_0") or #row("lamp_eng_fire_1")): push.
+ If the light stays on: throttle OFF, fire extinguisher discharge, JFS switch OFF#to[section III, "Engine fire during start", page 3-4].

#in-sim[*A simulated fire* can come in the right engine once it runs #then[its fire light comes on and the voice calls it.] #row("lamp_eng_fire_1") pressed cuts its fuel, and the fire goes out 15 seconds after; with the extinguisher at DISCHARGE at once. At IDLE it burns on, and the engine fails after two minutes. A fire on the take-off roll or in flight is in @emergency-fire.]

=== Air conditioning on the ground <emergency-ecs-ground>
#state("full")

An #term("ECS") caution on the ground with both engines running means the cooling of the avionics has failed, and the avionics can be damaged by heat. Set the cockpit temperature control switch to AUTO and the air source knob to BOTH. If the caution stays on for 2 minutes, shut down either engine: the jet then shuts down its avionics by itself to protect them. If it does not, turn off every avionics set but the UHF radio and shut down the other engine as soon as practical#to[section III, "ECS malfunctions", page 3-4]. On one engine the cooling air can also run short; the jet's avionics then shut down, and the only sign is blank displays. Raise that engine to 73~% RPM: normal operation resumes within two minutes#to[section III, "Single engine operation (automatic avionics shutdown)", page 3-4].

#in-sim[*A simulated cooling failure* can come once an engine runs #then[ECS comes on, and after 5 minutes the radar fails for good.] One engine shut down #then[the avionics go off by themselves, the displays blank;] the other engine at 73~% RPM brings them back at once. Two minutes after the shutdown the ground crew has restored the cooling #then[ECS stays off, and the engine can be started again] (the two minutes and the repair are the sim's own). One in flight is in @emergency-ecs.]

=== Brake overheat <emergency-brake-overheat>
#state("part")

#idx("Brake overheat")A brake overheats when it takes more than 23 million foot-pounds in a stop. Above that the tyres may deflate and the wheel catch fire, mostly a small fire of the dirt on the wheel and the brake; above 48 million foot-pounds the brake's seals give way and its hydraulic fluid can burn. Expect it after braking above 100 kt, after taxiing with dragging brakes, and after more than one fast stop within an hour. A tyre's fuse plug lets the tyre down within about 20 minutes of the stop#to[section III, "Brake overheat", pages 3-4 and 3-5]. If you suspect it:

+ Taxi to the nearest safe place, using the brakes only to stop or turn, and turn into the wind.
+ Have the wheels chocked; release the brakes.
+ Keep the engines running until the fire crew is there: fuel that drains after the shutdown can reach a hot wheel and burn.
+ Leave the jet along its nose line. Stay out of a 45° cone at least 300 ft out from each side of the axle until the brakes have cooled or the plugs have let the tyres down#to[section III, "Brake overheat", page 3-5].

#in-sim[
  - *Hot brakes.* Past 23 million ft-lb a brake #then[the ground crew says "your brakes are smoking" and the wheel smokes.] 3 to 20 minutes after that #then[the tyre may go down with a bang], sooner the hotter the brake and with the parking brake set. Past 35.5 million ft-lb #then[the wheel burns, and the ground crew says so.] Stop at once: the fire crew puts it out in about 90 seconds. Then shut down. Past 48 million the brakes fade.
  - No light shows a hot brake. The fire's energy, its times and the fade are inferred.
  - #term("Not modelled"): the wheels' chocks, the hydraulic fluid's fire.
]

=== Loss of brakes <emergency-brakes>
#state("full")

#idx("Loss of brakes")The normal brakes can fail with the anti-skid, the brakes themselves, a strut that has lost its weight-on-wheels signal, or the loss of the utility A hydraulic system. Above 100 kt little deceleration is felt even with good brakes, so aerodynamic braking comes first on the landing roll#to[section III, "Loss of brakes", pages 3-5 and 3-6]. The emergency brake/steering handle gives the brakes and the nose wheel steering the JFS accumulators' pressure and bypasses the anti-skid; the accumulators hold enough to stop the jet, and a smooth, steady pressure uses them more slowly than repeated pressing. Do not pull the handle in flight: the nose wheel then follows the rudder pedals at the touchdown. With a brake failure on the landing roll, consider the hook before trying to get the brakes back.

+ Brakes: release.
+ #row("ANTI_SKID"): OFF or PULSER (OFF at taxi speed).
+ Brakes: apply again.
+ If there is still no braking: brakes released, both feet off the pedals.
+ #row("EMER_BRAKE"): pull. Above 70 kt a blown tyre is more likely.
+ Paddle switch: hold pressed, so the nose wheel steering takes the JFS accumulator's pressure.
+ Brakes: apply lightly first, to feel how hard they brake#to[section III, "Loss of brakes", page 3-6].

#in-sim[
  - The wheel brakes go with damage to the brakes. #row("ANTI_SKID") at PULSER brakes less, at OFF a hard pedal locks the wheels; #row("EMER_BRAKE") keeps the brakes and the steering on the #term("JFS") accumulator without the utility pressure.
  - *Simulated utility pressure loss* #then[the brakes work only with #row("EMER_BRAKE") pulled, on the accumulator:] about ten applications, or one long one; JFS LOW with half of it gone (the number is inferred).
  - *The paddle switch.* #key("Paddle switch: autopilot interrupted (hold)") on the ground takes the nose wheel steering off; with #row("EMER_BRAKE") pulled it gives the steering all of the accumulator's pressure. The handle alone, without the utility pressure, steers at half (the share is inferred).
]

=== Loss of directional control <emergency-directional>
#state("part")

On the ground the jet can veer with a blown tyre, nose gear shimmy, a steering fault, the anti-skid, an over-extended strut or a brake. When the cause is not known, time spent finding it makes things worse: one procedure covers all of them, because the emergency handle gives each powered system another source#to[section III, "Loss of directional control", page 3-6].

+ Brakes: release.
+ Emergency brake/steering handle: pull. Expect a wheel to lock and a tyre to blow: the anti-skid is out.
+ Paddle switch: hold pressed.
+ Leaving the paved surface: throttles OFF, if conditions permit.

#in-sim[A blown main tyre pulls the jet toward its side (@emergency-blown-tyres). #row("EMER_BRAKE") works. #term("Not modelled"): the steering's faults, the shimmy and the strut.]

=== Cabin pressure on the ground <emergency-cabin-pressure>
#state("part")

A pressure fault is felt in the ears and read on the cabin altimeter. On the ground, if the cabin altimeter does not read the field's elevation, turn the emergency vent handle before you open the canopy: a canopy opened under pressure can tear off#to[section III, "Cabin pressurization malfunction", page 3-6].

#in-sim[The cabin's pressure follows its schedule while an engine supplies the air; #row("EMER_VENT") pulled dumps it and shuts off the cockpit's ECS air (@ecs). #term("Not modelled"): a pressure fault, and a canopy torn off by the pressure.]

=== Ground egress <emergency-egress>
#state("part")

Agree with the rear seat on how you leave before you start. If time is very short, consider a ground ejection (@ejection). Leaving the jet is otherwise a normal exit; take care not to catch equipment on the canopy rail's hooks. If the canopy is jettisoned, stay in the seat while it goes. The ladder is the safest way down; hanging from the canopy rail and dropping is the fastest, and may injure you#to[section III, "Ground egress", page 3-7].

+ Ejection controls safety lever: LOCKED.
+ Shoulder harness, lap belt and survival kit straps: release.
+ G-suit: disconnect.
+ Canopy: open#to[section III, "Ground egress", page 3-7].

#in-sim[The canopy opens and shuts: #row("CANOPY"). #row("CANOPY_JETT") throws it off, only while it is closed and locked. #term("Not modelled"): the harness and leaving the seat.]
