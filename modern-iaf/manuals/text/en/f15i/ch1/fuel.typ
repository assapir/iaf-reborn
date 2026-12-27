#import "src.typ": *

=== The tanks

The internal fuel is in four connected fuselage tanks (tank 1 with its right auxiliary tank, and the left and right engine feed tanks) and in the two wing tanks. Outside, the jet carries the two conformal tanks (#term("CFT")) on the outer sides of the engine nacelles, and up to three external tanks on the centreline and the wing pylons#to[section I, "Aircraft fuel system"]. Each conformal tank holds 750 US gallons#usaf, about 4,875 lb of JP-4#to[appendix A, the sample problem of page A9-4]. The internal tanks hold 12,915 lb#wp-e.

All internal tanks lie forward of the engines and hold foam against fire and explosion; the feed tanks seal themselves after a hit, and so do most fuel lines outside the tanks#to[section I, "Survivability"].

=== Transfer

The internal wing tanks and tank 1 are transfer tanks: three electric pumps move their fuel into the feed tanks. Tank 1 gives its first 200 lb before the wing tanks start, to move the centre of gravity aft; then they empty together, within 200 lb of each other. If the pumps fail, the fuel still falls into the feed tanks, more slowly#to[section I, "Internal fuel transfer"].

The external tanks are emptied by engine bleed air pressure, with the gear handle up. Each conformal tank has its own pumps, which empty it in an order that keeps the centre of gravity inside its limits#to[section I, "External wing and centerline tank transfer" and "CFT transfer"]. The external fuel goes first, before the internal tanks start to transfer#to[section I, "External wing and centerline tank transfer"].

#table(
  columns: (auto, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  [#row("EXT_TRANS")], [WING/CTR or CONF TANK: which external tanks empty first. The others wait until those are empty, or until they cannot keep the internal tanks full#to[section I, "External transfer switch"].],
  [#row("FUEL_EXT_WING"), #row("FUEL_EXT_CTR"), #row("FUEL_CFT")], [NORM: the tank transfers and fills. STOP TRANS: it holds its fuel, unless FUEL LOW is on. STOP REFUEL: it does not fill#to[section I, "Fuel control switches"].],
  [#row("CFT_EMERG_TRANS")], [NORM, L, R: on the emergency generator alone, L or R runs that conformal tank's centre pump and turns off the pitot heaters#to[section I, "CFT emergency transfer switch"].],
  [#row("FUEL_DUMP")], [DUMP sends all fuel but the feed tanks' overboard from the right wing tip, about 910 lb a minute, and the left wing gets heavier as it does. Dumping stops at NORM, at the bingo caution, or when only the feed tanks' fuel is left#to[section I, "Fuel dump system"].],
)

=== Feed

Each engine has its own feed system: the left main boost pump feeds the left engine, the right the right. If a main boost pump or a main generator fails, an emergency boost pump comes on and the feed tanks are joined, so that all their fuel reaches both engines. With one main pump and the emergency pump working, both engines get pressurised fuel at every power below the afterburner. With no boost pump, the engines draw their fuel by suction only, and at most heights the fuel then vaporises#to[section I, "Fuel feed system"]. The cautions are L BST PUMP and R BST PUMP (low pressure), EMER BST ON (the emergency pump runs), BST SYS MAL, and XFER PUMP (a conformal or wing tank's transfer pump failed, with the voice "Warning, transfer pump")#to[section I, "L/R boost pump cautions", "Emergency boost pump ON caution", "Transfer pump caution" and "Transfer pump voice warning"].

=== Quantity, low fuel and bingo

The fuel quantity indicator, #row("FUEL_QTY"), is on the lower right of the main instrument panel. Its pointer shows the internal fuel; the TOTAL LBS counter all the fuel, internal, conformal and external; the LEFT and RIGHT counters a group of tanks chosen with the selector lever, such as the feed tanks, the wing tanks or the conformal tanks. #term("BIT") drives the pointer and the total to 6,000 lb and the two counters to 600 lb#to[section I, "Fuel quantity indicating system" and "Fuel quantity indicator"].

FUEL LOW has its own sensors in the feed tanks, at 960 lb in the right one and 540 lb in the left. It comes on when either is uncovered, normally at 1,500 ± 200 lb of internal fuel, and the voice says "Warning, fuel low". It also makes the conformal and external tanks transfer, whatever their switches#to[section I, "FUEL LOW caution" and "FUEL LOW voice warning"]. FUEL LOW means the last of the fuel: land as soon as possible (inferred).

#term("Bingo fuel") is set with the bingo knob on the indicator, as an index on its scale. Below it the BINGO caution comes on and the voice says "Bingo fuel"#to[section I, "BINGO fuel caution" and "BINGO fuel voice warning"]. The action is to turn for home.

=== Air refuelling

The jet takes fuel from a tanker through a fixed receptacle behind a slipway door. The #row("SLIPWAY") switch at OPEN opens the door and turns on the receptacle lights and the READY light: the boom can connect#to[section I, "Air refueling system"].
The procedure is in @air-refuelling.

#in-sim[
  - *Tanks.* 22,665 lb in the tanks of the #jet.short, the conformal tanks included: the feed tanks, tank 1, the internal wing tanks and the CFTs in the proportions of the F-15E's; the external tanks add fuel, weight and drag. Each engine feeds from its own feed tank, and the transfer runs in the order above: tank 1's first 200 lb, tank 1 and the wings together, the external tanks to keep the internal tanks full.
  - *Switches.* #row("FUEL_CFT"), #row("FUEL_EXT_WING") and #row("FUEL_EXT_CTR") at STOP TRANS (up) hold their tanks in transfer, FUEL LOW overriding; at STOP REFUEL (down) the tank stays unfilled in refuelling. The quantity indicator's selector, its TOTAL, LEFT and RIGHT counters and the bingo index with its knob work. EXT TRANS chooses which external tanks go first. The CFT emergency transfer switch runs one CFT's pump on the emergency generator (its key #key("CONF TANK EMERG TRANS: next position")). #key("FUEL DUMP (DUMP / NORM)") dumps 910 lb a minute until the BINGO caution.
  - *Quantity.* #row("FUEL_QTY") shows the internal fuel. Its selector turns with #key("FUEL QTY SEL: next position")\; the bingo index moves with #key("BINGO 100 lb up") and #key("BINGO 100 lb down"), the same bingo as the other jets'. The gauge's TOTAL, LEFT and RIGHT counters show what the selector picks, and its BIT position drives them to a test reading. FUEL LOW lights its light on the caution lights panel; FUEL LOW, BINGO FUEL and XFER PUMP light MASTER CAUTION (@warnings). The voice says "Bingo fuel", "Warning, fuel low" and "Warning, transfer pump" with their cautions (@warnings).
  - *A leak.* A hit can hole a tank: #then[the fuel runs out faster.]
  - *A boost pump* fails as a simulated failure (@emergency-boost-pumps); a generator failure lights EMER BST ON and BST SYS MAL too (@electrical). The transfer rates are the sim's own (the manual gives none).
]
