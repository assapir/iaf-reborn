#import "../src.typ": *

=== Negative g

At negative load factors the jet's answer to roll and yaw can be very disorienting. Abrupt rudder or crossed controls can put it out of control#to[page 6-8].

- *Pitch.* The pitch rate grows quickly as the load factor falls through zero.
- *Stick sideways.* A large input rolls the jet out from under the pilot.
- *Rudder.* At positive g left rudder rolls the jet left. As the g falls the rudder gives more sideslip and less roll; between 0 and −0.5~g it gives only sideslip. Below about −0.5~g it rolls the jet the other way, with large swings of pitch.
- *Crossed controls.* Stick and rudder against each other can couple into rolls of more than 200° a second in the stick's direction. Avoid them#to[page 6-9].

In each case centring or releasing the controls recovers the jet, with an asymmetric load too#to[pages 6-8 and 6-9]. Negative g is limited to 10 seconds (@limits-engine).

=== Low and fast

The wing is large for the jet's weight, so low and fast the jet feels gusts. In heavy turbulence, as over mountainous desert, flight above about Mach 0.8 can bring abrupt vertical jolts and small lateral ones; none of them changes the flight path much. Stores raise the wing's load and soften the gusts#to[page 6-9].

=== One engine

One engine gives enough power to fly. What is lost is the second source of electricity and hydraulics, so keep the ailing engine running if it is safe, even at idle#to[page 3-28]. With an engine that will not start, the best cruise is a climb at 250 kt until the jet climbs no more, then military power at Mach 0.7, climbing slowly as the fuel burns#to[page 3-11]. The procedures are in @emergency-engine and @emergency-single-engine-landing.

#in-sim[
  - *Negative g.* The control system stops a full push at −3~g, the jet's limit.
  - *One engine.* With one engine damaged or shut down #then[the jet keeps the other's thrust and yaws toward the dead engine:] hold it with the rudder. Both lost #then[no thrust.]
  - *Gusts.* They come with the wind of the day (inferred).
  - *The rudder at negative g.* Below about −0.5~g a full pedal rolls the jet away from it and the nose swings up and down; centre the pedals and it stops (the rates are inferred).
]
