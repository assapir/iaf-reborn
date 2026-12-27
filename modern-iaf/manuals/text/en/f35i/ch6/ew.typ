#import "src.typ": *

This section covers what warns you of a threat, how you release chaff and flares, what they do to a missile, and the jammer.

=== The TWD format <ew-twd>

The threat warning display, TWD, is a format of the #term("PCD"). It shows the radars that the jet hears. The real format's layout is open; the sim's circle is inferred, and each threat is drawn in the jet's own track shape for a hostile.

#display("twd_maw", [The TWD: one fighter radar locked on the jet, in the square, and one that has launched a radar-guided missile, in the circle and the diamond; a missile warning at the upper right, "AAM" with the seconds to impact.])

- *Your jet* is at the centre, its nose up.
- *Each radar* shows at its bearing. Its ring tells what it does: the outer ring while it searches, the inner ring when it locks on you, close to the centre when it launches a radar-guided missile. A missile that homes on heat sends no radar signal, so its launch does not show here. A shoulder-fired missile team has no radar at all: nothing of it shows here.
- *The colour:* yellow while it searches, red when it locks or launches.
- *The symbol* is a red diamond, the jet's sign for a hostile; a ground threat stands on a short line.
- *The label* under it tells its kind: an aircraft by a number, a ground site by a digit or a letter, a gun by an A, a ship by an S. A radar that the jet cannot name is a U.
- *The larger diamond* is on the threat that matters most: a launch before a lock, a lock before a search. *A square* marks a lock. *A flashing circle* marks a launch.
- *Bottom:* the count of the threats.

A new threat flashes for 4 seconds with a tone. A launch has its own tone.

#table(
  columns: (1.5fr, 2.4fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([Key], [What it does]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [#key("Threat warning: HANDOFF")], [Moves the diamond to the next threat.],
  [#key("Threat warning: priority / open mode")], [Shows the 5 first threats, or up to 16.],
  [#key("Threat warning: unknowns")], [Shows or hides the U symbols.],
  [#key("Threat warning: target separate (hold)")], [Spreads symbols that lie over each other.],
  [#key("Threat warning: system test")], [Shows a test pattern for 3 seconds.],
)

These are the functions of the F-16's threat warning panel. The #jet.short's own controls for the format are open.

=== The missile warning <ew-maw>

The real jet's cameras detect and track a missile in flight#das-wiki. How the pilot is warned is not public: open.

#in-sim[A missile launched at you, radar-guided or heat-seeking, shows as a red M at its bearing. Under it are its class, AAM for a missile fired from the air or SAM for one fired from the ground (inferred), and the seconds to its arrival, or two dashes while it does not close:
  - on the TWD, on the outer ring (@fig-d-twd_maw);
  - in the helmet, on a ring about the nose mark (@hmd).
  The launch tone sounds. The warning does not name the missile itself. The DAS format shows the same marks under the forward camera's picture (@pcd).]

=== Chaff and flares <ew-cmds>

The jet carries chaff and flares. The function bar and the SMS format show their counts (@stores). The real jet has no dispenser panel; its controls are on the grips and on the display (inferred). In the sim the F-16's dispenser set stands in, on keys only.

- #key("Drop chaff") and #key("Drop flares") release one at a time.
- #key("CMDS mode knob") steps the dispenser's mode: OFF, STBY, MAN, SEMI, AUTO, BYP. It starts at STBY.
- #key("CMDS program (1-4)") selects one of four programs. A program is a fixed number of chaff and flares at fixed intervals.
- #key("CMS forward: run the CMDS program") runs the selected program in MAN, SEMI and AUTO. In BYP it releases one chaff and one flare.
- #key("CMS aft: stop dispensing") stops it.
- In SEMI, a launch warning makes the voice say "Counter"; #key("CMS right: consent (SEMI) / enable AUTO") then runs the program. In AUTO, after the same key once, the program runs by itself at each launch warning.

Nothing leaves the jet with #ctl("gear_handle") down.

A flare burns hotter than the engine and draws the seeker of a heat-seeking missile. Chaff is a cloud of thin strips that gives a radar a larger echo than the jet's. A decoy acts on a missile in flight, at the moment it is released. Newer heat-seeking missiles tell a flare from a jet by the colours of its heat and by its path#footnote[Wikipedia, "Flare (countermeasure)": "More modern IR-guided missiles have sophisticated on-board electronics and secondary electro-optical sensors that help discriminate between flares and targets"; "spectral discrimination" and "trajectory discrimination", #link("https://en.wikipedia.org/wiki/Flare_(countermeasure)"). Checked 22 November 2026.]. A radar that measures speed along its line of sight tells the chaff, which slows at once, from a jet that flies toward it or away from it. A jet that turns to move across the radar's line is hard to tell from the chaff#footnote[Wikipedia, "Chaff (countermeasure)": modern radars "can thus distinguish chaff from an aircraft, which continues to move at high speed"; an aircraft moving "predominantly perpendicular to the radar source" is "more difficult to separate from the effectively stationary chaff", #link("https://en.wikipedia.org/wiki/Chaff_(countermeasure)"). Checked 22 November 2026.].

#in-sim[
  - *A decoy.* At each release, every missile flying at the jet may follow it: a flare draws a heat-seeking missile, and chaff draws a radar-guided one. A missile that follows a decoy stays off the jet. Full effectiveness applies within the missile's last 6 seconds; earlier decoys are weaker, and decoys burn out after 4 seconds. Above 4 g every decoy has 1.5 times its chance; a flare beside a lit afterburner has a quarter of its chance. The chances below are the sim's own (inferred):
  #table(
    columns: (1.2fr, 0.6fr, 1.2fr),
    stroke: none,
    inset: (x: 6pt, y: 4pt),
    fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
    table.header(..([Missile], [Decoy], [Chance (last 6 s)]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
    [Strela-2M], [Flare], [About 1 in 2],
    [R-73], [Flare], [About 1 in 3],
    [AIM-9M], [Flare], [About 1 in 4],
    [Igla], [Flare], [About 1 in 5],
    [AIM-9X, Python 5], [Flare], [Fewer than 1 in 10],
    [Radar-guided (on the beam)], [Chaff], [About 2 in 5],
    [R-27R (flying straight away)], [Chaff], [About 1 in 5],
    [AIM-120, SAM (flying straight away)], [Chaff], [About 1 in 12],
  )
  - *Enemy radars*, on the ground and in fighters, find the jet by its echo seen from where they are: smallest head on, larger from the side, much larger with the bays open or a loaded external station. Head on and clean, an enemy fighter finds the #jet.short at about 10 km, an S-300's search radar at 39 km; with the bays open, 50 km and 200 km. They see the jet only over the terrain. Most of them lose a jet that flies across their line of sight: the Tor and the S-300 always, an enemy fighter when it looks down at you (inferred: 30 m/s along the line of sight).
]

=== The jammer <ew-jammer>

The real jet jams. Its electronic warfare suite gives the pilot "evasion, engagement, countermeasure, and jamming options"#footnote[BAE Systems, "AN/ASQ-239 F-35 EW countermeasure system", #link("https://www.baesystems.com/en/product/an-asq-239-f-35-ew-countermeasure-system"). Checked 25 November 2026.], and its radar is also an electronic warfare aperture with electronic attack#footnote[Wikipedia, "AN/APG-81", citing Northrop Grumman: "electronic protection (EP), electronic attack (EA) and electronic support measures (ESM)", #link("https://en.wikipedia.org/wiki/AN/APG-81"). Checked 25 November 2026.]. The #jet.short carries Israeli electronic warfare equipment made by Elbit Systems#footnote[Wikipedia, "Lockheed Martin F-35 Lightning II Israeli procurement", citing Flight International, 29 August 2012 (second-hand), #link("https://en.wikipedia.org/wiki/Lockheed_Martin_F-35_Lightning_II_Israeli_procurement"). Checked 25 November 2026.]. What it does and how the pilot runs it are not public: open.

A jammer sends noise on an enemy radar's frequency, so that the radar cannot pick the jet's echo out of the noise. Close to the radar the echo is stronger than the noise: inside its #term("burn-through range") the radar sees the jet again. A smaller echo has a shorter burn-through range, so the #jet.short's small echo head on leaves a radar very little of it.

#caution[The jammer shows the enemy where you are. An enemy fighter's radar sees your bearing beyond the burn-through range and the fighter flies toward it. Turn the jammer on when a radar locks on you or a missile flies at you, and off when the threat is gone.]

+ Press #key("ECM jammer"). #then[The advisory ECM ON shows (@warnings).]
+ Press #key("ECM jammer") again. #then[The jammer is off; ECM ON goes out.]

The real jet's controls for it are open; in the sim the key stands in.

#in-sim[
  - *The jammer's burn-through range* is 0.3 of the radar's range against an echo of 5 m², times the square root of the jet's echo over 5 m², as the Sufa's (inferred: the jammer's power is not public). Head on and clean, an S-300 site's search radar finds the jet inside 1.6 km, its tracking radar holds it inside 1 km, and an enemy fighter's radar inside 0.4 km. With the bays open: 40 km, 27 km and 10 km.
  - *The jammer against a missile* acts as the Sufa's: farther than the seeker's own burn-through range, the jammer may break a radar-guided missile's track once (inferred).
  - #term("Not modelled"): the radar's own electronic attack.
]
