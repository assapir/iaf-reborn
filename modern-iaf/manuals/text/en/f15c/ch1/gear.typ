#import "../src.typ": *

=== Landing gear

The gear is worked by electricity and moved by hydraulics. It cannot retract with the jet's weight on it#to[page 1-22].

#facts(
  [#row("gear_handle")], [A wheel-shaped handle on the lower left of the main instrument panel: UP, DN#to[page 1-22].],
  [#row("lamp_gear_transit_0")], [The red light in the handle: a gear leg is not locked where the handle puts it, or a door is not locked with the handle up#to[pages 1-22 and 1-23].],
  [#row("lamp_gear_nose_0"), #row("lamp_gear_left_0"), #row("lamp_gear_right_0")], [Three green lights, one for each leg down and locked#to[page 1-23].],
  [#row("ALT_GEAR")], [The emergency gear handle on the left of the main instrument panel. Pulled, it bypasses the normal system and releases the doors and the gear with the starter's accumulator pressure. The gear falls down and locks, and the doors stay open#to[page 1-23].],
)

#display("gear", [The gear handle down, with the three green lights on.], width: 50%)

=== Landing gear warning <gear-warning>

The jet warns of a landing with the gear up: the handle's red light comes on and a tone sounds when all four are true at once#to[page 1-23]:

- the gear handle is not down;
- the jet is below 10,000 ft;
- its speed is below 200 kt;
- it descends faster than 250 ft a minute.

The light and the tone also come on when the air data computer fails. With the handle down, the tone sounds from 10 seconds after the handle's move until all three legs are down and locked. The warning tone silence button beside the handle, #row("BAZ_TONE_SIL"), stops the tone#to[pages 1-22 and 1-23].

=== Nose wheel steering

The nose wheel is steered from the rudder pedals, with the pressure of utility circuit A, whenever the jet's weight is on it. Its normal range is 15° either side. The nose gear steering button on the stick, #row("hotas_nws"), widens it to 45°. The paddle switch, #row("hotas_paddle"), held, disengages the steering#to[page 1-23].

=== Brakes

The wheel brakes are worked with the toes on the rudder pedals. #row("ANTI_SKID") on the miscellaneous panel has three positions#to[pages 1-23 and 1-24]:

- *NORM*: the anti-skid works with the gear down. The brakes take no pressure until both main wheels have spun up after touchdown. Below 30 kt the anti-skid is less effective, and heavy braking can lock the wheels.
- *PULSER*: the anti-skid is off and a pulser interrupts the brake pressure again and again, so that the wheels do not lock. The pulser cannot bring the jet to a complete stop.
- *OFF*: neither works.

The ANTI-SKID light comes on when the anti-skid fails with the gear down, and the pulser then takes over by itself#to[page 1-24].

*Emergency brakes and steering.* #row("EMER_BRAKE"), pulled, brakes and steers on the starter's accumulator, with no anti-skid, so the brakes feel sharper#to[pages 1-23 and 1-25].

=== Arresting hook

A hook under the rear fuselage stops the jet on a runway's arresting cable. #row("HOOK") lowers and raises it: the hook falls by its own weight, and the utility hydraulics raise it. The HOOK light stays on while the hook is not up and locked#to[page 1-25].

#in-sim[
  - *Gear.* #key("Landing gear up / down"). With the jet's weight on the gear it stays down: with the handle at UP it goes up at lift-off (inferred). The four lights follow the legs. Faster than 300 KCAS or Mach 0.65 with the gear down, the gear is damaged.
  - *Gear warning.* The light and the tone work as in @gear-warning. With both main generators off line and the gear handle up, the warning is on too. #key("Gear warning tone silence (F-15C, F-15I)") or #row("BAZ_TONE_SIL") silences the tone until the next warning.
  - *Brakes.* #key("Wheel brakes (hold)") brakes both wheels, and so does #key("Speedbrakes open / close") held on the ground; #key("Parking brake (set / off)") holds them. The brakes fade when they get too hot (@limits-weight). #row("ANTI_SKID") (#key("ANTI-SKID: next position (NORM / OFF / PULSER)")): PULSER brakes less; OFF #then[a hard pedal locks the wheels and the tyres slide.]
  - *Emergency handles.* #row("EMER_BRAKE") (#key("Emergency brake / steering handle (pull / reset)")) keeps the brakes and the steering on the accumulator. #row("ALT_GEAR") lowers the gear, also with the utility system's circuit A lost. A second click is its RESET: the gear handle moves the gear again. On the ground, or with circuit A lost, the gear stays down.
  - *Steering.* The nose wheel steers with the rudder, 15° each side. #key("Missile seeker: UNCAGE / CAGE") on the ground, the steering button, gives 45° until the next press or the take-off.
  - *Hook.* #key("Arresting hook (DOWN / UP)") lowers and raises it. Where a runway has a cable, the hook down catches it as the jet rolls over, and the jet stops in about 290~m (inferred). Faster than 165~kt over the ground the hook fails.
  - *A hit.* It can damage the gear: #then[a leg stays where it is.]
]
