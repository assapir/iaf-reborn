#import "../ch1/src.typ": *

This section takes the #jet.name from the end of the card's AFTER TAKEOFF section (@cold-start) to the start of the approach. The card has no section for the climb and the cruise: the flight manual gives them as techniques.

=== The climb <climb>

#idx("Climb schedule")The climb schedule depends on the power and on the drag index of the load, a number that sums the drag of the stores (@handling-performance)#to[section II, "Climb techniques", page 2-13]:

#table(
  columns: (auto, auto, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 4pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([Power], [Drag index], [Schedule]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [MIL], [40 or less], [350 KCAS to Mach 0.88, then hold the Mach to the cruise height],
  [MIL], [40 to 100], [330 KCAS to Mach 0.83],
  [MIL], [over 100], [310 KCAS to Mach 0.74],
  [MAX], [60 or less], [350 KCAS to Mach 0.95. If the Mach passes 0.95 at 40° of pitch, hold the 40° and let the Mach rise: it comes back to 0.95],
  [MAX], [over 60], [350 KCAS to Mach 0.92, then hold Mach 0.92],
)

In afterburner the nozzles open with each segment, and the thrust and the fuel flow rise smoothly from the least to the greatest afterburner#to[section II, "Afterburner operation", page 2-13].

=== The cruise <cruise>

The best cruise and the longest endurance are flown at the Mach that the performance charts give for the load and the height (@handling-performance). Without the charts, 12 units of angle of attack give about the best cruise and 14.5 units the longest endurance#to[section II, "Inflight", page 2-14].

=== Fuel monitoring <cruise-fuel>

#idx("Fuel monitoring")The fuel moves from the external tanks and the conformal fuel tanks (@fuel) into the internal tanks, and from there to the feed tanks that feed the engines. Three rules keep it honest#to[section II, "Fuel monitoring", page 2-14]:

- *Low and fast*, the engines can burn up to 150,000 lb an hour, 2,500 lb a minute: more than the transfer can move. The feed tanks then empty early. Check the fuel more often and watch the feed tanks.
- *Manoeuvring and acceleration* make the gauge read high: the real fuel can be more than 1,000 lb less than the gauge shows.
- *With external wing tanks*, one tank can stop feeding before the other: compare the internal pointer with the total counter. The jet flies safely below 30 units of angle of attack with up to one full wing tank's imbalance.

When all the conformal tanks' fuel has gone, their transfer switch goes to STOP TRANS, so that the pumps do not run dry#to[section II, "Fuel monitoring", page 2-14].

=== Holding and descent <descent>

#idx("Holding speed")The holding speed is 250 kt. For a penetration, set about 72~% #term("RPM"), lower the nose about 10° and let the speed rise slowly to 300 kt; the speed brake gives a steeper descent. Approaching the final approach fix, slow to 200 to 250 kt and lower the gear and the flaps#to[section II, "Recommended airspeeds", page 2-15]. Before a descent from high altitude that may fog the windshield, set the windshield to hot#to[section II, "Descent check/before landing", page 2-16].

#in-sim[
  - *Power.* #key("Throttle military power") is MIL; #key("Afterburner stage 1") and #key("Afterburner stage 2") the afterburner. Both engines answer the one throttle together.
  - *Climb and cruise* follow the flight model: about 6,500 lb of fuel an hour at 30,000 ft, Mach 0.85, at 55,000 lb, as the manual's cruise table; the climbs and the speeds are in @handling-performance.
  - *Fuel* transfers in the F-15E's order (@fuel); the conformal tanks' switch at STOP TRANS holds their fuel. #term("Not modelled"): the gauge's error in manoeuvres.
  - *Speed brake:* #key("Speedbrakes open (hold)"), #key("Speedbrakes close").
]

=== If something goes wrong <climb-cruise-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [The external or conformal tanks do not empty.], [Their transfer switch is at STOP.], [Set #row("FUEL_CFT"), #row("FUEL_EXT_WING") and #row("FUEL_EXT_CTR") to NORM.],
  [The jet climbs slowly or burns more fuel than expected.], [Afterburner selected, high drag index, or speed brake open.], [Close the speed brake (#key("Speedbrakes close")) and climb at MIL on the schedule above.],
  [BINGO or FUEL LOW sounds early.], [High fuel flow or a fuel leak.], [Reduce power below afterburner, check the fuel switches and follow @emergency-fuel.],
  [The cabin altitude climbs with the jet.], [The air source knob is at OFF.], [Set #row("AIR_SOURCE") to BOTH, L ENG or R ENG.],
)
