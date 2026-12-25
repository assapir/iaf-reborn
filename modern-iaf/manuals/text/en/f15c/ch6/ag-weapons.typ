#import "../src.typ": *

The Baz has two weapons for the ground: the GBU-31, a bomb of about 2,000~lb that steers by satellite, and the gun. A photograph shows an Israeli F-15C with three GBU-31s#twz-photos.

=== How the GBU-31 finds its target

The bomb flies to coordinates. The jet hands them over at the release, and the bomb then steers alone, in cloud or at night. In *PRE* the coordinates are those of a target planned before the flight: one for each bomb, or the route's target. In *VIS* they are those of a point designated in flight.

#note[Use PRE. The jet has no targeting pod and no ground map, so nothing in it designates a point for VIS. A bomb released with no point falls like an unguided one.]

=== Releasing a GBU-31

+ Raise the landing gear and set #row("MASTER_ARM") to ARM.
+ Select the bomb: #key("Next air-to-ground weapon"). #then[The #term("HUD") goes to air-to-ground and shows PRE at the lower left. The armament page frames the bomb's station.]
+ If it reads VIS, press #key("GPS bomb PRE / VIS").
+ Step to the target you want with #key("GPS bomb next PRE target"). #then[A line on the screen names the choice, as PRE 2/5.]
+ Turn until the box and the upright line through it stand ahead. #then[An X over the box means that the target is outside the glass.]
+ Fly the velocity vector onto the line. #then[At the right a scale shows the target's range as a caret, and a bracket the ranges from which the bomb reaches it. TMR counts down to the bracket.]
+ At IN RNG press #key("Release selected weapon"). #then[The bomb leaves. TTI counts the seconds to the impact.]
+ For the next bomb, check its target and press again.

#display("hud_gbu_far", [A GBU-31 before its range: the upright line through the velocity vector, the caret above the bracket, and TMR.])

#display("hud_gbu", [The same bomb in range: the caret in the bracket, and IN RNG at the lower right.])

Height and speed carry the bomb farther: a release from high and fast opens the bracket sooner.

After a release from one wing the jet is heavy on the other. A 2,000~lb bomb on one side alone is more than the 7,000~ft-lb of the asymmetry limit: read @handling-stores.

=== The gun on the ground

+ Set #row("MASTER_ARM") to ARM.
+ Press #key("Next air-to-ground weapon") until the armament page selects the gun. #then[The gunsight's ring and pipper show where the rounds fall.]
+ Dive at the target, wings level.
+ Put the pipper on it and hold #key("Gun trigger") for a short burst.
+ Let go and pull up early. #then[The pull-up from a steep dive takes much height.]

#display("hud_gun_ag", [The gun in a dive at the ground: the ring and the pipper below the velocity vector.])

=== If a bomb will not release <ag-weapons-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [The bomb does not leave.], [#row("MASTER_ARM") is at SAFE, or the landing gear is down.], [Set it to ARM and raise the gear.],
  [It does not leave in a turn or a push-over.], [The bank is past 90°, or the g is below zero.], [Fly level and press again.],
  [It does not leave in a fast or steep dive.], [The calibrated airspeed is above 600 kt, or the dive is steeper than 60°.], [Slow down or dive less, and press again.],
  [No box, no line.], [The bomb has no point.], [Choose PRE, then step to a target.],
  [The bomb falls short.], [It was released outside the bracket.], [Wait for IN RNG.],
)

#in-sim[
  - *The numbers.* Half the bombs land within 5 m of the point. The bomb's reach is inferred.
  - *Symbols.* The GPS bomb's cues on the HUD are inferred.
]
