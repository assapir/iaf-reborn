#import "src.typ": *

=== Landing gear

The gear is worked by electricity and moved by hydraulics; it cannot retract with the jet's weight on it. With the gear down and locked, the forward doors close again#to[section I, "Landing gear system"].

#table(
  columns: (auto, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  [#row("gear_handle")], [A wheel-shaped handle on the lower left of the main instrument panel: UP, DN#to[section I, "Landing gear control handle"].],
  [#row("lamp_gear_transit_0")], [Red, in the handle: a gear leg or door is not locked where the handle puts it. Ten seconds after the handle goes down, a low tone sounds until all three legs are down and locked. The light and the tone also come on, with the handle up, below 10,000 ft and 200 kt in a descent of more than 250 ft/min, and when the air data computer fails; #row("TONE_SIL"), beside the handle, silences the tone#to[section I, "Landing gear warning/UNSAFE lights and warning tone"].],
  [#row("lamp_gear_nose_0"), #row("lamp_gear_left_0"), #row("lamp_gear_right_0")], [Three green lights, one for each leg down and locked#to[section I, "Landing gear warning/UNSAFE lights and warning tone"].],
  [#row("ALT_GEAR")], [The emergency gear handle on the left main instrument panel. Pulled full travel and locked, it bypasses the normal system and releases the doors and the gear with the starter's accumulator pressure; the gear falls down and locks, and the doors stay open. In front it is reset by turning it 45° to the right and pushing it in#to[section I, "Emergency landing gear handle"].],
)

=== Nose wheel steering

The nose wheel is steered all the time from the rudder pedals, with utility circuit A's pressure. Its normal range is 15° either side; a wider range for manoeuvring on the ground is chosen with the nose gear steering button on the stick#to[section I, "Nose gear steering system"]. With the utility pressure lost, the emergency brake and steering handle gives steering on the starter's accumulator#to[section I, "Nose gear steering system"].

=== Brakes

The wheel brakes are worked with the rudder pedals#to[section I, "Rudder pedals"] and have an anti-skid system. Its switch, #row("ANTI_SKID") on the miscellaneous control panel, has three positions: NORM, anti-skid with the gear down; PULSER, anti-skid off and a pulser that interrupts the brake pressure again and again, so that the wheels do not lock (the jet then cannot be stopped completely on the pulser); OFF, neither. With the anti-skid on, the brakes take no pressure until both main wheels have spun up after touchdown. The ANTI-SKID caution comes on when the anti-skid fails with the gear down, and the pulser takes over by itself#to[section I, "Anti-skid system"].

- *Emergency brakes.* The emergency brake and steering handle, in either cockpit, brakes on the starter's accumulator, without anti-skid, so the brakes feel sharper#to[section I, "Emergency brake system"].
- *Holding brake.* A switch on the lower main instrument panel, #row("BRAKE_HOLD"), holds 3,000 psi on the brakes. It switches itself off when a throttle moves above IDLE, the jet leaves the ground or the power goes. It is not set while the jet moves#to[section I, "Holding brake"].

=== Arresting hook

A hook under the rear fuselage stops the jet on a runway's arresting cable. Its switch, #row("HOOK") (UP, DOWN), is on the left sub panel. The hook falls by its own weight, damped by a hydraulic dashpot, and the utility hydraulics raise it. The HOOK caution and the master caution light stay on while the hook is not up and locked#to[section I, "Arresting hook system"].

#in-sim[
  - *Gear.* #key("Landing gear up / down"). #row("gear_handle") works it; #row("lamp_gear_transit_0") is red while a leg is not where the handle is, and #row("lamp_gear_nose_0"), #row("lamp_gear_left_0") and #row("lamp_gear_right_0") are green with each leg down. The gear's limit speed is 300 KCAS or Mach 0.65; flown faster with the gear down, the gear is damaged.
  - *Brakes.* #key("Wheel brakes (hold)") brakes both wheels, and so does #key("Speedbrakes open / close") held on the ground; #key("Parking brake (set / off)") holds them. The brakes fade when they have taken more than 48 million ft-lb a brake of energy. #row("ANTI_SKID") (#key("ANTI-SKID: next position (NORM / OFF / PULSER)")): PULSER brakes less; OFF #sym.arrow.r *a hard pedal locks the wheels and the tyres slide.* #row("EMER_BRAKE") (#key("Emergency brake / steering handle (pull / reset)")) keeps the brakes and the steering on the #term("JFS") accumulator, without anti-skid.
  - *Holding brake.* #row("BRAKE_HOLD") goes to OFF by itself when a throttle moves above IDLE, the jet leaves the ground or the electrical power goes.
  - *Gear warning.* The red light and a steady low tone come on with the gear handle up below 10,000 ft and 200 kt in a descent of more than 250 ft/min, and with the air data computer lost in flight. The tone alone sounds 10 seconds after the handle goes down, until all three legs are down and locked. #key("Gear warning tone silence (F-15C, F-15I)") or #row("TONE_SIL") silences it until the next warning, #row("RIC_VW_SILENCE") for a minute.
  - *Steering.* The nose wheel steers with the rudder, 15° each side; #key("Missile seeker: UNCAGE / CAGE") on the ground, the nose gear steering button, gives 45° until the next press or the take-off.
  - *Hook.* #row("HOOK") (#key("Arresting hook (DOWN / UP)")) lowers and raises the hook. Where a runway has an arresting cable, the hook down and rolling over it catches the cable, and the cable stops the jet in about 290~m (inferred). Faster than 165~kt over the ground the hook fails and catches nothing more. The hook up lets the cable go.
  - *A hit.* It can damage the gear: #sym.arrow.r *a leg stays where it is.*
  - *Emergency gear.* #row("ALT_GEAR") pulled lowers the gear, also with the utility system's circuit A lost (@hydraulic). A second click is its RESET: the gear handle moves the gear again. On the ground, or with circuit A lost, the gear stays down.
  - *Cautions.* ANTI-SKID out of NORM with the gear down, and the hook down, light their cautions and MASTER CAUTION (@warnings).
]
