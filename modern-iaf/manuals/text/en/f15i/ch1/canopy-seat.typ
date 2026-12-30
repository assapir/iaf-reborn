#import "src.typ": *

=== Canopy

One clamshell canopy covers both cockpits, behind an impact-resistant windshield. A hydraulic actuator opens and closes it; latches along its frame lock it to the sills, and a seal round its edge, inflated once it is locked, keeps the cockpit's pressure. Without utility hydraulic pressure an accumulator moves it 2½ to 3 times. With no pressure at all it can be opened by hand: handle at UP, then push the canopy up#to[section I, "Canopy system" and "Normal canopy system"].

The canopy control handle (#row("CANOPY")), under the right canopy sill in each cockpit, has four positions#to[section I, "Internal canopy control handle"]:

- *UP* opens the canopy.
- *HOLD* stops it at any point, and holds it there.
- *DN* lowers it fully.
- *LOCKED*, from DN once the canopy is down, locks it with the latches.

The red CANOPY UNLOCKED light, at the upper right of the instrument panel in each cockpit, is on whenever the canopy is not locked#to[section I, "Canopy unlocked warning lights"].
The black and yellow canopy jettison handle under the left canopy sill fires a charge that throws the canopy off; it works only with the canopy closed and locked#to[section I, "Emergency canopy system" and "Internal canopy jettison handle"].

=== Ejection seats

Each cockpit has an ACES II ejection seat, a catapult and a rocket that work by themselves once fired#to[section I, "Ejection seat system", and figure 1-54]. The seat chooses one of three modes by itself#to[section I, "Ejection seat system", and figure 1-54]:

- *Mode 1*, at low speed: the parachute opens almost as soon as the seat leaves the jet.
- *Mode 2*, at high speed: a small drogue chute first slows the seat, then the parachute opens.
- *Mode 3*, high up: the drogue as in mode 2, with the man and seat parting and the parachute opening delayed until the seat has fallen to a safe height.

Each seat has a primary and a redundant firing system: if the canopy has not gone, the seat breaks through it. In a dual ejection the rear seat fires first, 0.4 seconds before the front#to[section I, "Ejection seat system", and figure 1-54].

- *The ejection handles* (#row("EJECT_HANDLE")), one on each side at the front of the seat, are linked: either one fires the seat, with a pull of about 45 lb#to[section I, "Ejection control handles"].
- *The safety lever* (#row("SEAT_SAFETY")), behind the left handle, locks both handles when up and forward (the placard EJECTION CONTROLS LOCKED) and arms them when aft and down (EJECTION CONTROLS ARMED)#to[section I, "Ejection controls safety lever"].
- *The command selector valve*, in the rear cockpit, chooses who goes: at NORM the rear handle ejects the rear seat only, the front handle both seats, rear first; at AFT INITIATION either handle ejects both; at SOLO only the front seat can eject#to[section I, "Command selector valve"].

When to eject is in @ejection.

=== Oxygen

Later jets breathe from an oxygen concentrator (#term("MSOGS")), which takes the oxygen out of engine bleed air while either engine runs, with a backup supply in it; earlier ones from a liquid oxygen converter, with OXY LOW below 4 litres. Each seat also carries an emergency bottle of about 10 minutes' oxygen, which opens by itself in an ejection or with its green ring#to[section I, "Oxygen system", "Emergency oxygen supply" and "Molecular sieve oxygen generating system (MSOGS)"]. A regulator on each right console, with its supply lever #row("OXY_SUPPLY"), sets the flow and pressure by demand and cockpit altitude#to[section I, "Oxygen regulator"].

#in-sim[
  - *Canopy.* #key("Canopy") opens or closes it. #row("CANOPY") forward closes and locks it, aft opens it. The CAN UNLKD light, over the right #term("MPD"), is on until the canopy is closed and locked. #row("CANOPY_JETT") pulled throws it off, only while it is closed and locked.
  - *Seat height.* #row("SEAT_ADJUST") held UP or DN moves the seat, and your eye with it, up or down: 5 inches in all, from the middle of the travel at the start.
  - *Ejection.* #key("Eject (press 3 times)"), pressed three times within a second, ejects both seats: the rear leaves first, the front 0.4 seconds later, as with the command selector valve at AFT INITIATION.
  - *Safety lever.* #key("Seat safety lever LOCKED / ARMED (F-15C, F-15I)"), or a click on #row("SEAT_SAFETY"), moves it, and a note says where it stands. The jet starts cold with it at LOCKED #then[the ejection key and handles do nothing.] Set ARMED before the take-off and LOCKED after the landing. It is at ARMED when you start in flight or with the engines running, and after the start engine command.
  - *#term("Not modelled").* The seat's modes and the command selector valve's other positions; the canopy's seal and the accumulator. The oxygen system is in @ecs.
]
