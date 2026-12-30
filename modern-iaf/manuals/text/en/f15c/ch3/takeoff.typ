#import "src.typ": *

=== Abort <emergency-abort>
#state("full")

#idx("Abort")Whether to stop or to go on depends on the runway, on the jet and on what can stop it. With enough runway left, an abort can still be made after the jet is airborne#to[pages 3-7 and 3-8].

+ Throttles: IDLE.
+ Brakes: apply. With a blown tyre set #row("ANTI_SKID") to OFF or PULSER and brake lightly on the good tyre.
+ #row("HOOK"): as required#to[page 3-8].

#warning[After hard braking keep the engines running until the fire crew is there: fuel that drains at the shutdown can reach a hot brake#to[page 3-8].]

#in-sim[
  - *Stopping.* The throttles at idle and the wheel brakes stop the jet. The brakes fade when they get too hot, and a wheel can burn (@limits-weight).
  - *The cable.* Where the runway has one, #row("HOOK") down catches it at up to 165~kt over the ground (@gear).
  - *Tyres.* A main tyre bursts past 225~kt over the ground (inferred) #then[its wheel runs on the rim: it drags and does not brake.]
  - *Hot brakes.* Past 23 million ft-lb a brake #then[the ground crew says "your brakes are smoking" and the wheel smokes.] 3 to 20 minutes after that #then[the tyre may go down with a bang], sooner the hotter the brake and with the parking brake set. Past 35.5 million ft-lb #then[the wheel burns, and the ground crew says so.] Stop at once: the fire crew puts it out in about 90 seconds. Then shut down. Past 48 million the brakes fade.
  - No light shows a hot brake. The figures are the F-15E's (inferred for the #jet.short); the fire's energy, its times and the fade are inferred.
]

=== Jettison of the stores <emergency-jettison>
#state("full")

Two controls drop the stores: the emergency jettison button and the selective jettison (@stores). The emergency button drops every pylon and the AIM-7 missiles at once, and they can hit each other. On the ground a store can hit the runway before it is free, and the centreline pylon almost surely hits the gear. Do not use it on the ground, or with AIM-7s aboard, except as a last resort#to[page 3-8].

#in-sim[#row("EMER_JETT") or #key("Emergency jettison") drops the stores. #term("Not modelled"): a store that hits another or the jet.]

=== Engine failure on take-off <emergency-engine-takeoff>
#state("full")

#idx("Engine failure on take-off")Military power on the other engine should keep the jet flying. It accelerates better with the nose lower. Use the afterburner only as needed#to[page 3-8].

+ Throttle: as required.
+ Climb to a safe height and find the fault#to[page 3-8].

#in-sim[
  - *One engine lost* #then[its thrust is gone and the jet yaws toward it.] The rudder holds it.
  - *Both engines lost* #then[no thrust:] an abort or an ejection.
]

=== Afterburner failure <emergency-ab-takeoff>
#state("full")

When an afterburner blows out, the engine's control relights it up to three times in about 12 seconds while the throttle stays above MIL. After that, bring the throttle to MIL or below before the next try. With the ENG CONTR light on, the afterburner does not light, or only its first two segments do. Cycle the ENG CONTR switch ON, OFF, ON with the throttle at MIL or below#to[page 3-9].

#in-sim[
  - *One afterburner damaged* #then[that engine stays at military power,] and the jet yaws a little toward it. Both damaged #then[the throttles stop at military power.]
  - *A simulated blow-out* #then[the right engine's afterburner goes out while it burns, and the thrust falls to military.] With the throttle above MIL the control tries again every 4 seconds: it lights on the second try, or on none of the three. Then bring the throttle to MIL and forward again.
]

=== Engine fire on take-off <emergency-fire-takeoff>
#state("full")

To abort:

+ The engine's fire light (#row("lamp_eng_fire_0") or #row("lamp_eng_fire_1")): push.
+ If the light stays on: throttle OFF, #row("FIRE_EXT") to DISCH#to[page 3-9].

To go on: climb to a safe height and follow @emergency-fire#to[page 3-9].

#in-sim[As @emergency-fire.]

=== Pitch ratio failure <emergency-pitch-ratio-takeoff>
#state("none")

With the #term("CAS") on, the take-off may go on. With the CAS off, the stick forces are high and the nose wheel lifts late: an abort is preferred. The aileron-rudder interconnect (#term("ARI")) does not work with the CAS off#to[page 3-9].

#in-sim[The pitch ratio and the CAS work as in @flight-controls. A simulated failure of the ratio is in @emergency-flight-controls.]

=== Tyre failure on take-off <emergency-tyre-takeoff>
#state("part")

A blown tyre is hard to notice in the cockpit. If you go on with the take-off, do not raise the gear, and follow @emergency-blown-tyres#to[page 3-9].

#in-sim[A main tyre bursts past 225~kt over the ground (inferred) #then[its wheel runs on the rim: it drags and does not brake.]]

=== The gear does not retract <emergency-gear-retract>
#state("full")

The light in the gear handle stays on after the handle goes up#to[page 3-9].

+ Airspeed: below 250~kt.
+ Gear handle: DOWN.
+ If the gear comes down normally: try UP once more.
+ If the light is still on: gear DOWN, reduce the weight and land. If a leg is not down and locked, follow @emergency-gear-extension#to[page 3-9].

#in-sim[
  - *A gear failure* or damage to the gear #then[the gear stays where it is, and the light in #row("gear_handle") stays on with the handle moved.] Keep below the gear's limit speed and land.
  - *Too fast.* The gear down past its limit speed is damaged (@limits-airspeed).
]
