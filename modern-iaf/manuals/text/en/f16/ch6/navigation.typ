#import "src.typ": *

#layout-head

=== The INS

The #term("INS") gives the jet its position, heading and attitude. It must align before it can navigate: the full alignment at NORM takes about 8 minutes, the stored-heading alignment (#term("STOR HDG")) about 90 seconds#dcs["INS alignment", page 169]. Then #row("INS") goes to NAV. The steps are in @cold-start.

#in-sim[
  - While it aligns #then[the #term("HUD") shows ALIGN; the #term("DED")'s INS page (LIST, 6) counts its status down from 99 to 10 and then shows RDY; ALIGN flashes.]
  - Until the INS navigates, the HUD, the EHSI and the DED show no steerpoint, and the NAV page reads LOW.
  - The INS does not drift, so #row("gps-switch") moves only: the GPS has no error to correct.
]

=== Steerpoints

The route is a list of steerpoints. The current one is on the DED's main page, on the HUD (a diamond, with its bearing, distance and time) and on the HSD (@mfd).

+ Step the steerpoint: #key("Next waypoint") or #key("Previous waypoint"), or the #term("ICP")'s rocker on the main page (@ufc). #then[The HUD's diamond and the HSD's filled steerpoint move to it.]
+ Edit one: the STPT page; type the latitude, longitude, elevation and time, each with ENTR.
+ Mark a place: the MARK page, ENTR. #then[It becomes steerpoint 26; the next marks take 27 to 30. The HSD draws each as an X.] Pick a markpoint on the STPT page to steer to it.

The autopilot's steering follows the route's steerpoints only.

=== TACAN and the EHSI

The TACAN gives the bearing and distance to a ground station. Set its channel and band on the T-ILS page. The EHSI, the compass display low on the centre panel, steers to the steerpoint or to the TACAN station: press #row("EHSI_button") (#key("EHSI mode NAV / TCN")) to step its mode. A station is received within the line of sight.

=== ILS

With the gear down the HUD shows the ILS's two needles, the localizer and the glide slope, for the runway. The approach is in @landing.

#in-sim[#row("ils-vol-knob") at OFF #sym.arrow.r *the ILS needles go from the HUD and the ADI*; #row("tacan-vol-knob") at OFF #sym.arrow.r *the EHSI's TACAN bearing and distance go*#fm[figure 1-79, page 1-190]. With the TACAN at A/A TR the T-ILS page and the EHSI read the distance to the tanker (channel 29Y, with its bearing) or to the nearest jet of the flight (37Y, the distance alone); the channels are the sim's own. Turned up, each knob sets the level of its station's Morse letters in the headset: the localizer's every 10 seconds within 18 NM of the runway, the TACAN's every 30 seconds (the letters are inferred). #term("Not modelled"): the ILS's own frequencies (the ILS serves the runway at any frequency), marker beacons, the INS's position error and its updates.]

=== If something goes wrong <nav-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [No steerpoint shows on the HUD, EHSI or DED.], [The #row("INS") is still aligning, or not set to NAV.], [Wait for ALIGN to flash, then turn #row("INS") to NAV (@cold-start).],
  [No ILS needles on the HUD.], [Gear up, another master mode, or #row("ils-vol-knob") at OFF.], [Lower the gear, select Navigation mode and turn the ILS knob on.],
  [No TACAN bearing or distance on the EHSI.], [Out of line of sight, wrong channel/band, or #row("tacan-vol-knob") at OFF.], [Check the channel and band on the T-ILS page and turn the TACAN knob on.],
)
