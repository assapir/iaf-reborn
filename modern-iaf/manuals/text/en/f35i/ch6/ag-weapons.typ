#import "src.typ": *

This section gives the cockpit steps for the bombs that fly to coordinates, and for the gun against the ground. The real jet's weapon formats and its helmet's bombing symbols are not public, so they are #nis: the sim's cues are the F-16's, which stand in (inferred).

=== The bombs <ag-bombs>

The GBU-31, the GBU-31(V)3 (the hard-target penetrator variant), the GBU-39 and the SPICE 1000 steer themselves to a point on the ground that the jet gives them at the release. They do not follow the laser. Where the jet carries one large bomb it can carry four GBU-39 instead#sdb. In the sim the four hang on one rack in the bay, and each takes its own target.

A bomb takes its point in one of two modes. #key("GPS bomb PRE / VIS") changes the selected bomb's mode; the helmet's weapon line reads PRE or VIS.

- *PRE, planned:* the point is known before the release. Each bay station, and each of the four GBU-39 on its rack, takes its own PRE target before the flight (#other("game", "briefing")). A bomb with no target of its own takes its station's; a station with none takes the route's target steerpoint (the steerpoint placed on the target area). #key("GPS bomb next PRE target") steps the next bomb's point from its own through the other planned targets and the route's steerpoints; the WPN-S page lists each bomb's target.
- *VIS, by eye:* the point is the one you designate in flight: the point under the TFLIR's cross while its laser fires (@tflir), or else the point designated on the radar's ground map (@radar-ag).

The WPN-S format (@pcd) lists each bomb of the selected store with its PRE target name (TGT 2, STPT 1, or PT for a map point), distance and bearing, and greys out released bombs. Its right-edge legends set the release profile (PROF, SGL or PAIR), count and interval.

#in-sim[The PRE targets are picked on the map before the flight (#other("game", "briefing")).]

=== The helmet's cues <ag-cues>

With one of these bombs selected and a point to aim at, the helmet shows:

#display("helmet_gps", [A GBU-31 in PRE, level, 18 km from Target 1: the steering line through the centre, the bracket and its caret, and TMR 0:45 under the bracket.], width: 100%)

- *a box* on the point. Outside the display's field it waits at the edge with an X over it. It shows when you look aside too;
- *a steering line* through the point; place the flight path marker on this line;
- *a bracket* right of the centre, with a caret beside it. The caret is the distance to the point; the bracket is the span of distances from which the bomb can be released;
- *under the bracket,* TMR with the time until the caret enters the bracket, and then IN RNG;
- *after the release,* TTI with the time until the last bomb arrives, in the time's row at the lower right.

With no point to aim at, the helmet shows the aiming mark of a falling bomb instead, and the bomb goes where that mark lies.

=== To release <ag-release>

Before releasing a bomb: ensure the jet is airborne with #ctl("gear_handle") up, at 600 KCAS or less, in a dive of 60° or less, upright and under positive g (@stores-checks).

+ *Set* #ctl("MASTER_ARM") *to ARM.*
+ *Press* #key("Next air-to-ground weapon") *until the helmet names the bomb.* #then[The master mode is air-to-surface. The SMS boxes the station.]
+ *Press* #key("GPS bomb PRE / VIS") *to choose PRE or VIS.*
+ *In VIS, designate the target* with the TFLIR laser (@tflir) or the ground radar (@radar-ag).
+ *Turn until the flight path marker is on the steering line.*
+ *Wait for IN RNG.*
+ *Check:* #ctl("gear_handle") is up, speed is at most 600 KCAS, and dive angle is at most 60°.
+ *Hold* #key("Release selected weapon") *until the bomb leaves.* #then[The bay doors open, the bomb leaves, and the doors shut. TTI counts down.] Hold the key to release the next bomb onto its own point.

=== Strafing <ag-strafe>

#warning[A steep strafing dive close to the ground can cause terrain impact before the jet can pull out. Set an early pull-out altitude and pull immediately when the break X appears in the helmet (@hmd-ground).]

+ *Select the gun in the air-to-surface master mode* using #key("Next air-to-ground weapon"). #then[The helmet shows an aiming mark for the gun, and the radar measures the distance to the ground along it (@radar-ag).]
+ *Roll into a dive and place the aiming mark on the target.*
+ *Hold* #key("Gun trigger"). #then[The gun fires and the round count falls from 180.]
+ *Pull out early.*

=== If a bomb does not release <ag-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [Release button does nothing.], [#ctl("MASTER_ARM") is at SAFE, or #ctl("gear_handle") is down.], [Set #ctl("MASTER_ARM") to ARM and raise #ctl("gear_handle").],
  [Release refused in flight.], [Speed above 600 KCAS, dive past 60°, inverted, or negative g.], [Slow to 600 KCAS or less, shallow the dive, and fly upright at positive g.],
  [No IN RNG cue.], [No target assigned (in VIS, none designated), or out of range.], [Designate a target or pick a PRE point, and fly down the steering line.],
  [Bomb hesitates after pressing release.], [The bay doors take about half a second to open.], [Hold #key("Release selected weapon") until the bomb leaves.],
)
