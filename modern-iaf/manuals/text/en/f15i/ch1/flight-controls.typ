#import "src.typ": *

The control surfaces are two ailerons, two rudders and two stabilators, which move together for pitch and apart for roll. Hydraulic actuators move them. Two systems command the actuators: a mechanical one, linkages from the stick and pedals, and an electrical one, the control augmentation system (#term("CAS")). Normally they work together; either one alone can fly the jet. Springs give the stick and pedals their feel, and the trim moves the springs' neutral points#to[section I, "Flight control system"].

=== The mechanical system

- *Pitch.* The stick moves the stabilators together. The pitch ratio, the stabilators' travel for a given stick travel, changes by itself with the speed, so that a given stick travel gives about the same g: high at low speed (1.0), near zero at Mach 0.9 low down. The pitch ratio indicator shows it, and PITCH RATIO lights when it is wrong for the speed below 20,000 ft or its switch is at EMERG#to[section I, "Longitudinal control", "Pitch ratio indicator" and "PITCH RATIO caution"]. With the gear down and above 220 kt the caution may come on until the ratio passes 0.9: this is normal#to[section I, "PITCH RATIO caution"].
- *Roll.* The stick moves the ailerons and the stabilators apart. The roll ratio is high below the speed of sound and lower above it; it also falls as the stick moves forward or back, except with the gear down. When the yaw rate passes 41.5° a second and stays above 30° a second for 5 seconds, a spin recovery aid gives full roll authority at any stick position#to[section I, "Lateral control"].
- *Aileron-rudder interconnect.* With the stick aft of neutral, a sideways stick also moves the rudders the same way; forward of neutral, the other way. It is off above the speed of sound and on landing#to[section I, "Mechanical ARI"].
- *Yaw.* The pedals move the rudders. Near Mach 1.5 a limiter shortens the pedals' travel; RUDR LMTR lights when the limiter is out above Mach 1.5 or in below it#to[section I, "Yaw control", "Rudder travel limiter" and its caution].

The #row("PITCH_RATIO") and ROLL RATIO switches (AUTO, EMERG) take the hydraulic pressure off that axis's mechanical schedule: the ratio drives to its middle and locks, and the interconnect is off#to[section I, "Pitch ratio switch" and "Roll ratio switch"].

=== Trim

The trim button on the stick moves the stick's and the pedals' neutral points, and with them the surfaces. In the air a pitch trim compensator keeps the jet trimmed by itself as the speed changes, the flaps or speed brake move, or a store leaves. #row("TO_TRIM"), pressed on the ground, drives the stick and the pedals to the take-off position and lights the T/O TRIM light; the departure tone sounds while it is held#to[section I, "Longitudinal trim/feel system", "Lateral trim/feel system" and "T/O trim button and light"].

=== Control augmentation system

The CAS has three channels in each of the three axes. It adds to the mechanical system's surface movements, to give the jet its handling and damping, from the forces on the stick and pedals: with all the mechanical linkages lost, the CAS alone still gives limited control. It moves the stabilators and the rudders only, the ailerons not. An axis turns itself off at its second like failure; with pitch or yaw off, roll goes off too, and roll cannot be engaged without yaw#to[section I, "Control augmentation system (CAS)" and "CAS caution display"].

The CAS switches (ON, RESET, OFF) are on the CAS control panel, one for each axis: #row("CAS_PITCH"), #row("CAS_ROLL"), #row("CAS_YAW"). RESET engages an axis again once its fault has cleared. CAS YAW, CAS ROLL and CAS PITCH show on the displays with an axis off, with FLT CONTR and the master caution light. LAT STK LMT means: use no more than half the sideways stick#to[section I, "CAS switches" and "CAS caution display"].

The autopilot holds attitude, height, heading or a steering mode in pitch and roll, chosen on the upfront control with all three CAS axes on#to[section I, "Autopilot functions" and "Upfront control"]. The terrain following is described in a classified manual#to[section I, "Automatic flight control system (AFCS)"].

=== Flaps

The flaps are plain trailing-edge flaps (inferred). The flap switch on the throttle quadrant, #row("FLAP"), has two positions, UP and DN. Above about 250 kt the flaps retract by themselves; below about 240 kt they go down again if the switch is still at DN. A yellow light shows them moving, a green one down#to[section I, "Flap system", "Flap control switch" and "Flap position lights"].

=== Speed brake

The speed brake is a large panel on the top of the fuselage, behind the canopy. The switch on the throttle opens it (aft), stops it where it is (centre) and closes it (forward), so it can be set anywhere between closed and fully open. It does not open above about 25 units of angle of attack, and it closes by itself when the angle of attack passes 25 units#to[section I, "Speed brake system"].

=== Warning tones

- *Gear down.* A high beeping tone, 1,600 Hz, from about 30 units of angle of attack, faster as the angle grows#to[section I, "AOA tone"].
- *Gear up.* A medium tone, 900 Hz, beeping at 28 units, faster at 30 and steady at 33; the stores' configuration has to be set right for it#to[section I, "High angle of attack warning"].
- *Departure.* With the gear up, a 900 Hz beep from 30° a second of yaw rate, at its fastest at 60° a second#to[section I, "Departure warning"].

#in-sim[
  - *Control laws.* The sim flies the #jet.short with a control system that commands g with the stick, standing for the CAS and the mechanical system together. It holds the load factor within the #jet.short's +8.1 and −2.0 g limits (@limits-g). The stick fully back takes the jet past the stall: nothing limits the angle of attack but the autopilot. How the jet flies is in @handling-general and @handling-high-aoa.
  - *CAS.* #row("CAS_PITCH"), #row("CAS_ROLL") and #row("CAS_YAW") (#key("PITCH CAS (OFF / ON)"), #key("ROLL CAS (OFF / ON)"), #key("YAW CAS (OFF / ON)")): pitch off #sym.arrow.r *a slower, less damped pitch response, the stick moving the stabilators without a g command*; roll off #sym.arrow.r *the ailerons by the stick alone*; yaw off #sym.arrow.r *no yaw damping*. Pitch or yaw off takes roll off too; ON again is the reset, roll only with yaw on.
  - *Ratios.* #row("PITCH_RATIO") and ROLL RATIO at EMERG lock the ratios mid-range and take the interconnect off; it shows with the CAS off. The rudder limiter halves the pedals above Mach 1.5.
  - *Trim.* #key("Roll trim left") and #key("Roll trim right") trim the roll, #key("Pitch trim nose up") and #key("Pitch trim nose down") the pitch, which the jet also trims by itself. #row("TO_TRIM") held brings all the trims to the take-off position, and its light comes on.
  - *#term("BIT").* The CAS panel's BIT button, held on the ground with the holding brake on, runs the flight control BIT for 20 seconds.
  - *Flaps.* #key("Flaps up / down"). The flaps go 30° down in about 6 seconds; above 250 KCAS they blow up, and below 240 KCAS they come down again while the switch is at DN. The two FLAP lights on the left knee panel follow the flaps themselves: yellow while they move, green when they are down.
  - *Speed brake.* In the air #key("Speedbrakes open / close") opens it fully or closes it; on the ground a short press does, and the key held brakes the wheels. #key("Speedbrakes close") always closes it. It opens to 60°, with the gear up or down. It closes by itself past 25 units of angle of attack.
  - *Tones.* The angle-of-attack tones (gear up and down) and the departure tone (gear up) sound as above (@ows).
  - *Autopilot.* The UFC's A/P button or #key("Autopilot: level / nav / off") engages the autopilot: it holds the attitude and the heading, or, with NAV selected on its UFC submenu, steers to the steerpoint (@ufc). Engaged between 7° and 60° of bank it holds the bank, then the heading once within 7°. With the HSI at TCN or GT and that line selected it steers the TACAN course or the ground track; ILS is shown and not coupled. ALT HOLD holds the barometric altitude; with its source at RDR (the button beside ALT HOLD) it holds the radar height, and a height typed on that button (1,000 to 50,000 ft) is flown to. The paddle switch (#key("Paddle switch: autopilot interrupted (hold)")) disengages the autopilot and lights AUTO PLT until MASTER CAUTION is pushed.
  - *A hit.* #sym.arrow.r *Flaps damaged: the flap key does nothing. Speed brake damaged: it closes and stays closed. All flight controls lost: the surfaces stay where they were.*
  - *Cautions.* A CAS axis off or a ratio at EMERG lights its caution: the FLT CONTR light on the caution lights panel and MASTER CAUTION (@warnings).
  - *Spin recovery.* In a spin the ailerons get their full travel at any fore and aft stick position (@handling-high-aoa). A failed CAS axis, a failed ratio and a trim runaway are in @emergency-flight-controls.
]
