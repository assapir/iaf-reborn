#import "../src.typ": *
// The pictures' captions.
#let caps = (
  lower_left: [The landing gear handle, HOOK and PITCH RATIO, under the main instrument panel on the left.],
  left_misc: [The miscellaneous panel, left console, forward.],
  cas: [The #term("CAS") panel and FLAP, left console.],
  front: [MASTER ARM, the fire panel and MASTER CAUTION, main instrument panel.],
)

This section takes the #jet.name from the descent to the end of the landing roll. The sim models it in part: the jet, its speeds, its gear and flaps are modelled; the radio calls of the pattern are in the #other("game", "tower").

=== The pattern <landing-pattern>

#idx("Overhead pattern")Come to the break at 300~kt or more. On the downwind leg, below 250~kt, lower the gear and the flaps#to[page 2-11]. In the base turn slow down, so that the jet reaches final at the on-speed angle of attack.

An instrument pattern is flown at 200 to 250~kt, with the on-speed angle of attack on final. A glide slope of 2½° is held by keeping the #term("HUD")'s velocity vector at that angle#to[page 2-10]. The steering to an ILS is in @navigation.

=== The final approach <landing-speed>

#idx("Angle of attack, on speed")The F-15 is flown down final at a fixed angle of attack, read in units on #row("AOA"): on speed is 20 to 22 units. Faster, the jet floats; slower, a light buffet may be felt#to[page 2-11]. The speed that goes with the angle rises with the weight.

#in-sim[The sim's approach speeds with the flaps down are about 145~kt at 35,000~lb, 165~kt at 45,000~lb and 182~kt at 55,000~lb (@handling-performance).]

=== Before landing <landing-card>

#steps(
  "before_landing",
  captions: caps,
  figs: ("front", "lower_left", "left_misc", "cas",),
  seen: (
    gear_down_ldg: [Three green lights; the handle's light out],
  ),
  notes: (
    altimeters: [The real jet's descent check also selects the attitude mode on the HUD#to[page 2-11].],
  ),
)

=== The flare and the touchdown <landing-flare>

#caution[Keep the pitch at 15° or less. The aircraft symbol on the #term("HUD") flashes at 13°#to[page 2-11].]

+ At the flare, bring the throttles smoothly to IDLE and reduce the sink rate. The ground effect cushions the jet.
+ Do not raise the nose too far: the jet balloons and can land hard, with the tail or the engines on the runway. At a high weight, take the power off later.
+ #idx("Aerobraking")After the touchdown, raise the nose to about 13° of pitch: the wing then brakes the jet. This works well above 90~kt. With the conformal tanks the jet answers more in pitch.
+ When the nose comes down, brake with the wheels. At a high weight, or with the centre of gravity forward, the nose falls at a higher speed. The idle thrust may stop the jet from slowing down without brakes#to[page 2-11].

=== Crosswind and short landings <landing-crosswind>

- *Crosswind.* A landing is not recommended with more than 30~kt of crosswind. Fly a wings-level crab down final and hold it through the touchdown; then use the rudder, with aileron into the wind. Above 25~kt of crosswind keep the pitch at 10° or less after the touchdown. If the jet is hard to hold, lower the nose and brake on three wheels#to[page 2-12].
- *A short landing.* Fly final at 23 units and a flatter approach, 1½° to 2°. On a dry runway lower the nose after the touchdown and brake with the most pedal pressure#to[page 2-12].
- *No flaps.* The approach is a little faster, the jet is more sensitive in pitch, the nose is higher, and the jet slows down more slowly#to[page 2-12].

=== Go-around <landing-go-around>

Advance the power as needed and close the speed brake. Raise the gear and the flaps once the climb is established#to[page 2-11].

#in-sim[
  - *Controls.* #key("Flaps up / down") moves the flaps and #key("Landing gear up / down") the gear. #key("Wheel brakes (hold)") held brakes the wheels.
  - *Touchdown.* The tail strikes the runway past 15° of pitch. The gear breaks above 3~m/s (10~ft/s) of sink (@limits-weight).
  - *Fog.* A descent into warm air fogs the windshield when no warm air reaches it: with #row("ANTI_FOG") at COLD and the temperature knob in its lower half, or with the air source OFF. HOT clears it fastest (@ecs).
]

=== If the landing goes wrong <landing-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [A green gear light stays out.], [Gear damaged, or the utility system's circuit A lost.], [Pull #row("ALT_GEAR") below 250~kt; follow @emergency-gear-extension.],
  [The brakes do not stop the jet.], [Brakes damaged, or circuit A lost.], [Aerobrake above 90~kt; pull #row("EMER_BRAKE") or lower #row("HOOK") for an arrestment (@emergency-brakes).],
  [The jet floats down the runway.], [The approach was faster than 20 to 22 units.], [Go around and fly the approach again, on speed (@landing-go-around).],
  [The aircraft symbol flashes on the HUD after the touchdown.], [The pitch is at 13° or more.], [Hold the pitch below 15°.],
)
