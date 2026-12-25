#import "../src.typ": *

The head-up display (#term("HUD")) shows the flight and the weapons on the glass ahead, so that the eyes stay outside. #row("HUD_BRT") turns it on and sets its brightness, #row("HUD_DAY") the range of the brightness. Sit so that the eyes are level with the top of the glare shield, the place the display is made for#to[page 1-65].

=== In every mode

- *Left:* the airspeed on a moving scale, in knots. A fixed caret marks the speed now. Higher speeds are lower on the scale.
- *Right:* the barometric altitude on a moving scale, in feet.
- *Top:* the magnetic heading; 09 is 090°.
- *Centre:* the velocity vector, a small circle with wings, shows where the jet is going. The pitch ladder is drawn about it. A W shape marks the nose.
- *Lower left:* the g, to a tenth, as 2.3G. In the air-to-air modes the Mach number is under it.
- *Lower right:* the steering: the number of the steerpoint and the source, then the range in nautical miles and the minutes to go.

With the landing gear down the scales move lower, and a scale of the angle of attack appears beside the airspeed#to[page 1-65].

#display("hud_nav", [The HUD in ADI: the speed at the left, the altitude at the right, the heading on top, the velocity vector and the pitch ladder in the middle. The short upright bar right of the nose calls for a turn to the right.])

=== Master modes

#facts(
  [ADI], [Navigation. An upright bar shows the turn to the steerpoint: turn towards it until it stands on the nose. #row("BAZ_MODE_ADI") or #key("Navigation mode").],
  [A/A], [Air-to-air. The weapon switch on the throttle selects it with the weapon (@hotas).],
  [A/G], [Air-to-ground, for the GBU-31 and the gun. #row("HUD_AG") or #key("Next air-to-ground weapon").],
  [VI], [Visual identification: the air-to-air mode with no g on the glass. #row("BAZ_MODE_VI")\; pressed again, it ends.],
)

=== On an ILS approach

With #row("BAZ_STEER_MODE") at one of the ILS positions the window reads ILSN or ILST, for the range to a steerpoint or to a TACAN station. The upright bar steers to the localizer. Within 0.6° of the glideslope GSUP or GSDN tells you that the slope is above or below; once on it, a level bar joins the upright one#to[page 1-70]. The approach itself is in @navigation.

#display("hud_ils", [On an ILS approach with the gear down: the upright bar stands just left of the nose, GSDN under the window says that the slope is below, and the scale of the angle of attack stands beside the airspeed.])

=== Air-to-air symbols

- *A box* stands on the radar's target.
- *The range scale* at the right shows the target's range with the missile's nearest and farthest range. IN RNG, under the steering, shows between the two. An X across the glass means too near: break away.
- *Medium-range missile:* a circle with a dot. Fly the dot into the circle.
- *Short-range missile:* a large circle ahead of the jet, and a small one where the seeker looks.
- *Gun:* the gunsight, a ring with 12 ticks and a dot, the pipper. An arc inside the ring shows the target's range: 1,000~ft a tick.

#display("hud_mrm", [A medium-range missile with a target locked and in range: the box on the target, the circle with its dot, and the range scale at the right.])

=== The helmet

The DASH helmet of the Israeli jets shows the pilot's data on the visor, and points the seeker of a short-range missile where the pilot looks#twz-f15d. A cross marks the line of sight. The heading is above it. On the left are the g, the airspeed and the mode; on the right the altitude and the range. The radar's target has its box here too.

#display("helmet", [The helmet looking left at a locked target with a Python 5 selected: the cross, the box of the radar and the diamond of the seeker on the target.], width: 90%)

With a Python 5 selected a diamond shows the seeker: on its target, or on the cross while it follows your look. An X over the diamond means that you look beyond the seeker's reach. SHOOT shows a good shot. LOAL flashes while a missile launched with no lock still searches.

#in-sim[
  - *Looking aside.* The helmet's symbols come on when you look away from the HUD, and go out when you look into the cockpit or through the HUD.
  - *Lights.* The two LOCK/SHOOT lights, #row("lamp_lock_shoot_l") and #row("lamp_lock_shoot_r"), are steady with a radar lock and flash when a shot is good.
  - *Angle of attack.* The scale beside the airspeed reads degrees, with the units' numbers. The indicator on the panel reads units (@instruments).
  - *Keys.* #key("Step HUD brightness"), #key("HUD DAY / AUTO / NIGHT switch") and #key("Cycle master mode").
  - *Source.* The HUD follows the flight manual's figures for navigation and landing; its weapon symbols and the helmet's drawing are inferred.
  - *#term("Not modelled").* Centring the velocity vector with the throttle's button, the marker beacon's sign, and the g limit beside the g.
]
