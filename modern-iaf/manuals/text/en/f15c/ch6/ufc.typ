#import "../src.typ": *

The up-front control display (#term("UFCD")) is the colour display under the #term("HUD"). The radios, the steerpoints, the TACAN, the ILS and the identification are set here. Its maker, Astronautics, shows one page of it, the radios'#ufcd-src\; every other page in the sim is inferred.

=== The glass

- *The tabs* on the top edge name the groups of pages: DATA 1, DATA 2, MENU 1, MENU 2 and COMM. A key over each tab opens it.
- *Ten options*, five down each side, each with its key. A frame round an option shows that it is on.
- *The boxes* of the two radios: UHF 1 in blue on the left, UHF 2 in red on the right. 07/ is the preset channel, M/ a frequency set by hand, G/ the guard channel.
- *The scratchpad*, in amber, holds what you type.
- *The strip* at the foot always shows the flight: speed, Mach, heading and altitude; the steerpoint, its bearing, range and time; the source of the position, the clock, the fuel and the wind.

#display("ufcd_data1", [The up-front display on DATA 1: the tabs, the options with their keys, the boxes of the two radios, and the strip at the foot.], width: 46%)

=== Entering a value

+ Open the page.
+ Type the value on the keypad. #then[It shows in the scratchpad.]
+ Press the key beside the option. #then[The option takes the value and the scratchpad empties. A value it cannot take stays in the scratchpad.]

CLR removes the last character; pressed again, it clears the scratchpad. The cursor key steps from option to option, and ENT presses the one at the cursor. LNG types a letter: press it, then 2 for N, 4 for W, 5 for A, 6 for E, 7 for R, 8 for S or 9 for B. A minus sign has its own key.

#display("ufcd_typed", [251.3 typed: the value waits in the scratchpad under the boxes of the radios.], width: 46%)

=== The pages

#facts(
  [DATA 1], [The steerpoint and the way to it; the calibrated, true and ground speeds; the altitude; the wind or the time. Type a steerpoint's number and press its option to steer to it. With an empty scratchpad the same key opens the steerpoint's own page.],
  [DATA 2], [Two points ahead: the fuel left over each, the time of arrival, and the ground speed that makes a set time.],
  [MENU 1], [The TACAN's channel, the transponder's modes and the interrogator's code. An option opens its page.],
  [MENU 2], [Secure voice, the ILS frequency, the source of the position, the position updates, and both radios together.],
  [COMM], [The radios (@radios).],
)

#display("ufcd_menu1", [MENU 1: the TACAN channel, the transponder and the interrogator.], width: 46%)

=== The keys and knobs of the frame

#facts(
  [#row("BAZ_UFCD_MSN")], [Opens the page of the selected steerpoint.],
  [#row("BAZ_UFCD_COM")], [Opens UHF 1's page. Pressed there, UHF 2's.],
  [#row("BAZ_UFCD_BOTTOM0")], [Steps the time in the strip: over the point, to go, of arrival.],
  [#row("BAZ_UFCD_BOTTOM1"), #row("BAZ_UFCD_BOTTOM2")], [The previous and the next steerpoint.],
  [#row("BAZ_UFCD_K1"), #row("BAZ_UFCD_K2")], [UHF 1's channel and volume.],
  [#row("BAZ_UFCD_K3"), #row("BAZ_UFCD_K4")], [UHF 2's channel and volume.],
  [#row("BAZ_UFCD_BRT"), #row("BAZ_UFCD_ROCKER_1")], [The brightness.],
  [#row("PWR_UFCD")], [The display's power.],
  [#row("BAZ_UFCD_DSPLY")], [The picture off and on.],
)

#in-sim[
  - *Keys.* The digits are #key("ICP 1 (T-ILS)") to #key("ICP 0 (M-SEL)"), the point #key("UFC decimal point"), CLR #key("ICP RCL (clear); F-15I UFC: CLR"). #key("ICP ENTR; F-15I UFC: then a digit presses that option button") and then a digit presses an option. #key("DED back to CNI (DCS RTN); F-15I UFC: DATA") opens DATA 1 and DATA 2 in turn, #key("ICP LIST; F-15I UFC: MENU") MENU 1 and MENU 2. #key("ICP COM1 (UHF); F-15I UFC: UHF 1") and #key("ICP COM2 (VHF); F-15I UFC: UHF 2") open a radio's page, or tune that radio to a typed channel or frequency.
  - *By mouse only.* The tabs, the cursor, ENT, MSN, COM, the minus key and the knobs. So are the radar, radio, IFF, TACAN and ILS panels, beyond the keys this chapter names.
  - *Markpoints.* #key("DED field up (DCS up); F-15I UFC: MARK") stores the place the jet is over as a point, 26 to 30. Type its number to steer to it.
  - *#term("Not modelled").* The two right keys under the glass, #row("BAZ_UFCD_ROCKER_2") and #row("BAZ_UFCD_ROCKER_3") only move: no public source gives their use.
]
