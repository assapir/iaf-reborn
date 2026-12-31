#import "../src.typ": *

The control surfaces are two ailerons, two rudders and two stabilators, which move together for pitch and apart for roll. Hydraulic actuators move them. Two systems command the actuators: a mechanical one, linkages from the stick and pedals, and an electrical one, the control augmentation system (#term("CAS")). Normally they work together; either one alone can fly the jet. Springs give the stick and pedals their feel, and the trim moves the springs' neutral points#to[page 1-26].

The real jet has no limiter of load factor or angle of attack: the pilot keeps the limits of @limits-g.

=== The mechanical system

- *Pitch.* The stick moves the stabilators together. The pitch ratio, the stabilators' travel for a given stick travel, changes by itself with speed and height, so that a given stick travel gives about the same g. It is 1.0 at low speed and near zero at Mach 0.9 low down. The pitch ratio indicator, #row("PRATIO"), shows it. PITCH RATIO lights when the ratio is wrong for the speed below 20,000 ft, or when its switch is at EMERG. With the gear down and above 220 kt it may come on until the ratio passes 0.9: this is normal#to[pages 1-28 and 1-29].
- *Roll.* The stick moves the ailerons, and the stabilators apart. The roll ratio is high below the speed of sound and lower above it, and it falls as the stick also moves forward or back. With the gear down, full roll travel is there at any stick position. The same holds while the jet yaws faster than 60° a second: this helps to stop a spin#to[page 1-29].
- *Aileron-rudder interconnect* (#term("ARI")). With the stick aft of neutral, a sideways stick also moves the rudders the same way; forward of neutral, the other way. It is off above the speed of sound and on landing#to[page 1-29].
- *Yaw.* The pedals move the rudders. Near Mach 1.5 a limiter shortens the pedals' travel#to[page 1-30].

#row("PITCH_RATIO") and #row("ROLL_RATIO") (AUTO, EMERG) take the hydraulic pressure off that axis's schedule at EMERG: the ratio drives to its middle and locks, the pitch indicator shows 0.4, and the interconnect is off#to[pages 1-28 and 1-29].

=== Trim

The trim switch on the stick, #row("hotas_trim"), trims pitch and roll; #row("RUD_TRIM") on the throttle quadrant trims the rudders. In the air a compensator keeps the jet trimmed by itself as the speed changes, the flaps or speed brake move, or a store leaves. #row("TO_TRIM"), held on the ground, drives the stick and the pedals to the take-off position. Its light, #row("lamp_to_trim_0"), then comes on and the departure tone sounds#to[pages 1-28 to 1-30].

=== Control augmentation system

The CAS has two channels in each of the three axes. It adds to the mechanical system's movements, to give the jet its handling and damping, from the force on the stick and the pedals' position. With all the mechanical linkages lost, the CAS alone still gives control. It moves the stabilators and the rudders, not the ailerons. An axis turns itself off when it fails. With pitch or yaw off, roll goes off too, and roll cannot be engaged without yaw#to[page 1-30].

The CAS panel has one switch for each axis: #row("CAS_PITCH"), #row("CAS_ROLL"), #row("CAS_YAW"). ON is the normal position, RESET engages an axis again once its fault has cleared, OFF disengages it. The CAS YAW, CAS ROLL and CAS PITCH lights are on while that axis is off#to[pages 1-30 and 1-31].

=== Autopilot <autopilot>

The autopilot has two modes, each with a switch on the CAS panel. Both work only with all three CAS axes on#to[page 1-31].

- *Attitude hold*, #row("BAZ_ATT_HOLD"), holds the pitch and the bank, up to 45° of pitch and 60° of bank. The stick overrides it; when the stick is let go, the autopilot holds the new attitude. Its switch goes to OFF by itself below 0~g or above 4~g, when an axis of the CAS goes off, when the navigation set's attitude is lost, and with the paddle switch.
- *Altitude hold*, #row("BAZ_ALT_HOLD"), holds the altitude at which it is switched on. It works only with attitude hold on. Its switch goes to OFF by itself with attitude hold and above 2,000 ft a minute of climb or descent.

When a mode goes off by itself, the AUTO PLT light comes on; pressing MASTER CAUTION puts it out#to[page 1-31].

=== Flaps

Each wing has a trailing-edge flap with two positions, up and down. #row("FLAP") on the throttle quadrant works them. Above about 250 kt the flaps retract by themselves; below about 240 kt they go down again if the switch is still at DN. #row("lamp_flap_transit") shows them moving, #row("lamp_flap_down") down#to[page 1-25].

=== Speed brake

The speed brake is a large panel on the top of the fuselage, behind the canopy. The switch on the right throttle, #row("hotas_spdbrk"), opens it (aft), stops it where it is (centre) and closes it (forward). Above about 25 units of angle of attack it does not open, and it closes by itself#to[page 1-25].

=== Warning tones

- *Gear down.* A beeping tone from about 30 units of angle of attack (#term("AOA")), faster as the angle grows#to[page 1-30].
- *Gear up: departure.* A lower beeping tone from 30° a second of yaw rate, at its fastest at 60° a second#to[page 1-30].

#in-sim[
  - *Control laws.* The sim flies the #jet.short with a control system that commands g with the stick, standing for the CAS and the mechanical system together. It holds the load factor within +9 and −3~g, or +8~g with the conformal tanks (@limits-g). The stick fully back takes the jet past the stall: nothing limits the angle of attack but the autopilot. How the jet flies is in @handling-general and @handling-high-aoa.
  - *CAS.* #key("PITCH CAS (OFF / ON)"), #key("ROLL CAS (OFF / ON)") and #key("YAW CAS (OFF / ON)"). Pitch off: #then[a slower, less damped pitch response, the stick moving the stabilators without a g command.] Roll off: #then[the ailerons by the stick alone.] Yaw off: #then[no yaw damping.] ON again is the reset.
  - *Ratios.* At EMERG the ratios lock mid-range and the interconnect is off; it shows with the CAS off. Above Mach 1.5 the limiter halves the pedals' travel.
  - *Trim.* #key("Roll trim left") and #key("Roll trim right") trim the roll, #row("RUD_TRIM") the rudder. The pitch is trimmed by itself; the switch's pitch does nothing. #row("TO_TRIM") held brings the roll and the rudder trim to the take-off position.
  - *Autopilot.* #key("ATT HOLD (F-15C: OFF / ON)") and #key("ALT HOLD (F-15C: OFF / ON)") work as described. The paddle is #key("Paddle switch: autopilot interrupted (hold)"). #key("Autopilot: level / nav / off") is the sim's own autopilot, the same in every jet: it flies level, or along the route. While it flies, attitude hold does not engage.
  - *Flaps.* #key("Flaps up / down"). The flaps go 30° down in about 6 seconds.
  - *Speed brake.* In the air #key("Speedbrakes open / close") opens it fully, to 60°, or closes it; on the ground a short press does, and the key held brakes the wheels. #key("Speedbrakes close") always closes it.
  - *A hit.* Flaps damaged: #then[the flap switch does nothing.] Speed brake damaged: #then[it closes and stays closed.] All flight controls lost: #then[the surfaces stay where they were.]
  - *Spin recovery.* In a spin the ailerons get their full travel at any fore and aft stick position (@handling-high-aoa).
  - *#term("Not modelled").* The limiter's light. A failure of the flight controls is in @emergency-flight-controls.
]
