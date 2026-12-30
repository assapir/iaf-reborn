#import "src.typ": *

No public source gives the #jet.short's procedures for electrical or flight control failures: open. The rule that is public is to land from a straight-in approach with any flight control fault#afi[paragraph 7.4.3]. The jet's controls are moved by electrically powered actuators (@flight-controls, @hydraulic), so the two kinds of failure are closely tied (inferred).

=== Electrical failures <emergency-electrical>
#state("part")

#open-proc Electrical power runs the jet's displays, sensors and actuators (@electrical, @hydraulic).

#in-sim[
  - A set generator failure #then[shows ELEC FAIL on the ICAWS.] In the air the #term("IPP") keeps the displays powered.
  - Battle damage (*ELEC FAIL*) removes the radar and the warning receiver; total electrical loss also removes the weapons and the displays' flight data.
  - #term("Not modelled"): random electrical faults, and failures of #row("ICC1") or #row("ICC2").
]

=== Flight control failures <emergency-fcs>
#state("part")

#open-proc With any flight control fault, the public rule is to land from a straight-in approach#afi[paragraph 7.4.3].

#in-sim[
  - A set degraded control system #then[shows FCS DEGD on the ICAWS.] The controls fly on fixed gains (inferred from the F-16's standby gains): fly gently at 12° angle of attack or less, and land straight in.
  - Battle damage: *FCS DEGD* leaves the stick a quarter of its authority (fly gently and land straight in); *FCS FAIL* stops the control surfaces (eject).
  - #row("FCS_RESET") moves only and clears neither battle damage nor a set FCS DEGD failure.
  - Each surface runs on its own electric actuator, so hydraulic failures do not apply to this jet.
]

=== Smoke in the cockpit <emergency-smoke>
#state("part")

#open-proc The pilot breathes through the mask, and #row("CABIN_PRESS") at DUMP lets the cockpit's air out (their use against smoke is inferred from the F-16's procedure).

#in-sim[*A simulated smoke*, from the engine's air or electrical, fills the cockpit in about 25 seconds and hides more and more of the view. No light goes with it. #row("CABIN_PRESS") at DUMP #then[clears it in about 15 seconds]; do it below 25,000 ft. Smoke from the engine's air comes back when the switch leaves DUMP; electrical smoke has burnt out by then. The mask always gives pure oxygen, so the smoke does not reach you. All of it is inferred. #term("Not modelled"): a fire in the cockpit.]

=== Loss of the displays or of orientation <emergency-displays>
#state("none")

A pilot who loses the sense of attitude looks at the instruments more often, calls up the full flight instrument format, flies straight and level for about a minute, and considers the autopilot#afi[paragraph 7.9]. If the helmet's night picture fails, the first move is to the instruments#afi[paragraph 3.19.8.2].

=== Radio failure <emergency-radio>
#state("none")

Without a radio the pilot joins another jet, sets the transponder to 7600 (7700 with an emergency as well), lowers the hook to ask for a cable, and flashes the landing light on final#afi[paragraphs 7.6.2.2, 7.6.6.3 and 7.8.5].

=== Jettison <emergency-jettison>
#state("full")

#idx("Emergency jettison")#row("EMER_JETT") drops the stores in one press (inferred from its name; the real sequence is open).

#in-sim[#key("Emergency jettison") or the button #then[drops the stores #row("JETT_SEL") selects, unarmed: ALL drops every station, EXT the external stations only, SEL the selected store's stations; the bay doors open for a bay store; the air-to-air missiles stay.] On the ground nothing is dropped.]
