#import "src.typ": *

The #jet.short has an electro-optical targeting sensor built in under its nose: an infrared camera with a laser#wiki[Avionics] (known as TFLIR on the display). The real format works the infrared camera, which identifies and designates targets#ife\; its details are open.

=== The format <tflir-format>

The TFLIR format of the #term("PCD") shows:

- the camera's infrared picture in a square, black and white: hot shows white. Before the camera runs the square reads NO VIDEO;
- a cross fixed at the picture's centre: the line of sight, and the place of the laser's spot;
- top left, Z and the zoom step; top right, the track (AREA, a held ground point; INR, the line of sight while you move it; POINT, a followed vehicle) and WIDE or NARO, the field of view;
- bottom left, LSR SAFE, or LSR FIRE in yellow while the laser fires;
- bottom right, the distance to the point under the cross;
- down the right edge, five legends to click: Z+ and Z- (the zoom), WIDE or NARO (the field of view), LSR (the laser) and CZ (your movements of the camera removed).

#display("tflir", [The TFLIR at zoom 4 with the laser firing: the cross on the ground, its distance at the lower right.], width: 60%)

=== To use it <tflir-use>

+ *Press* #key("FLIR page"). #then[The TFLIR format comes to a portal and the camera's picture runs.] With TFLIR already on a portal, as when the display starts, its picture runs. A click on the picture, or TFLIR picked on a portal (@pcd-choose), starts it too. The key also puts the display's cursor on the portal with TFLIR, and the cursor keys then move the camera. With the display's cursor on the portal with SRCH they move the radar's cursor (inferred).
+ *Move the line of sight* with #key("Slew EO sensor / radar cursor up"), #key("Slew EO sensor / radar cursor down"), #key("Slew EO sensor / radar cursor left") and #key("Slew EO sensor / radar cursor right"). #then[The picture moves under the cross. With the keys free the camera stays on the same ground while the jet moves.]
+ *Zoom* with #key("Zoom in (equals key)") and #key("Zoom out (minus key)"), Z+ and Z- on the format, or ZOOM IN and ZOOM OUT on the portal's control page (@pcd-cntl). #then[Z shows the step.]
+ *Change the field of view* with WIDE or NARO on the format, or WIDE or SPOT on the control page. #then[The legend at the top right changes.]
+ *Fire the laser* with #key("Laser designator"). #then[The legend reads LSR FIRE.] The point under the cross is now the aim of a bomb in VIS (@ag-weapons).
+ *Stop the laser* by pressing #key("Laser designator") again. #then[The legend returns to LSR SAFE.]

#in-sim[
  - The format's legends and the control page's (@pcd-cntl) work the same camera.
  - #key("Weapon page full screen") shows the camera's picture over the whole screen while the camera runs; the key again brings the cockpit back.
  - The picture shows heat, the same by night as by day: water is colder than the land by day and warmer by night, and vehicles and aircraft show warm. With the Settings' volumetric clouds, a cloud hides what is behind it.
  - #term("Not modelled"): the polarity and a television picture.
]

=== If the TFLIR shows no video <tflir-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [NO VIDEO in the square.], [The camera has not been activated yet.], [Press #key("FLIR page") or click inside the TFLIR square.],
  [The cursor keys move the radar.], [The TFLIR camera is off, or the radar has priority.], [Activate TFLIR with #key("FLIR page") and focus its portal.],
  [LSR SAFE stays on.], [The laser is off.], [Press #key("Laser designator") to arm and fire it.],
)
