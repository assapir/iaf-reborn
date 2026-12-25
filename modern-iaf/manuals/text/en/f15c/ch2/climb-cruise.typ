#import "../src.typ": *

This section takes the #jet.name from the end of the card's last take-off step (@cold-start) to the start of the approach. The card has no section for the climb and the cruise: the flight manual gives them as techniques.

=== The climb <climb>

#idx("Climb schedule")#facts(
  [*MIL*], [350~kt to Mach 0.90, then hold the Mach to the cruise height#to[page 2-9].],
  [*MAX*], [350~kt to Mach 0.95. If the Mach passes 0.95 at 40° of pitch, hold the 40°#to[page 2-9].],
)

In afterburner the nozzles open with each segment, and the thrust and the fuel flow rise smoothly#to[page 2-9].

=== The cruise <cruise>

On the angle of attack gauge, 12 units give about the best cruise and 14.5 units the longest endurance#to[page 2-9]. Through the flight, watch the engines, the cabin pressure, the oxygen and the fuel#to[page 2-9].

=== Fuel monitoring <cruise-fuel>

#idx("Fuel monitoring")The fuel moves from the external and conformal tanks into the internal tanks, and from there to the feed tanks (@fuel). These rules keep it honest#to[page 2-10]:

- *Low and fast*, the engines can burn up to 150,000~lb an hour, 2,500~lb a minute. That can be more than the transfer moves. Check the fuel more often.
- *The gauge can read high.* The real fuel can be more than 1,000~lb less than it shows.
- *Compare the internal pointer with the total.* It shows whether the external fuel moves.
- *External wing tanks.* One may keep its fuel until the other is empty. With one full external wing tank's imbalance the jet flies safely below 30 units of angle of attack.
- *Three external tanks.* To check that the centreline tank transfers, set the wing tanks' switch to STOP TRANS, watch the centreline tank, and set it back to NORM.

=== Holding and descent <descent>

#idx("Holding speed")Hold at 250~kt. For a penetration, set about 72~% #term("RPM"), lower the nose about 10° and let the speed rise to 300~kt; the speed brake gives a steeper descent. Approaching the final fix, slow to 200 to 250~kt and lower the gear and the flaps#to[page 2-10]. Before a descent that may fog the windshield, set its air to hot#to[page 2-11].

#in-sim[
  - *Power.* #key("Throttle military power") is MIL; #key("Afterburner stage 1") and #key("Afterburner stage 2") the afterburner. Both engines answer the one throttle together.
  - *Climb and cruise* follow the flight model; the climbs and the speeds are in @handling-performance.
  - *Fuel.* The transfer and its switches work as @fuel describes.
  - *Speed brake.* #key("Speedbrakes open (hold)") held opens it, #key("Speedbrakes close") closes it.
  - *#term("Not modelled").* The gauge's error.
]

=== If something goes wrong <climb-cruise-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [The external or conformal tanks do not empty.], [Their transfer switch is at STOP TRANS.], [Set #row("FUEL_CFT"), #row("FUEL_EXT_WING") and #row("FUEL_EXT_CTR") to NORM.],
  [The jet climbs slowly or burns more fuel than expected.], [Afterburner selected, or the speed brake open.], [Close the speed brake (#key("Speedbrakes close")) and climb at MIL on the schedule above.],
  [BINGO or FUEL LOW comes early.], [High fuel flow or a fuel leak.], [Come out of the afterburner, check the fuel switches and follow @emergency-fuel.],
  [The cabin altitude climbs with the jet.], [The air source knob is at OFF.], [Set #row("AIR_SOURCE") to BOTH, L ENG or R ENG.],
)
