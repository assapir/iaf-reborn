#import "src.typ": *

=== Controllability check <emergency-controllability>
#state("full")

#idx("Controllability check")When damage or a failure may have changed how the jet handles, find the slowest speed at which it still handles well before you land#to[section III, "Controllability check", page 3-30]:

+ Climb to a safe height.
+ Reduce the weight as far as practical.
+ Set the landing configuration. Do not use the flaps if the wing may be damaged.
+ Slow down, but not below the on-speed angle of attack (20 to 22 units), and only as far as the handling stays acceptable.
+ If the jet can be recovered: keep the landing configuration and fly a straight-in approach no slower than the angle of attack found in step 4.
+ Bring the power back only well into the flare#to[section III, "Controllability check", page 3-30].

#in-sim[The check flies as the real one does; the angle of attack is read on #row("AOA") in units.]

=== Landing on one engine <emergency-single-engine-landing>
#state("part")

One engine gives enough power to land. The larger concern is the loss of electric and hydraulic redundancy, so keep the failing engine running, even at idle, where it is safe to. Otherwise fly the normal procedures, allowing for the lower thrust: reduce the weight, and plan so that no high thrust is needed. With an #term("ECS") caution, the avionics may shut down on the landing roll: the #term("HUD"), the displays and the first UHF radio go out; aerobrake by the view outside. Without the caution, and below 73~% #term("RPM"), expect the same#to[section III, "Single-engine operation", pages 3-30 and 3-31].

#in-sim[
  - On one engine the jet has half its thrust. A go-around in afterburner with the gear and flaps down at 170 KCAS climbs about 8,300 ft a minute at 45,000 lb and 7,000 ft a minute at 50,000 lb, against 21,200 and 18,300 on two engines (the flight model's figures at 1,000 ft).
  - The jet yaws toward the stopped engine; hold it with the rudder.
  - #term("Not modelled"): the avionics' shutdown on the landing roll.
]

=== Flap malfunctions <emergency-flaps>
#state("full")

If the flaps split, with one side down and the other up, and they cannot be brought back together, the jet rolls toward the raised flap; with the speed brake out the tendency is larger, but not severe. A failure of utility A and #term("PC1") B, or of utility B and PC2 B, splits the flaps if they are down#to[section III, "Flap malfunctions", page 3-31].

#in-sim[
  - Damage to the flaps #sym.arrow.r *the console says "Flaps damage", and the flaps do not move:* they stay where they are.
  - *Simulated split flaps* #then[one flap stays up: the jet rolls slightly toward it as the flaps come down.] Raise the flaps, or hold the roll with the stick (the roll's size is inferred).
]

=== Blown tyres <emergency-blown-tyres>
#state("part")

#idx("Blown tyre")The anti-skid's PULSER stops the brake pressure from bleeding away on the blown tyre's skid signal, and lets you brake on the good tyre. With both main tyres blown, be ready to catch a skid with the nose wheel steering, toward the skid; the risk grows as the speed falls and the tails lose their effect. At high speed, lateral stick holds the wings level and takes load off the blown tyre. Set the anti-skid from PULSER to OFF at taxi speed. Stop straight ahead and shut down when the fire crew is there#to[section III, "Blown tires", page 3-31].

With a main tyre known blown before landing, consider an approach-end arrestment, land on the centre line, set PULSER before the landing, and fly gently: the #term("ARI") is off with the gear down and PULSER selected. A tyre that blows on the roll calls for a mid-field or departure-end arrestment. With the nose tyre blown, rubber can go into the engines: hold the nose wheel off as long as practical (below 70 kt) and have the engines at IDLE when it touches#to[section III, "Blown tires", pages 3-31 and 3-32].

+ Before landing: anti-skid switch PULSER; consider an approach-end arrestment.
+ On the roll: hook as required; anti-skid switch PULSER; brake on the good tyre as required.

#in-sim[A main tyre on the runway above 225~kt over the ground #then[bursts: its wheel runs on the rim, does not brake, and pulls the jet toward its side.] The speed is inferred from the F-16's. #term("Not modelled"): a nose tyre, rubber in the engines, and a tyre burst by a locked wheel.]

=== Anti-skid malfunction <emergency-anti-skid>
#state("full")

An ANTI-SKID caution, in flight or on the ground, may mean the loss of the anti-skid: run with the anti-skid switch at OFF or PULSER. The pulser comes on by itself with the caution; if it does not, select PULSER. With it the ARI is off while the gear handle is down. Turn the anti-skid OFF at a comfortable taxi speed: on the pulser the jet creeps and cannot be fully stopped. If the runway is too short for aerobraking followed by braking without anti-skid, plan an approach-end arrestment#to[section III, "Anti-skid malfunction", pages 3-31 and 3-32].

+ Anti-skid switch: PULSER.
+ At taxi speed: anti-skid switch OFF.

#in-sim[#row("ANTI_SKID") works (@gear); out of NORM with the gear down it lights the ANTI-SKID caution and MASTER CAUTION. *A simulated anti-skid failure* #then[ANTI-SKID with the gear handle down, and the pulser at NORM.]]

=== Landing gear unsafe <emergency-gear-unsafe>
#state("part")

If one or both main gear show unsafe but every leg is seen to be down and looks locked, leave the handle down and, if conditions warrant, plan an approach-end arrestment; if only the nose gear shows unsafe, land normally. Set the anti-skid to OFF or PULSER in either case. Yawing the jet or pulling g may bring a locked indication. If all three legs are seen down but no green light is on, a circuit breaker has probably popped: test the lights, because the anti-skid may be out#to[section III, "Landing gear unsafe", pages 3-32 and 3-34]. If you cannot see the gear, or a leg has failed to come down, use the emergency extension.

#in-sim[
  - Damage to the gear #sym.arrow.r *the console says "Gear damage", and the gear stays where it is.* The gear lights show where each leg is.
  - A touchdown that sinks faster than 10 ft a second #sym.arrow.r *gear damage.*
  - *A simulated unsafe indication* #then[one main leg's green light stays out and the handle's light and tone stay on, with the leg down.] Look at the jet from outside (#key("Chase view")) and pull 2~g with the gear down #then[the light may come: here it does.] Still out: a normal landing with #row("ANTI_SKID") at PULSER or OFF.
  - #term("Not modelled"): the circuit breaker.
]

=== Landing gear emergency extension <emergency-gear-extension>
#state("full")

#idx("Emergency gear extension")A gear that does not come down has lost utility A's pressure, or has an electrical or mechanical fault, or is jammed. The emergency landing gear handle, pulled until it locks, bypasses the normal electrical and hydraulic controls and sends the #term("JFS") accumulators' pressure to open the doors and unlock the gear; the gear falls down and locks by its weight and the air loads. Resetting the handle with the normal handle down, without such a failure, closes the doors and lets the accumulators recharge. A jam may give way to repeated normal cycles, 10 seconds apart, pulling g during each#to[section III, "Landing gear emergency extension", page 3-34].

+ Airspeed: below 250 kt.
+ Landing gear handle: DOWN.
+ Emergency landing gear handle: pull until locked. Yawing the jet and slowing below 200 kt may help.
+ With utility A's pressure at zero: emergency landing gear handle RESET.
+ If any leg fails to extend: landing gear control circuit breaker pull, wait at least 30 seconds; emergency landing gear handle pull.
+ If the gear extends: landing gear control circuit breaker reset.
+ If a leg still does not extend or cannot be seen down: the gear emergency landing chart (below). If any leg retracts: emergency landing gear handle pull, and do not reset it#to[section III, "Landing gear emergency extension", pages 3-34 and 3-35].

#in-sim[#row("ALT_GEAR") pulled lowers the gear, also with utility A's pressure lost (such as a hydraulic failure). A second click is its RESET: the gear handle moves the gear again. On the ground, or with utility A's pressure lost, the gear stays down. *A simulated leg failure* #then[one leg stays up: its light stays dark and the handle's light stays on.] #row("ALT_GEAR") pulled below 200~kt brings it down in 5 seconds, or the gear handle moved down three times with 2~g (inferred). #term("Not modelled"): the circuit breaker.]

=== Landing with the gear not down <emergency-abnormal-gear>
#state("part")

Before landing with a gear fault: jettison the stores (consider keeping the racks), dump or burn the spare fuel, keep empty drop tanks, flaps down, and fly 18 units #term("AOA") on a flat approach to the runway's centre line, touching down 800 to 1,200 ft before the cable for a planned arrestment#to[section III, figure 3-4, "Landing gear emergency - landing", page 3-36]. The damaged gear, a store or the stabilator can catch the cable and swing the jet. So an approach-end arrestment is not advised with a main wheel and brake stack both gone or a main leg broken to a stub; with the brake stack intact it is, because the stack rolls over the cable. Use the aileron to hold the wings level and take weight off the damaged leg. With one main leg up, be ready to stop the wing from dropping with aileron and some power, engage the cable wings level, and go around if the arrestment fails#to[section III, "Landing with abnormal gear configuration", pages 3-34 and 3-35]. If conditions are poor, eject.

#block(sticky: true)[The chart's cases#to[section III, figure 3-4, page 3-36]:]

- *One main leg, no nose leg:* landing not advised. Raise the gear and land with all gear up; if it will not go up, eject.
- *All gear up:* no arrestment; touch down at 170 kt.
- *A stub main leg:* no arrestment; land past the cable, anti-skid OFF, on the runway's side toward the good leg, the wings level as long as possible.
- *Both main legs, no nose leg (or a stub):* no arrestment; keep the engines running until the jet stops.
- *No main leg, nose down; one main leg, nose down; a main wheel gone with its brake stack:* approach-end arrestment; be ready to stop the wing dropping, and keep fuel to try again.

#in-sim[
  - A touchdown with the gear up #sym.arrow.r *the jet is destroyed.*
  - *A landing on two legs* #then[the jet comes to rest on the wing or the nose, without a crash if the wing is held up to the last.]
  - #term("Not modelled"): a leg broken to a stub, a wheel or a brake stack gone.
]

=== Arrested landing <emergency-arrestment>
#state("part")

*Approach end.* Weigh the emergency, a second arresting gear, the runway, the weather and the fuel for a missed engagement. With all gear down, touch down at least 800 ft before the cable, so the nose wheel is on the runway before it. Above 35,000 lb, an engagement with the nose wheel up may break the nose gear. The throttles are at idle before the engagement; after it, let power and light braking control the cable's pull-back, and wait for the arresting gear crew#to[section III, "Approach end arrestment", page 3-35].

+ Reduce the landing weight.
+ Hook: DOWN.
+ Inertia reel: LOCKED.
+ Lower the nose at once after the touchdown.
+ Throttles: IDLE.

*Departure end.* If the jet may not stop on the runway left, lower the hook: stopping short only needs the hook up again, but rolling over a needed cable can cause serious damage. Engage as near the centre as you can, without brakes, with the throttles at idle and on all three wheels. An engagement up to a quarter of the cable's length off centre gives only a small yaw, easily held with the nose wheel steering#to[section III, "Departure end arrestment", pages 3-35 and 3-37].

#in-sim[#row("HOOK") lowers and raises the hook. Where a runway has an arresting cable, the lowered hook rolling over it catches it and the jet stops in about 290~m (inferred); above 165~kt over the ground the hook fails (@gear). #term("Not modelled"): the cable's engaging limits by weight.]
