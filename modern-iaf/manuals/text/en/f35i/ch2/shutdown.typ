#import "/modern-iaf/manuals/text/en/f35i/ch2/src.typ": *
#let caps = (
  gear_panel: [The gear panel, left of the display.],
  front: [Under the display: the #term("HMD") knob and MASTER ARM.],
  seat: [The SEAT lever on the left side of the seat.],
  start_panel: [The start panel on the left console.],
)

This section takes the #jet.name from the end of the landing roll to a cold, dark jet. It follows the last two sections of the checklist card. No F-35 checklist is public: both sections are inferred from the F-16's and from this cockpit.

#phases(
  ("after_landing", "shutdown"),
  ([No.], [Phase of the card], [Steps], [Ticked by the sim]),
)

=== After landing <shutdown-after-landing>

Leave the runway to its cold side#afi[paragraph 3.21.3]: the side that the jets landing behind do not use (the meaning is inferred). Do these steps once the jet is off the runway and slow.

#steps(
  "after_landing",
  captions: caps,
  seen: (
    taxi_light_in: [Taxi light on at night],
    arm_safe: [SMS reads SAFE],
    seat_safe: [Lever at SAFE; handle disabled],
  ),
  notes: (taxi_light_in: [Exterior lights: @lighting.]),
  figs: ("gear_panel", "front", "seat"),
)

Taxi back as you taxied out, at no more than 30 kt, and 10 kt in a turn#afi[paragraph 3.4.1].

=== Engine shutdown <shutdown-engine>

Stop on the parking spot.

#idx("Throttle OFF")#warning[The throttle at OFF cuts the engine's fuel at once, wherever the jet is. In the air, it stops the engine and leaves the jet gliding with no thrust. Use #key("Throttle OFF (engine shutdown)") only after stopping on the parking spot, or as a step of an in-flight engine restart (@emergency-flameout). The key is apart from the other throttle keys for this reason.]

#steps(
  "shutdown",
  captions: caps,
  seen: (
    park_brake_on: [Wheels held on the spot],
    throttle_off: [#term("RPM") falls: stopped after about a minute; the display goes dark at about 52~%],
    batt_off: [Lamps and display go dark],
  ),
  figs: ("gear_panel", "start_panel"),
  notes: (
    throttle_off: [The throttle stops at idle; OFF takes its own key.],
  ),
)

After the flight the real pilot walks around the jet once more and looks for bird strikes, lost panels and damage from too much g#afi[paragraph 3.28]. #term("Not modelled").

#in-sim[A jet shut down can be started again with the card from its first section, once the RPM is under 20~%.]

=== If the shutdown goes wrong <shutdown-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [The engine stays at idle.], [The throttle lever or keys stop at idle.], [Press #key("Throttle OFF (engine shutdown)").],
  [The jet rolls after stopping.], [#ctl("PARK_BRAKE") is still at OFF.], [Set #ctl("PARK_BRAKE") to ON (#key("Parking brake (set / off)")).],
  [The lamps stay lit after engine shutdown.], [#ctl("BATT") is still at ON.], [Set #ctl("BATT") to OFF.],
  [A new start does nothing.], [#term("RPM") is still above 20~%.], [Wait until #term("RPM") drops below 20~%, then start from @cold-start.],
)
