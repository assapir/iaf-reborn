#import "../src.typ": *

The switches on the stick and the throttles work the radar, the weapons, the radios and the decoys, so that the hands stay on the controls in a fight. The upgraded Baz has the stick and throttle grips of the later F-15C#twz-cockpit. The tables give the flight manual's use of each switch, and the notes at the end give the sim's#to[pages 1-6 and 1-27].

=== The stick

#facts(
  [#row("hotas_trigger")], [The first detent runs the #term("HUD") camera. The second fires the gun.],
  [#row("hotas_pickle")], [Launches the selected missile or releases the selected bomb.],
  [#row("hotas_auto_acq")], [Forward: the wide close-combat scan; pressed again, the boresight. Aft: the vertical scan. Down: back to search. With the slipway open it lets go of the tanker's boom.],
  [#row("hotas_nws")], [In the air, uncages and cages the seeker of a short-range missile. On the ground, held, gives the nosewheel its full angle.],
  [#row("hotas_paddle")], [Switches off the autopilot's modes in the air, and the nosewheel steering on the ground.],
  [#row("hotas_trim")], [Trims the jet in pitch and roll.],
)

=== The throttles

#facts(
  [#row("hotas_wpn_mode")], [Forward: medium-range missiles (MRM). Centre: short-range missiles (SRM). Aft: the gun. Each selects the air-to-air master mode.],
  [#row("hotas_tdc")], [Moves the cursor on the radar scope. Pressed and let go, it takes the target under the cursor.],
  [#row("hotas_boat")], [Forward: the next missile. Aft: drops the target.],
  [#row("hotas_ant_elev")], [Turns the radar's antenna up and down.],
  [#row("hotas_coolie")], [Down: the missile and the radar look straight ahead. Outboard: asks the contacts who they are. Up: from target to target.],
  [#row("hotas_mic")], [Forward transmits on UHF 1, aft on UHF 2.],
  [#row("hotas_spdbrk")], [Aft extends the speed brake, forward retracts it, the centre holds it.],
  [#row("hotas_cmd")], [Runs the chaff and flare dispenser.],
)

#in-sim[
  - *Keys.* Each switch moves while a key of the same function is held:
    #table(columns: (30%, 1fr), stroke: none, inset: (x: 5pt, y: 3pt),
      fill: (_, y) => if calc.even(y) { paper },
      table.header[*Switch*][*Key*],
      [Trigger], [#key("Gun trigger").],
      [Weapon release], [#key("Release selected weapon").],
      [Auto acquisition], [#key("Radar submode / ACM pattern").],
      [Nosewheel steering], [#key("Missile seeker: UNCAGE / CAGE").],
      [Paddle], [#key("Paddle switch: autopilot interrupted (hold)").],
      [Weapon mode], [#key("Missile override (MSL OVRD)") for MRM, #key("Dogfight (DGFT)") for SRM, #key("Weapon mode select GUN") for the gun.],
      [TDC], [The radar cursor keys, for example #key("Slew EO sensor / radar cursor up")\; let go: #key("Radar: bug / lock (TMS up)").],
      [Missile reject], [Forward: #key("Next air-to-air weapon"). Aft: #key("Radar: drop bug / lock (TMS down)").],
      [Antenna], [#key("Radar antenna up (hold)") and #key("Radar antenna down (hold)").],
      [Multi-function], [Up: #key("Next waypoint"), the next steerpoint. Down: #key("Radar boresight (hold)"). Outboard: #key("AIFF: scan interrogation (TMS left)").],
      [Microphone], [#key("Microphone switch forward: transmit on UHF 1 and call") and #key("Microphone switch aft: transmit on UHF 2 and call").],
      [Speed brake], [#key("Speedbrakes open / close") and #key("Speedbrakes close").],
      [Dispenser], [#key("CMS forward: run the CMDS program") (@ew).],
    )
  - *Auto acquisition.* One key does all its work: in search it steps the search mode, and in close combat the scan (@radar).
  - *The castle switch*, #row("hotas_castle"), has no public description for this jet. In the sim it steps the pages of the colour display (@displays).
  - *Trim.* #key("Roll trim left"), #key("Roll trim right"), #key("Pitch trim nose up") and #key("Pitch trim nose down") work the trim switch.
  - *#term("Not modelled").* The HUD camera, the multi-function switch inboard, and #row("hotas_laser").
]
