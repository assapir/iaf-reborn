#import "src.typ": *

#idx("Out-of-control recovery")The jet is out of control when it does not answer the stick and the pedals as it should. The departure tone is the best sign that a spin is near#to[page 3-10]. How a departure begins is in @handling-high-aoa.

=== What to do <emergency-out-of-control>
#state("part")

+ Controls: neutral, at once. This recovers the jet from every departure. With the jet trimmed near 1~g, letting go of the stick does it.
+ If the jet rolls by itself: rudder against the roll.
+ If it does not recover: stick centred fore and aft.
+ Stick sideways: full, the way of the yaw.
+ When the jet recovers: controls neutral.
+ If it has not recovered by 10,000~ft above the ground: eject (@ejection)#to[page 3-10].

Move the throttles only from the afterburner to MIL#to[page 3-10].

=== Reading the motion <emergency-spin>
#state("part")

- *An auto-roll* is a roll that goes on by itself. At positive g use full rudder against it and no aileron. Read its direction on the attitude indicator, not on the turn needle. The tone may be silent.
- *A spin* shows as the turn needle steady at full deflection. Hold the stick centred fore and aft and full sideways the way of the yaw. Use rudder only against the yaw.
- *At negative g* neutral controls recover the jet; rudder with the roll does it faster#to[page 3-10].

#in-sim[
  - *The limiter* holds the angle of attack below 25.2°, so a departure takes a load or a manoeuvre it cannot hold (@handling-high-aoa).
  - *The tone* beeps from 30° a second of yaw with the gear up, at its fastest at 60°, and stops below 30°.
  - *#term("Not modelled").* The F-15's own spins and auto-rolls.
]
