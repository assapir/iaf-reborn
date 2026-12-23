#import "src.typ": *

The environmental control system (#term("ECS")) gives conditioned air and pressure to the cockpit and the avionics, and also the windshield's anti-fog and anti-ice air, the anti-g, the canopy seal and the fuel pressurisation. It runs on bleed air from both engines. With the air source knob or the cabin temperature switch OFF, the avionics' cooling goes to ram air by itself, as it does whenever the compressor inlet duct pressure falls#to[section I, "Environmental control system (ECS)"].

=== Controls

The air conditioning control panel on the right console holds:

#table(columns: (24%, 1fr), table.header[*Control*][*Positions and effect*],
  [Air source knob], [BOTH: bleed air from both engines. L ENG shuts off the right engine's bleed air, R ENG the left's, OFF both. With OFF, the avionics' cooling goes to ram air and may overheat; watch the ECS caution#to[section I, "Air source knob"].],
  [Air flow selector], [MAX, NORM, MIN: the cockpit's flow at the pilot's choice; the step from MIN to MAX is not always felt.],
  [Cabin temperature knob and switch], [The switch AUTO holds the temperature set on the knob; MANUAL lets the knob change it without holding it; OFF turns off the cockpit air, the avionics air and the anti-fog, puts the avionics on ram air, and leaves the canopy seal, the fuel pressurisation, the radar waveguide, the anti-g and the windshield anti-ice working#to[section I, "Cockpit temperature control"].],
  [Anti-fog switch], [NORMAL, HOT or COLD (the cockpit temperature knob then sets the air's temperature, from colder to hotter than normal); electrically held, it returns to NORMAL when power is lost.],
  [Emergency vent handle (right main instrument sub-panel)], [Turned 45° counterclockwise, it dumps the cabin pressure; drawn out, it shuts off the ECS air to the cockpit, sends all cooling air to the avionics and lets ram air into the cockpit, in proportion to how far the handle is drawn; at full travel it locks. Pushed in and turned clockwise, it restores normal operation. Drawn, it selects hot anti-fog air#to[section I, "Emergency vent control"].],
)

=== Pressure

The cockpit pressure regulator is automatic, with a differential of 5 psi at height. The cockpit pressure altimeter (0 to 50,000 ft) is on the right main instrument panel (#row("CABIN_ALT"))#to[section I, "Cockpit pressurization", figure 1-49].

=== Cautions

- *ECS.* Overtemperature or low air flow in the avionics cooling air. It may light in low-speed flight at high power or in idle descents even when the system works. With one engine on the ground, selected avionics are switched off by themselves.
- *L BLEED AIR and R BLEED AIR.* A bleed air leak between the engine and the primary heat exchanger.
- *DSPL FLO LO.* Too little cooling air for the cockpit displays, found from the pressure difference between the cabin and the display cooling line#to[section I, "ECS caution", "Display flow low caution"].

=== Anti-ice and anti-fog

The engine anti-ice is described with the engines (@engine). The windshield anti-ice switch (ON, OFF) sends hot air from the primary heat exchanger to the windshield's exterior nozzle; using it in non-icing conditions may damage the windshield. The WINDSHLD HOT caution says the anti-ice air is too hot; it does not measure the glass, so it may not warn of damage coming#to[section I, "Anti-icing systems", "Windshield anti-ice switch"]. The pitot heat is described with the instruments (@instruments).

#in-sim[
  - *Pressure.* AIR SOURCE (BOTH, L ENG, R ENG, OFF) with its engine running keeps the cabin on its schedule; at OFF the cabin climbs to the jet's height. The cockpit pressure altimeter (#row("CABIN_ALT")) shows it.
  - *Oxygen.* #row("OXY_SUPPLY") at ON, the 100 % lever (#key("Oxygen regulator 100% / NORMAL")) and the emergency lever (#key("Oxygen emergency lever: next position (EMERGENCY / NORMAL / TEST MASK)")) draw on the 10 litres of LOX; the gauge on the right console shows what is left. The OXY TEST button held runs its needle to 0. Without oxygen above a cabin height of 10,000 ft #sym.arrow.r *the crew loses consciousness within the time of useful consciousness.*
  - *Temperature and anti-g.* TEMP AUTO holds the knob's temperature, MAN lets the outside air pull on it. The ANTI-G TEST button fills the suit. A cockpit above 30 °C or below 10 °C is called out.
  - *Hypoxia.* The view narrows into a tunnel before consciousness is lost.
  - *Fog and vent.* The windshield fogs when the air is much warmer than the glass and no hot air reaches it; #row("ANTI_FOG") at HOT clears it fast. #row("EMER_VENT") pulled dumps the cabin's pressure, shuts off the cockpit's ECS air and sends hot air to the windshield.
  - The windshield anti-ice and the pitot heat switches are drawn and move only: the sim has no icing (#row("ANTI_ICE_WSHLD"), #row("ANTI_ICE_PITOT")).
  - *Caution.* OXY LOW shows on the displays with MASTER CAUTION when the gauge reads under 4 litres, in the test too (@warnings).
  - #term("Not modelled"): the avionics' cooling, the ECS, bleed air and display flow cautions.
]
