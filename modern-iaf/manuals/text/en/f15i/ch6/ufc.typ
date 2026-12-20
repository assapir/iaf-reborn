#import "src.typ": *

#to-line

The upfront controls (UFC) in each cockpit are the crew's main way into the avionics. A UFC has ten function buttons, six 20-character rows of display, four radio volume controls, two rotary switches, a 20-key keyboard, a brightness knob and an EMIS LMT button. Either UFC controls all the systems; each has its own processor, with a path to the other, so the loss of one unit or processor does not lose the control#to[section I, "Upfront controls (UFC)", page 1-60, figure 1-18].

The UFC controls the inertial navigation system (data entry and display), the TACAN, the autopilot's attitude hold, altitude hold, radar preset altitude and steering modes, terrain following, the IFF, the air-to-air interrogator (AAI), the UHF radios with the ADF and the KY-58, the ILS, the navigation FLIR, and the bias of the air-to-ground weapon delivery#to[section I, "Upfront controls (UFC)", page 1-60].

=== The keyboard

#table(columns: (24%, 1fr), table.header[*Key*][*What it does*],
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

The multifunction buttons are numbered 1 to 10: 1 to 5 down the left, 6 to 10 down the right. Buttons 5 and 6 are dedicated to the radios and their submenus. There are two data displays, two menu formats and nineteen submenus; the radio information stays on the top lines whatever is shown#to[section I, "UFC displays", page 1-62].

- *DATA 1.* Button 1 toggles the bearing and range to the steerpoint, then the time en route, then the time of arrival. Buttons 2, 3 and 4 show the calibrated, true and ground speed; 3 and 4 also set the true speed or the ground speed on the #term("HUD") and the EADI (an asterisk shows it is set). Button 7 shows the winds or the clock time; 8 and 9 the radar and the barometric altitude, and 8 also sets the radar altitude on the HUD. Button 10 shows the steerpoint: a number typed in the scratchpad and entered with button 10 changes it; with a blank scratchpad button 10 calls up the point data.
- *DATA 2.* The navigation data: for a chosen steer or target point, the fuel left on arrival at the present ground speed, the time of arrival or en route, the range and bearing and the time on target and command ground speed#to[section I, "Data 2 display", page 1-62, figure 1-18].
- *MENU 1 and MENU 2.* The menu formats of the submenus: the TACAN, the ILS, the IFF, the radios, the autopilot and the others (@navigation, @radios).

#in-sim[
  - The UFC's six rows are drawn in the 3D cockpit, lit and blank: the F-15I's LCD pages are not public (the Israeli jet has "a more modern LCD display" in place of the F-15E's#f15einfo), and none of the F-15E's is built. #nig
  - The sim's own up-front keys (ICP 1 to 0, ENTR, RCL) were built for the F-16’s panel and have no button here. #term("Not modelled"): every key, button and knob above, the scratchpad, and the submenus.
]
