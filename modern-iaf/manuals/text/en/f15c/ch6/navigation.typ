#import "../src.typ": *

The jet finds its way with an inertial navigation set, a TACAN receiver and an ILS receiver. Israel's upgrade added satellite navigation#twz-f15d#hamichlol.

=== Inertial navigation

The inertial navigation set (#term("INS")) keeps the jet's position, heading and speed, and gives the attitude to the instruments, the #term("HUD") and the radar#to[page 1-73]. It must learn on the ground where level and north are: this is the alignment.

+ Hold the jet still.
+ Turn #row("INS") to GC, the full alignment, or to STOR. #then[STOR uses the heading kept from the last flight. It is quicker, and right only if the jet has not moved since#to[page 1-74].]
+ Wait until the alignment ends.
+ Turn the knob to NAV before taxiing.

The F-15C's own set takes about 9 minutes at GC and 3 at STOR#to[page 1-74]. The knob's words OFF, STOR and GC are read from a picture of the Baz's display#ufcd-src\; the other positions are inferred.

=== Steerpoints

The route's points are numbered from 1. Change the point with #key("Next waypoint") and #key("Previous waypoint"), with the keys under the up-front display's strip, or by its number (@ufc).

=== Choosing the steering

#row("BAZ_STEER_MODE") chooses what the HUD, the attitude indicator and the HSI steer to#to[pages 1-62 and 1-64]:

#facts(
  [NAV], [The steerpoint.],
  [TCN], [The TACAN station, on the course you set.],
  [ILS/NAV], [The runway's localizer and glideslope, with the range to the steerpoint.],
  [ILS/TCN], [The same, with the range to the TACAN station.],
)

=== TACAN

The TACAN gives the bearing and the distance to a ground station, up to about 300 miles at height#to[page 1-68].

+ Set the station's channel with #row("BAZ_TCN_CHAN"), and X or Y with #row("BAZ_TCN_XY").
+ Turn #row("BAZ_TCN_MODE") to T/R. #then[REC would give the bearing only.]
+ Turn #row("BAZ_STEER_MODE") to TCN. #then[The bearing pointer turns to the station; the HUD reads TCN and the range.]
+ Set the course with #row("BAZ_HSI_CRS") and fly the deviation bar to the middle.

=== ILS

The ILS brings the jet to the runway's centre line and down the glideslope#to[page 1-70].

+ Set the runway's frequency with #row("BAZ_ILS_FREQ"), 108.10 to 111.95~MHz.
+ Set the runway's heading with #row("BAZ_HSI_CRS").
+ Turn #row("BAZ_STEER_MODE") to ILS/NAV or ILS/TCN.
+ Lower the landing gear. #then[The HUD shows the upright bar for the localizer. Turn towards it.]
+ When GSUP or GSDN shows, get ready to descend. #then[On the slope the level bar appears.] Hold both bars on the nose. The approach itself is in @landing.

#display("hsi_ils", [The HSI on the localizer: the course arrow on the runway's heading, the deviation bar a little to the left.], width: 46%)

=== The backup heading and attitude

The attitude heading reference set (AHRS) gives the magnetic heading, and the attitude if the INS fails#to[page 1-67]. #row("BAZ_COMPASS_KNOB") stays at SLAVED: the gyro is then held to the magnetic heading. DG is for places where the magnetic field is no use, and COMP for a failed gyro. #row("BAZ_COMPASS_SW") at N is for the northern half of the earth#to[page 1-68].

#in-sim[
  - *Alignment.* About 9½ minutes at GC and 3 at STOR. #key("INS alignment") turns the knob one position.
  - *Position.* The satellites aid the INS, so its position does not drift. The up-front display can take the position from the INS alone, the TACAN or the air data too.
  - *Updates.* MENU 2's update pages show the difference between the kept position and a known point, and correct it.
  - *Landing data.* The ILS steering shows on the HUD with the landing gear down.
  - *Identification.* With an ILS steering mode the headset has the localizer's Morse letters every 10 seconds, within 18 NM of the runway, at the level of #row("RIC_ILS"); and the tuned TACAN station's every 30 seconds. The letters are the sim's own: the stations' are not public (inferred).
  - *TACAN to another aircraft.* A/A reads the distance to an aircraft whose set is 63 channels from yours#to[page 1-68]. The tanker answers channel 29Y, with its bearing too; the nearest jet of your flight answers 37Y, with the distance alone, and the bearing pointer then turns at 30° a second (the channels are the sim's own).
  - *#term("Not modelled").* The navigation keypad on the right console, which only moves.
]
