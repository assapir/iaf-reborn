#import "src.typ": *

#idx("Ejection")Ejection is the last procedure: the seats (@canopy-seat) take the crew out of a jet that cannot be landed.

=== When <ejection-when>

Eject when the jet is out of control and has not recovered by 10,000 ft above the ground (@emergency-control), when a fire goes on, when both engines have failed with no runway in reach, when both AMADs have failed, or when a landing with damage would be worse. The seat ejects from the ground at zero to 600 kt, wings level and not sinking. Above 450 kt the forces on the body are heavy; above 600 kt the wind blast makes an ejection extremely dangerous. The least heights for each speed, attitude and sink rate are in the ejection seat's charts, in the manual's foldouts#to[section III, "Ejection", page 3-10].

=== Two seats <ejection-crew>

- With time, the pilot decides to eject, warns the #term("WSO") to get ready, and then orders each to eject or ejects both, as briefed.
- The WSO ejects the pilot only in an emergency when the pilot orders it or cannot act; the pilot briefs the signals (on the intercom and by hand) and when the WSO ejects the crew.
- Either may eject at any time.
- A dual ejection without warning the other crew member can injure the one who is not sitting right for it.
- With fire or smoke as the cause, eject both at once: the wind and the draught through the open cockpit can burn the pilot if the WSO goes alone#to[section III, "Ejection", the notes and warnings, pages 3-10 and 3-11].

=== How <ejection-how>

+ Ejection handle or handles: pull. Try to pull both#to[section III, "Ejection", page 3-10].

*With time*#to[section III, figure 3-7, "Ejection procedures", page 3-42]: warn the rear seat; at low height trade speed for height, and eject wings level with no sink; sit in the ejection position.

*If the canopy does not go* (on jets before a seat modification that fires the seat through the canopy): pull the canopy jettison handle (press its unlock button); then the canopy control handle up; then pull the canopy aft and push it open. Then actuate the restraint emergency release while pushing up on the left pitot probe's support#to[section III, figure 3-7, "Canopy separation failure", page 3-42].

*After the seat.* If the emergency oxygen does not start by itself, pull its ring on the back of the left armrest. If the survival kit does not come down by itself after the parachute opens, open the face mask and pull the kit's handle with the right hand; the raft inflates when its drop line is fully out. Below 15,000 ft, if the harness release does not work, the manual release separates you from the seat by hand: use it only as a last resort#to[section III, figure 3-7, "Descent and manual survival equipment deployment" and "Manual separation", page 3-43].

#in-sim[
  - #key("Eject (press 3 times)"): three presses, each within a second of the one before. #sym.arrow.r *The canopy goes, the rear seat fires, then yours 0.4 seconds later, and the parachutes open.* The engines wind down as after a flame-out, and the controls are dead.
  - The height and the speed at ejection make no difference in the sim: the seat works from any height and speed. #row("EJECT_HANDLE"): three pulls within a second eject, as #key("Eject (press 3 times)").
  - After 5 seconds the view moves to your parachute. The flight ends about 9 seconds after the last pull, once the survival kit has come down on its line.
  - #term("Not modelled"): the canopy's failure to separate, the kit's own handle and raft.
]
