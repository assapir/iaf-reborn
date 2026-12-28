#import "src.typ": *

The avionics are tied together by a few computers. This section names them so that the cockpit's displays and their failures can be understood; their functions are in chapter 6.

=== Central computer

The central computer (CC) is a stored-program computer that works out the navigation and the weapon delivery from the data of the panels and the subsystems. It watches the peripheral systems and itself, and substitutes a backup where it can. It is tied to the radar, the programmable armament control set, the AFCS, the air data computer, the attitude heading reference set, the multipurpose displays, the #term("HUD"), the signal data recorder, the radar warning receiver, the inertial navigation unit, the engine diagnostic unit and the avionics status panel. A CC reset is made with the reset button on the sensor control panel (#row("CC_RESET")), and only when a CC problem is suspected#to[section I, "Central computer (CC)", "Central computer interface"].

If the CC loses power or fails, the displays change at once to the backup arrangement (@displays): in the front cockpit the left #term("MPD") shows the air-to-air radar, the #term("MPCD") the ADI, the right MPD the TEWS, and the HUD a backup format#to[section I, "Central computer (CC)"].

=== The multiplex bus and the interface units

The multiplex bus carries the data between the computers and the avionics interface units (AIU). Each UFC is driven by its own AIU with a path to the other, which gives the control a spare when a unit fails (@ufc)#to[section I, "Multiplex bus (MUX BUS)" and "Avionics interface units (AIU)"].

=== Built-in test

Each system has built-in test (#term("BIT")). The tests that the pilot starts, the initiated BIT, are chosen on the BIT format of menu 1, and the displays carry a BIT ball that turns white when the unit has failed (@displays). The AFCS has its own test, started with #row("CAS_BIT") on the ground and ended by the paddle switch (@hotas)#to[section I, "Built-in-test (BIT) system"; "Control stick", figure 1-13 sheet 4, page 1-47].

#in-sim[
  - The BIT format starts a system's test and lists the results (@displays). With the central computer off (the ground power panel's CC switch at OFF) the #term("HUD") and the displays show their backup formats (@hud, @displays). A failure of the computer, and its reset, are in @emergency-air-data.
  - #term("Not modelled"): the bus and the units. A system fault shows as a caution (@warnings).
]
