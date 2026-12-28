#import "../src.typ": *

The colour display (#term("MPCD")) is at the lower left of the panel. It shows the armament, the tests, the data transfer, a map and two instrument pages. Twenty push buttons surround the glass, and a legend beside a button names its work#to[page 1-59].

=== Pages

The button with M beside it, at the lower right, opens the menu. Press a legend to open its page. DTM is on the menu's second page: press the same button again.

#display("mpcd_menu", [The menu. The legends down the left side open the pages; the middle shows the three pages kept in turn and the master modes that open them.], width: 50%)

#facts(
  [ARMT], [The armament: each station's store, the gun, the decoys, and the jettison pages (@stores).],
  [#term("BIT")], [The built-in tests.],
  [DTM], [The data transfer module.],
  [TSD], [The moving map.],
  [HSI], [The compass card, the course and the steering.],
  [ADI], [The attitude ball with speed, altitude and heading.],
)
The menu's ARMT, BIT and DTM are the flight manual's; it also names a page for weapons with a camera#to[page 1-60]. No public source shows the Baz's own menu, so ADI, HSI and TSD are inferred.

=== The map

The TSD turns with the jet: up is where the nose points. It shows the borders, the route and its steerpoints, known air defence sites with their range, the radar's tracks, and the tracks of the data link when it is on (@radios). The left button on the top edge steps the range: 10, 20, 40, 80 or 160~NM.

#display("mpcd_tsd", [The map at 40~NM: the jet in the middle of the compass circle, the borders, and the route with steerpoint 1.], width: 50%)

=== The HSI page

It shows what the instrument above it shows, and more: the TACAN station and the steerpoint in their places round the jet, and the symbol of the radio direction finder.

- The arrows on the left set the heading marker, those on the right the course. They move the instrument's too.
- The two RNG buttons at the top change the range.
- The bottom row chooses the steering; #row("BAZ_STEER_MODE") does the same work (@navigation).

#display("mpcd_hsi", [The HSI page: the course arrow and the deviation bar, the TACAN station at the lower left, the steerpoint at the lower right, and NAV framed in the bottom row.], width: 50%)

=== Tests and data

- *BIT.* Press a system's legend to test it, or AUTO to test all. STOP ends the tests. The upper window lists the systems in test, the lower one those that failed. MAINT lists the failures of this flight.
- *DTM.* LOAD reads the flight's data: LOAD IN PROG, then LOAD COMPLETE. CLR clears the computer's store.

=== One page after another

The display keeps up to three pages in turn, and each can open by itself with a master mode. At the start all three places are taken.

+ Open the menu and press PROG. #then[A frame stands round each page that is kept.]
+ Press a framed page to take it out.
+ To tie the new page to a master mode, press the button beside PROG until it reads A/A, A/G or NAV. Leave it blank for none.
+ Press the new page. #then[Its frame shows.]
+ Press PROG again to end.

#in-sim[
  - *At the start.* The map shows first. ARMT opens in the air-to-air and air-to-ground master modes. The stick's castle switch then steps to the HSI and the ADI.
  - *Next page.* #key("DMS down (SOI to an MFD; F-15I: the castle aft, the MPCD)"), the stick's castle switch aft.
  - *Map.* #key("TSD page on MFD") opens it.
  - *Drawings.* The pages' layouts are the F-15E's or inferred.
  - *#term("Not modelled").* The page for weapons with a camera: the jet carries none. The three rockers on the frame only move.
]
