#import "src.typ": *

The front cockpit has two monochrome multipurpose displays (#term("MPD")) and one multipurpose colour display (#term("MPCD")); the rear cockpit has two MPDs and two MPCDs. Each has twenty buttons round its frame, numbered counterclockwise from the upper button on the left side to the left button on the top edge, a power rocker switch, a brightness switch, a contrast switch and a built-in-test (#term("BIT")) ball that rolls white when the unit has failed#to[section I, "Multipurpose display / multipurpose color display (MPD/MPCD)", pages 1-83 and 1-84, figure 1-24]. A legend beside each button names what it does on the format shown. The content of the formats is software programmable#to[section I, "Multipurpose display / multipurpose color display (MPD/MPCD)", page 1-83].

=== Switching on

+ Turn the display's power rocker switch on. #then[The display comes up at 50~% brightness, showing the format it showed at shutdown, with its menu button (M or M2) in the lower right corner.]
+ Set the brightness with the brightness rocker, whose backlit arrows show the direction, and the raster contrast with the contrast rocker, which springs back to the centre#to[section I, "Multipurpose display / multipurpose color display (MPD/MPCD)", figure 1-24].

After a short power interruption in flight the displays return by themselves; the power switch is not set again. The default brightness follows the DAY / NIGHT switch of the interior lights panel#to[section I, "Power up operation"].

=== The menu formats

The lower right button, always labelled M or M2, opens the menu and then alternates between the two menu formats. Any format may be shown on any display, except the air-to-ground radar, which a colour display does not offer#to[section I, "Menu display", page 1-83].

#grid-table((24%, 1fr), ([Menu], [Legends]),
  [Menu 1], [ADI, ARMT (the armament format), HSI, TF (terrain following), TSD (the tactical situation display), PROG (display sequence and master mode program), the master mode legend (NAV, A/A, A/G or INST), WPN 1 and WPN 2 (video weapon formats, offered when a video weapon is loaded), VTRS (the video tape recording system), M2, TGT IR (the LANTIRN targeting FLIR), TEWS, A/G RDR (air-to-ground radar, monochrome MPD only), A/A RDR (air-to-air radar), #term("OWS") (button 16, as the recording figure shows it), #term("HUD") (repeater), ENG (engine display), EVENT (marks the flight recorder), and BIT.],
  [Menu 2], [PROG, the master mode legend, M, and DTM (the data transfer module).],
)

The radar's air-to-air and air-to-ground formats sit on Menu 1's buttons 15 and 14#to[section I, "Menu display", page 1-84; the radar formats themselves are in TO 1F-15E-34-1-1].

=== Display rotation and master modes

Each display can be set to give the crew hands-on access to up to three formats. Open the menu, press PROG (it is boxed), then select the formats in the order wanted; the boxed sequence number shows in the middle of the screen with the format's name to its left. The castle switch then scrolls the formats of the display it points to; its first aft move shows the first of the sequence#to[section I, "Display sequence programming", figure 1-25, figure 1-26].

A format can also be tied to a master mode: select PROG, then the master mode's button, then the format; a format cannot be assigned to a master mode before it is on a display. Each master mode goes to one format at a time; the displays on the sides can be assigned three master modes. The front and rear cockpits program their displays independently#to[section I, "Master mode programming", figure 1-27, page 1-85].

The instrument master mode calls up in one step the air-to-air radar on the left MPD, the ADI on the MPCD and the HSI on the right MPD#to[section I, "Instrument master mode", pages 1-85 and 1-86]. The ADI and the HSI are described with the instruments (@instruments).

=== Take command

Each cockpit can take command of a display from the other, never give it. The front cockpit may command one display; the rear, two (one each side). The formats that can be taken are TSD, the air-to-air radar, the air-to-ground radar, TGT IR, WPN 1, WPN 2, the #term("HUD") and the armament display. Press and release the stick's castle switch, then within two seconds move it toward the display or the HUD that shows the format; vertical bars at the foot of the format show that the command is taken#to[section I, "Take command operation", page 1-86].

=== When the central computer fails

The displays then fall back: in the front cockpit the left MPD shows the air-to-air radar (the air-to-ground format may be chosen), the MPCD the ADI and the right MPD the TEWS; the HUD shows a backup format#to[section I, "Central computer (CC)", page 1-42] (@avionics-core, @emergency-air-data).

=== Video tape recording

The video tape recorder set (VTRS) records the HUD, the targeting FLIR and the weapon videos. The stick's gun trigger starts the camera video at its first detent, and the weapon release button, pressed with the VTRS selected, enables the programmed recording#to[section I, "Control stick", figure 1-13 sheet 2, page 1-45; section I, "Video tape recorder set (VTRS)", page 1-146].

#grid(columns: (1fr, 1fr), column-gutter: 14pt,
  display("menu1", [MENU 1 on the right MPD.], width: 100%),
  display("tsd", [The TSD: the map round the jet, with the wingman.], width: 100%),
)

#grid(columns: (1fr, 1fr), column-gutter: 14pt,
  display("eng", [The ENG format.], width: 100%),
  display("ows", [The OWS format with two stored overloads.], width: 100%),
)

#grid(columns: (1fr, 1fr), column-gutter: 14pt,
  display("bit", [The BIT format during the automatic test.], width: 100%),
  display("vtrs", [The VTRS format with two displays picked.], width: 100%),
)

#in-sim[
  - *Displays.* The two MPDs and the MPCD come on with their power rocker switches (#row("PWR_MPD_L"), #row("PWR_MPCD"), #row("PWR_MPD_R")) and draw the F-15E's formats (the F-15I's own are not public). MENU 1 and MENU 2, PROG with its sequences and master modes, the instrument master mode and the castle switch's rotation and take command work as above; command of the air-to-ground radar is refused with the radar in an air-to-air mode or within 15 seconds of release. The places on MENU 1 and MENU 2 are the flight manual's figures; the default programs are the sim's own (inferred).
  - *Cautions.* They show on the right MPD and move with MASTER CAUTION and the castle switch (@warnings). On the emergency generator alone only the front MPCD is lit, in the ADI (@electrical).
  - *Formats.* The sim draws the air-to-air radar and the air-to-ground radar (@radar), the TSD, the ADI and the HSI (@instruments), ARMT (@stores), TEWS (@ew), TF and TGT IR (@pods), and ENG, OWS, BIT, VTRS, DTM and the HUD repeater below. Their layouts are inferred where the avionics manual holds them. EVENT draws no format: it marks the flight recorder. OWS is on MENU 1's button 16, as the recording figure shows it; DTM stays on MENU 2.
  - *ENG* (@fig-d-eng) shows each engine's rpm, turbine temperature, fuel flow, nozzle position and oil pressure; a value out of its range shows the limit, boxed. ATDP TEST (button 20) is offered on the ground at taxi speed#to[section I, "MPD/MPCD engine display", page 1-8A, figure 1-4].
  - *OWS* (@fig-d-ows) lists the stored overloads: the flight's worst, the latest, then each one in turn, with the load (ACC, g × 10), the percent overload (OVL) and a severity code under the component. CLR (button 15) clears it on the ground#to[section I, "Overload warning system", page 1-36, figure 1-10].
  - *BIT* (@fig-d-bit) starts a system's test from its button and the automatic test from AUTO; STOP ends them. The upper window lists the systems in test, the lower the failed ones; DETAIL shows the flight controls', the pods' and the terrain following radar's status#to[section I, "Built-in test (BIT) system", pages 1-39 to 1-42, figure 1-12].
  - *VTRS* (@fig-d-vtrs) picks up to two displays to record, numbered by priority, and OFF, STBY (recording from the weapon release), RUN (recording now) and AUTO (the HUD with the gun and a radar target within 10 nautical miles, or after an air-to-air missile launch). RCD beside a format's button records that display alone; the clock time beside the button shows it recording#to[section I, "Video tape recorder set (VTRS)", pages 1-132 to 1-136, figure 1-48].
  - *DTM* loads the flight's data (LOAD) and clears the central computer's buffer (CLR); the HUD format repeats the HUD's symbols.
  - WPN 1 and WPN 2 are not offered: none of the sim's stores for the #jet.short is a video weapon.
  - *Rockers.* BRT and CONT under each MPD set its brightness and contrast. The VTRS panel's RECORD switch, RESET, RCD and EOT lights and minutes counter work.
  - *The fallback.* With the central computer failed the left MPD has only the radar formats, the MPCD the ADI and the right MPD the TEWS, without the menu formats; the cautions show on the radar's display. The castle switch steps the left MPD to the air-to-ground radar, and aft the MPCD to the TSD (inferred). An AIM-120 does not launch. The displays from before come back with the computer.
  - #term("Not modelled"): the rear cockpit's displays and its take command, and the BIT balls.
]
