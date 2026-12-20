#import "../ch4/src.typ": *

The flight manual's appendix A gives the F-15E's performance as charts: take-off, climb, range, endurance, descent, landing and combat. The figures below are its worked examples, each a point the manual reads off its own charts; the charts give every other point.

#e220

=== Take-off <performance-takeoff>

#table(
  columns: (1fr, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Case: 75,000 lb, conformal tanks and wing stores, maximum thrust*], [*Figure*]),
  [Ground run, no wind, 20~°C, 2,000 ft pressure altitude], [4,050 ft],
  [The same with 25 kt of headwind], [3,100 ft],
  [Distance to clear a 50~ft obstacle, with that headwind], [5,400 ft],
  [Least speed at which the take-off can go on after an engine fails, 9,000 ft of runway, density ratio 0.90], [172 KCAS],
  [Greatest speed at which the take-off can be stopped on a hard dry runway, the same case], [125 KCAS],
  [Climb on one engine, maximum thrust, 204 KCAS, sea level, 5~°C, wing stores, drag index 100], [+1,200 ft/min],
)
The figures are the worked examples of the take-off charts#to[appendix A, part 3: "Takeoff distance charts", the sample problem, page A3-5; the minimum go speed, maximum abort speed and single engine rate of climb charts' sample problems, pages A3-2 to A3-7]. Rotate at the speed of the take-off speeds chart and hold 10° to 12° of pitch#to[section II, "Takeoff", page 2-13].

=== Climb and ceiling

#table(
  columns: (1fr, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Case*], [*Figure*]),
  [Military thrust climb to 20,000 ft, 60,000 lb, drag index 120, a day 10~°C above standard], [6.0 min, 1,700 lb of fuel, 35 NM],
  [Combat ceiling at maximum thrust, both engines, 55,000 lb, conformal tanks and four AIM-7F (drag index 18.6)], [49,700 ft],
)
The figures are the worked examples of the climb and combat ceiling charts#to[appendix A, part 4, "Climb charts", the sample problem, page A4-1; "Combat ceiling charts", the sample problem, page A4-2].

=== Cruise

At 55,000 lb and 30,000 ft, with the conformal tanks and four AIM-7F, the jet cruises at Mach 0.855, 510 KTAS, on 6,600 lb of fuel an hour: 0.078 NM a pound#to[appendix A, part 5, "Constant altitude cruise", the sample problem, page A5-3].

=== Speed and acceleration

#table(
  columns: (1fr, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Case: conformal tanks, four AIM-7 and four AIM-9*], [*Figure*]),
  [Greatest level Mach, 35,000 ft, 52,500 lb, standard day], [Mach 1.52],
  [Acceleration from Mach 0.8 to 0.9, 10,000 ft, 58,100 lb, maximum thrust], [6 seconds],
)
The figures are the worked examples of the level flight envelope and level flight acceleration charts#to[appendix A, part 9, the level flight envelope and level flight acceleration charts' sample problems].

=== Stall and approach

#table(
  columns: (1fr, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Case*], [*Figure*]),
  [Stall in level flight, power off, gear and flaps up, 45,000 lb], [about 130 KCAS],
  [The same at 60,000 lb], [about 155 KCAS],
  [Stall, gear and flaps down, maximum thrust, 40,000 lb, 15° of bank, 10,000 ft], [107 kt],
  [Approach speed, flaps down, 50,000 lb], [174 kt],
  [Landing roll, 40,000 lb, 20~°C, 2,000 ft, 15 kt of headwind, dry runway], [4,500 ft],
  [The same over a 50~ft obstacle], [5,600 ft],
)
The two power-off stall speeds are read off the stall speeds chart#to[appendix A, part 1, figure A1-6, "Stall speeds, military thrust", page A1-13; read off the chart]\; the others are the worked examples of the stall speeds, approach speed and landing distance charts#to[appendix A, part 1, "Stall speeds charts", the sample problem; part 8, "Landing approach speed chart" and "Landing distance chart", the sample problems].

#in-sim[
  #table(
    columns: (1fr, auto),
    stroke: none,
    inset: (x: 6pt, y: 3.5pt),
    table.header([*Measure*], [*#jet.short*]),
    [Thrust at sea level, standing, both engines: military power / full afterburner], [2 × 17,800 / 2 × 29,160 lb],
    [Greatest level speed at sea level], [Mach 1.24],
    [Greatest level speed at 40,000 ft], [Mach 2.28],
    [Least speed at 1 g, power off, flaps up], [155 KCAS],
    [Turn at 420 kt, 10,000 ft, full back stick], [15.2° a second at 5.3 g],
    [Fuel flow at sea level, both engines: military power / full afterburner], [28,000 / 122,100 lb an hour],
  )
  The weight is the #jet.short's with full internal fuel and the conformal tanks, no stores: 59,665 lb. Stores lower every figure but the thrust. The thrust is the F100-PW-229’s rating; installed, the engines give 0.913 of it at military power and 0.893 at full afterburner.

  To compare with the charts above, the flight model is flown with the manual's own F100-PW-220 engines, on a standard day. Its lift, drag, the engines' installation and their fuel consumption are fitted to 120 of the manual's figures at once (inferred: the F-15’s own wind-tunnel data are open):

  #table(
    columns: (1fr, auto),
    stroke: none,
    inset: (x: 6pt, y: 3.5pt),
    table.header([*Measure, F100-PW-220s*], [*Sim (manual)*]),
    [Stall in level flight, power off, flaps up, 59,665 lb], [155 KCAS (155)],
    [Approach speed, flaps down, 50,000 lb], [174.4 kt (174.1)],
    [Cruise at 55,000 lb, 30,000 ft, Mach 0.85: fuel flow], [6,505 lb an hour (6,600)],
    [Climb to 20,000 ft, 60,000 lb, military thrust, a standard day], [5.2 minutes (5.2)],
    [Combat ceiling, maximum thrust, 55,000 lb], [49,110 ft (49,700)],
    [Acceleration from Mach 0.8 to 0.9, 10,000 ft, 58,100 lb], [7.0 seconds (6.7, read off the chart)],
    [Greatest level speed, 35,000 ft, 52,500 lb, eight missiles], [Mach 1.52 (1.52)],
  )
  The manual's figures here are read off its charts for a standard day, so two of them differ from the worked examples in the tables above: the climb (6.0 minutes there, on a day 10~°C hotter and at drag index 120) and the acceleration (6 seconds there, the example's rounded answer).
  On its own F100-PW-229s, at the same weights, the #jet.short's combat ceiling is about 51,800 ft, the climb to 20,000 ft takes about 3.2 minutes and Mach 0.8 to 0.9 about 5.1 seconds.
]
