#import "../src.typ": *

=== The stations

The jet has nine stations in the sim, numbered from the left wing. The flight manual's own stations are 2, 5 and 8, for tanks and bombs, with missile rails on the wing pylons and four missiles on the fuselage#to[pages 1-17 and 1-60].

#table(
  columns: (auto, 1fr, 1.6fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Station*], [*Place*], [*Stores*]),
  [1, 9], [Rails of the wing pylons], [Two Python 5 or two Python 4 on each],
  [2, 8], [Wing pylons], [A 610-gallon tank, a GBU-31 or a GBU-31(V)3],
  [3, 7], [Fuselage, rear], [An AIM-120 or an AIM-7M],
  [4], [Fuselage, left forward], [An AIM-120, an AIM-7M, or the EL/L-8222 pod with the conformal tanks],
  [6], [Fuselage, right forward], [An AIM-120 or an AIM-7M],
  [5], [Centreline], [A 610-gallon tank, a GBU-31 or a GBU-31(V)3],
)
The gun has 940 rounds. The conformal tanks (#term("CFT")) are a choice of the load; the fuselage missiles then hang on them. Photographs show the missiles, the bomb and the pod on Israeli F-15s#twz-photos. The AIM-7 may be fired with tanks aboard#to[page 5-8A]. The limits of a load are in @limits-weight.

=== Master arm

#row("MASTER_ARM") at SAFE stops every release and every shot. Set it to ARM, #key("Master arm"), when a weapon may be needed, and back to SAFE after the fight.

=== The armament page

ARMT on the colour display shows the load: each store beside a push button at its place on the jet, with its count. The selected station is framed. In the middle are the master mode, the weapon with its count, and RDY when it can be fired. The rounds, the chaff and the flares are at the foot. Press a store's button to select its station.

#display("mpcd_armt", [The armament page with a full load: a GBU-31 on each wing pylon and two Python 5 beside it, four AIM-120, a tank on the centreline, the gun's rounds, the chaff and the flares.], width: 50%)

=== Emergency jettison

#row("EMER_JETT") jettisons the wing and centreline stores with their pylons, and the AIM-7s, all together and on the ground too#to[page 1-16].

+ Press #row("EMER_JETT") or #key("Emergency jettison").

=== Selective jettison

+ Turn #row("JETT_KNOB") to the group: A/A, A/G or COMBAT#to[page 1-17].
+ At A/A or A/G, choose the stations on the page that opens. At A/G choose also STORE, RACK or PYLON.
+ Press the button in the middle of the knob. #then[The chosen stores leave the jet unarmed.]

*Combat jettison* keeps two programs, so that one press in a fight drops the tanks#to[page 2-12A]:

+ Open ARMT and press CBT JETT.
+ Press 1 for the first program.
+ Choose the stations, then STORE, RACK or PYLON.
+ Press ENTER.
+ Do the same with 2 for the second.

At COMBAT the first press of the knob's button drops the first program, the second press the second.

#in-sim[
  - *Keys.* #key("SELECT JETT knob clockwise"), #key("SELECT JETT knob back") and #key("JETT button: selective jettison").
  - *When it works.* The button drops nothing with the landing gear handle down. The master arm does not matter. The pod always stays.
  - *Emergency jettison* works in the air only. The AIM-120s, the Pythons and the pod stay.
  - *Programs.* Both are empty at the start of every flight. At A/G and COMBAT, STORE and RACK leave every missile on the jet. PYLON on a wing station takes the Pythons on its rails with it. A/A drops one fuselage missile or one wing pylon at a time.
  - *Ready loads.* Air patrol, interception, long range, and a strike with three GBU-31.
  - *Inferred.* The places of the buttons on the pages, and the Python 5 on the single-seat jet: a photograph cannot tell a Python 4 from a 5.
  - *A hung store.* In a check ride the first bomb released may stay on its station. #then[ARMT shows HUNG in place of its count, and the next press drops another station's bomb.] Set the master arm to SAFE and jettison it. If it stays, land with it: the jet is heavy on that side. The steps are inferred.
  - *#term("Not modelled").* The switch beside the armament panel, which only moves.
]
