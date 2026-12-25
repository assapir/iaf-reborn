#import "../src.typ": *

This section gives the steps for each air-to-air weapon. The flight manual leaves the weapons to another book#to[page 1-81]\; the steps are the sim's.

=== Before any shot

+ Raise the landing gear.
+ Set #row("MASTER_ARM") to ARM.
+ Turn the radar on (@radar).
+ Know who the target is: ask it (@radios), or look at it.

=== AIM-120

The AIM-120 steers on your radar at first, and then on its own.

+ Select it: weapon switch forward, #key("Missile override (MSL OVRD)"). #key("Next air-to-air weapon") steps to the next missile.
+ Lock the target (@radar). #then[The #term("HUD") shows a box on it, the range scale, and the circle with its dot.]
+ Fly the dot into the circle.
+ Wait for IN RNG. #then[The LOCK/SHOOT lights flash.]
+ Press #key("Release selected weapon").
+ Keep the lock until the missile's own radar has the target. The HUD does not show when that is; from far, keep the lock longer. A lock lost early leaves the missile to fly to where the target should be.

=== AIM-7M

The AIM-7M follows the echo of your radar all the way.

+ Select it, lock and launch as with the AIM-120.
+ Hold the lock until the impact.

#caution[When the lock breaks, the AIM-7M is lost. Do not turn the nose more than 60° from the target.]

=== Python 5 and Python 4

The Python homes on heat. It looks where the radar looks, or where you look with the helmet.

+ Select it: weapon switch to the centre, #key("Dogfight (DGFT)").
+ Look at the target, or lock it with the radar. #then[The missile's tone rises when the seeker hears the target.]
+ Press #key("Missile seeker: UNCAGE / CAGE"). #then[The seeker follows the target by itself.]
+ Press #key("Release selected weapon"). It guides alone: turn away.

Both can be aimed far to the side of the nose. The Python 5 can also be launched before it has a lock: it searches after the launch, and LOAL flashes in the helmet while it does (@hud).

#display("hud_srm", [A Python 5 with a target ahead in range: the large circle, and the seeker's small circle in the box on the target.])

=== The gun

The gun is the 20~mm M61A1.

+ Select it: weapon switch aft, #key("Weapon mode select GUN").
+ Lock the target with a close-combat scan. #then[The gunsight takes the range; the arc in its ring shrinks as you close.]
+ Fly the pipper onto the target and hold it there.
+ Fire short bursts with #key("Gun trigger").

#display("hud_gun", [The gun with a target locked: the ring with its 12 ticks, the pipper in its middle, and the box on the target.])

=== If a weapon does not fire <aa-weapons-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [Nothing fires or launches.], [#row("MASTER_ARM") is at SAFE, or the landing gear is down.], [Set it to ARM and raise the gear.],
  [No box and no range scale.], [The radar has no lock.], [Lock the target (@radar).],
  [An X across the HUD.], [The target is nearer than the missile's least range.], [Break away, or take the gun.],
  [An AIM-7M misses.], [The lock broke in its flight.], [Hold the lock until the impact.],
  [A Python has no tone.], [Its seeker does not hear the target.], [Look at the target, or lock it, then uncage.],
)

#in-sim[
  - *Rounds.* The HUD does not count them. The armament page does (@stores).
  - *Inferred.* The missiles' figures, and the symbols of the HUD and the helmet.
]
