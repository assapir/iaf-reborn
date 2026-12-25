#import "src.typ": *

The F-15E's tactical electronic warfare system (TEWS) is described in TO 1F-15E-34-1-1-1, which is not public; the flight manual names only the TEWS format on menu 1, a TEWS launch warning tone, the TEWS output on the right #term("MPD") when the central computer fails, and the interference blanker that keeps it from the jet's other transmitters (@radios)#to[section I, "Tactical electronic warfare system (TEWS)", "Menu display", "Audio warning system"].

=== What the Israeli jet carries

The F-15I came without the F-15E's TEWS: "the TEWS was deleted altogether"#f15einfo, and it "initially lacked radar warning receivers"#wp-e. Its own suite is Israeli. Baugher names an Elisra SPS-2110 integrated electronic warfare system with a missile approach warning#baugher\; the fan site names an Elisra SPS-3000#f15einfo\; Wikipedia says "Elisra ASPS"#wp-e. Which designation is right is open (inferred: the suite is Elisra's Advanced Self-Protection System with the SPS-3000 as its radar warner). Extra chaff and flare dispensers are on the tail booms or the upper rear fuselage#f15einfo#baugher. The crew's display, its symbols and tones, and the suite's controls are not public: open.

=== The crew's controls

The throttle's pinky switch works the countermeasures dispenser: up the semiautomatic manual program 2, down the manual program 1 (@hotas)#to[section I, "Throttle quadrant", figure 1-14 sheet 4, page 1-51]. The COOLIE switch inboard activates the EWWS and the NCTR. The tone of a TEWS launch is not overridden by the intercom's radio override (@radios).

#display("tews", [The TEWS format: a missile warning ahead (M, its class and the seconds to impact), and the dispenser's mode, program and stock at its foot.], width: 46%)

#in-sim[
  - *Warning.* The sim gives the Ra'am a radar warner, a missile approach warner and a jammer (inferred for the Israeli suite). The TEWS format shows the threats round the jet, the missile approach warnings (an M at the missile's bearing, its class and the seconds to impact) and, at its foot, the dispenser's mode, program and the chaff and flares left. An infrared missile, which the radar warner does not hear, is warned of by the missile approach warner. The TEWS knob on the intercom panel (#row("TEWS_VOL")) sets the threat tones' volume.
  - *Dispenser.* It runs the F-16's programs on the keys #key("CMS forward: run the CMDS program"), #key("CMS aft: stop dispensing"), #key("CMS right: consent (SEMI) / enable AUTO"), #key("CMDS mode knob") and #key("CMDS program (1-4)")\; single decoys on #key("Drop chaff") and #key("Drop flares"). On the TEWS format CMDS (push button 16) shows the selected program and sets it: PGM the next program, CHAFF or FLARE the part, BQ and BI the bursts and their interval, SQ and SI the salvos and theirs, + and − the value (the page is inferred). Its control panel is the rear cockpit's, which is #term("not modelled"). The #jet.short's voice warnings are the F-15E's, with no threat calls (@warnings).
  - *EWWS.* The jammer, #key("ECM jammer"), works only while the EWWS is active (inferred: the flight manual gives the switches and no function). Lift the guard (#row("EWWS_ENABLE_GUARD")), set #row("EWWS_ENABLE") to ON, then press the COOLIE switch inboard (#key("NCTR / EWWS activate (COOLIE inboard)")): the note reads EWWS ON. A second press reads EWWS OFF (with NCTR also enabled, a press turns on whichever of the two is off, else turns both off), and the enable switch at OFF (closing the guard sets it there) deactivates the EWWS too; either way the jammer goes off and its lamp goes out. #key("ECM jammer") with the EWWS not active only shows EWWS not active. One COOLIE press works the EWWS and the NCTR together, each whose enable switch is on (inferred). Before flight the switch is OFF with the guard down.
  - #term("Not modelled"): the Israeli suite's own display and controls and the interference blanker.
]
