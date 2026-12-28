#import "src.typ": *

The engines' limits are read on their gauges: #term("RPM"), #term("FTIT") and oil pressure (@engine). Past a limit an engine can be damaged at once or lose life, so the pilot reduces its power and lands (@emergency-engine). Each engine has its own gauges and its own limits.

=== Engine limits <limits-engine-table>

#table(
  columns: (auto, auto, auto, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Condition*], [*FTIT, °C*], [*RPM, %*], [*Oil pressure, psi*]),
  [Start on the ground], [680], [], [],
  [Idle on the ground], [], [], [15 to 80],
  [Military power and afterburner, on the ground], [960, for 30 seconds at most], [94], [30 to 80],
  [Transient, on the ground], [970, for 30 seconds at most], [94], [30 to 80],
  [Air start], [800], [], [],
  [Idle in flight], [], [], [15 to 80],
  [Military power and afterburner, in flight], [970], [96], [30 to 80],
  [Transient, in flight], [990, for 10 seconds at most], [96], [30 to 80],
)
The limits are the flight manual's; the figure names no engine model#to[section V, "Engine limitations", figure 5-2, page 5-3]. That they hold for the #jet.short's F100-PW-229 engines is inferred.

- *Fluctuation.* The gauges may swing by ±10~°C, ±1~% RPM and ±10~psi of oil pressure inside the limits. Several gauges swinging together, or short swings with surges of thrust, mean a fault of the engine control. The nozzle may swing by ±2~% at military power and above, and not at all below it#to[figure 5-2, notes 3, 4 and 6, page 5-3].
- *Oil pressure.* Any pressure from 0 to 100~psi is allowed for one minute after an engine reaches idle. At military power and above it must be at least 15~psi above the idle pressure. At less than 0~g it may fall to 0~psi#to[figure 5-2, notes 5, 7 and 8, page 5-3].
- *Nozzle.* At military power the nozzle is 30~% open or less#to[figure 5-2, note 9, page 5-3].
- *VMAX.* The switch that raises the engines' temperature and speed above Mach 1.1 is prohibited#to[figure 5-2, note 1, page 5-3; section I, "VMAX Switch"].

=== Jet fuel starter limits

- The #term("JFS") must show its READY light within 10 seconds of its start, 15 seconds below 0~°F (−18~°C).
- It may turn an engine for 90 seconds at most; after a #term("hot start") for 150 seconds.
- Wait 10 seconds between the first engine reaching idle and the start of the second. After 90 seconds of turning an engine, wait 20 seconds before turning it again or shutting the JFS down.

The limits are the flight manual's#to[section V, "Systems limitations", figure 5-4, page 5-5]. The start itself is in @cold-start.

=== Fuel limits

- *Fuels.* JP-4 is the primary fuel. JP-8, JP-5, their NATO grades and commercial Jet A, Jet A-1 and Jet B are alternate fuels and may be mixed with it in any proportion. With an alternate fuel a ground start below −20~°C makes more smoke and takes longer to light, and no ground start is made with the fuel below −40~°C#to[section V, "Primary fuel" and "Alternate fuel", page 5-1].
- *Negative g.* Flight at negative g is limited to 10 seconds at every power setting#to[section V, "Negative G flight", page 5-6].
- *External tanks.* Do not stop the external tanks' transfer while they hold fuel: the internal fuel keeps feeding the engines while the external fuel moves, and the centre of gravity can pass its limit. With the pitch #term("CAS") off, stop it only in an emergency#to[section V, "External fuel transfer", page 5-6].

#in-sim[
  - *The engines.* Each engine has its own start, spool, fuel flow and damage; above IDLE one throttle setting drives both. The engine monitor display shows each engine's RPM, temperature, fuel flow, nozzle position and oil pressure.
  - *The start.* It has one limit: the throttle leaves OFF at 18~% RPM or more. Below it the start is a hot start (@emergency-ground).
  - An engine passes its temperature limit or loses its oil pressure only as a simulated failure or in a start (@emergency-stall, @emergency-oil, @emergency-hot-start). Flying alone passes no temperature, RPM or oil-pressure limit.
  - #term("Not modelled"): the JFS's time limits, the negative-g limit, the kinds of fuel, nozzle failures.
  - #row("VMAX") moves; the F100-PW-229 does not respond to it#to[section I, "VMAX Switch -229 Engines"], in the sim as in the jet.
]
