#import "src.typ": *

=== Landing gear

The gear has a nose leg and two main legs. #row("gear_handle") is up or down; the #row("lamp_gear_transit_0") is on while the gear moves. #row("ALT_GEAR"), under its #row("ALT_GEAR_GUARD"), lowers the gear when the normal way fails. The gear's state is also on the display. The details of the real system are not public: this is inferred from the cockpit.

=== Brakes and steering

The toes of the rudder pedals brake the main wheels, and the pedals steer the nosewheel on the ground (inferred). #row("PARK_BRAKE") holds the jet when it is parked.

=== Hook

The F-35A has an arresting hook for emergencies: it catches a cable across the runway when the jet cannot stop by itself#footnote[The Aviationist, "The F-35A has started tailhook testing at Edwards AFB", 20 May 2016, #link("https://theaviationist.com/2016/05/20/the-f-35a-has-started-tailhook-testing-at-edwards-afb/"). #checked]. #row("HOOK") lowers it.

#in-sim[
  - *Gear.* #key("Landing gear up / down") moves the handle; the gear takes about 3 seconds. ALT GEAR lowers the gear when the handle is up, duplicating the normal handle. #then[Above 300 kt or Mach 0.65 with the gear down, the gear is damaged.] The real jet's limit is open; the sim uses this one.
  - *Touchdown.* A sink rate above 10 ft a second damages the gear; above 13 ft a second, or with the gear moving, the jet is lost.
  - *Brakes.* #key("Wheel brakes (hold)") brakes both wheels on the ground while it is held, and so does #key("Speedbrakes open / close"). #row("PARK_BRAKE") holds them on with no key held; #key("Parking brake (set / off)") moves it too. The jet starts on the ground with the parking brake set; release it before taxiing. The speedbrakes: @flight-controls.
  - *Steering.* The rudder pedals steer the nosewheel on the ground.
  - *#term("Not modelled").* The hook (#row("HOOK") moves and does nothing), and a second extension system behind ALT GEAR. The real F-35A stops with wheel brakes and, in an emergency, its arresting hook.
]
