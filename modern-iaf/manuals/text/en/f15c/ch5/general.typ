#import "../src.typ": *

The mechanical controls and the control augmentation system (#term("CAS")) work together, so that the jet's handling changes little through the envelope. When an axis of the CAS fails, the mechanical controls still fly the jet, with other handling#to[page 6-1].

=== Pitch

- *CAS on, pitch ratio AUTO.* The answer to the stick changes little with speed, height, power or load. The stick forces rise at high angle of attack, so the nose feels heavy there. The automatic trim holds the jet at 1~g in level flight whatever the thrust, speed or load. It works with a delay: as the jet rolls out of a turn the nose tends to rise. Hold it with the stick and wait; most of the tendency goes by itself#to[page 6-1].
- *CAS on, pitch ratio EMERG.* The handling is nearly the same. The danger is the pitch CAS dropping off as well#to[page 6-2].
- *CAS off, pitch ratio AUTO.* The jet feels less solid in pitch, and tracking and air refuelling are harder. Above 600 kt supersonic the pitch is very sensitive and the pilot can set off an oscillation: release the stick and slow down. High up as much as 2~g less is available at full back stick; below 10,000 ft the loss is negligible#to[page 6-1].
- *CAS off, pitch ratio EMERG.* The stick forces are very high at low speed, and pitch is very sensitive at high subsonic speed. There is no automatic trim, and much less angle of attack and g. On landing the flare is weak: fly the approach at 18 units of angle of attack (#term("AOA")) or less and avoid a high sink rate#to[page 6-2].

=== Roll and yaw

- *CAS on, roll ratio AUTO.* Full stick rolls fast nearly everywhere. The stick is light and the roll starts sharply, above all low and fast, so the pilot tends to over-control there. Continuous full-stick rolls can throw the nose in pitch and yaw, most at negative or high positive g and above 550 kt or Mach 1.4. The aileron-rudder interconnect (#term("ARI")) with the CAS makes every roll with the stick alone, even at high angle of attack.
- *CAS on, roll ratio EMERG.* The roll is a little slower. The mechanical interconnect is off, so a roll at high angle of attack yaws the nose against it, and a landing in a crosswind is a little harder.
- *Yaw or roll CAS off, roll ratio AUTO.* The Dutch roll, a rocking of the nose and the wings together, is much less damped, most at the approach speed. A roll can yaw the nose, above all as it ends, and fine tracking is hard. On landing the jet wallows and some rudder may be needed.
- *Yaw or roll CAS off, roll ratio EMERG.* The roll is slow, the stick forces are high and there is no interconnect. An approach in a crosswind, in turbulence or with an asymmetric load is difficult.

The descriptions are the flight manual's#to[page 6-2].

=== Weight

The jet shows no bad handling at its greatest weight. The control system hides the weight so well that the pilot can put a heavy jet at a high angle of attack and a high sink rate with little warning, above all in the pattern and the landing. Fly a wide pattern or a straight-in approach, the final at the on-speed angle of attack, and take the power off only well into the flare#to[page 6-3].

The flight manual gives these angles of attack for flight without its charts: 12 units for the best cruise and 14.5 units for the greatest endurance#to[page 2-9].

#in-sim[
  - *The control system.* The stick commands g, within +9 and −3~g, or +8~g with the conformal tanks. The control laws are the F-16's on the F-15's lift, drag and inertia (inferred). Near and past the stall the jet has a handling of its own (@handling-high-aoa).
  - *Trim.* The control system holds the commanded g, so the jet needs little pitch trim.
  - *CAS off.* The jet flies on the mechanical controls: pitch slower and less damped, roll by the stick alone, no yaw damping. EMERG on a ratio locks it mid-range (@flight-controls).
  - *Weight.* A heavier jet turns and climbs less, and approaches faster (@handling-performance).
  - #idx("Wake turbulence")*Wake turbulence.* Behind a tanker or another jet the air whirls off its wing tips, sinks slowly and fades in a few minutes. Crossing it #then[a bump and a roll.] The heavier and slower the other aircraft, the stronger it is; straight behind a tanker it can bank the jet 40° if you do not hold it with the stick. Fly above the other aircraft's path; join a tanker from the side or from below. On the boom, before contact and in close formation the air is calm, and with an autopilot flying you feel none (the sim's own rules, inferred).
  - #term("Not modelled"): the stick's forces, the throw of continuous rolls.
]
