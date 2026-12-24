#import "../ch1/src.typ": *
// The pictures' captions.
#let caps = (
  engine_panel: [The engine control panel, right console.],
  lower_right: [The #term("JFS") handle and BRAKE HOLD, under the main instrument panel on the right.],
  lower_left: [The landing gear handle, HOOK and PITCH RATIO, under the main instrument panel on the left.],
  left_fwd: [The #term("CAS") panel, the anti-skid, landing light and flap switches, left console, forward.],
  left_aft: [The sensor control panel, left console, aft.],
  right_console: [The oxygen supply lever, the anti-ice switches and LT TEST, right console.],
  front: [MASTER ARM, the fire panel and MASTER CAUTION, main instrument panel.],
  canopy: [The canopy control handle, right wall.],
  avionics: [The displays' power rockers and the #term("HUD")'s BRT knob, main instrument panel.],
)

This procedure takes the #jet.name from a cold, dark jet on its parking spot to a climb with the gear up. It follows the jet's checklist card, which keeps the sections and the order of the F-15E's normal procedures#to[section II, "Starting engines" to "Before takeoff", pages 2-6 to 2-12C]. The start takes a few minutes; most of that is the #term("INS") alignment.

The sim models this procedure in part. It ticks the steps it can check. A step marked ○ is one it does not check, in most cases because the system is #term("not modelled"): read it and go on.

=== Before you begin <cold-start-before>

- *The jet.* The jet is parked with the engines off, no electrical power and the canopy open.
- *The checklist.* #key("Checklist notebook") raises the #term("notebook"). Its CHECKLIST tab shows the same steps as this section, ticks each one the sim sees done, and marks the current step in yellow. See the #other("game", "notebook").
- *The controls.* A click moves a switch one position; a held click holds a test switch. Many steps also have a key, shown in the Key column. See the #other("game", "clicking").
- *Clearances.* Four points of this procedure need a clearance: the engine start, the taxi, the line-up and the take-off. How to ask for one is in the #other("game", "tower").

#idx("Clearances")The procedure has eight phases. Seven are sections of the checklist card; the take-off itself is flown, not read.

#phases(
  ("before_start", "start", "after_start", "before_taxi", "taxi", "before_takeoff", "after_takeoff"),
  ([No.], [Phase of the card], [Steps], [Ticked by the sim]),
)

=== Before starting engines <cold-start-before-start>

These steps are the front cockpit's interior check, in the order of its panels: the left console, the instrument panel, the right console. They set every switch for the start. The avionics stay off until the engines run#to[section II, "Front cockpit interior check", pages 2-4 to 2-7].

#steps(
  "before_start",
  captions: caps,
  figs: ("front", "avionics", "lower_left", "left_fwd", "left_aft", "right_console", "engine_panel"),
  seen: (
    main_power: [The lamps and the engine instruments come alive],
  ),
  notes: (
    anti_ice: [A warm engine restarted without the anti-ice's air can start hot#to[section II, "Starting engines", page 2-7].],
    main_power: [The F-15 has no battery switch: the generators' switches are set ON before the start, and the jet's power comes once the engines turn the generators#to[section II, "Front cockpit interior check", the engine control panel, page 2-7].],
    eng_master: [Each engine master switch opens its engine's fuel shut-off valve and powers the fuel transfer pumps; an engine couples to the JFS only with its switch ON#to[section I, "Engine master switches"]. In the sim ON lets the JFS turn the engine; OFF cuts its fuel.],
  ),
)

=== Starting engines <cold-start-start>

Get the start-up clearance first.

The jet fuel starter (#term("JFS")) is a small turbine. It runs on the jet's fuel, is spun up by a hydraulic accumulator, and turns one engine at a time through the central gearbox (@secondary-power). Each engine's #term("RPM") and #term("FTIT") show on the engine display once the emergency generator comes on line at 15 to 17~%; the other engine instruments once a main generator comes on at 56 to 58~%#to[section II, "Starting engines", page 2-7].

#caution[Do not move the ENG CONTR switches until one minute after the engine start: the central gearbox's shear section can fail, and the engine control can fall back to its secondary mode#to[section II, "Engine start", the caution, page 2-7].]

#steps(
  "start",
  captions: caps,
  figs: ("lower_right", "engine_panel", "front", "right_console"),
  seen: (
    starter: [The JFS whines up; JFS READY lights],
    engine: [The RPM climbs to idle; the generators come on line],
    lamp_test: [Every warning and caution light comes on],
    fire_test: [Both engine fire lights come on; the voice says "Warning"],
  ),
  notes: (
    starter: [If the JFS does not start, set its switch to OFF and wait 30 seconds before the next try, so that it runs down#to[section II, "JFS start", the note, page 2-7].],
    engine: [In the real jet the finger lift on the throttle couples the JFS to its engine; the engine turns, and the throttle goes to IDLE at 18~% RPM. The right engine is started first, so that the utility hydraulic pressure is checked on the right pump alone#to[section II, "Starting engines" and "Engine start", page 2-7]. In the sim one press of #key("Throttle idle") does both: the right engine starts first, then the left by itself. The finger lifts are drawn on the throttles and do not move.],
    engine_gauges: [Abort the start if no oil pressure shows within one minute#to[section II, "Engine start", the caution, page 2-7].],
    jfs_off: [After the first engine the JFS uncouples by itself and is ready for the second; after the second it shuts down by itself#to[section II, "Starting engines", page 2-7].],
    other_engine: [In the sim, once the right engine runs, the JFS turns the left engine and lights it by itself. With the right engine running, #row("JFS") or #row("JFS_HANDLE") starts the left engine alone.],
    fire_test: [In the real jet every fire light comes on and the voice warning sounds#to[section II, "Engine start", item 3, page 2-7]. In the sim the #term("AMAD") fire light and the burn-through lights come on at this test only.],
  ),
)

=== After engine start <cold-start-after-start>

This section of the card gathers the items of the flight manual's "Before taxiing (front cockpit)" that come before the taxi.

#steps(
  "after_start",
  captions: caps,
  figs: ("avionics", "lower_right", "left_aft", "left_fwd", "front"),
  seen: (
    avionics: [The displays come up],
    cautions: [MASTER CAUTION light out],
  ),
  notes: (
    avionics: [The F-15 has no avionics master switch: each system has its own; each display has its own power rocker#to[section I, "Multi-purpose display", figure 1-24, page 1-84]. #key("Avionics power") turns the three displays, the HUD and the sensor control panel's RADAR, RDR ALT and NAV FLIR on together.],
    hud_on: [The BRT knob's detented OFF removes the HUD's power; turned clockwise it powers the HUD and sets the symbols' brightness#to[section I, "HUD controls", figure 1-21, page 1-68]. In the sim a click turns the #term("HUD") off and on, and the wheel sets its brightness.],
    ins_align: [In the real jet GC, the full alignment, takes about 4 minutes and STOR, the stored-heading alignment, about 30 seconds; the INS may go to NAV once it reads OK#to[section II, "Before taxiing (front cockpit)", item 7e, page 2-8]. In the sim GC takes 8 minutes and STOR 90 seconds (@navigation).],
    to_trim: [In the real jet the stick and the rudders drive to the take-off trim and the T/O trim light comes on#to[section II, "Before taxiing (front cockpit)", item 9, page 2-9]. In the sim, held, the button runs the roll trim to its take-off position and the T/O TRIM light comes on; the sim has no pitch trim.],
    flight_controls: [The real check is made twice, with the #term("CAS") off and on, and watches the stabilators and the rudders from the cockpit#to[section II, "Before taxiing (front cockpit)", items 8 and 25, pages 2-8 to 2-11].],
  ),
)

=== Before taxiing <cold-start-before-taxi>

#steps(
  "before_taxi",
  captions: caps,
  figs: ("left_fwd", "left_aft", "lower_right"),
  notes: (
    altimeter: [The altimeter and the #term("HUD")'s height agree within 60 ft#to[section II, "Before taxiing (front cockpit)", item 36, page 2-12].],
  ),
)

=== Taxiing <cold-start-taxi>

#caution[Stop the jet completely before the holding brake goes ON: a skid can burst a tyre#to[section II, "Taxiing", the caution, page 2-12C].]

Get the taxi clearance; it names the runway. Release the holding brake, add a little power and follow the taxiway signs to that runway's holding point. Hold #key("Wheel brakes (hold)") to slow down.

#steps(
  "taxi",
  captions: caps,
)

The idle thrust is high: the jet may speed up without power. When heavy, turn at the least practical speed and the widest practical radius#to[section II, "Taxiing", page 2-12C].

=== Before take-off <cold-start-before-takeoff>

Do these steps at the holding point or lined up, before the take-off clearance.

#steps(
  "before_takeoff",
  captions: caps,
  figs: ("left_fwd", "canopy", "front"),
  seen: (
    canopy: [The canopy down in about 10 seconds],
  ),
  notes: (
    canopy: [Wait 10 seconds after the canopy is down before it locks: it may bounce slightly on its sill#to[section II, "Before takeoff", item 7, page 2-12C].],
    trim_check: [Trimmed more nose-down than the take-off trim, the nose wheel lifts later#to[section II, "Before takeoff", item 6, page 2-12C].],
  ),
)

=== Take-off <cold-start-takeoff>

The take-off is flown from memory. It is not on the card.

+ Line up on the centreline and hold the brakes.
+ Get the take-off clearance.
+ Set 80~% and check the engine instruments; the jet may creep. Release the brakes and set MIL or MAX (#key("Throttle military power") or #key("Afterburner stage 2"))#to[section II, "Takeoff", page 2-12C].
+ Keep the jet on the centreline with the rudder.
+ #idx("Rotation speed")At the rotation speed (@handling-performance), move the stick about halfway back and raise the nose to 10° to 12° of pitch. Pulled earlier, the nose wheel can bounce. With the conformal tanks the pitch answer is quicker: too much stick brings a high pitch rate#to[section II, "Takeoff", "With CFT", page 2-13].
+ When the jet climbs, go on with the next phase. The gear and the flaps come up once airborne.

#in-sim[The sim's #jet.short has no rotation or lift-off speed of its own: the jet lifts off as the speed and the stick allow.]

=== After take-off <cold-start-after-takeoff>

#steps(
  "after_takeoff",
  captions: caps,
  figs: ("lower_left", "left_fwd"),
)

=== If the start goes wrong <cold-start-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [Nothing lights.], [No electrical power.], [Set #row("GEN_L") or #row("GEN_R") to ON.],
  [The throttle step does not start the engines.], [The JFS is not running yet.], [Pull #row("JFS_HANDLE") first; wait for JFS READY.],
  [The displays stay dark.], [Their power rockers are off.], [Set #row("PWR_MPD_L"), #row("PWR_MPCD") and #row("PWR_MPD_R") to ON, or #key("Avionics power").],
  [The HUD stays dark.], [Its BRT knob is at OFF.], [Turn #row("HUD_BRT") out of OFF.],
  [The INS does not align.], [The knob is at OFF, or the jet moves.], [Set #row("INS") to GC or STOR, #row("BRAKE_HOLD") to HOLD.],
)

#in-sim[
  - *The start.* One engine at a time, the right first. The JFS turns the engine to 18~% RPM in about 13.5 seconds. With its throttle out of OFF it lights 5 seconds later and reaches idle about 15 seconds after that; its generator comes on line at 57~%. Then the JFS turns the left engine and lights it the same way by itself, and stops once it runs. With the right engine running, #row("JFS") or #row("JFS_HANDLE") turns the left one alone. These times are the sim's own (inferred).
  - #key("Throttle idle") lifts the throttle of the engine the JFS turns; #key("Left throttle OFF / IDLE") and #key("Right throttle OFF / IDLE") move one throttle alone.
  - A throttle out of OFF below 18~% RPM is a #term("hot start"): that engine shuts down (@emergency-ground).
  - #term("Not modelled"): the JFS accumulators, the flight control checks with the CAS off, the engine control transfer check.
]
