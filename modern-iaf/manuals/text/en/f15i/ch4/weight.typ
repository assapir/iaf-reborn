#import "src.typ": *

=== Weight

The greatest weight for flight, ground operation and landing is 81,000 lb. At a heavy weight avoid abrupt nose-wheel steering, make turns at a practical radius and keep off rough taxiways and runways, or the tyres can be damaged#to[section V, "Gross weight limitations", page 5-9].

=== Centre of gravity

The centre of gravity is measured in per cent of the wing's mean aerodynamic chord (MAC).

- *Forward, on the ground.* 22~% MAC below 76,000 lb, with the gear down; 0.5~% further aft for every 2,000 lb above 76,000 lb.
- *Aft, gear up, without the conformal tanks.* 29.0~% MAC with the wing pylons, 29.9~% without them.
- *Aft, gear up, with the conformal tanks.* 29.3~% MAC with air-to-air missiles or nothing on the tanks; 27.8~% with air-to-ground stores on them. The navigation and targeting pods take 0.5~% more off each.

A failed transfer from the forward fuselage tank, while the wing tanks feed, moves the centre of gravity forward until the wing tanks are empty, and the jet departs more easily#to[section V, "Center of gravity limitations", page 5-9]. Stores that stay on the aft conformal stations can move it behind its aft limit, above all with less than 5,000 lb of fuel#to[section VI, "CG effects", page 6-3].

=== Stores

Only the loads that the flight manual's external stores chart lists may be carried, each with its own limits of speed, Mach and g; where the chart gives the basic aircraft's limits, those of this chapter hold. The #term("OWS") knows only the basic limits#to[section V, "External stores limitations", page 5-10]. The limits of the Israeli stores are open; the sim's by kind of store are in @limits-airspeed. How an asymmetric load flies is in @handling-stores.

=== Landing

- *Sink rate.* The touchdown's allowed sink rate falls with the weight: 600 ft/min up to about 35,000 lb, about 420 ft/min at 60,000 lb and about 290 ft/min at 81,000 lb#to[section V, figure 5-6, "Allowable landing sink rate", page 5-11; read off the chart].
- *Pitch.* Above 15° of pitch on the runway the tail drags#to[section II, "Normal landing", the caution, pages 2-16 and 2-17].
- *Brakes.* The heat the brakes take up adds over every stop and taxi, and grows with the speed and the weight. Set no holding brake once a brake has taken up more than 16.6 million ft-lb#to[section V, "Brakes" and "Holding brake", page 5-6]. Past 23 million ft-lb a brake overheats; past 48 million ft-lb hydraulic fluid can burn (@emergency-ground)#to[section III, "Brake overheat", pages 3-4 and 3-5].

#in-sim[
  - *Weight.* The #jet.short's maximum take-off weight limit in the sim is 81,000 lb (36,741 kg), the F-15E flight manual's figure.
  - *Touchdown.* Sinking faster than 3 m/s (10 ft/s) #then[the gear is damaged.] Faster than 4 m/s, too much bank or the nose too low #then[the jet is lost.] Above 15° of pitch #then[a tail strike, and the jet is lost.]
  - *Brakes.* They take up the braking's energy and cool over about 15 minutes. Past 48 million ft-lb a brake they fade, and soon after they are gone. The figures are inferred.
  - *Centre of gravity.* The fuselage fuel moves the c.g. as it burns, in two groups, forward and aft, as on the F-16 (inferred for the #jet.short: its tanks' arms are not public); the conformal and external tanks and the stores sit at the reference c.g.
  - #term("Not modelled"): the centre-of-gravity limits, the stores chart's g limits, the holding brake's limit, the tyres' damage on rough ground.
]
