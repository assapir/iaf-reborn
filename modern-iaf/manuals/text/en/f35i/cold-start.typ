#import "/modern-iaf/manuals/layout/manual.typ": *
#let jet = book.jet
// The pictures' captions.
#let caps = (
  gear_panel: [The gear panel, left of the display.],
  front: [Under the display: the #term("HMD") knob and MASTER ARM.],
  master_caution: [The MASTER CAUTION light, right of the standby display.],
  start_panel: [The start panel on the left console.],
  engine: [The ENGINE panel on the left console, aft of the throttle: the ENG switch under its red guard.],
  canopy: [The CANOPY lever on the left wall, over the ENGINE panel.],
  seat: [The SEAT lever on the left side of the seat.],
  fcs_reset: [The FCS/ENG RESET button on the left console, forward of the throttle.],
)
#let ayton = [#footnote[Mark Ayton, "Blue Sky OPS", AIR International, 26 April 2012, quoted on F-16.net, "Engine start up procedure": three switch selections (battery, IPP, engine), and "After 90 seconds, if there are no problems, the aircraft declares itself ready for flight" (checked 18 November 2026), #link("https://www.f-16.net/forum/viewtopic.php?p=317934").]<ayton>]

This procedure takes the #jet.name from a cold, dark jet on its parking spot to a climb with the gear up. It follows the jet's checklist card. The start takes about a minute and a half: the jet tests itself for 90 seconds from the moment the #term("IPP") is on.

#idx("Self test")#idx("Checklist card, sources")#note[No F-35 checklist is public. The one public description of the start gives three switch selections, battery, #term("IPP") and engine, and a 90-second self test#ayton. Those four steps of the card follow it. Every other step, and the order of the sections, is inferred from the F-16's normal procedures and from this cockpit.]

The sim ticks the steps it can check. A step marked ○ is one it does not check, in most cases because the system is #term("not modelled"): read it and go on.

=== Before you begin <cold-start-before>

- *The jet.* The jet is parked with the engine off, no electrical power and the canopy open.
- *The checklist.* #key("Checklist notebook") raises the #term("notebook"). Its CHECKLIST tab shows the same steps as this section, ticks each one the sim sees done, and marks the current step in yellow. See the #other("game", "notebook").
- *The controls.* A click moves a switch one position. Some steps also have a key, shown in the Key column. See the #other("game", "clicking").
- *Clearances.* Four points of this procedure need a clearance: the engine start, the taxi, the line-up and the take-off. How to ask for one, and what follows a move made without it, is in the #other("game", "tower").
- *In the sim.* This section says what each action does to the jet.

#idx("Clearances")The procedure has eight phases. Seven are sections of the checklist card; the take-off itself is flown, not read.

#phases(
  ("before_start", "start", "after_start", "before_taxi", "taxi", "before_takeoff", "after_takeoff"),
  ([No.], [Phase of the card], [Steps], [Ticked by the sim]),
)

=== Before engine start <cold-start-before-start>

These steps check that the cockpit is safe to power.

#steps(
  "before_start",
  captions: caps,
  seen: (
    park_brake: [Switch holds the wheels],
    master_arm_safe: [Switch at SAFE],
    alt_gear_norm: [Handle in, guard down],
    land_taxi_off: [Switch at OFF],
    gear_down: [Handle down],
  ),
  notes: (land_taxi_off: [At night, with the gear down and the generator on line, TAXI lights the taxi light and LAND the landing light. See @lighting for the exterior lights and night use.]),
  figs: ("gear_panel", "front"),
)

=== Engine start <cold-start-start>

Get the start-up clearance first.

The integrated power pack (IPP) is a small turbine. It powers the jet on the ground and turns the engine. Three switches start the jet: #row("BATT"), #row("IPP") and #row("ENG").

#idx("IPP")#caution[Wait 10 seconds after IPP – ON before you set the ENG switch to NORM. The IPP is what turns the engine: until it is up to speed the switch goes back to MOTOR and nothing starts. Wait, then select NORM again.]

#steps(
  "start",
  captions: caps,
  seen: (
    main_power: [The lamps come alive],
    starter: [The 90-second self test starts; the IPP whines up to speed in 10 seconds; the display lights 3 seconds later],
    engine: [The engine cranks, lights and runs up to idle in about 35 seconds],
    selftest: [The helmet shows steering when the test is done],
  ),
  figs: ("start_panel", "engine"),
  notes: (
    starter: [The display runs on the IPP's power.],
    engine: [#key("Start engine") does steps 1 to 3 by itself and closes the canopy.],
    selftest: [Nothing to do but wait. When the test is done, the navigation system is ready.],
  ),
)

=== After engine start <cold-start-after-start>

#steps(
  "after_start",
  captions: caps,
  seen: (
    hmd: [Helmet shows flight symbols],
    displays: [Brightness steps by 2.5~%],
    icaw: [MASTER CAUTION light out],
  ),
  figs: ("front", "master_caution"),
  notes: (
    hmd: [The helmet serves as the head-up display. With the knob at OFF the helmet shows nothing.],
    icaw: [The step is ticked while the MASTER CAUTION light is out.],
  ),
)

=== Before taxi <cold-start-before-taxi>

#steps(
  "before_taxi",
  captions: caps,
  seen: (
    canopy: [Canopy down in about 10 seconds],
    seat_arm: [Lever at ARM],
    taxi_light: [Taxi light on at night],
    lights_master: [Red and green lights on the wingtips (an outside view shows them)],
    park_brake_off: [Wheels free to roll],
  ),
  figs: ("canopy", "seat", "gear_panel"),
  notes: (
    canopy: [The CANOPY lever is on the left wall, aft of the throttle: look left and down, or use its key.],
    taxi_light: [Exterior lights: @lighting.],
  ),
)

=== Taxi <cold-start-taxi>

Get the taxi clearance; it names the runway. Release #ctl("PARK_BRAKE") (#key("Parking brake (set / off)")), add a little throttle and follow the taxiway signs to that runway's holding point. Hold #key("Wheel brakes (hold)") to slow down.

#steps(
  "taxi",
  captions: caps,
)

At the holding point, stop and get the line-up clearance.

=== Before take-off <cold-start-before-takeoff>

Do these steps at the holding point or lined up, before the take-off clearance.

#steps(
  "before_takeoff",
  captions: caps,
  seen: (
    fcs_reset: [Button moves],
    cautions: [MASTER CAUTION light out],
    landing_light: [Landing light on at night],
  ),
  notes: (
    fcs_reset: [The button moves only: battle damage and set FCS DEGD failures stay after a reset.],
    landing_light: [Exterior lights: @lighting.],
  ),
  figs: ("fcs_reset", "master_caution", "gear_panel"),
)

=== Take-off <cold-start-takeoff>

The take-off is flown from memory. It is not on the card.

+ Line up on the runway's centreline.
+ Stop.
+ Get the take-off clearance.
+ Set full power: #key("Throttle military power"), or #key("Afterburner stage 2") with a heavy load.
+ Keep the jet on the centreline with the rudder.
+ #idx("Lift-off speed")At about 170 kt, 10 kt before the take-off speed (the sim's: about 181 kt at a full internal load; the real jet's lift-off speed is open), ease the stick back and let the jet fly off.
+ When the jet climbs, go on with the next phase.

=== After take-off <cold-start-after-takeoff>

#steps(
  "after_takeoff",
  captions: caps,
  seen: (
    gear_up: [Handle light on while moving, then out; gear up on the #term("PCD")],
    landing_light_off: [Landing light off],
  ),
  notes: (landing_light_off: [Exterior lights: @lighting.]),
  figs: ("gear_panel",),
)

=== If the start goes wrong <cold-start-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [The IPP switch does nothing.], [No electrical power.], [Set #ctl("BATT") to ON, then #ctl("IPP").],
  [The ENG switch does not move.], [Its guard is down.], [Click #row("ENG_GUARD") once to lift the guard, then click #ctl("ENG") to MOTOR and to NORM.],
  [The ENG switch goes back to MOTOR and nothing starts.], [The IPP is not running, or not yet up to speed.], [Check that #ctl("IPP") is at ON, wait until 10 seconds after it, and set #ctl("ENG") to NORM again.],
  [The helmet shows no steering.], [The self test is still running, or #ctl("HMD_MODE") is at OFF.], [Wait until 90 seconds after #ctl("IPP") – ON, and set #ctl("HMD_MODE") to AUTO or DAY.],
)
