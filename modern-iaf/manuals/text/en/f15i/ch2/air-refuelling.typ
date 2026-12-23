#import "../ch1/src.typ": *
#let caps = (
  front: [MASTER ARM, the fire panel and MASTER CAUTION, main instrument panel.],
  fuel: [The fuel control panel with the SLIPWAY switch, left console.],
)

The F-15 takes fuel from a tanker's boom into a fixed receptacle behind a hydraulic door, the slipway door. The procedures are in the flight crew's air refuelling manual, TO 1-1C-1-25, which is not public#to[section I, "Air refueling system", page 1-16]. This section describes the system as the flight manual does. The steps after it are the cockpit's part in outline, inferred from the flight manual's system description (the procedure itself is in TO 1-1C-1-25); the box after them gives what the sim does. The #term("notebook")'s air refuelling tab holds the same steps and ticks them in flight; it is there only when the flight has a tanker (#other("game", "notebook")).

=== The system <air-refuelling-system>

- *The slipway switch* on the fuel control panel has three positions. CLOSE closes the door and restores the external tanks' pressure. OPEN opens the door, turns on the receptacle's lights and the READY light, which shows that the system is ready for the boom. ORIDE does the same and also lets the boom lock#to[section I, "Slipway switch", page 1-16].
- *The fuel control switches* choose which external and conformal tanks fill: NORM fills them, STOP REFUEL does not#to[section I, "Fuel control switches"].
- *The fill order.* A float switch in tank 1 keeps the external tanks from filling until tank 1 holds about 1,560 lb; the conformal tanks fill at once, in an order that keeps the centre of gravity#to[section I, "Air refueling system", page 1-16].
- *The release button* is the auto acquisition button: pressed, it unlatches the receptacle from the boom#to[section I, "Air refueling release button", page 1-18].
- *The emergency air refuelling switch* opens the door with pyrotechnic charges. The door then stays open for the rest of the flight, and the READY light stays on#to[section I, "Emergency air refueling switch", page 1-18].

#caution[With the slipway switch at OPEN or ORIDE and the door open, the external tanks have no pressure: descend at no more than 10,000 ft a minute#to[section I, "Slipway switch", the note, page 1-18].]

=== Before contact <ar-before>

#steps("ar_before", captions: caps, figs: ("front", "fuel"))

=== Contact <ar-contact>

#steps("ar_contact", notes: (ar_contact: [To leave the boom, press the air refuelling release button for a moment.]))

=== After refuelling <ar-after>

#steps("ar_after", captions: caps, figs: ("fuel",))

#idx("Tanker")#idx("Pre-contact")#idx("Pilot director lights")#in-sim[
  The tanker is a KC-46A Gideon or a 707 Re'em. It flies a left-hand racetrack at 30,000 ft and 310 KCAS (480 kt true), its legs 50 NM long and 20 NM apart, and shows on the radar as a friendly aircraft. Ask it for fuel on the radio (#other("game", "tanker")).
  - *Door.* #row("SLIPWAY") to OPEN (#key("Air refuelling door (open / close)"), or a click on the switch) opens the slipway door in the left wing root. #sym.arrow.r *The door opens; seen from outside, the receptacle shows.* The green READY light on the canopy bow, left of the middle mirror, comes on, and goes out while the boom is latched. With the utility system's circuit A lost the light is out and the boom does not connect. The receptacle's lights and the slipway lights are #term("not modelled").
  - *Pre-contact.* About 15 m (50 ft) behind the contact position and 3 m below it, steady, closing at under 1 m/s, for 2 s. #sym.arrow.r *"Cleared contact".*
  - *Contact.* Close at 2 to 3 kt; within 1.5 m of the contact position the boom latches. #sym.arrow.r *"Contact".* Fuel flows at 3,000 lb a minute from the KC-46A and 2,000 lb a minute from the Re'em. The pilot director lights under the tanker's nose command the moves: the left row up (U) and down (D), the right row forward (F) and aft (A).
  - *Disconnect.* Leaving the boom's envelope, #key("A/R DISC: disconnect from the boom") (the release button's job), or the door closed. #sym.arrow.r *"Disconnect".* Back to pre-contact to be cleared again.
  - *Fuel switches.* The tanks fill only where the fuel control switches are at NORM (@fuel).
  - *Tanks full.* #sym.arrow.r *The boom lets go; "refuelling complete, cleared right wing".*
  - *#term("Not modelled").* The fuel control switches' STOP REFUEL as a position of its own (their one STOP position holds the tank in transfer and in refuelling), the fill order and tank 1’s float switch, the external tanks' depressurisation, the switch's ORIDE position, the emergency air refuelling switch, the rendezvous, refuelling without radio.
]
