#import "../ch4/src.typ": *

=== Negative g

At negative load factors the jet's answer to roll and yaw can be very disorienting, and abrupt rudder or crossed controls can put it out of control#to[section VI, "Negative G flight characteristics", page 6-9].

- *Pitch.* The pitch rate grows quickly as the load factor falls through zero.
- *Stick sideways.* A large input rolls the jet out from under the pilot, who is thrown against the canopy's side.
- *Rudder.* At positive g left rudder rolls the jet left. As the g falls the rudder gives more sideslip and less roll; between 0 and −0.5~g it gives only sideslip, and the jet flies sideways with a high side g. Below about −0.5~g the rudder rolls the jet the other way, with large swings of pitch.
- *Crossed controls.* Stick and rudder against each other at negative g can couple into rolls of more than 200° a second in the stick's direction. Avoid them.

In each case centring or releasing the controls recovers the jet almost at once, with an asymmetric load too#to[section VI, "Negative G flight characteristics", pages 6-9 and 6-10]. Negative g is limited to 10 seconds (@limits-engine).

=== Low and fast

The wing is large for the jet's weight, so low and fast the jet feels gusts. In heavy turbulence, as over mountainous desert, flight above about Mach 0.8 can bring abrupt vertical jolts and small lateral ones; none of them changes the flight path much. Stores make the wing carry more and soften the gusts#to[section VI, "Low-altitude high speed flight", page 6-10].

=== One engine

- *Asymmetric thrust.* A large loss of thrust on one engine at a high dynamic pressure, such as an afterburner blowing out, yaws the jet into a fast sideslip that can pass the structure's limits. The asymmetric thrust departure prevention system (#term("ATDPS")) guards against it: it puts both engines into their secondary control mode until the jet leaves the critical region, then gives the primary mode back#to[section VI, "Asymmetric thrust departure prevention system (ATDPS)", page 6-6A; section I, "Asymmetric thrust departure prevention system (ATDPS)"]. With the ATDP caution lit the jet is unprotected: without the conformal tanks stay below 650 KCAS above Mach 1.3 below 35,000 ft; with them below 525 KCAS above Mach 1.35, and below 600 KCAS between Mach 1.25 and 1.35, below 35,000 ft#to[section III, "Asymmetric thrust departure prevention (ATDP) system caution"].
- *Flying on one engine.* The jet flies on one engine; its handling is in the emergency procedures (@emergency-engine). With one engine that will not start, the best cruise is a climb at 250 kt until the jet climbs no more, then military power at Mach 0.7 (Mach 0.6 with the -220), climbing slowly as the fuel burns#to[section III, "Single engine operation", page 3-12].

#in-sim[
  - *Negative g.* A slow full push at full throttle reaches −2.3 to −2.46 g, past the #jet.short's −2.0 g limit: the over-g is counted, and from −2.3 g the structure is damaged. Push with care.
  - *One engine.* With one engine damaged or shut down #sym.arrow.r *the jet keeps the other's thrust and yaws toward the dead engine:* hold it with the rudder. Both damaged #sym.arrow.r *no thrust.*
  - *ATDPS.* One engine's thrust lost with the other in afterburner at high speed puts both engines in the secondary mode: no afterburner until the speed falls.
  - *The rudder at negative g.* Below about −0.5~g a full pedal rolls the jet away from it and the nose swings up and down; centre the pedals and it stops (the rates are inferred).
]
