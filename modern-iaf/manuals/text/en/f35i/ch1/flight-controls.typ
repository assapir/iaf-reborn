#import "src.typ": *

The #jet.short is flown through a computer: the stick, the pedals and the throttle send electrical signals, and the flight control system moves the surfaces. The #row("side_stick") is an active stick: its forces and its travel can be programmed#footnote[Code One magazine, John Kent, "The New Front Office", 15 June 2006: "The side stick is also an active controller", #link("https://www.codeonemagazine.com/u2_article.html?item_id=35"). #checked].

=== Control surfaces

The jet has horizontal tails, flaperons, two rudders and leading-edge flaps#av[page 13]. The computer uses them together:

- *Flaps.* The flaperons and the leading-edge flaps take their positions by themselves (inferred: the cockpit has no flap lever).
- *Speedbrakes.* The jet has no separate speedbrake surface. To slow down, the computer deflects the other surfaces against each other#footnote[Code One magazine, an interview with the test pilot Jon Beesley, 2007: the jet "doesn't have a dedicated speed brake", #link("https://www.codeonemagazine.com/article.html?item_id=33"). #checked].

=== The limiters

The computer limits what the pilot can ask for: 9 g#card-a and an angle of attack of 50°#footnote[Second Line of Defense, "The F-35 and High Angle of Attack Flight Testing", November 2012: the jet was flown "to its 50 degree limit", #link("https://sldinfo.com/2012/11/the-f-35-and-high-angle-of-attack-flight-testing/"). #checked].

=== Automatic ground collision avoidance

The F-35A has a system that takes the controls and pulls the jet up when it is about to fly into the ground and the pilot does nothing#footnote[Lockheed Martin, "Life-Saving Anti-Collision Software Integrated into First F-35s Seven Years Ahead of Schedule", 24 July 2019, #link("https://news.lockheedmartin.com/2019-07-24-Life-Saving-Anti-Collision-Software-Integrated-into-First-F-35s-Seven-Years-Ahead-of-Schedule"). #checked]. That #row("AUTO_RECOVERY") is its switch is inferred.

=== Reset

#row("FCS_RESET") resets the flight control system after a fault (inferred from its name).

#in-sim[
  - *Limiters.* +9 and −3 g, and 50° angle of attack.
  - *Flaps.* They move by themselves: down with the gear handle down, up as the speed rises between 240 and 370 kt.
  - *Speedbrakes.* In the air #key("Speedbrakes open / close") opens the speedbrakes fully or closes them; on the ground a short press does, and the key held brakes the wheels. #key("Speedbrakes close") always closes them.
  - *Autopilot.* #key("Autopilot: level / nav / off") steps through level flight, steering along the route, and off.
  - *Trim.* #key("Roll trim left") and #key("Roll trim right") trim the roll, #key("Pitch trim nose up") and #key("Pitch trim nose down") the pitch.
  - *Faults.* A set degraded control system or battle damage shows FCS DEGD on the ICAWS; heavy damage shows FCS FAIL (@emergency-systems).
  - *#term("Not modelled").* Random flight control faults; FCS RESET, #row("STICK_ACTIVE") and #row("THR_ACTIVE"), which move and do nothing; the automatic pull-up (the helmet shows a pull-up cue, @hmd). AUTO REC at OFF only silences the "Pull up" call.
]
