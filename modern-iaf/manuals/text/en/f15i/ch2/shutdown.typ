#import "../ch1/src.typ": *
#let caps = (
  lower_left: [The landing gear handle, HOOK and PITCH RATIO, under the main instrument panel on the left.],
  lower_right: [The #term("JFS") handle and BRAKE HOLD, under the main instrument panel on the right.],
  left_fwd: [The #term("CAS") panel, the anti-skid, landing light and flap switches, left console, forward.],
  left_aft: [The sensor control panel, left console, aft.],
  right_console: [The oxygen supply lever, the anti-ice switches and LT TEST, right console.],
  front: [MASTER ARM, the fire panel and MASTER CAUTION, main instrument panel.],
  canopy: [The canopy control handle, right wall.],
  avionics: [The displays' power rockers and the #term("HUD")'s BRT knob, main instrument panel.],
)

This section takes the #jet.name from the end of the landing roll to a cold, dark jet. It follows the last two sections of the checklist card, which are the F-15E's after-landing and engine shutdown procedures#to[section II, "After landing" and "Engine shutdown", pages 2-17 and 2-18A].

#phases(
  ("after_landing", "shutdown"),
  ([No.], [Phase of the card], [Steps], [Ticked by the sim]),
)

=== After landing <shutdown-after-landing>

Do these steps once the jet is off the runway and slow.

#steps(
  "after_landing",
  captions: caps,
  figs: ("left_fwd", "left_aft", "right_console", "front"),
)

The real jet may taxi on one engine: the avionics off but the right display, one throttle OFF and its engine master switch OFF. The other engine then runs at 71 to 73~% to keep enough cooling air for the avionics#to[section II, "Single-engine taxi", pages 2-17 and 2-18]. In the sim one throttle to OFF (#key("Left throttle OFF / IDLE") or #key("Right throttle OFF / IDLE")) stops its engine, and the jet taxis on the other; the avionics' cooling is #term("not modelled").

=== Engine shutdown <shutdown-engine>

Stop on the parking spot.

#idx("Throttle OFF")#caution[The throttles at OFF cut the engines' fuel at once, wherever the jet is. In the air it stops the engines: the jet glides. The key is apart from the other throttle keys for this reason.]

#steps(
  "shutdown",
  captions: caps,
  figs: ("lower_right", "left_aft", "avionics", "canopy"),
  seen: (
    throttle_off: [The #term("RPM") falls; the lamps and displays go dark as the generators drop off],
  ),
  notes: (
    avionics_off: [Every avionics system goes off before the engines, those of the upfront controls too: else the status panel stores false faults#to[section II, "Engine shutdown", item 7, page 2-18A].],
    throttle_off: [Five minutes at IDLE before OFF, the taxi included; and 15 seconds after the #term("INS") goes off#to[section II, "Engine shutdown", item 8, page 2-18A]. The throttles stop at IDLE; OFF takes its own key.],
    gen_out: [The lights show that the generator failure circuit works and that the emergency generator carries the essential power#to[section II, "Engine shutdown", page 2-18A].],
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
  [One engine keeps running after the other stops.], [Only one throttle moved to OFF.], [Move the other throttle to OFF (#key("Left throttle OFF / IDLE"), #key("Right throttle OFF / IDLE")) or set its #row("ENG_MASTER_L") / #row("ENG_MASTER_R") switch OFF.],
  [The cockpit stays lit with both engines stopped.], [The generator switches remain ON (main power in the sim).], [Set #row("GEN_L") and #row("GEN_R") to OFF.],
  [The canopy stays closed.], [The handle was not moved aft.], [Move #row("CANOPY") aft or press #key("Canopy").],
)
