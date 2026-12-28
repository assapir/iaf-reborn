#import "../src.typ": *

=== Central computer

The central computer (CC) works out the steering, the navigation and the weapon delivery from the data of the panels and the other systems, and drives the displays. It is joined to the radar, the armament control system, the air data computer, the attitude heading reference system, the inertial navigation set, the #term("HUD"), the radar scope and the warning receiver. It watches these systems and itself, and puts a backup in the place of a source that fails#to[page 1-76].

The Israeli upgrade gave the jet a new fire control computer#hamichlol\; its own data are not public.

=== Built-in test

Each avionics system tests itself (#term("BIT")). Some signals are watched all the time, and some tests run between the normal signals. The full test of a system interrupts its work, so the pilot starts it. A system that fails lights AV BIT on the caution light panel; MASTER CAUTION stays off#to[page 1-58B].

The F-15C's test panel is on the left console. A knob, #row("BAZ_BIT_SEL"), selects the system and a button, #row("BAZ_BIT_INIT"), starts its test#to[pages 1-58A and 1-58B]. On later F-15Cs the colour display shows the results#to[page 1-58B].

#display("mpcd_bit", [The BIT page of the colour display: a legend for each system that can be tested, and AUTO for all.], width: 50%)

#in-sim[
  - *The tests* run from the BIT page of the colour display, which lists the systems and their results (@displays). A test that ends NO GO lights AV BIT.
  - *#term("Not modelled").* The test panel's knob. A failure of the central computer is in @emergency-air-data.
]
