#import "../src.typ": *

The radar finds other aircraft and shows them on the radar scope, the #term("VSD") at the upper left of the panel. The scope is the F-15C's own; the upgrade kept it#twz-cockpit. The flight manual leaves the radar to another book#to[page 1-81], so the picture and the numbers below are the sim's.

=== Switching on

+ Turn #row("RADAR") past STBY to OPR. #then[The scope shows STBY on the ground. In the air the radar starts to search.]
+ Set the picture with #row("BAZ_VSD_BRT"), #row("BAZ_VSD_CONT") and #row("BAZ_VSD_SYM").

The radar does not transmit with the wheels on the ground.

=== The picture

The scope is a map of the air ahead. The jet is at the bottom edge. Left and right are the bearing, 60° to each side; up is the range.

#facts(
  [Upper right corner], [The range at the top edge, in nautical miles.],
  [Lower left corner], [The number of bars the antenna scans, then HI, the high pulse rate.],
  [Middle of the foot], [The mode: RWS, TWS, and in close combat SS, VERT, SLEW or BST. STT is a single target tracked.],
  [Foot, left and right], [G: the ground speed. T: the true airspeed.],
  [Left edge], [The lowest and the highest altitude the scan covers at the cursor, in thousands of feet, and a caret for the antenna's elevation.],
  [Bottom edge], [A caret for the antenna's bearing. Two ticks mark the scan's sides.],
  [Long broken line], [The horizon.],
  [Two short upright bars], [The cursor.],
  [Small bar], [A contact in search. Older hits are dimmer.],
  [Filled square with a line], [A contact that is tracked. The line is its heading.],
  [Hollow square with a line], [The target you chose.],
  [Triangle with a number], [The steerpoint.],
  [Circle; diamond], [An answer to the interrogator: a friend; unknown (@radios).],
  [Dashed line], [A jammer at that bearing, with no range.],
)

#display("vsd_rws", [The scope in RWS at 20~NM: two contacts, the nearer one straight ahead.], width: 50%)

=== Search

#row("BAZ_RDR_MODE") selects the search mode, and so does #key("Radar submode / ACM pattern").

- *RWS, range while search,* sees farthest: about 73~NM against a fighter.
- *TWS, track while scan,* keeps a track on each contact while it searches, to about 40~NM against a fighter. It has three scans: 25° to each side with 3 bars, 10° with 4, and 60° with 2.
- *VSR, velocity search,* shows closing speed in place of range. The legend stays RWS; the number at the upper right becomes the closing speed at the top edge, in knots.

#display("vsd_tws", [TWS at 40~NM: the contact is a filled square, its track kept.], width: 50%)

The rest of the radar panel shapes the search:

#facts(
  [#row("BAZ_RDR_RANGE")], [10, 20, 40, 80 or 160~NM; 80~NM at most in TWS. #key("Radar range up"), #key("Radar range down").],
  [#row("BAZ_RDR_AZ")], [10°, 30° or 60° to each side. #key("Radar scan width (A6 / A3 / A1)").],
  [#row("BAZ_RDR_EL")], [1, 2 or 4 bars. #key("Radar scan bars (B4 / B1 / B2)").],
  [#row("BAZ_RDR_FRAME")], [How many older hits stay on the scope.],
)
A narrow scan comes back to a contact sooner. In TWS the two scan knobs step the three scans.

=== Taking a target

+ Move the cursor onto the contact.
+ Turn the antenna up or down if the contact fades: the altitudes on the left edge must cover its height.
+ Press #key("Radar: bug / lock (TMS up)"). #then[The contact becomes a hollow square; the scan follows it.]
+ Press it again. #then[STT: the radar tracks this target alone. The LOCK/SHOOT lights are steady in the air-to-air master mode. The top line shows its speed, aspect and heading; its altitude is at the left; the closing speed is beside its range at the right.]
+ To let go, press #key("Radar: drop bug / lock (TMS down)").

#display("vsd_stt", [STT on a target 6~NM ahead: its speed, aspect and heading on the top line, its altitude at the left, the closing speed at the right.], width: 50%)

=== Close combat

The close-combat scans lock the first aircraft they meet, inside 10~NM. The scope shows nothing until then. Reach them with #key("Cycle radar mode"), then step the scan with #key("Radar submode / ACM pattern").

#facts(
  [SS], [30° wide and 20° high, ahead of the jet.],
  [VERT], [10° wide, from 5° below the nose to 55° above it: for a target above you in a turn.],
  [SLEW], [60° wide and 20° high, moved with the cursor and the antenna switch.],
  [BST], [Straight ahead, for the aircraft under the gun cross. #key("Radar boresight (hold)") gives it at once.],
)

#in-sim[
  - *Keys.* #key("Radar to standby") stops the transmitter, and the scope reads STBY. #key("Radar override: stop radiating") stops it too, and the scope reads NO RAD.
  - *Air-to-ground.* #key("Radar air / ground") takes the radar away from the air: the scope shows A/G and no contacts. Press it again to come back. No source shows a ground map in the Baz.
  - *Figures.* The range against a fighter is the sim's for the F-15C's first radar. The scans of TWS and of close combat, and the drawing of the scope, are inferred from the F-15E's.
  - *#term("Not modelled").* #row("BAZ_RDR_SPL") and #row("BAZ_RDR_CONTR") only move: no public source gives their use.
]
