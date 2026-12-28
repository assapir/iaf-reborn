#import "../src.typ": *

The engines' limits are read on their gauges: #term("RPM"), #term("FTIT") and oil pressure (@engine). Each engine has its own gauges and its own limits. A failed engine is in @emergency-engine.

=== Engine limits

#table(
  columns: (auto, auto, auto, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Condition*], [*FTIT, °C*], [*RPM, %*], [*Oil pressure, psi*]),
  [Start on the ground], [680], [], [],
  [Idle on the ground], [], [], [15 to 80],
  [Military power and afterburner, on the ground], [960], [94], [30 to 80],
  [Transient, on the ground], [970, for 30 seconds at most], [94], [30 to 80],
  [Air start], [800], [], [],
  [Idle in flight], [], [], [15 to 80],
  [Military power and afterburner, in flight], [970], [96], [30 to 80],
  [Transient, in flight], [990, for 10 seconds at most], [96], [30 to 80],
)
The limits are the flight manual's#to[figure 5-2, page 5-5].

- *Fluctuation.* The gauges may swing by ±10~°C, ±1~% RPM and ±10~psi of oil pressure inside the limits. Several gauges swinging together, or short swings with surges of thrust, mean a fault of the engine control. The nozzle may swing by ±2~% at military power and above, and not at all below it#to[figure 5-2, notes 2 to 4, page 5-5].
- *Oil pressure.* Any pressure from 0 to 100~psi is allowed for one minute after an engine reaches idle. At military power and above it must be at least 15~psi above the idle pressure. At less than +1~g it may fall to 0~psi#to[pages 5-3 and 5-5].
- *Nozzle.* At military power on the ground the nozzle is 30~% open or less#to[figure 5-2, note 6, page 5-5].

=== Jet fuel starter limits

- The #term("JFS") shows its READY light within 10 seconds of its start, 15 seconds below 0~°F (−18~°C).
- It may turn an engine for 90 seconds at most; after a #term("hot start") for 150 seconds.
- Wait 10 seconds between the first engine reaching idle and the start of the second. After more than 90 seconds of turning an engine, wait 20 seconds before turning it again or shutting the starter down.

The limits are the flight manual's#to[figure 5-4, page 5-9]. How a start goes is in @cold-start.

=== Fuel limits

- *Fuels.* JP-4 is the primary fuel. JP-8, JP-5, their NATO grades and commercial Jet A-1 and Jet B are alternate fuels and may be mixed with it in any proportion. With an alternate fuel a ground start below −20~°C makes more smoke and takes longer to light, and no ground start is made with the fuel below −40~°C#to[page 5-1].
- *Negative g.* Flight at negative g is limited to 10 seconds at every power setting#to[page 5-4].
- *External tanks.* Stopping their transfer while they are partly full can move the centre of gravity the wrong way. With the pitch #term("CAS") off, stop it only in an emergency#to[page 5-4].

=== Hydraulic pressure

The three gauges read 2,750 to 3,250~psi with nothing moving, and 2,000 to 2,750~psi while the controls move fast. The most is 3,400~psi#to[figure 5-1, page 5-3].

#in-sim[
  - *The start.* It has one limit: the throttle leaves OFF at 18~% RPM or more. Below it the start is a hot start (@emergency-hot-start).
  - *The gauges.* An engine passes its temperature limit or loses its oil pressure only as a simulated failure or in a start (@emergency-stall, @emergency-oil, @emergency-hot-start). Flying alone passes no temperature, RPM or oil-pressure limit.
  - #term("Not modelled"): the starter's time limits, the negative-g limit, the kinds of fuel, nozzle failures.
]
