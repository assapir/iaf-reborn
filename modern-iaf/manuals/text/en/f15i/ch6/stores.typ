#import "src.typ": *

=== The stations

The F-15E has two wing stations (2 and 8), each a pylon with two missile rails (2A and 2B, 8A and 8B), the centreline station (5), and on each conformal fuel tank six bomb racks, three on top and three in a row below, with two missile launchers in each tank's lower row for AIM-7 and AIM-120 (@aircraft-stations)#to[section I, "Aircraft", "Weapon systems"; the stations' figure in the flight manual's foldout section].

=== The armament panel

The armament panel on the main instrument panel holds the MASTER ARM switch (#row("MASTER_ARM")), the SELECT JETT knob with its button (#row("JETT_KNOB")) and the emergency jettison button (#row("EMER_JETT")); the armament safety switch is on the left console (#row("ARMT_SAFETY_ORIDE"), OVERRIDE or SAFE)#to[section I, "Stores jettison systems", "Armament control panel", pages 1-163 to 1-165, figure 1-55].

=== Master arm

+ Set MASTER ARM to ARM, #key("Master arm"). #then[The gun cross shows in the #term("HUD"), 2° above the waterline#to[section I, "HUD symbols", figure 1-22].]

=== Jettison

All stores are jettisoned unarmed whatever the master arm switch says: pressing the emergency jettison button or the select jettison button (in COMBAT, A/A or A/G) first de-energises all arming solenoids#to[section I, "Stores jettison systems", page 1-163].

- *Emergency jettison.* #row("EMER_JETT") is on the centre of the front instrument panel, left of the #term("MPCD"), with a guard. Pressed, it jettisons at once all the pylons with cartridges installed (stations 2, 5 and 8), all stores on the conformal tanks' stations that are carried on cartridges, and all AIM-7 missiles. The button is hot whenever the jet has electrical power. To see that it is not stuck, look at the lip of the guard: only black shows when the button is normal; yellow under the black means it is stuck#to[section I, "Stores jettison systems", "Emergency jettison button", page 1-164]. In the sim: #key("Emergency jettison").
- *Selective jettison.* The SELECT JETT knob has OFF (the button has no power), COMBAT, A/A, A/G, ALTN REL, MAN RET and MAN FF; ALTN REL is for nuclear weapons, MAN RET and MAN FF are in the avionics manual. In *COMBAT* the first press of the button jettisons what is assigned to the CBT 1 program, the second what is assigned to CBT 2. In *A/A* the A/A selective jettison format opens on the display: select each weapon to be jettisoned on it, one at a time, then press the button. In *A/G* the display shows the stations: choose the station and STORE, RACK or PYLON, then press the button; the conformal tanks' stations leave first and the wing station of the same side 65 milliseconds later#to[section I, "Select jettison knob/button", pages 1-164 to 1-167, figures 1-55 to 1-57].
- *Programming combat jettison.* Open the ARMT format and then CBT JETT. Press 1 for the CBT 1 program, select stations with the top five buttons and STORE, RACK or PYLON on the left side (STORE is boxed), then ENTER. Repeat with 2 for CBT 2. With the knob at COMBAT, CBT 1 and CBT 2 are boxed. Selecting the format again resets the first press to CBT 1#to[section I, "Programming combat jettison", pages 1-164 to 1-166, figure 1-55].
- *Armament safety switch.* OVERRIDE bypasses the gear handle's interlock for armament checks on the ground. It is held by a solenoid until electrical power is removed, the gear handle is placed up, or the switch is set to SAFE#to[section I, "Armament safety switch"].

=== The weapons' own pages

The programmable armament control set (PACS) is described in TO 1F-15E-34-1-1, which is not public, as are the ARMT format's other pages and the stores inventory: open.

#display("armt", [The ARMT format: each station's store and count beside its button, the selected weapon boxed, the gun's rounds and the decoys left.], width: 46%)

#in-sim[
  - *Panel.* The MASTER ARM switch works (#row("MASTER_ARM")), and so does the emergency jettison button (#row("EMER_JETT"), the sim's #key("Emergency jettison")).
  - *Selective jettison.* Turn the SELECT JETT knob (#row("JETT_KNOB"): click it, or #key("SELECT JETT knob clockwise") and #key("SELECT JETT knob back")) and press its button with #key("JETT button: selective jettison"). The landing gear handle down stops it, unless the armament safety switch is at OVERRIDE; the master arm switch has no effect. The pods stay on the jet.
  - *Combat jettison.* CBT JETT is the push button at the lower left of the ARMT format (its place is inferred). The five top buttons are the left wing, the left conformal tank, the centreline, the right conformal tank and the right wing (inferred). The programs are empty at the start of each flight, ENTER on the display and the up-front control's ENTR both store one, and a third press at COMBAT does nothing.
  - PYLON takes the wing pylon with its rails and their missiles; RACK takes the store and its rack; STORE takes the store alone (inferred). A/G leaves the air-to-air missiles on the jet.
  - *A/A.* A/A JETTISON lists each conformal tank's AIM-7 or AIM-120 (the front one at the upper button, the rear one at the lower) and LEFT PYLON and RIGHT PYLON. The status reads MRM, RDY (the selected missile, master arm on), STBY (no stores power) or FAIL (weapon system damage).
  - *TRNG.* The push button at the bottom right of the ARMT format puts the armament control system in its training mode: the #term("HUD") shows TRNG in every master mode, and the trigger and the weapon release button release and fire nothing. The jettisons still work. How the real jet enters the mode comes with the data loaded before the flight; this button and its behaviour are inferred.
  - #row("ARMT_SAFETY_ORIDE") at OVERRIDE lets the weapons fire and release with the gear handle down; it drops to SAFE when the gear handle goes up or the power goes off.
  - *Loads.* The jet's loads are the sim's records: Python 5 or AIM-9L two to a wing pylon, the GBU-31 and its BLU-109 version, GBU-28, GBU-39, SPICE 1000, the AIM-120, the AIM-7M on the conformal stations and the gun of 500 rounds; the stores screen before the flight refuses a load the jet cannot use (#other("game", "loadout")).
  - *ARMT format* (@displays). It shows each station's store and count by its button, the conformal tanks' stations in a column at each side, the selected weapon boxed with its count and status (RDY with the master arm on), the gun's rounds and the chaff and flares left; a store's button selects its station. Its layout is inferred: the real format is in the avionics manual.
  - *A hung store.* In a check ride the first bomb released may stay on its station. #then[The ARMT format shows HUNG in place of its count, and the next press drops another station's bomb.] Set #row("MASTER_ARM") to SAFE and jettison it with #row("EMER_JETT") or with SELECT JETT at A/G. If it stays, land with it: the jet is heavy on that side. The steps are inferred.
  - #term("Not modelled"): the ALTN REL, MAN RET and MAN FF positions (nuclear weapons).
]
