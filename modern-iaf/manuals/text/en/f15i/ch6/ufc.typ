#import "src.typ": *

The upfront controls (UFC) in each cockpit are the crew's main way into the avionics. A UFC has ten function buttons, six 20-character rows of display, four radio volume controls, two rotary switches, a 20-key keyboard, a brightness knob and an EMIS LMT button. Either UFC controls all the systems; each has its own processor, with a path to the other, so the loss of one unit or processor does not lose the control#to[section I, "Upfront controls (UFC)", page 1-60, figure 1-18].

The UFC controls the inertial navigation system (data entry and display), the TACAN, the autopilot's attitude hold, altitude hold, radar preset altitude and steering modes, terrain following, the IFF, the air-to-air interrogator (AAI), the UHF radios with the ADF and the KY-58, the ILS, the navigation FLIR, and the bias of the air-to-ground weapon delivery#to[section I, "Upfront controls (UFC)", page 1-60].

=== The keyboard

#grid-table((24%, 1fr), ([Key], [What it does]),
  [A/P], [Selects the autopilot format and couples the autopilot.],
  [MARK], [Marks the present position and selects the marked point for display.],
  [MENU], [MENU 1 on the first push, MENU 2 on the second, MENU 1 on the third.],
  [DATA], [DATA 1, DATA 2, DATA 1 on successive pushes.],
  [CLR], [First push removes the last character entered; second clears the scratchpad; third clears the display except the radio data (the top eight buttons recall the top four lines); fourth clears all six rows, and only MARK, A/P, DATA, MENU, I/P and EMIS LMT stay active.],
  [0 to 9, letters, dash, colon, decimal point], [Enter data in the scratchpad. A decimal point must be entered, except in a manual UHF frequency. SHF enables the upper-case functions of the next key pressed.],
  [I/P], [Starts the IFF's identification of position.],
  [G REC / M], [With the left or the right key, switches the guard receiver on or off, or changes between a preset channel and a manual frequency on that radio.],
  [VOL, R1 to R4], [Volume of the selected radio.],
  [EMIS LMT], [Limits the jet's emissions for passive operation: the terrain-following radar, if active, goes to its low-probability-of-intercept mode and the other emitters to standby. The light comes on at the first press; the second press restores most emitters, but the TACAN must be reselected, terrain following reset and the IFF modes selected again#to[section I, "Upfront controls (UFC)", page 1-61].],
  [BRT], [Brightness of the UFC's displays.],
  [Left and right rotary knobs], [Pressing the left knob chooses between UHF 1 and JTIDS; turning the knobs chooses the radio channel (1 to 20) and the guard transmitter of the radio.],
)

An entry that is invalid, or made with data in the scratchpad when one of the top eight buttons is pressed, makes the scratchpad flash. The UFC's built-in test has three levels: a basic self-test each time the unit comes out of off, an initiated test, and a continuous one that depends on the crew's observation. Each is desensitised so that a single glitch does not give a no-go#to[section I, "Upfront controls (UFC)", page 1-60].

=== The displays

The multifunction buttons are numbered 1 to 10: 1 to 5 down the left, 6 to 10 up the right, bottom to top#footnote[The flight manual's text prints "top to bottom" for the right column, while its figures and examples (button 10 steerpoint, button 7 clock) number it bottom to top.]. Buttons 5 and 6 are dedicated to the radios and their submenus. There are two data displays, two menu formats and nineteen submenus; the radio information stays on the top lines whatever is shown#to[section I, "UFC displays", page 1-62].

- *DATA 1.* Button 1 toggles the bearing and range to the steerpoint, then the time en route, then the time of arrival. Buttons 2, 3 and 4 show the calibrated, true and ground speed; 3 and 4 also set the true speed or the ground speed on the #term("HUD") and the EADI (an asterisk shows it is set). Button 7 shows the winds or the clock time; 8 and 9 the radar and the barometric altitude, and 8 also sets the radar altitude on the HUD. Button 10 shows the steerpoint: a number typed in the scratchpad and entered with button 10 changes it; with a blank scratchpad button 10 calls up the point data.
- *DATA 2.* The navigation data: for a chosen steer or target point, the fuel left on arrival at the present ground speed, the time of arrival or en route, the range and bearing and the time on target and command ground speed#to[section I, "Data 2 display", page 1-62, figure 1-18].
- *MENU 1 and MENU 2.* The menu formats of the submenus: the TACAN, the ILS, the IFF, the radios, the autopilot and the others (@navigation, @radios).

#grid(columns: (1fr, 1fr), column-gutter: 14pt,
  display("ufc_menu1", [The UFC's MENU 1.], width: 100%),
  display("ufc_menu2", [The UFC's MENU 2.], width: 100%),
)

#in-sim[
  - *Pages.* The UFC's six rows show the F-15E's pages (the F-15I's own LCD pages are not public#f15einfo): DATA 1 and 2, MENU 1 and 2 and their submenus. These include the present position source and its HUD titling, the four update submenus, TACAN and its program, IFF and its phasing program, navigation FLIR and its boresight, and point data with UTM and its program. Every button, key and knob is a click on the 3D UFC, and the sim's up-front keys stand for its keyboard.
  - *Points.* Their names follow the flight manual: route points 1A to 25A, the markpoints M1 to M5, and B the home base; DATA 2's buttons 1 and 3 step its two points.
  - *IFF.* Its submenu holds modes 1, 2, 3 and C, mode 5 on button 7, and up to 13 phases by time of day. The remote intercom panel's IFF switches (mode 4, its crypto, the master's EMERG, the reply light and the antenna) work; with EMERG the jet replies 7700.
  - *Radio keys.* #key("UHF 2 channel knob down"), #key("UFC SHF"), #key("UFC decimal point"), #key("UFC EMIS LMT"), #key("UFC GREC C/M, UHF 1") and #key("UFC GREC C/M, UHF 2"). The VOL and BRT knobs are clicks only: the upper half of a knob turns it up, the lower half down, a VOL knob's side its outer ring (R3, R4), which turns without sound.
  - *Delivery.* A/G DLVRY, on MENU 2's button 2, opens the air-to-ground delivery submenu: the modes on buttons 10 (CDIP), 9 (AUTO), 8 (DIRECT), 7 (MANUAL) and 3 (LADD), an asterisk on the one in use, and HUD RET on button 2: type the reticle's depression in mils, 0 to 260, and press it (@ag-weapons). The submenu's layout and the limit are inferred.
  - *Offset points:* on a point's page type the point and two digits (`2.01`) and press the first push button; give the range and bearing, or step with the fourth push button to the direction and distances.
]
