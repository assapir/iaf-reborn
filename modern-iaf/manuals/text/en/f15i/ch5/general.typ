#import "../ch4/src.typ": *

The #jet.short's flight controls are hydraulic and mechanical, with the control augmentation system (#term("CAS")) on top of them in pitch, roll and yaw (@flight-controls)#to[section I, "Flight control system", page 1-24]. The CAS shapes how the jet answers the stick; when an axis of it fails, the mechanical controls still fly the jet, with other handling. This section gives the handling with the CAS on, and how it changes with each failure#to[section VI, "Handling qualities", page 6-1].

=== Pitch

- *CAS on, pitch ratio AUTO.* The answer to the stick changes little with speed, height, power or load. The stick forces rise at high angle of attack, so the nose feels heavy there. In fine tracking (close formation, gunnery) the stick can show a small dead band near the trimmed position, more at heavy weights. The automatic trim holds the jet where it was trimmed: trimmed hands-off at 1~g in level flight, it stays at 1~g in level flight whatever the thrust, speed or load#to[section VI, "Pitch CAS ON, pitch ratio AUTO", page 6-1].
- *CAS off, pitch ratio AUTO.* The jet feels less solid in pitch, above all with changes of power, speed or load, and when rolling out of turns. Supersonic above 600 kt and transonic between Mach 0.8 and 1.0, less g is available at full back stick; high up as much as 2~g less. Below 10,000 ft the handling is severely degraded if the pitch CAS drops off#to[section VI, "Pitch CAS OFF, pitch ratio AUTO", pages 6-1 and 6-2].
- *CAS off, pitch ratio EMERG.* The stick forces are very high at low speed and pitch is very sensitive at high subsonic speed. There is no automatic trim, and the available angle of attack and g are much lower. On landing the flare is weak: fly the approach at 18 units of angle of attack or less, and avoid a high sink rate at low speed#to[section VI, "Pitch CAS OFF, pitch ratio EMERG", page 6-2].

=== Roll and yaw

- *CAS on, roll ratio AUTO.* The roll answer changes little through the envelope, and full stick rolls fast nearly everywhere. Continuous full-stick rolls can throw the nose in pitch and yaw (inertial coupling), most at negative or high positive g and above 550 kt or Mach 1.4. The stick is light and the roll starts sharply, above all low and fast, so the pilot tends to over-control there. The aileron-rudder interconnect (#term("ARI")) with the CAS makes every roll with the stick alone, even at high angle of attack: no rudder is needed#to[section VI, "Yaw and roll CAS ON, roll ratio AUTO", page 6-2].
- *CAS on, roll ratio EMERG.* The roll is a little slower; the mechanical ARI is off, so a roll at high angle of attack yaws the nose against it a little. The landing in a crosswind is a little harder#to[section VI, "Yaw and roll CAS ON, roll ratio EMERG", page 6-2].
- *Yaw or roll CAS off, roll ratio AUTO.* The Dutch roll (a rocking of the nose and the wings together) is much less damped, most at the approach speed. A roll can yaw the nose, above all as it ends, and fine tracking is hard. On landing the jet wallows and some rudder may be needed#to[section VI, "Yaw or roll CAS OFF, roll ratio AUTO", page 6-2].
- *Yaw or roll CAS off, roll ratio EMERG.* The roll is slow at every speed, the stick forces are high and there is no ARI. An approach in a crosswind, in turbulence or with an asymmetric load is difficult#to[section VI, "Yaw or roll CAS OFF, roll ratio EMERG", page 6-2].

=== Weight and the conformal tanks

The jet shows no bad handling at its greatest weight. The control system hides the weight so well that the pilot can put a heavy jet at a high angle of attack and a high sink rate with little warning, above all in the pattern and the landing. Fly a wide pattern or a straight-in approach, the final at the on-speed angle of attack, and take the power off only well into the flare#to[section VI, "Heavy gross weight", page 6-3].

With full or partly full conformal tanks the jet flies much as the basic jet at the same weight, but it buffets later, at 20 to 21 units, and holds its speed less firmly: look at the angle-of-attack indicator more often in the pattern and the flare. Below Mach 1 the tanks change the roll and yaw handling little, and the jet keeps its good resistance to departures; supersonic they lower the directional stability#to[section VI, "Heavy gross weight", the conformal tanks, page 6-3]. Stores and wing tanks lower the stability in pitch, the centreline tank alone in roll and yaw; with the CAS on this shows little below 30 units#to[section VI, "External stores", page 6-2].

#in-sim[
  - *The control system.* The #jet.short flies the F-16’s fly-by-wire control laws on its own lift, drag, span and inertia (inferred for the #jet.short's CAS): the stick commands g. Near and past the stall the jet has a handling of its own (@handling-high-aoa). Its full-stick roll is 90° in 1.4, 1.0 and 0.8 seconds and 360° in 3.4, 2.6 and 2.2 seconds at 250, 350 and 450 kt true at 10,000 ft (the manual gives no full-stick figure).
  - *Trim.* The control laws hold the commanded g, so the jet needs little pitch trim; #key("Roll trim left") and #key("Roll trim right") trim the roll, #key("Pitch trim nose up") and #key("Pitch trim nose down") the pitch.
  - *CAS off.* With a CAS switch at OFF the jet flies on the mechanical controls: pitch slower and less damped, roll by the roll ratio with no rate damping, no yaw damping (@flight-controls); the ratios' EMERG lock them mid-range.
  - *Weight.* The heavier jet turns and climbs less, as the flight model's mass and inertia give.
  - #term("Not modelled"): the dead band, the inertial coupling of continuous rolls, the conformal tanks' later buffet.
]
