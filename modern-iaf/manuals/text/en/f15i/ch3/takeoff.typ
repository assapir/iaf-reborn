#import "src.typ": *

=== Abort <emergency-abort>
#state("full")

#idx("Abort")Whether to stop or to go on depends on the runway (what is left, its surface, the arresting gear, what stands beside and beyond it, the wind and the weather). It also depends on the jet (weight, stores, the emergency, speed, the flight's priority) and what stops it (brakes, speed brake, hook, jettisoning stores, shutting the engines down). The jet's take-off is short, so an abort is seldom a problem, but an early decision gives the best conditions. Once in the air with enough runway left, an abort can still be considered#to[section III, "Abort", page 3-7].

+ Throttles: IDLE.
+ Brakes: apply. With a blown main tyre, or one that blows in the abort, set #row("ANTI_SKID") to PULSER and brake on the good tyre.
+ #row("HOOK"): as required.
+ If the brakes may be hot: the brake overheat procedure (@emergency-brake-overheat)#to[section III, "Abort", page 3-7].

#in-sim[
  - The throttles to idle, the wheel brakes and the speed brake stop the jet. The brakes fade past 48 million ft-lb a brake, the energy of a stop from about 161 kt at about 83,500 lb.
  - #row("HOOK") lowers the hook; where the runway has an arresting cable, the hook catches it at up to 165~kt over the ground (@gear).
]

=== External stores jettison <emergency-jettison>
#state("full")

Two controls jettison the stores: the emergency jettison button on the front instrument panel and the select jettison control on the armament control panel. The emergency jettison button drops the pylons of stations 2, 5 and 8 and every store on the conformal tanks (#term("CFT")). In the air a wing store can hit a store on a conformal tank, and then the jet; on the ground a store or pylon can hit the ground before the pylon's rear lets go, and the centreline pylon almost certainly hits the gear. Air-to-ground stores on the conformal tanks go before those on the wings. Do not use the emergency jettison on the ground, or with AIM-7 missiles aboard, except as a last resort#to[section III, "External stores jettison", pages 3-7 and 3-8].

#in-sim[The stores jettison: #row("EMER_JETT"). #term("Not modelled"): a store that hits another or the jet.]

=== Engine failure on take-off <emergency-engine-takeoff>
#state("full")

#idx("Engine failure on take-off")With one engine lost, military power on the other may hold the jet in the air, depending on the failure and the jet's state; it accelerates better at a lower angle of attack. If the afterburner is needed, use only as much as keeps the flight safe#to[section III, "Engine failure on takeoff", page 3-8]. To go on with the take-off, put in half aft stick at the rotation speed for a continued take-off of the take-off charts (with or without the conformal tanks) and rotate to 10° of pitch: the later rotation gives a better climb on one engine. With the conformal tanks, check the charts for the climb rate on one engine at that speed. With runway to spare, rotate later still, up to the runway's or the tyres' limit speed#to[section III, "Engine failure on takeoff", pages 3-8 and 3-9].

+ Throttle or throttles: as required.
+ Climb to a safe height and find the fault#to[section III, "Engine failure on takeoff", page 3-9].

#in-sim[
  - An engine lost to damage #then[that engine's thrust and fuel flow are gone, and the jet yaws toward it.] The rudder holds it.
  - Both engines lost #then[no thrust:] an abort or an ejection.
  - On one engine in afterburner, flaps down, the jet still climbs well: at 200 KCAS about 8,500 ft a minute at 50,000 lb and 5,200 ft a minute at 68,000 lb with the gear down, 500 to 800 ft a minute more with it up (the flight model's figures, near sea level).
  - #term("Not modelled"): the take-off charts' speeds.
]

=== Asymmetric thrust departure prevention system <emergency-atdps-takeoff>
#state("full")

The #term("ATDPS") guards against the yaw of a large thrust loss on one engine at high dynamic pressure: it puts both engines in their secondary mode until the jet leaves that region#to[section I, "Asymmetric thrust departure prevention system (ATDPS)"] (@engine). When its ATDP caution is on, the loss of an afterburner or a change to the secondary mode on one engine can take thrust off both engines: follow the engine control malfunction procedure (@emergency-engine-control)#to[section III, "Asymmetric thrust departure prevention system (ATDPS) failure", page 3-8].

#in-sim[The ATDPS puts both engines in the secondary mode when one engine's thrust is lost with the other in afterburner at high speed, and gives primary back as the speed falls (its region inferred: the flight manual gives no figure). The ATDP caution lights the ENGINE light and MASTER CAUTION. The test works on the ground at taxi speed: with ATDP TEST selected on the ENG format (@displays), one ENG CONTR switch at OFF puts both engines in the secondary mode; both switches at ON and the test deselected give primary back.]

=== Afterburner failure <emergency-ab-takeoff>
#state("full")

When an afterburner does not light, or blows out, the engine's control relights it by itself up to three times in about 12 seconds while the throttle stays above MIL. If it still does not light, bring the throttle to MIL or below before the next try. With the ENG CONTR caution on, the afterburner may not light or may light only its first and second segment; in the secondary mode it does not light, and about 80 to 85~% of the military thrust is left. Cycling the engine control switch ON, OFF, ON at MIL or below may bring the engine back to normal; if the caution comes on again with the afterburner, follow the engine control malfunction procedure (@emergency-engine-control)#to[section III, "Afterburner failure", pages 3-8 and 3-9].

#in-sim[
  - Damage to one afterburner #then[that engine stays at military power while the other's afterburner works:] the jet yaws a little toward it, and at high speed the ATDPS puts both in the secondary mode.
  - Damage to both #then[the throttles stop at military power.]
  - *A simulated blow-out* #then[the right engine's afterburner goes out while it burns, and the thrust falls to military.] With the throttle above MIL the control tries again every 4 seconds: it lights on the second try, or on none of the three. Then bring the throttle to MIL and forward again.
]

=== Engine fire on take-off <emergency-fire-takeoff>
#state("full")

To abort:

+ Fire warning light (#row("lamp_eng_fire_0") or #row("lamp_eng_fire_1")): push.
+ If the light stays on: throttle OFF, fire extinguisher discharge#to[section III, "Engine fire on takeoff", page 3-9].

To go on: climb to a safe height and follow the engine fire procedure (@emergency-fire).

#in-sim[As @emergency-fire.]

=== Pitch ratio failure <emergency-pitch-ratio-takeoff>
#state("none")

With the #term("CAS") on, a pitch ratio failure is unlikely to make the jet hard to control, and the take-off can go on; the PITCH RATIO caution may be its only sign. With the CAS off, the stick forces can be much higher than normal and the nose wheel lifts late: abort if conditions permit. A take-off continued with the CAS off is flown gently, because the aileron-rudder interconnect (#term("ARI")) does not work#to[section III, "Pitch ratio failure", page 3-9].

#in-sim[The pitch ratio and the CAS work as in @flight-controls; a simulated failure of the ratio is in @emergency-flight-controls.]

=== Tyre failure on take-off <emergency-tyre-takeoff>
#state("part")

A blown tyre is hard to notice in the cockpit. If you suspect it or know it:

- To stop: abort, anti-skid switch to PULSER.
- To go on: do not raise the gear, and follow the blown tyres procedure (@emergency-blown-tyres)#to[section III, "Tire failure during takeoff", page 3-9].

#in-sim[As @emergency-blown-tyres.]

=== Landing gear fails to retract <emergency-gear-retract>
#state("full")

If the light in the gear handle stays on after the handle goes up, or comes on in flight, the gear or its doors are out of sequence. Slow below 250 kt, check the gear circuit breaker in, and lower the gear. If it comes down normally, try to raise it once more; if the light is still on, lower the gear, reduce the weight and land#to[section III, "Landing gear fails to retract", page 3-9].

#in-sim[
  - *A simulated gear failure* on the take-off roll, or damage to the gear #then[the gear stays where it is, and the light in #row("gear_handle") stays on with the handle at UP.] Keep below the gear's limit speed, set the handle to DN and land.
  - The gear down past its limit speed #then[gear damage] (@limits-airspeed).
  - #term("Not modelled"): the gear's doors out of sequence, the circuit breaker.
]
