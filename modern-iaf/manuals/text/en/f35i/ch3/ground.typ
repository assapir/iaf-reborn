#import "src.typ": *

=== A start out of order <emergency-start-order>
#state("part")

The #jet.short's start is three selections in order: battery, #term("IPP"), engine (@cold-start). The IPP supplies electrical power to the engine's starter/generator to turn the engine (@electrical), so the engine switch stays inactive until the IPP is up to speed. What the real jet does with a start out of order is open; a fault of the start would show as an ICAWS message (inferred).

#in-sim[
  - #row("ENG") selected with the IPP not running, or less than 10 seconds after its start #then[nothing happens.] Wait for the IPP and select it again.
  - #row("IPP") with #row("BATT") off #then[nothing happens.]
  - #term("Not modelled"): a hot or hung start, and motoring the engine (the ENG switch's MOTOR position moves only).
]

=== Fire on the ground and leaving the jet <emergency-ground-fire>
#state("part")

#open-proc The cockpit has the parts such a procedure would use: the #row("lamp_eng_fire_0") light, which is also a push-button, #row("IPP_EMER_OFF") under its #row("IPP_EMER_OFF_GUARD"), and #ctl("CANOPY") (their use is inferred from their names).

#in-sim[
  - A set engine fire can come once the engine runs on the ground #then[ENG FIRE lights on the panel and on the ICAWS format, and "Warning" sounds.] #key("Throttle OFF (engine shutdown)") #then[puts it out after 15 seconds.] At IDLE it burns on #then[and the engine fails after two minutes.] The times are the sim's own.
  - A push on #row("lamp_eng_fire_0") #then[fires the extinguisher], as #key("Extinguish engine fire") does (one charge); it works on a fire after a hit.
  - #row("IPP_EMER_OFF"), its guard lifted by the first click #then[shuts the IPP down.]
  - #term("Not modelled"): leaving the jet.
]

=== Ice at the intake <emergency-ice>
#state("none")

A jet that stands for long with the engine running in icing weather has its intake watched. If ice is seen the engine is shut down at once, and the intake is inspected before the next start#afi[paragraphs 3.3.2.2 to 3.3.2.4]: ice breaking off goes through the engine.

=== Brake failure while taxiing <emergency-brakes>
#state("part")

With the brakes lost on the ground the pilot lowers the hook: it is the signal to the ground crew#afi[paragraph 3.2.6]. A jet stopped with hot brakes goes to the airfield's hot-brake area#afi[paragraph 7.3.2]. The steps in the cockpit are open.

#in-sim[Damage to the brakes #then[shows BRAKES FAIL; #key("Wheel brakes (hold)") and the keys for the speedbrakes do nothing.] #row("PARK_BRAKE") still holds the wheels. #row("HOOK") moves only.

*Hot brakes.* After a long, heavy or fast stop #then[the ground crew says "your brakes are smoking" and the wheel smokes;] 3 to 15 minutes later #then[the tyre may go down with a bang], sooner with #row("PARK_BRAKE") set. Hotter still #then[the wheel burns, and the ground crew says so.] Stop at once: the fire crew puts it out in about 90 seconds. Then shut down. No light shows a hot brake (inferred), and the figures are the F-16's by the jet's weight (inferred).]
