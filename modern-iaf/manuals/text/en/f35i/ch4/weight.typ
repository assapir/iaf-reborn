#import "src.typ": *

=== Weight

The F-35A's maximum take-off weight is 65,918 lb#wiki[Specifications (F-35A)]. The #jet.short's own figure, a landing weight and the centre-of-gravity limits are open.

=== Stores and asymmetric loads

What each bay and wing station may carry is in @aircraft-stations. The stores' limits of speed, g and release, the limits with the bay doors open and the limit of an asymmetric load are open.

=== Landing and the runway

- *Runway.* Do not take off or land when the computed ground roll is more than 80~% of the runway#afi[paragraphs 3.6.2 and 3.21.4]. Touch down 500 to 1,000 ft past the threshold#afi[paragraph 3.21.1].
- *Crosswind, sink rate, brakes.* Open. #fsd
- *Hook.* The hook is lowered on an aborted take-off when the stop is in doubt (@emergency-abort)#afi[paragraph 7.3.3]. Its engagement speeds are open.

#in-sim[
  - *Weight.* The maximum take-off weight is 70,000 lb (31,751 kg). A load that passes it is refused when the jet is loaded.
  - *Asymmetry.* No limit, and no warning.
  - *Touchdown and take-off roll.* On touchdown, sinking faster than 10 ft/s #then[damages the gear.] Sinking faster than 13 ft/s, more than 10° of bank or the nose below −5° #then[destroys the jet.] Pitch above 15° on touchdown #then[causes a tail strike and destroys the jet] (the F-16's figure, inferred). On the take-off roll, pitching past 21° strikes the tail (read off the model, inferred).
  - *Crosswind.* No limit.
  - *Centre of gravity.* The fuselage fuel moves it; the wing tanks and the stores sit at it (inferred).
  - *Brakes.* Past 14.8 million ft-lb a brake the tyre may go down, past 24 million the wheel burns (@emergency-brakes). A full stop from about 150 kt at a heavy landing weight takes them to their energy limit, 33.1 million; past it they fade, and they are gone at 1.25 times it. They cool over about 15 minutes. The figures are inferred.
  - #term("Not modelled"): the hook, the runway-length rule.
]
