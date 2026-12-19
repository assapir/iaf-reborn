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
The two power-off stall speeds are read off the stall speeds chart#to[appendix A, part 1, figure A1-6, "Stall speeds, military thrust", page A1-13; read off the chart]; the others are the worked examples of the stall speeds, approach speed and landing distance charts#to[appendix A, part 1, "Stall speeds charts", the sample problem; part 8, "Landing approach speed chart" and "Landing distance chart", the sample problems].

#in-sim[
  #table(
    columns: (1fr, auto),
    stroke: none,
    inset: (x: 6pt, y: 3.5pt),
    table.header([*Measure*], [*#jet.short*]),
    [Thrust at sea level, standing, both engines: military power / full afterburner], [2 × 17,800 / 2 × 29,160 lb, the -229's ratings; installed, 0.913 and 0.912 of them],
    [Stall in level flight, power off, flaps up, at a weight], [155 KCAS at 59,665 lb (the manual: 155)],
    [Approach speed, flaps down, 50,000 lb], [174.3 kt (the manual: 174.1)],
    [Cruise at 55,000 lb, 30,000 ft, Mach 0.85: fuel flow], [6,490 lb an hour (the manual: 6,600)],
    [Climb to 20,000 ft, 60,000 lb, military thrust], [4.9 minutes on a standard day (the manual: 5.2 minutes)],
    [Combat ceiling, 55,000 lb], [49,750 ft (the manual: 49,700)],
    [Acceleration from Mach 0.8 to 0.9, 10,000 ft, 58,100 lb], [7.0 seconds (the manual's standard-day curve: 6.7)],
    [Greatest level speed, 35,000 ft, 52,500 lb, eight missiles], [Mach 1.55 (the manual: 1.52)],
    [Fuel flow at sea level: military power / full afterburner], [about 27,000 / 113,000 lb an hour, both engines],
  )
  The figures from the stall down are the sim's flight model flown with the manual's own F100-PW-220 engines, on a standard day, so that they compare with the charts: its lift, drag and the engines' installation are fitted to 29 of the manual's figures at once (inferred: the F-15's own wind-tunnel data are open).

  The sim's #jet.short flies its F100-PW-229s, with more thrust than the charts' engines: at the same weights its combat ceiling is about 53,400 ft, the climb to 20,000 ft takes about 3 minutes, Mach 0.8 to 0.9 about 5 seconds, and clean it reaches about Mach 2.2 at 40,000 ft and Mach 1.13 at sea level. Stores lower every figure but the thrust.
]
