#import "../src.typ": *

The environmental control system (#term("ECS")) gives conditioned air and pressure to the cockpit and the avionics. It also gives the windshield's anti-fog and anti-ice air, the air of the anti-g suit and the canopy's seal, and the pressure in the fuel tanks. It runs on bleed air from both engines#to[page 1-39].

=== Controls

#facts(
  [#row("AIR_SOURCE")], [BOTH: bleed air from both engines. L ENG or R ENG: from that engine only. OFF: from none, and the avionics are cooled with outside air#to[pages 1-39 and 1-40].],
  [#row("TEMP_MODE")], [AUTO holds the temperature set on #row("TEMP_KNOB"). MANUAL lets the knob change it without holding it. OFF turns off the air to the cockpit, the avionics and the windshield's anti-fog; the avionics are then cooled with outside air#to[page 1-41].],
  [#row("ANTI_FOG")], [The windshield's anti-fog air: NORMAL, HOT or COLD. It returns to NORMAL when power is lost#to[page 1-41].],
  [#row("EMER_VENT")], [Turned 45° to the left, it dumps the cabin's pressure. Pulled out, it shuts off the conditioned air to the cockpit, lets outside air in and makes the anti-fog air hot. The further out, the more air; at full travel it locks. Pushed in and turned back, it restores normal operation#to[page 1-41].],
)

=== Pressure

The cockpit's pressure is regulated by itself. #row("CABIN_ALT") shows the pressure as an altitude, 0 to 50,000 ft#to[page 1-41].

=== Anti-ice

The windshield's anti-ice switch, #row("ANTI_ICE_WSHLD"), blows hot air over the outside of the glass. Used without ice, it can damage the windshield#to[page 1-42]. The engines' anti-ice is in @engine, the pitot heat in @instruments.

=== Caution lights

- *ECS*: the avionics' cooling air is too hot or too little. The light may come on at low speed with high power, or in an idle descent, with nothing wrong. On the ground with one engine, some avionics are turned off by themselves#to[page 1-41].
- *L BLEED AIR, R BLEED AIR*: a leak or an overheat in that engine's bleed air#to[page 3-42].
- *WNDSHLD HOT*: the windshield's anti-ice air is too hot#to[page 1-42].

#in-sim[
  - *Pressure.* #row("AIR_SOURCE") with its engine running keeps the cabin on its schedule. At OFF #then[the cabin climbs to the jet's altitude,] and #row("CABIN_ALT") shows it.
  - *Temperature.* AUTO holds 15 to 30~°C by the knob. At MANUAL the outside air pulls on it, and at OFF the cockpit drifts to the outside temperature.
  - *Fog.* The windshield fogs when the cockpit's air is much warmer than the glass and no hot air reaches it. #row("ANTI_FOG") at HOT clears it fast.
  - *Vent.* #row("EMER_VENT") pulled dumps the cabin's pressure, shuts off the conditioned air and sends hot air to the windshield.
  - *#term("Not modelled").* Icing: the three anti-ice switches move only. The avionics' cooling, the bleed air's leaks and the caution lights above.
]
