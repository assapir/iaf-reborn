#import "src.typ": *

#not-public

The F-15E's tactical electronic warfare system (TEWS) is described in TO 1F-15E-34-1-1-1, which is not public; the flight manual names only the TEWS format on menu 1, a TEWS launch warning tone, the TEWS output on the right #term("MPD") when the central computer fails, and the interference blanker that keeps it from the jet's other transmitters (@radios)#to[section I, "Tactical electronic warfare system (TEWS)", "Menu display", "Audio warning system"].

=== What the Israeli jet carries

The F-15I came without the F-15E's TEWS: "the TEWS was deleted altogether"#f15einfo, and it "initially lacked radar warning receivers"#wp-e. Its own suite is Israeli. Baugher names an Elisra SPS-2110 integrated electronic warfare system with a missile approach warning#baugher\; the fan site names an Elisra SPS-3000#f15einfo\; Wikipedia says "Elisra ASPS"#wp-e. Which designation is right is open (inferred: the suite is Elisra's Advanced Self-Protection System with the SPS-3000 as its radar warner). Extra chaff and flare dispensers are on the tail booms or the upper rear fuselage#f15einfo#baugher. The crew's display, its symbols and tones, and the suite's controls are not public: open.

=== The crew's controls

The throttle's pinky switch works the countermeasures dispenser: up the semiautomatic manual program 2, down the manual program 1 (@hotas)#to[section I, "Throttle quadrant", figure 1-14 sheet 4, page 1-51]. The COOLIE switch inboard activates the EWWS and the NCTR. The tone of a TEWS launch is not overridden by the intercom's radio override (@radios).

#in-sim[
  - The sim keeps its own warning logic for the Ra'am: a radar warner and a jammer. The F-15’s built-in jammer stands for the Israeli suite's (inferred). The keys are #key("ECM jammer"), #key("Drop chaff") and #key("Drop flares"). A missile approach warning that names the missile is not given. The F-15 has the sim's voice warning (inferred for the Ra'am: the warning in 2012 was a light and a tone#footnote[M. Ginsburg, "Top guns, top geeks", The Times of Israel, 2 December 2012 (read 2 November 2026; not read again for this chapter).]).
  - #term("Not modelled"): the Israeli suite's display and controls, the dispenser's programs, the EWWS and NCTR, and the interference blanker. #nig
]
