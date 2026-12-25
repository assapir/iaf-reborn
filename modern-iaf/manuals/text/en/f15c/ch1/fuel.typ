#import "../src.typ": *

=== The tanks

The internal fuel is in four connected fuselage tanks and two wing tanks. The two feed tanks supply the engines. Tank 1, with its left and right auxiliary tanks, and the wing tanks pass their fuel to them. The jet can also carry the two conformal tanks (#term("CFT")) and up to three external tanks, on the centreline and the wing pylons#to[page 1-9].

#facts(
  [Tank 1], [4,250 lb],
  [Feed tanks, right and left], [1,500 lb and 1,250 lb],
  [Internal wing tanks, each], [3,200 lb],
  [*Internal fuel*], [*13,450 lb*],
  [An external tank], [3,950 lb],
  [A conformal tank], [4,900 lb],
  [*Internal fuel, both conformal tanks and three external tanks*], [*35,100 lb*],
)
The figures are for JP-4 at 6.5 lb a gallon, each rounded by itself#to[page 1-15].

All internal tanks lie forward of the engines and hold foam against fire and explosion. The feed tanks seal themselves after a hit, and so do most fuel lines outside the tanks#to[page 1-9].

=== Transfer

Three electric pumps move the fuel of tank 1 and the wing tanks into the feed tanks. If the pumps fail, the fuel still falls into the feed tanks, more slowly#to[page 1-10].

The external tanks are emptied by engine bleed air pressure, with the gear handle up. Each conformal tank has two pumps of its own, which empty it in an order that keeps the centre of gravity inside its limits. This fuel normally goes first, before the internal tanks start to empty#to[pages 1-10 and 1-11].

#facts(
  [#row("EXT_TRANS")], [WING/CTR or CONF TANK: which tanks empty first. When these cannot keep the internal tanks near full, the others transfer too. Without conformal tanks the switch stays at WING/CTR#to[page 1-11].],
  [#row("FUEL_EXT_WING"), #row("FUEL_EXT_CTR"), #row("FUEL_CFT")], [NORM: the tank transfers and fills. STOP TRANS: it holds its fuel, unless FUEL LOW is on. STOP REFUEL: it does not fill#to[page 1-11].],
  [#row("CFT_EMERG_TRANS")], [NORM, L, R. On the emergency generator alone, L or R runs that conformal tank's centre pump and turns off the pitot heaters#to[page 1-11].],
  [#row("FUEL_DUMP")], [DUMP sends all fuel but the feed tanks' overboard from the right wing tip. Dumping stops at NORM, at the bingo light, or when only the feed tanks' fuel is left. External fuel is dumped only with the gear handle up#to[page 1-16].],
)

=== Feed

Each engine has its own feed system: the left main boost pump feeds the left engine, the right the right. If a main boost pump or a main generator fails, an emergency boost pump comes on and the feed tanks are joined, so that all their fuel reaches both engines. With one main pump and the emergency pump working, both engines get fuel under pressure at every power below the afterburner. With no boost pump, the engines draw their fuel by suction only, and the fuel can vaporise on the way#to[page 1-12].

The lights are L BST PMP and R BST PMP (that pump's pressure is low) and EMER BST ON (the emergency pump runs)#to[page 1-12]. BST SYS MAL means that the emergency pump's pressure is low or its power comes from an abnormal source#to[page 1-22].

=== Quantity, low fuel and bingo

The fuel quantity indicator, #row("FUEL_QTY"), is on the lower right of the main instrument panel. Its pointer shows the internal fuel. The TOTAL counter shows all the fuel, and the LEFT and RIGHT counters show the tanks chosen with the selector, #row("FUEL_QTY_SEL"). #term("BIT") on the selector drives the pointer and the total to 6,000 lb and the two counters to 600 lb: the indicator works#to[page 1-13].

#display("fuel", [The fuel quantity indicator with the internal tanks and both conformal tanks full: the pointer at the internal fuel, the total below it, then the two feed tanks. The red index is the bingo setting.], width: 46%)

*FUEL LOW* has its own sensors in the feed tanks, at 960 lb in the right one and 540 lb in the left. The light comes on when the fuel drops below either, normally with 1,500 ± 200 lb of internal fuel left. It also makes the conformal and external tanks transfer, whatever their switches#to[page 1-16].

#term("Bingo fuel") is set with the bingo knob, #row("FUEL_BINGO_SET"), as an index on the indicator's scale. With the internal fuel down to the index, the BINGO FUEL light comes on#to[page 1-16].

=== Air refuelling <fuel-ar>

The jet takes fuel from a tanker's boom through a fixed receptacle behind a slipway door. The slipway switch, #row("SLIPWAY"), has three positions#to[pages 1-17 and 1-18]:

- *OPEN* opens the door, turns off tank 1's transfer pump, takes the pressure off the external tanks and turns on the receptacle's lights. #row("lamp_ar_ready") comes on: the boom can connect.
- *ORIDE* does the same and also lets the boom lock when the normal latch system has failed. The tanker then cannot disconnect; the pilot does.
- *CLOSE* closes the door and restores the transfer.

The auto acquisition button on the stick, #row("hotas_auto_acq"), lets go of the boom#to[page 1-18]. The procedure is in @air-refuelling.

#in-sim[
  - *Tanks.* The tanks hold the quantities above, 13,450 lb inside. The conformal tanks are an option of the load. Each engine feeds from its own feed tank. Tank 1 gives its first 200 lb alone, then tank 1 and the wing tanks empty together, and the external fuel keeps the internal tanks full.
  - *Switches.* The transfer switches, #row("EXT_TRANS") and #row("CFT_EMERG_TRANS") (#key("CONF TANK EMERG TRANS: next position")) work as described. #key("FUEL DUMP (DUMP / NORM)") dumps 910 lb a minute until the bingo light.
  - *Quantity.* The selector turns with #key("FUEL QTY SEL: next position"), and the bingo index moves with #key("BINGO 100 lb up") and #key("BINGO 100 lb down"). The indicator's needle, counters and BIT position work.
  - *Lights and voice.* FUEL LOW, BINGO FUEL and XFER PUMP (a transfer pump has failed) light MASTER CAUTION (@warnings). The voice says "Warning, fuel low" and "Bingo fuel".
  - *A leak.* A hit can hole a tank: #then[the fuel runs out faster.]
  - *#term("Not modelled").* A boost pump's own failure: its lights stay dark, and EMER BST ON and BST SYS MAL come from the electrical system (@electrical).
]
