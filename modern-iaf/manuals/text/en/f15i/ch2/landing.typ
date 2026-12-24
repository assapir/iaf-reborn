#import "../ch1/src.typ": *
#let caps = (
  lower_left: [The landing gear handle, HOOK and PITCH RATIO, under the main instrument panel on the left.],
  lower_right: [The #term("JFS") handle and BRAKE HOLD, under the main instrument panel on the right.],
  left_fwd: [The #term("CAS") panel, the anti-skid, landing light and flap switches, left console, forward.],
  left_aft: [The sensor control panel, left console, aft.],
  right_console: [The oxygen supply lever, the anti-ice switches and LT TEST, right console.],
  front: [MASTER ARM, the fire panel and MASTER CAUTION, main instrument panel.],
  canopy: [The canopy control handle, right wall.],
)

This section takes the #jet.name from the descent to the end of the landing roll. The sim models it in part: the jet, its speeds, its gear and flaps are modelled; the radio calls of the pattern are the #other("game", "tower")'s.

=== The pattern <landing-pattern>

#idx("Overhead pattern")Approaching the break, set the power to hold the height and the speed, at least 300 kt; the speed brake may be used. On the downwind leg, below 250 kt, lower the gear and the flaps. In the base turn slow so that the jet reaches final at the on-speed angle of attack#to[section II, "Landing technique", page 2-16].

=== The final approach <landing-speed>

#idx("Angle of attack, on speed")The F-15 is flown down final at a fixed angle of attack, read in units on the #term("AOA") indicator: on speed is 20 to 22 units. Faster, the jet floats a long way; slower, a light buffet may be felt#to[section II, "Landing technique", page 2-16]. The speed that goes with the angle rises with the weight (@handling-performance).

#in-sim[The sim's approach speed: about 174 kt at 50,000 lb with the flaps down, at 10.8° of angle of attack (the units' conversion to degrees is open).]

=== Before landing <landing-card>

#warning[Do not land with the holding brake on: when the struts compress and the throttles go to IDLE, the jet goes out of control#to[section II, "Descent check/before landing", the warning, page 2-16].]

#steps(
  "before_landing",
  captions: caps,
  figs: ("lower_left", "left_fwd"),
  seen: (
    gear_down_ldg: [Three green lights; the handle's light out],
  ),
  notes: (
    altimeters: [A descent from high altitude can fog the windshield: set the windshield's air to hot before it#to[section II, "Descent check/before landing", page 2-16].],
  ),
)

=== The flare and the touchdown <landing-flare>

#caution[Keep the pitch below 15°, or the tail drags. The aircraft symbol on the #term("HUD") flashes at 13°#to[section II, "Landing technique", the caution, page 2-16].]

#note[On the real jet, with less than 2,000 lb of fuel, take care in turns and avoid high speeds: the weight-off-wheels switch can lose contact, and with it the brakes#to[section II, "Landing technique", the caution, page 2-16].]

+ At the flare, bring the throttles smoothly to IDLE and reduce the sink rate. Ground effect cushions the jet, and the touchdown can be hard to feel.
+ Do not raise the nose too far in the flare: the jet balloons and can land hard, with the tail or the engines on the runway. At a high weight, fly on-speed but keep the power until well into the flare.
+ #idx("Aerobraking")After touchdown, raise the nose to about 13° of pitch: the wing then brakes the jet. Aerobraking works well above 90 kt and saves the brakes and the tyres; brake with the wheels after it#to[section II, "Landing technique", page 2-16].
+ At 80 to 90 kt, fly the nose to the runway and brake as needed. At a high weight or with the centre of gravity forward, the nose falls at a higher speed. The idle thrust is high: without the brakes the jet may not slow down#to[section II, "Landing technique", page 2-16].

=== Crosswind and short landings <landing-crosswind>

- *Crosswind.* A landing is not recommended with more than 30 kt of crosswind. Fly a wings-level crab down final and hold it through the touchdown; then keep the track with the rudder and the wings level with aileron into the wind. Above 25 kt of crosswind keep the pitch at 10° or less after touchdown; if the jet is hard to hold, lower the nose and brake on three wheels#to[section II, "Crosswind landing", page 2-16].
- *A short landing.* Fly final at 23 units and a flatter approach, 1.5° to 2°. On a dry runway and at 45,000 lb or less, lower the nose at once and brake to the anti-skid's limit with full pedal pressure; above 45,000 lb, aerobrake first#to[section II, "Crosswind landing", page 2-17].
- *No flaps.* No special technique: the approach is a little faster at on-speed, the jet is more sensitive in pitch, the pitch is higher on final and the jet slows more slowly#to[section II, "No flap landing", page 2-17].

=== Go-around <landing-go-around>

Advance the power as needed and close the speed brake. Raise the gear and the flaps once the jet climbs#to[section II, "Missed approach/go around", page 2-16].

#in-sim[
  - *Flaps:* #row("FLAP") or #key("Flaps up / down"). *Gear:* #key("Landing gear up / down"). *Wheel brakes:* #key("Wheel brakes (hold)").
  - The tail strikes the runway past 15° of pitch; the gear breaks above 3 m/s (10 ft/s) of sink (@limits-weight).
  - A descent into warm air fogs the windshield when no warm anti-fog air reaches it: #row("ANTI_FOG") at COLD with the temperature knob in its lower half, or the air source OFF. NORMAL keeps the glass clear; HOT clears it fastest (@ecs).
  - #term("Not modelled"): the weight-off-wheels switch's loss of the brakes.
]

=== If the landing goes wrong <landing-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [A green gear light stays out.], [Gear damaged or utility A pressure lost.], [Pull #row("ALT_GEAR") below 250 kt; follow @emergency-gear-extension.],
  [The brakes do not stop the jet.], [Anti-skid fault, overheated brakes, or utility A lost.], [Aerobrake above 90 kt, pull #row("EMER_BRAKE") or lower #row("HOOK") for an arrestment (@emergency-brakes).],
  [The jet floats down the runway.], [Approach flown faster than 20 to 22 units AOA.], [Go around and re-fly the approach on speed (@landing-go-around).],
  [The HUD flashes after touchdown.], [Pitch is at or above 13°.], [Hold pitch below 15° to avoid a tail strike; lower the nose at 80 to 90 kt.],
)
