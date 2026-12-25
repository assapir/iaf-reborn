#import "../src.typ": *
// The pictures' captions.
#let caps = (
  engine_panel: [The engine control panel, right console.],
  lower_right: [The #term("JFS") handle, under the main instrument panel on the right.],
  lower_left: [The landing gear handle, HOOK and PITCH RATIO, under the main instrument panel on the left.],
  left_misc: [The miscellaneous panel, left console, forward.],
  fuel: [The fuel control panel, left console.],
  left_aft: [The radar, interrogator, IFF and exterior lights panels, left console.],
  cas: [The #term("CAS") panel and FLAP, left console.],
  right_console: [The oxygen, air conditioning and interior lights panels, right console.],
  front: [MASTER ARM, the fire panel and MASTER CAUTION, main instrument panel.],
  canopy: [The canopy control handle, right wall.],
  avionics: [The up-front display with the #term("INS") and BRT knobs beside it, main instrument panel.],
)

This procedure takes the #jet.name from a cold, dark jet on its parking spot to a climb with the gear up. It follows the jet's checklist card, which keeps the sections and the order of the F-15C's normal procedures#to[pages 2-6 to 2-9]. The start takes a few minutes; most of that is the #term("INS") alignment.

The sim ticks the steps it can check. A step marked ○ is one it does not check: read it and go on.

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

These steps are the cockpit's interior check, in the order of its panels: the left console, the instrument panel, the right console. They set every switch for the start. The avionics stay off until the engines run#to[pages 2-4 to 2-6].

#steps(
  "before_start",
  captions: caps,
  figs: ("left_misc", "fuel", "left_aft", "cas", "lower_left", "front", "avionics", "right_console", "engine_panel",),
  notes: (
    oxygen_on: [The real lever can stop between its positions: check that it is fully ON. The supply pressure is 55 to 120~psi#to[pages 2-5 and 2-6].],
    main_power: [The cockpit has no battery switch: the generators' switches are set ON before the start, and the real jet's power comes once the engines turn the generators#to[page 2-6].],
    eng_master: [Each switch opens its engine's fuel shut-off valve (@engine). In the sim ON lets the #term("JFS") turn the engine; OFF cuts its fuel.],
  ),
)

=== Starting engines <cold-start-start>

Get the start-up clearance first.

The jet fuel starter (#term("JFS")) is a small turbine. It is spun up by a hydraulic accumulator and turns one engine at a time (@secondary-power). The start works without external power. The #term("RPM") and #term("FTIT") gauges are dead until the emergency generator comes on line, and the other engine instruments until a main generator does, at about 44~%#to[page 2-6].

#steps(
  "start",
  captions: caps,
  figs: ("engine_panel", "lower_right", "front", "right_console",),
  seen: (
    starter: [The JFS whines up; JFS READY lights],
    engine: [The RPM climbs to idle; the generators come on line],
    lamp_test: [Every warning and caution light comes on],
    fire_test: [The fire lights come on; the voice gives its warnings],
  ),
  notes: (
    starter: [READY comes on within 10 seconds, 15 below 0~°F (−18~°C)#to[page 2-7]. If it stays dark, see @emergency-jfs.],
    fire_test: [In the real jet the test with the JFS alone lights the #term("AMAD") light and sounds the voice warning; repeated with the engine turning, it lights every fire light#to[page 2-7].],
    engine: [In the real jet the finger lift on the throttle, raised and released, couples the JFS to its engine. Its whine drops, then rises higher, and the engine turns within about 5 seconds. The throttle goes to IDLE at 18~% RPM. The right engine is started first, so that the utility pressure is checked on the right pump alone#to[pages 2-6 and 2-7]. In the sim one press of #key("Throttle idle") does both: the right engine starts first, then the left by itself.],
    engine_gauges: [In a normal start the RPM rises before the FTIT moves#to[page 2-6]. Any oil pressure from 0 to 100~psi is allowed for one minute after the engine reaches idle#to[pages 5-3 and 5-5].],
    jfs_off: [The JFS uncouples by itself after the first engine and shuts down after the second#to[page 2-6].],
    other_engine: [Between the first generator and the second, EMER BST ON is on; 30 seconds later BST SYS MAL joins it, as the emergency generator cuts off. Both go out with the second generator#to[page 2-7].],
  ),
)

=== After engine start <cold-start-after-start>

#block(sticky: true)[This section of the card gathers the items of the flight manual's "Before taxiing" that come before the INS is aligned.]

#steps(
  "after_start",
  captions: caps,
  figs: ("avionics", "left_aft", "cas", "front",),
  seen: (
    avionics: [The up-front display comes up],
    cautions: [MASTER CAUTION light out],
  ),
  notes: (
    ins_align: [GC is the full alignment, STOR the stored-heading alignment; the real jet's times are in @navigation. The jet must not move while it aligns.],
    fuel: [On the real jet the pilot reads each tank, tests the gauge and sets the bingo index#to[page 2-7].],
    to_trim: [In the real jet the stick and the rudders drive to the take-off trim and the light comes on#to[page 2-7]. In the sim, held, the button runs the roll and the rudder trim to the take-off position; the sim has no pitch trim.],
    flight_controls: [The real check moves the stick to its corners. A stick moved too fast, or held in a corner for more than 3 seconds, may drop the #term("CAS"): reset it and repeat the check#to[page 2-7].],
  ),
)

=== Before taxiing <cold-start-before-taxi>

#steps("before_taxi", captions: caps, figs: ("avionics", "left_misc",))

=== Taxiing <cold-start-taxi>

Get the taxi clearance; it names the runway. Release the parking brake with #key("Parking brake (set / off)"), add a little power and follow the taxiway signs to that runway's holding point. Hold #key("Wheel brakes (hold)") to slow down. #key("Missile seeker: UNCAGE / CAGE"), the steering button on the ground, changes between the narrow and the wide steering range (@gear).

#steps(
  "taxi",
  notes: (
    brakes_nws: [Check the brakes as the jet starts to roll, then the steering both ways, then the flight instruments#to[page 2-8].],
  ),
)

The idle thrust is more than a taxi needs: the jet may speed up without power. When heavy, turn at the least practical speed and the widest practical radius#to[page 2-8].

#caution[At a high weight, a turn with uneven thrust or uneven braking can damage the nose gear#to[page 2-8].]

=== Before take-off <cold-start-before-takeoff>

Do these steps at the holding point or lined up, before the take-off clearance.

#steps(
  "before_takeoff",
  captions: caps,
  figs: ("left_aft", "cas", "canopy", "front",),
  seen: (
    canopy: [The canopy down in about 10 seconds; #row("lamp_canopy") out],
  ),
  notes: (
    trim_check: [Trimmed more nose-down than the take-off trim, the nose wheel lifts at a higher speed#to[page 2-8].],
    canopy: [Wait 10 seconds after the canopy stops before you lock it: it may bounce on its sill. If the handle moves heavily, go back to DN and try again#to[pages 2-8 and 2-9].],
  ),
)

=== Take-off <cold-start-takeoff>

The take-off is flown from memory. It is not on the card.

+ Line up on the centreline and hold the brakes.
+ Get the take-off clearance.
+ Set 80~% and check the engine instruments; the jet may creep. Release the brakes and set MIL or MAX (#key("Throttle military power") or #key("Afterburner stage 2"))#to[page 2-9].
+ Keep the jet on the centreline with the rudder.
+ #idx("Rotation speed")At about 120~kt, move the stick halfway back and raise the nose to about 10° of pitch. With the conformal tanks use less stick: the jet over-rotates easily#to[page 2-9].
+ When the jet climbs, go on with the next phase. The gear and the flaps come up once airborne#to[page 2-9].

For the shortest run, hold full aft stick below the speed at which the nose wheel lifts, and then 12° of pitch#to[page 2-9]. A heavier jet, or a centre of gravity further forward, needs more speed (@handling-performance).

#in-sim[The jet lifts off as its speed and the stick allow: about 163~kt at 45,000~lb with full power. The tail strikes past 15° of pitch (@limits-weight).]

=== After take-off <cold-start-after-takeoff>

#steps(
  "after_takeoff",
  captions: caps,
  figs: ("lower_left", "cas",),
  notes: (
    gear_up: [The gear must be up and locked below its limit speed (@limits-airspeed).],
    climb_checks: [In flight the pilot goes on checking the engines, the cabin pressure, the oxygen, the fuel and its transfer#to[page 2-9].],
  ),
)

=== If the start goes wrong <cold-start-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [The cockpit is dark before the start.], [Normal: the generators give no power until the engines turn.], [Go on with the start. For light before it, set #row("EXT_PWR") to RESET.],
  [The cockpit goes dark after the start.], [The generator switches are at OFF.], [Set #row("GEN_L") and #row("GEN_R") to ON.],
  [The throttle step does not start the engines.], [The JFS is not running yet, or its switch or an engine master switch is OFF.], [Check #row("JFS"), #row("ENG_MASTER_L") and #row("ENG_MASTER_R") at ON. Pull #row("JFS_HANDLE"); wait for JFS READY.],
  [The displays stay dark.], [The up-front display's power switch is off.], [Set #row("PWR_UFCD") to ON, or #key("Avionics power").],
  [The #term("HUD") stays dark.], [Its BRT knob is at OFF.], [Turn #row("HUD_BRT") out of OFF.],
  [The INS does not align.], [The knob is at OFF, or the jet moves.], [Set #row("INS") to GC or STOR and hold the jet with #key("Parking brake (set / off)").],
)

#in-sim[
  - *The start.* One engine at a time, the right first. The JFS turns the engine to 18~% RPM in about 13.5 seconds. With its throttle out of OFF it lights 5 seconds later and reaches idle about 15 seconds after that; its generator comes on line at 44~%. Then the JFS turns the left engine and lights it the same way by itself, and stops once it runs. With the right engine running, #row("JFS_HANDLE") or #key("Starter (JFS / IPP)") turns the left one alone. These times are the sim's own (inferred).
  - *The throttles.* #key("Throttle idle") lifts the throttle of the engine the JFS turns; #key("Left throttle OFF / IDLE") and #key("Right throttle OFF / IDLE") move one throttle alone.
  - *Too early.* A throttle out of OFF below 18~% RPM is a #term("hot start"): that engine shuts down (@emergency-hot-start).
  - *#term("Not modelled").* The starter's accumulators, the pitch trim's part of the take-off trim, the seat's safety lever, the harness, and the pitot heat, which the real jet turns on before the take-off.
]
