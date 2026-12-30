#import "../src.typ": *

=== Canopy

One clamshell canopy covers the cockpit, behind the windshield. Utility hydraulic pressure opens and closes it. Without that pressure an accumulator gives it 2½ to 3 cycles. With no pressure at all a handle on the right canopy frame unlocks it, and it is pushed up by hand#to[page 1-33].

The canopy control handle, #row("CANOPY"), has four positions#to[page 1-33]:

- *UP* opens the canopy.
- *HOLD* stops it at any point, and holds it there.
- *DN* lowers it fully and moves it forward against the windshield.
- *LOCKED* locks it, once it is down.

#row("lamp_canopy") is red whenever the canopy is not locked. #row("CANOPY_JETT"), under the left canopy sill, throws a closed and locked canopy off#to[page 1-35].

=== Ejection seat

The jet has an ACES II ejection seat, a catapult and a rocket that work by themselves once fired. The canopy goes first, about 0.3 seconds before the seat. The seat works from 0 to 600 kt and chooses one of three modes by itself#to[pages 1-35 to 1-37]:

- *Mode 1*, at low speed: the parachute opens almost as soon as the seat leaves the jet.
- *Mode 2*, at high speed: a small drogue parachute first slows the seat, then the parachute opens.
- *Mode 3*, high up: the drogue opens as in mode 2, and the parachute waits until the seat has fallen to a safe height.

#row("EJECT_HANDLE"), one on each side of the seat, fire it: either one is enough. #row("SEAT_SAFETY"), behind the left handle, locks both when it is up and forward, and arms them when it is aft and down. When to eject, and how, is in @ejection.

=== Oxygen <oxygen>

The pilot breathes from a liquid oxygen supply through a regulator on the right console#to[pages 1-55 and 1-56]:

#facts(
  [#row("OXY_SUPPLY")], [ON opens the oxygen to the mask.],
  [#row("OXY_100")], [NORMAL mixes air and oxygen by the cockpit's altitude. 100% gives pure oxygen, against smoke or fumes.],
  [#row("OXY_EMERG")], [EMERGENCY gives oxygen under pressure all the time, NORMAL on each breath. TEST MASK gives pressure to test the mask.],
  [#row("OXY_PRESS")], [The regulator's pressure: 55 to 90 psi, normally 70.],
  [#row("LOX")], [The oxygen that is left, 0 to 5 litres. OXYGEN lights below 2 litres.],
)
#row("LOX_TEST") runs the quantity's needle down to test the gauge and the light. The seat also carries a bottle of about 10 minutes' oxygen#to[page 1-56].

#in-sim[
  - *Canopy.* #key("Canopy") opens or closes it. #row("CANOPY") aft opens it, forward closes and locks it. #row("CANOPY_JETT") pulled throws a closed and locked canopy off.
  - *Ejection.* #key("Eject (press 3 times)"), pressed three times within a second, ejects. Three pulls of #row("EJECT_HANDLE") do the same.
  - *Oxygen.* The 5 litres are used faster at 100% and at EMERGENCY. With the supply at OFF and the cabin above 10,000 ft #then[the view narrows into a tunnel, then the pilot loses consciousness.]
  - *Safety lever.* #key("Seat safety lever LOCKED / ARMED (F-15C, F-15I)"), or a click on #row("SEAT_SAFETY"), moves it, and a note says where it stands. The jet starts cold with it at LOCKED #then[the ejection key and handles do nothing.] Set ARMED before the take-off and LOCKED after the landing. It is at ARMED when you start in flight or with the engines running, and after the start engine command.
  - *#term("Not modelled").* The seat's three modes; the canopy's accumulator; the seat's oxygen bottle.
]
