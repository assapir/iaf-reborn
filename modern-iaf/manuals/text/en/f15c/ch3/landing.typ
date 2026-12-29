#import "src.typ": *

=== Controllability check <emergency-controllability>
#state("full")

#idx("Controllability check")When damage or a failure may have changed how the jet handles, find the slowest speed at which it still handles well before you land#to[page 3-28]:

+ Climb to a safe height and reduce the weight as far as practical.
+ Set the landing configuration. Leave the flaps up if the wing may be damaged.
+ Slow down, but not below the on-speed angle of attack, 20 to 22 units.
+ Fly a straight-in approach no slower than the speed you found.
+ Take the power off late in the flare#to[page 3-28].

#in-sim[The check flies as the real one does; read the angle of attack on #row("AOA").]

=== Landing on one engine <emergency-single-engine-landing>
#state("part")

One engine gives enough power to land. Reduce the weight, and plan the approach so that no high thrust is needed. A windmilling engine's hydraulic pressure rises and falls: the controls can jerk, the flaps can split and the #term("CAS") can drop off until the pressure is near zero. Avoid the region of 800 to 2,000~psi#to[page 3-28].

#in-sim[
  - The jet has half its thrust and yaws toward the stopped engine: hold it with the rudder.
  - Keep some power on until just before the touchdown.
  - *#term("Not modelled").* The jerks and the split flaps of a windmilling engine.
]

=== Split flaps <emergency-flaps>
#state("full")

With one flap down and the other up, the jet rolls slightly; with the CAS off it rolls more. Fly a wider pattern#to[pages 3-28 and 3-29]. The loss of the utility system's circuit A with #term("PC1") B, or of its circuit B with PC2 B, splits the flaps#to[page 3-29].

#in-sim[A hit on the flaps #then[both stay where they are.] *Simulated split flaps* #then[one flap stays up: the jet rolls slightly toward it as the flaps come down.] Raise the flaps, or hold the roll with the stick (the roll's size is inferred).]

=== Blown tyres <emergency-blown-tyres>
#state("part")

#idx("Blown tyre")
+ Before landing: #row("ANTI_SKID") to PULSER, and consider an approach-end arrestment.
+ On the roll: brake on the good tyre, and lower the hook as required.
+ At taxi speed: #row("ANTI_SKID") to OFF#to[page 3-29].

With PULSER and the gear down, the aileron-rudder interconnect (#term("ARI")) is off. With a blown nose tyre, hold the nose wheel off as long as practical, to below 70~kt, with the engines at IDLE. Do not taxi#to[page 3-29].

#in-sim[A main tyre bursts past 225~kt over the ground (inferred) #then[its wheel runs on the rim: it drags and does not brake.] #term("Not modelled"): a nose tyre that blows, a tyre that blows in the braking.]

=== Anti-skid malfunction <emergency-anti-skid>
#state("full")

The ANTI-SKID light means that the anti-skid may be lost. The pulser comes on by itself.

+ Aerobrake first.
+ #row("ANTI_SKID"): PULSER.
+ At taxi speed: OFF#to[pages 3-29 and 3-30].

#in-sim[#row("ANTI_SKID") out of NORM lights ANTI-SKID with the gear handle down. PULSER brakes less; at OFF a hard pedal locks the wheels (@gear). *A simulated anti-skid failure* #then[ANTI-SKID with the gear handle down, and the pulser at NORM.]]

=== Landing gear unsafe <emergency-gear-unsafe>
#state("full")

Have another aircraft or the ground look at the gear. If every leg is down, set #row("ANTI_SKID") to OFF or PULSER and land normally. If a leg is not down, use the emergency extension#to[page 3-32].

#in-sim[
  - *Damage* to the gear #then[a leg stays where it is.] The green lights show which.
  - *A hard touchdown* above 3~m/s (10~ft/s) of sink damages the gear.
  - *A simulated unsafe indication* #then[one main leg's green light stays out and the handle's light and tone stay on, with the leg down.] Look at the jet from outside (#key("Chase view")) and pull 2~g with the gear down #then[the light may come: here it does.] Still out: a normal landing with #row("ANTI_SKID") at PULSER or OFF.
]

=== Emergency gear extension <emergency-gear-extension>
#state("full")

#idx("Emergency gear extension")
+ Airspeed: below 250~kt.
+ Gear handle: DOWN.
+ #row("ALT_GEAR"): pull. Yawing the jet and slowing below 200~kt help the legs down.
+ The emergency handle: RESET.
+ If a leg stays up: gear circuit breaker out, wait 30 seconds or more, and the breaker back in.
+ If it still stays up, with electrical and hydraulic power: normal cycles 10 seconds apart, pulling g.
+ If it still stays up: @emergency-abnormal-gear. If any leg retracts, pull the emergency handle and do not reset it#to[page 3-32].

#in-sim[#row("ALT_GEAR") pulled lowers the gear, also with the utility system's circuit A lost. A second click is RESET: the gear handle moves the gear again. On the ground, or with circuit A lost, the gear stays down. *A simulated leg failure* #then[one leg stays up: its light stays dark and the handle's light stays on.] #row("ALT_GEAR") pulled below 200~kt brings it down in 5 seconds, or the gear handle moved down three times with 2~g (inferred). #term("Not modelled"): the circuit breaker.]

=== Landing with the gear not down <emergency-abnormal-gear>
#state("part")

Fly a flat approach at 18 units to the runway's centre line. For an arrestment touch down 800 to 1,200~ft before the cable, and keep enough fuel to try again#to[page 3-33]. The flight manual's chart gives each case#to[figure 3-4, page 3-35]:

#facts(
  [*One main leg, no nose leg*], [Raise the gear and land with all of it up. If it does not go up, eject.],
  [*All legs up*], [Touch down at 170~kt, without an arrestment.],
  [*A main leg broken to a stub*], [Land past the cable, anti-skid OFF, on the side of the runway toward the good leg. Hold the wings level.],
  [*Both main legs, no nose leg*], [Have the cables removed. Keep the engines running until the jet stops.],
  [*Nose leg only*], [Approach-end arrestment, with the centreline tank jettisoned. Be ready to stop a wing from dropping.],
  [*One main leg and the nose leg*], [Approach-end arrestment. If it is not possible, raise the gear and land with all of it up; if it does not go up, eject.],
)

#in-sim[A touchdown with the gear up #then[the jet is destroyed.] *A landing on two legs* #then[the jet comes to rest on the wing or the nose, without a crash if the wing is held up to the last.]]

=== Arrested landing <emergency-arrestment>
#state("part")

*At the approach end*, touch down at least 800~ft before the cable#to[page 3-33]:

+ Weight: reduce.
+ #row("HOOK"): DOWN.
+ Shoulder harness: locked.
+ After the touchdown: nose down, throttles IDLE.
+ Steer for the cable's centre with the brakes off#to[page 3-33].

Above 35,000~lb an engagement with the nose wheel in the air can break the nose gear. An engagement up to a quarter of the cable's length off its centre is acceptable#to[page 3-33].

*At the departure end*, lower the hook at least 2,000~ft before the cable. Roll over it on all three wheels, at idle, with the brakes off#to[page 3-33].

#in-sim[Where a runway has a cable, the lowered hook catches it as the jet rolls over, and the jet stops in about 290~m (inferred). Faster than 165~kt over the ground the hook fails (@gear). #term("Not modelled"): the cable's limits by weight.]
