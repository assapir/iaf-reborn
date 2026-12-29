#import "src.typ": *

The engines are started one at a time: the #term("JFS") turns the central gearbox, and the gearbox turns one engine through its #term("AMAD") (@secondary-power). The first part of this section is the start's emergencies, the second the ones on the ground with the engines running.

=== AMAD fire during start <emergency-amad-start>
#state("full")

#idx("AMAD fire")The AMAD FIRE light comes on: steady for a fire, flashing for an overheat. The extinguisher's discharge also shuts the JFS down#to[page 3-2].

+ AMAD FIRE light: push.
+ Fire extinguisher: discharge.
+ Throttles: OFF#to[page 3-2].

#in-sim[*A simulated AMAD fire* can come once the first engine runs #then[AMAD FIRE lights and the voice calls it.] #row("lamp_amad_fire") pressed and the extinguisher at DISCHARGE put it out in 3 seconds and stop the JFS; the left generator feeds half of them, so set #row("GEN_L") to OFF if it comes back. One in flight is in @emergency-amad-flight.]

=== JFS faults <emergency-jfs>
#state("part")

- *JFS READY does not come on within 10 seconds.* If the JFS sounds normal and the AMAD FIRE light tests good, only the READY light has failed, and the start may go on; the light is needed for a JFS start in flight. If not, cycle the JFS switch and have the ground crew check the JFS. After 30 seconds another start may be tried#to[page 3-2].
- *The JFS does not engage.* Its whine does not drop when the finger lift is raised. The throttle may not be fully off, the engine master switch may be off, or the gearbox may be short of oil#to[page 3-2]. Put the throttle fully OFF, cycle the engine master switch and raise the finger lift again. If it still does not engage: engine master switch OFF, and no further start#to[page 3-3].
- *It engages or lets go abnormally.* Throttle OFF, engine master switch OFF, JFS switch OFF, and no further start. If the JFS does not slow down after an engine's start, shut down the JFS and both engines: an AMAD's oil pump may have failed#to[page 3-3].

#in-sim[
  - *The accumulators.* Each start of the JFS empties one, and JFS LOW comes on. With both empty #then[the JFS does not start.] The ground crew fills one with the hand pump in 3 minutes (inferred); a running engine fills both.
  - *A simulated fault of the READY light* #then[the JFS runs with #row("lamp_jfs_ready_0") dark.] Go on with the start.
  - *A simulated JFS that does not start* #then[the handle does nothing.] Set #row("JFS") to OFF, wait 30 seconds, set it to ON and pull #row("JFS_HANDLE") again.
  - *A simulated JFS that does not engage* #then[it runs and the engine stands still.] Set the throttle to OFF, the engine master switch to OFF and ON, and pull #row("JFS_HANDLE") again.
  - *#term("Not modelled").* The AMAD oil pump, an odd engagement.
]


=== Emergency generator not on line <emergency-emer-gen-start>
#state("none")

The emergency generator comes on line within 30 seconds of raising the finger lift: the #term("RPM") gauge comes alive. It stays on line for 30 seconds after the first main generator#to[page 3-3].

+ Not on line: cycle the emergency generator switch through ISOLATE.
+ Still not on line: engine master switches OFF, JFS OFF, and abort the start.
+ It drops off early: throttles OFF, engine master switches OFF#to[page 3-3].

An early drop freezes the RPM and #term("FTIT") gauges at their last reading, which looks like a start that hangs. BST SYS MAL less than 30 seconds after the first main generator is the sign of it#to[page 3-3].

#in-sim[#row("EMER_GEN") at AUTO runs the emergency generator in the start until 30 seconds after the first main generator comes on line (@electrical). #term("Not modelled"): its failure in a start.]

=== Abnormal engine start <emergency-abnormal-start>
#state("part")

- *No light-off* within 30 seconds of the throttle at IDLE: throttle OFF. For another try, let the engine turn for 10 seconds, then throttle to IDLE. Without another try: engine master switch OFF, JFS OFF.
- *The engine does not accelerate.* RPM and FTIT stop rising: throttle OFF, engine master switch OFF, JFS OFF, and the shutdown procedure.
- *The engine accelerates past idle by itself:* throttle OFF, the engine's fire light pushed, engine master switch OFF#to[page 3-4].

#in-sim[
  - *A simulated no light-off* #then[the RPM stays at the JFS's speed and the FTIT does not rise.] Throttle OFF for 10 seconds while the JFS turns the engine, then IDLE: it lights.
  - *A simulated hung start* #then[the RPM stops at 40~% (inferred).] Throttle OFF and the engine master switch OFF. The next start is good (inferred).
  - How long a start takes is in @cold-start.
  - *#term("Not modelled").* The auto-acceleration.
]


=== Hot start <emergency-hot-start>
#state("full")

#idx("Hot start")A #term("hot start") is a start in which the FTIT passes its limit, 680~°C. Expect one when#to[page 3-4]:

- the RPM starts to rise only with the FTIT, or after it;
- the FTIT passes 500~°C with the RPM below 40~%;
- the FTIT rises fast through 580~°C;
- the RPM stops rising, then falls, with the FTIT steady or rising.

+ Throttle: OFF.
+ If the limit was not passed: let the engine turn until the FTIT is below 200~°C (the JFS can engage below 30~% RPM). Air source knob to the engine to be started, throttle to IDLE, and the knob back to BOTH at idle.
+ If the limit was passed: let the engine turn if practical, then engine master switch OFF, JFS OFF, and the shutdown procedure#to[page 3-4].

#in-sim[
  - *A throttle moved out of OFF before the engine reaches 18~% RPM* #then[a hot start: the engine is shut down.] Start again from the beginning.
  - *A simulated hot start* #then[the FTIT climbs through 580~°C with the throttle moved at the right moment.] Throttle OFF. Once the FTIT has been under 200~°C for 10 seconds, set IDLE again. Left past 680~°C for 30 seconds the engine fails for good (the time is inferred).
]


=== Engine fire during start <emergency-fire-start>
#state("full")

+ The engine's fire light (#row("lamp_eng_fire_0") or #row("lamp_eng_fire_1")): push.
+ If the light stays on: throttle OFF, fire extinguisher discharge, JFS switch OFF#to[page 3-4A].

#in-sim[*A simulated fire* can come in the right engine once it runs #then[its fire light comes on and the voice calls it.] #row("lamp_eng_fire_1") pressed cuts its fuel, and the fire goes out 15 seconds after; with the extinguisher at DISCHARGE at once. At IDLE it burns on, and the engine fails after two minutes. A fire on the take-off roll or in flight is in @emergency-fire.]

=== Air conditioning on the ground <emergency-ecs-ground>
#state("part")

The #term("ECS") light on the ground means that the avionics may lack cooling air. Raise the RPM a few per cent. If the light stays on#to[page 3-5]:

+ Avionics, except the UHF radio: OFF.
+ Emergency vent handle: turn and pull.
+ Either throttle: OFF.
+ That engine's master switch: OFF.

The jet then shuts its avionics down by itself, and OFF flags show on the airspeed indicator, the altimeter and the vertical speed indicator. If they do not, shut down the other engine too#to[page 3-5].

#in-sim[*A simulated cooling failure* can come once an engine runs #then[ECS comes on, and after 5 minutes the radar fails for good.] One engine shut down #then[the avionics go off by themselves, the displays blank;] the other engine at 73~% RPM brings them back at once. Two minutes after the shutdown the ground crew has restored the cooling #then[ECS stays off, and the engine can be started again] (the two minutes and the repair are the sim's own). One in flight is in @emergency-ecs. #term("Not modelled"): the OFF flags on the instruments, and the few per cent of RPM that can end the light with both engines running.]

=== Loss of brakes <emergency-brakes>
#state("full")

#idx("Loss of brakes")The brakes can fail with the anti-skid, with the brakes themselves, or with the loss of the utility system's circuit A. The ANTI-SKID light may stay off with an anti-skid fault. Above 100~kt little deceleration is felt even with good brakes, so aerobrake first#to[page 3-6].

+ Brakes: release.
+ #row("ANTI_SKID"): OFF or PULSER (OFF at taxi speed).
+ Brakes: apply again, lightly.
+ If there is still no braking: both feet off the brakes.
+ #row("EMER_BRAKE"): pull. Above 70~kt a blown tyre is more likely.
+ Paddle switch: hold pressed.
+ Brakes: apply lightly#to[page 3-6].

The accumulator holds enough pressure to stop the jet. One steady pressure uses less of it than repeated ones. With JFS LOW on, do not count on it for the taxi. Do not pull the handle in flight: the nose wheel then follows the pedals at the touchdown. On the landing roll, consider the hook#to[page 3-6].

#in-sim[
  - *Brakes damaged* by a hit #then[the wheel brakes do nothing.] With circuit A lost #then[the brakes and the steering work only with #row("EMER_BRAKE") pulled.]
  - *#row("ANTI_SKID")* at PULSER brakes less; at OFF a hard pedal locks the wheels.
  - *Simulated utility pressure loss* #then[the brakes work only with #row("EMER_BRAKE") pulled, on the accumulator:] about ten applications, or one long one; JFS LOW with half of it gone (the number is inferred).
  - *The paddle switch.* #key("Paddle switch: autopilot interrupted (hold)") on the ground takes the nose wheel steering off; with #row("EMER_BRAKE") pulled it gives the steering all of the accumulator's pressure. The handle alone, without the utility pressure, steers at half (the share is inferred).
]

=== Loss of directional control <emergency-directional>
#state("part")

On the ground the jet can veer with a blown tyre, a shimmy of the nose gear, a fault of the steering, the anti-skid, a strut or a brake. One procedure covers them all#to[page 3-7].

+ Brakes: release.
+ Emergency brake and steering handle: pull. A wheel may lock and a tyre blow.
+ Paddle switch: hold pressed.
+ If the jet leaves the prepared surface: throttles OFF#to[page 3-7].

#in-sim[A main tyre bursts past 225~kt over the ground (inferred) #then[its wheel drags and does not brake.] With the utility system's circuit A lost #then[the brakes and the steering work only with #row("EMER_BRAKE") pulled.] #term("Not modelled"): a shimmy, a fault of the steering itself.]

=== Leaving the jet on the ground <emergency-egress>
#state("part")

+ Ejection controls safety lever: LOCKED.
+ Shoulder harness, lap belt and survival kit straps: release.
+ Canopy: open#to[page 3-7].

Try the normal opening first. If the canopy is jettisoned, stay seated while it goes; jettisoned unlocked, it may not leave the jet. The canopy can also be freed by hand: handle UP, pull the internal unlocking handle, push. The ladder is the safest way down; hanging from the cockpit rail and dropping is the fastest. If time is critical, consider a ground ejection (@ejection)#to[page 3-7].

#in-sim[#row("CANOPY") opens the canopy; #row("CANOPY_JETT") throws it off, only while it is closed and locked. #term("Not modelled"): the harness, the unlocking handle and leaving the seat.]
