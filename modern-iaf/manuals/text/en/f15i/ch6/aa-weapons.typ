#import "src.typ": *

This section gives the cockpit procedure for each air-to-air weapon. It gives no weapon performance. The flight manual's switch tables (@hotas) give the real jet's controls; how the weapon's own symbols and the missile's launch cues are drawn is in TO 1F-15E-34-1-1, which is not public.

=== The weapons

The IAF's F-15I carries the Python 4 and the Python 5, which are helmet-cued off boresight; the AIM-9L; the AIM-7; and the AIM-120. The first F-15I shown in 1997 carried Pythons and AIM-120s#footnote[Flight International, 1997; and IAF photos of April 2024.]#baugher#f15einfo. The gun is the M61A1; the F-15E's has 500 rounds (the Israeli count is open)#footnote[US Air Force, "F-15E Strike Eagle" fact sheet, April 2019.].

=== Choosing the weapon

The weapon mode select switch on the throttle chooses the family: forward, the medium-range missiles (MRM); centre, the short-range missiles (SRM); aft, the gun#to[section I, "Throttle quadrant", figure 1-14 sheet 2, page 1-49]. The #term("HUD")'s window 5 then shows the count of the chosen weapon, the missile letter and the type in priority (@hud).

=== The medium-range missile

+ MASTER ARM to ARM (@stores).
+ Weapon mode select to MRM. #then[The HUD's window 5 shows the missile count and type.]
+ Bring a target up on the radar and designate it with the TDC (@radar). #then[The target is designated; the range scale and the missile's cues show (inferred).]
+ Press the weapon release button on the stick while the cues allow it (inferred)#to[section I, "Control stick", figure 1-13 sheet 2, page 1-45].
+ To refuse a launch, push the BOAT switch forward: missile reject. Aft of it undesignates the target (@hotas).

=== The short-range missile

+ MASTER ARM to ARM.
+ Weapon mode select to SRM.
+ The seeker is caged until the pilot presses the nosewheel steering button on the stick, which cages and uncages an air-to-air weapon in flight; the COOLIE switch down stiffens the missile's boresight (@hotas)#to[section I, "Control stick", figure 1-13 sheet 4, page 1-47; "Throttle quadrant", figure 1-14 sheet 3, page 1-50].
+ Press the weapon release button when the missile's tone says the seeker has the target (inferred).

A helmet-cued missile (the Python) follows the DASH helmet's sight, which the F-15I carries in both cockpits#footnote[Elbit DASH III on the F-15I.].

=== The gun

+ MASTER ARM to ARM.
+ Weapon mode select aft. #then[The gun cross and the rounds count show in the HUD.]
+ Press the gun trigger to its second detent; release it to stop. The first detent starts the camera video#to[section I, "Control stick", figure 1-13 sheet 2, page 1-45].

#display("hud_mrm", [The HUD with an AIM-120 selected and a target locked: the target's box, the steering circle, the range scale and the time to go.], width: 60%)

#in-sim[
  - *Window 5.* The missile letter is P for the Python 5 (inferred), L for the AIM-9L, M for the AIM-7M and A for the AIM-120.
  - *Keys.* With a load of Python 5 or AIM-9L (two per wing pylon), AIM-120 (the wing pylons and the conformal stations), AIM-7M (the conformal stations only) and the gun with 500 rounds, the sim's weapons work through its keys: arm with #key("Master arm")\; choose with #key("Next air-to-air weapon"), #key("Dogfight (DGFT)"), #key("Missile override (MSL OVRD)") or #key("Weapon mode select GUN")\; uncage with #key("Missile seeker: UNCAGE / CAGE")\; fire with #key("Release selected weapon") and #key("Gun trigger"). That the Ra'am works the same way as the Sufa's weapons (#other("f16i", "aa-weapons")) is inferred; its symbols are the F-15E's HUD's (@hud).
  - *AIM-7M.* It guides only while the radar illuminates its target: a lock (the radar goes to single-target track at launch), or with FLOOD on and no lock the nearest aircraft in the flood beam. Breaking the lock or leaving FLOOD ends its guidance. With a fuel tank aboard it is not fired: the stores screen refuses the load, as the flight manual allows no AIM-7 employment with a tank on the centreline or the wings#to[section V, figure 5-9 sheet 8, note 6]. The AIM-7 variant the IAF flies is not public; the sim carries the AIM-7M.
  - *Switches.* The weapon mode select switch, the BOAT switch, the nosewheel steering button and the TDC are keys labelled with the F-15 switch's name (@hotas): SRM selects an infrared missile first, MRM a radar missile first, GUN the gun, each with the air-to-air master mode; BOAT forward, missile reject, steps to the next air-to-air weapon; the nosewheel steering button cages and uncages the seeker. The target is found and locked on the A/A RDR format (@radar).
  - The weapon formats WPN 1 and WPN 2 are not offered: none of the sim's stores for the #jet.short is a video weapon (@displays). The AIM-9X is not carried: no source found has it on the F-15I.
]

=== If a weapon does not fire <aa-weapons-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [Nothing fires or launches.], [#row("MASTER_ARM") is at SAFE, or the gear handle is down.], [Set #row("MASTER_ARM") to ARM (#key("Master arm")) and raise #row("gear_handle") (or set #row("ARMT_SAFETY_ORIDE") on the ground).],
  [The AIM-7M loses guidance after launch.], [The radar lock broke or FLOOD was turned off.], [Keep the target locked in single-target track or keep FLOOD active until impact.],
  [An IR missile has no tone.], [The seeker is caged or pointed off target.], [Press #key("Missile seeker: UNCAGE / CAGE") and place the seeker on the target.],
  [The radar does not lock a contact.], [The radar power is off or in SNIFF.], [Set #row("RADAR") to ON, leave SNIFF on A/A RDR, and designate with the TDC (@radar).],
)
