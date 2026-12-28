#import "../src.typ": *
// The pictures' captions.
#let caps = (
  fuel: [The fuel control panel, left console.],
  front: [MASTER ARM, the fire panel and MASTER CAUTION, main instrument panel.],
)

The F-15 takes fuel from a tanker's boom into a fixed receptacle behind a hydraulic door, the slipway door. The procedures are in the flight crew's air refuelling manual, TO 1-1C-1-25#to[page 1-17], which is not public. This section describes the system as the flight manual does. The steps after it are the cockpit's part in outline, inferred from that description; the box after them gives what the sim does. The #term("notebook")'s air refuelling tab holds the same steps and ticks them in flight; it is there only when the flight has a tanker (#other("game", "notebook")).

=== The system <air-refuelling-system>

- *The slipway switch*, #row("SLIPWAY"), opens and closes the door. Its three positions are in @fuel.
- *The fuel control switches* choose which external and conformal tanks fill: NORM fills them, STOP REFUEL does not#to[page 1-18].
- *The fill order.* A float switch in tank 1 keeps the external tanks from filling until tank 1 holds about 1,560~lb#to[page 1-17]. ORIDE bypasses it: keep the external tanks at STOP REFUEL until tank 1 is above that figure#to[page 1-18].
- *The release button* is the auto acquisition button: pressed, it unlatches the receptacle from the boom#to[page 1-18].
- *The emergency air refuelling switch* of the real jet opens the door with pyrotechnic charges. The door then stays open for the rest of the flight, and the boom does not lock in the receptacle#to[page 1-18].

#note[On the real jet, with the slipway switch at OPEN or ORIDE and the door open, the external tanks have no pressure: descend at no more than 10,000~ft a minute#to[page 1-18].]

=== Before contact <ar-before>

#steps("ar_before", captions: caps, figs: ("front", "fuel",))

=== Contact <ar-contact>

#steps("ar_contact", notes: (ar_contact: [To leave the boom, press the air refuelling release button for a moment.]))

=== After refuelling <ar-after>

#steps("ar_after", captions: caps, figs: ("fuel",))

#idx("Tanker")#idx("Pre-contact")#idx("Pilot director lights")#in-sim[
  The tanker is a KC-46A Gideon or a 707 Re'em. It flies a left-hand racetrack at 30,000 ft and 310 KCAS (480 kt true), its legs 50 NM long and 20 NM apart, and shows on the radar as a friendly aircraft. Ask it for fuel on the radio (#other("game", "tanker")).
  - *Door.* #row("SLIPWAY") to OPEN (#key("Air refuelling door (open / close)"), or a click on the switch) opens the slipway door in the left wing root. #then[The door opens; seen from outside, the receptacle shows.] #row("lamp_ar_ready") comes on, and goes out while the boom is latched. With the utility system's circuit A lost the light is out and the boom does not connect. ORIDE keeps the door open with READY out, and the release button does not unlatch the boom.
  - *Pre-contact.* About 15 m (50 ft) behind the contact position and 3 m below it, steady, closing at under 1 m/s, for 2 s. #then["Cleared contact".]
  - *Contact.* Close at 2 to 3 kt; within 1.5 m of the contact position the boom latches. #then["Contact".] Fuel flows at 3,000 lb a minute from the KC-46A and 2,000 lb a minute from the Re'em. The pilot director lights under the tanker's nose command the moves: the left row up (U) and down (D), the right row forward (F) and aft (A).
  - *Disconnect.* Leaving the boom's envelope, #key("A/R DISC: disconnect from the boom") (the release button's job), or the door closed. #then["Disconnect".] Back to pre-contact to be cleared again.
  - *Tanks full.* #then[The boom lets go; "refuelling complete, cleared right wing".]
  - *Fill order.* The internal tanks fill first. Tank 1's float switch holds the external tanks back until tank 1 has more than 1,560 lb; at ORIDE it does not. How the flow divides between the tanks is inferred.
  - *Lights.* Two slipway lights and the receptacle's floodlight are on with the door open (their places are inferred).
  - *#term("Not modelled").* The external tanks' loss of pressure, the emergency air refuelling switch, the rendezvous, refuelling without radio.
]

=== If refuelling does not start <ar-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [The tanker does not answer.], [No radio is on the tanker's channel (7), or the call is not ciphered.], [Set a radio to channel 7 with the secure voice on (@radios), then ask for fuel (#other("game", "tanker")).],
  [No "Cleared contact" behind the tanker.], [Out of the pre-contact box, or closing faster than 1 m/s.], [Hold 15 m behind and 3 m below the contact position, steady, for 2 seconds.],
  [The boom disconnects during the transfer.], [The jet drifted outside the 1.5 m envelope, or #row("SLIPWAY") was closed.], [Keep #row("SLIPWAY") at OPEN, go back to pre-contact and steady the jet.],
  [A conformal or external tank does not fill.], [Its fuel control switch is at STOP REFUEL.], [Set #row("FUEL_CFT"), #row("FUEL_EXT_WING") and #row("FUEL_EXT_CTR") to NORM.],
)
