#import "../src.typ": *

The jet warns of radars that look at it, jams them from a pod, and drops chaff and flares. The flight manual leaves this system, the #term("TEWS"), to another book#to[page 1-81], and Israel fitted its own#twz-f15d. The drawing and the figures here are the sim's.

=== The warning scope

The round scope, #row("MPD_R"), is at the upper right of the panel. The jet is in the middle and up is ahead. Each radar is a code at its bearing. The nearer to the middle, the greater the threat: a searching radar is near the edge, a radar locked on you nearer, a launch nearest.

#facts(
  [A number or letters], [The radar's kind: 15 is an F-15, 29 a MiG-29. A ground radar has the number of its missile.],
  [A hat over the code], [An aircraft.],
  [A half circle over the code], [A new radar, in its first 4 seconds.],
  [A diamond round the code], [The threat to deal with first.],
  [A flashing circle], [A missile launched at you.],
  [An open X in the middle], [The jammer: flashing while it waits, steady while it works.],
)
#display("tews_launch", [A missile launched at the jet: the launching radar near the middle, in the diamond.], width: 42%)

A tone comes with each. #row("TEWS_LAUNCH_VOL") sets the launch tone's volume, #row("TEWS_VOL") the others', and #row("BAZ_TEWS_INT") the scope's brightness.

#warning[The scope hears radars. A missile that homes on heat sends no signal, and the jet has no warner that sees it. Look out.]

=== The jammer

The EL/L-8222 pod hangs on the left forward fuselage station, with the conformal tanks fitted. Photographs show it there#twz-photos. #key("ECM jammer") turns it on and off. A jammer hides the jet's range from a radar; near enough, the radar sees through it.

=== Chaff and flares

The jet carries 60 chaff and 60 flares. Chaff draws radar missiles, flares missiles that home on heat.

+ Lift #row("BAZ_CM_SW_1") for chaff and #row("BAZ_CM_SW_2") for flares.
+ Set the dispenser to MAN with #key("CMDS mode knob"). #then[It starts every flight at STBY, where no program runs.]
+ Pick the program with #key("CMDS program (1-4)").
+ Run it with #row("BAZ_CM_PUSH") or #key("CMS forward: run the CMDS program").

#table(
  columns: (auto, 1fr, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Program*], [*Chaff*], [*Flares*]),
  [1], [1], [1],
  [2], [4 in two pairs], [4 in two pairs],
  [3], [8 in four pairs], [None],
  [4], [None], [6 in three pairs],
)
#key("Drop chaff") and #key("Drop flares") drop one at a time. #key("CMS aft: stop dispensing") stops a program. The armament page shows how many are left; no voice warns of a low count.

#display("tews_test", [The system test: four threats, the first of them in the diamond.], width: 42%)

#in-sim[
  - *Modes.* #key("CMDS mode knob") steps OFF, STBY, MAN, SEMI, AUTO and BYP. The cockpit has no control for it. In SEMI a launch makes a program ready, and #key("CMS right: consent (SEMI) / enable AUTO") runs it; nothing on the displays asks for the key. In AUTO the same key lets the programs run by themselves at a launch.
  - *Landing gear.* No chaff or flares leave the jet with the gear down.
  - *Test.* #key("Threat warning: system test") shows four threats for 3 seconds.
  - *Inferred.* The codes and the rings of the scope, the counts, the programs and the pod's strength.
  - *#term("Not modelled").* #row("BAZ_CM_GUARD") only moves. #row("BAZ_CM_SW_3") keeps its place, and starts nothing.
]
