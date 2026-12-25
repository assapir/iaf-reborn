#import "src.typ": *

#idx("Ejection")Ejection is the last procedure: the seat (@canopy-seat) takes the pilot out of a jet that cannot be landed.

=== When <ejection-when>

- The jet is out of control and has not recovered by 10,000~ft above the ground (@emergency-control).
- A fire goes on after its procedure (@emergency-fire).
- Both engines have stopped and do not restart (@emergency-double-engine), or both gearboxes have failed (@emergency-amad).
- A landing with a damaged gear is worse (@emergency-abnormal-gear).

The seat works from the ground up, at 0 to 600~kt, with the wings level and no sink. Above 450~kt the forces on the body are heavy; above 600~kt an ejection is extremely hazardous. The seat does not fire until the canopy has separated. On the ground the canopy must be closed and locked, or already gone#to[page 3-10].

=== How <ejection-how>

+ *Before, with time.* Tighten the lap belt, lower the visor, stow loose equipment, and put the feet on the pedals. At low height trade speed for height. Throttles idle. Eject at 2,000~ft above the ground or higher in controlled flight.
+ *Ejection handles:* pull, and hold both#to[figure 3-7, page 3-40].

*If the canopy stays on:*

+ Pull the handles again, sharply.
+ Canopy jettison handle: press its unlock button and pull.
+ Canopy handle: UP.
+ Internal unlocking handle: pull aft, and push the canopy#to[figure 3-7, page 3-40].

*If the seat does not fire:* slow to 200 to 250~kt, release the survival kit's straps, trim nose down, let go of the stick, and pull the restraint release#to[figure 3-7, page 3-40].

*After the seat.* If the oxygen does not flow, pull the ring at the rear of the left armrest. Under the parachute, open the mask and pull the kit's handle with the right hand. Below 15,000~ft, if you are still in the seat, separate from it by hand#to[figure 3-7, page 3-41].

#in-sim[
  - #key("Eject (press 3 times)"): three presses, each within a second of the one before. Three pulls of #row("EJECT_HANDLE") do the same. #then[The canopy goes, the seat fires, and the parachute opens.] The engines wind down and the controls are dead.
  - The seat works from any height and speed.
  - After 5 seconds the view moves to your parachute. The flight ends about 9 seconds after the last pull.
  - *#term("Not modelled").* The canopy's or the seat's failure, the kit's handle and the raft.
]
