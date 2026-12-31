#import "src.typ": *

=== Landing gear

The gear has three legs: a nose leg and two main legs in the fuselage. Hydraulic system B raises and lowers it#fm[page 1-104].

#row("GEAR_LEVER") is up or down. Three green lights, #row("lamp_gear_nose_0"), #row("lamp_gear_left_0") and #row("lamp_gear_right_0"), are on when that leg is down and locked#fm[page 1-106]. The red #row("lamp_gear_transit_0") in the handle is on while any leg is not where the handle asks#fm[page 1-104]: in transit, or failed.

The gear may be down or moving up to 300 kt or Mach 0.65#fm[figure 5-6, "LG Extended or in Transit", page 5-15]. Above that the air load can damage the gear (inferred).

When system B fails, the #row("alt-gear") handle lowers the gear with stored air pressure#fm[page 1-106]. The DN LOCK REL button beside the gear handle unlocks the handle mechanically#fm[page 1-104].

The #row("lamp_to_ldg_config_0") warning light and a horn warn of an approach with the gear up: below 10,000 ft and 190 kt, in a descent of more than 250 ft a minute, with a leg not down and locked#fm[page 1-106]. #row("horn_silencer") stops the horn.

=== Brakes

The main wheels are braked with the toes of the rudder pedals. The BRAKES switch chooses one of two channels, CHAN 1 in normal use. #row("SW_PARKING_BRAKE") has three positions: PARKING BRAKE, ANTI-SKID and OFF. The anti-skid keeps a braked wheel from skidding#fm[pages 1-110, 1-111, 1-116 and 1-117].

=== Nosewheel steering

The pedals steer the nosewheel up to 32° to each side once the steering is engaged with a button on the stick; the green #row("lamp_ar_nws_0") light shows it#fm[page 1-110].

=== Hook and drag chute

#row("SW_HOOK") lowers an arresting hook for a cable across the runway#fm[page 1-118]. The flight manual also describes a drag chute, fitted to some air forces' jets#fm[pages 1-117 and 1-118].

#in-sim[
  - *Gear.* #key("Landing gear up / down") moves the handle; the gear takes about 3 seconds. The three green lights and the handle's red light work as above. #sym.arrow.r *Above 300 kt or Mach 0.65 with the gear down, the gear is damaged.*
  - *Touchdown.* A sink rate above 10 ft a second damages the gear; above 13 ft a second, or with the gear moving, the jet is lost. A pitch of more than 15° at touchdown strikes the tail.
  - *Brakes and tyres.* #key("Wheel brakes (hold)") brakes both wheels on the ground while it is held, and so does #key("Speedbrakes open / close"). #row("SW_PARKING_BRAKE") at PARKING BRAKE holds them on with no key held; #key("Parking brake (set / off)") moves it too. The jet starts on the ground with the parking brake set; release it before the taxi. The brakes heat and fade above their energy limit and cool over about 15 minutes (@limits-weight). A main tyre above 225 kt of ground speed bursts (@limits-airspeed). The speedbrakes: @flight-controls. Anti-skid is always on.
  - *Steering.* The rudder pedals always steer the nosewheel on the ground, up to 32°; no button is needed. #sym.arrow.r *AR/NWS is on while the jet is on the ground.*
  - *TO/LDG CONFIG* works as above #sym.arrow.r *and the horn sounds with it in the headset*; #row("horn_silencer") #sym.arrow.r *silences it until the condition ends.*
  - #row("alt-gear") pulled with the gear up #sym.arrow.r *the gear comes down.*
  - *#term("Not modelled").* The brake channels and DN LOCK REL; the HOOK switch only lights the #row("lamp_caution_hook_0") caution; the jet has no drag chute.
]
