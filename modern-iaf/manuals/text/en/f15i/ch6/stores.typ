#import "src.typ": *

#to-line

=== The stations

The F-15E has two wing stations (2 and 8), each a pylon with two missile rails (2A and 2B, 8A and 8B), the centreline station (5), and on each conformal fuel tank six bomb racks, three on top and three in a row below, with two missile launchers in each tank's lower row for AIM-7 and AIM-120 (@aircraft-stations)#to[section I, "Aircraft", "Weapon systems"; the stations' figure in the flight manual's foldout section].

=== The armament panel

The armament panel on the main instrument panel holds the MASTER ARM switch (#row("MASTER_ARM")), the SELECT JETT knob with its button (#row("JETT_KNOB")) and the emergency jettison button (#row("EMER_JETT")); the armament safety switch is on the left console (OVERRIDE or SAFE)#to[section I, "Stores jettison systems", "Armament control panel", pages 1-163 to 1-165, figure 1-55].

=== Master arm

+ Set MASTER ARM to ARM, #key("Master arm"). #then[The gun cross shows in the #term("HUD"), 2° above the waterline#to[section I, "HUD symbols", figure 1-22].]

=== Jettison

All stores are jettisoned unarmed whatever the master arm switch says: pressing the emergency jettison button or the select jettison button (in COMBAT, A/A or A/G) first de-energises all arming solenoids#to[section I, "Stores jettison systems", page 1-163].

- *Emergency jettison.* #row("EMER_JETT") is on the centre of the front instrument panel, left of the #term("MPCD"), with a guard. Pressed, it jettisons at once all the pylons with cartridges installed (stations 2, 5 and 8), all stores on the conformal tanks' stations that are carried on cartridges, and all AIM-7 missiles. The button is hot whenever the jet has electrical power. To see that it is not stuck, look at the lip of the guard: only black shows when the button is normal; yellow under the black means it is stuck#to[section I, "Stores jettison systems", "Emergency jettison button", page 1-164]. In the sim: #key("Emergency jettison").
- *Selective jettison.* The SELECT JETT knob has OFF (the button has no power), COMBAT, A/A, A/G, ALTN REL, MAN RET and MAN FF; ALTN REL is for nuclear weapons, MAN RET and MAN FF are in the avionics manual. In *COMBAT* the first press of the button jettisons what is assigned to the CBT 1 program, the second what is assigned to CBT 2. In *A/A* the A/A selective jettison format opens on the display: select each weapon to be jettisoned on it, then press the button. In *A/G* the display shows the stations: choose the station and STORE, RACK or PYLON, then press the button#to[section I, "Select jettison knob/button", pages 1-164 to 1-166, figures 1-55 to 1-57].
- *Programming combat jettison.* Open the ARMT format and then CBT JETT. Press 1 for the CBT 1 program, select a station with the top five buttons and STORE, RACK or PYLON on the left side (STORE is boxed when the format opens), then ENTER. Repeat with 2 for CBT 2. With the knob at COMBAT, CBT 1 and CBT 2 are boxed. Opening the format resets the first press to CBT 1#to[section I, "Programming combat jettison", pages 1-164 to 1-166, figure 1-55].
- *Armament safety switch.* OVERRIDE bypasses the gear handle's interlock for armament checks on the ground. It is held by a solenoid until electrical power is removed, the gear handle is placed up, or the switch is set to SAFE#to[section I, "Armament safety switch"].

=== The weapons' own pages

The programmable armament control set (PACS) is described in TO 1F-15E-34-1-1, which is not public, as are the ARMT format's other pages and the stores inventory: open.

#in-sim[
  - The MASTER ARM switch works (#row("MASTER_ARM")), and so does the emergency jettison button (#row("EMER_JETT"), the sim's #key("Emergency jettison")). The SELECT JETT knob moves only: selective jettison is not built for this jet (#row("JETT_KNOB")).
  - #row("ARMT_SAFETY_ORIDE") at OVERRIDE lets the weapons fire and release with the gear handle down; it drops to SAFE when the gear handle goes up or the power goes off.
  - The jet's loads are the sim's records: Python 5 or AIM-9L two to a wing pylon, the GBU-31 and its BLU-109 version, GBU-28, GBU-39, SPICE 1000, the AIM-120, the AIM-7M on the conformal stations and the gun of 500 rounds; the stores screen before the flight refuses a load the jet cannot use (#other("game", "loadout")).
  - The ARMT format (@displays) shows each station's store and count by its button, the conformal tanks' stations in a column at each side, the selected weapon boxed with its count and status (RDY with the master arm on), the gun's rounds and the chaff and flares left; a store's button selects its station. Its layout is inferred: the real format is in the avionics manual.
  - #term("Not modelled"): the CBT JETT programs, the stations' inventory pages, selective jettison in all modes, and the cartridge release of pylons and racks. #nig
]
