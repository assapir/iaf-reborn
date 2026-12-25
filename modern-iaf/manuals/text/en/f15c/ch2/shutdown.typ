#import "../src.typ": *
// The pictures' captions.
#let caps = (
  left_misc: [The miscellaneous panel, left console, forward.],
  fuel: [The fuel control panel, left console.],
  left_aft: [The radar, interrogator, IFF and exterior lights panels, left console.],
  cas: [The #term("CAS") panel and FLAP, left console.],
  front: [MASTER ARM, the fire panel and MASTER CAUTION, main instrument panel.],
  canopy: [The canopy control handle, right wall.],
  avionics: [The up-front display with the #term("INS") and BRT knobs beside it, main instrument panel.],
)

This section takes the #jet.name from the end of the landing roll to a cold, dark jet. It follows the last two sections of the checklist card, which are the F-15C's after-landing and engine shutdown procedures#to[pages 2-12 and 2-12A].

#phases(
  ("after_landing", "shutdown"),
  ([No.], [Phase of the card], [Steps], [Ticked by the sim]),
)

=== After landing <shutdown-after-landing>

Do these steps once the jet is off the runway and slow.

#steps(
  "after_landing",
  captions: caps,
  figs: ("cas", "left_aft", "left_misc", "front",),
  notes: (
    sensors_stby: [The real jet's radar goes to STBY, and its transponder's modes to OUT#to[page 2-12].],
  ),
)

The real jet may taxi on one engine: the avionics OFF, either throttle OFF, and that engine's master switch OFF. The master switch resets the automatic shutdown of the avionics#to[page 2-12]. In the sim one throttle to OFF (#key("Left throttle OFF / IDLE") or #key("Right throttle OFF / IDLE")) stops its engine, and the jet taxis on the other.

=== Engine shutdown <shutdown-engine>

Stop on the parking spot and set the parking brake with #key("Parking brake (set / off)").

#idx("Throttle OFF")#caution[The throttles at OFF cut the engines' fuel at once, wherever the jet is. In the air it stops the engines: the jet glides. The key is apart from the other throttle keys for this reason.]

#steps(
  "shutdown",
  captions: caps,
  figs: ("fuel", "avionics", "left_aft", "canopy",),
  seen: (
    throttle_off: [The #term("RPM") falls; the lamps and displays go dark as the generators drop off],
  ),
  notes: (
    avionics_off: [The avionics go off before the engines, or the built-in test stores false faults#to[page 2-12A].],
    throttle_off: [The 15 seconds run from the moment the #term("INS") goes off#to[page 2-12A].],
    gen_out: [The lights come on after the last generator drops off and before the emergency generator does. They show that the failure circuit works and that the emergency generator carries the essential power#to[page 2-12A].],
  ),
)

#in-sim[A jet shut down can be started again with the card from its first section, once the RPM is under 18~%.]

=== If the shutdown goes wrong <shutdown-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [One engine keeps running after the other stops.], [Only one throttle moved to OFF.], [Move the other throttle to OFF (#key("Left throttle OFF / IDLE"), #key("Right throttle OFF / IDLE")), or set its #row("ENG_MASTER_L") or #row("ENG_MASTER_R") to OFF.],
  [The cockpit stays lit with both engines stopped.], [External power is on the buses.], [Set #row("EXT_PWR") to OFF: press it and drag it down.],
  [The canopy stays closed.], [The handle was not moved aft.], [Move #row("CANOPY") aft or press #key("Canopy").],
)
