#import "/modern-iaf/manuals/layout/manual.typ": *

#idx("Training course")Each jet has its own training course: 47 #term("lesson")s in eight phases, from the first start-up to a full sortie. The course is the same in the F-16D Barak, the F-16I Sufa, the F-35I Adir and the F-15I Ra'am. The F-15C Baz flies 45 of the lessons: it has no low level at night (3.5) and no dive bombs (5.1), and with no goggles its night lessons fly on the instruments and the lights. Each jet flies the course from its home base: the Barak from Ramat David, the Sufa from Ramon, the Adir from Nevatim, the Ra'am from Hatzerim, the Baz from Tel Nof. You open it with #scr("sec_training") on the #scr("missions") screen (@mission-list-training).

#grid-table(
  (auto, 1fr, auto),
  ([Phase], [What it trains], [Section]),
  [1 Ground and start-up], [The cockpit, the start-up by the checklist, the taxi and the radio.], [@course-ground],
  [2 Basic handling, the pattern and landing], [The take-off, the overhead pattern, the landing, the take-off and flight emergencies.], [@course-pattern],
  [3 Navigation and instruments], [Steerpoints at altitude and at low level, the instrument approach, systems failures.], [@course-navigation],
  [4 Formation and flight lead], [Flying as a wingman, then leading a pair and a four-ship.], [@course-formation],
  [5 Air-to-ground], [Dive bombing, strafing and guided bombs at the range, by day and by night.], [@course-ground-attack],
  [6 #term("AWACS"), ground control, #term("tanker")], [Working with the AWACS and the tanker.], [@course-control],
  [7 Air-to-air], [The drone intercept, BVR, offensive and defensive BFM.], [@course-air-to-air],
  [8 Threats and electronic warfare], [Reading the threat display and using countermeasures, keeping out of a SAM site's sight, and striking a site.], [@course-threats],
)

=== A lesson <course-lesson>

#idx("Lesson")Each phase has its day lessons, one night lesson and a check ride, in that order. Every lesson starts cold and dark on the jet's parking spot at its home base, and ends back there with the jet shut down.

+ On the phase's list, select the lesson (@mission-list-lessons).
  #then[Its briefing opens: what you fly, the steps, and the items you are graded on (@briefing-lesson).]
+ Select #scr("fly"), and fly the lesson. The instructor tells you what comes next (@instructor); the #term("notebook")'s #scr("nb_lesson") tab holds the steps (@notebook-tabs).
+ Park and shut down.
  #then[The #term("debrief") opens with your grades (@debrief-lesson).]

Every lesson stays open to fly, in any order. The lists start on the first lesson you have not passed.

=== The grades <course-grades>

#idx("Grades")Each graded item has a standard, measured with your jet's own figures. The standard has three limits: those of #scr("grade_above"), #scr("grade_average") and #scr("grade_below"). Past the last one the item is #scr("grade_unsat")\; an item you did not fly is #scr("grade_unsat") too.

The lesson gets one grade:

#grid-table(
  (auto, 1fr),
  ([Lesson grade], [When]),
  [#scr("grade_unsat")], [The flight failed, or an item is #scr("grade_unsat"). A flight fails when the lesson does not reach its end within its #term("time allowed"), and at once when the jet crashes, is damaged or leaves the pavement, when you eject, and when you start, taxi, enter the runway or take off without the #term("tower")'s #term("clearance") or from the wrong runway (@tower).],
  [#scr("grade_marginal")], [An item is #scr("grade_below"). The lesson counts as passed.],
  [#scr("pass")], [Every item is #scr("grade_average") or better.],
)

The Training screens show your best grade in each lesson. The #scr("pilot") screen shows how far you are in each jet's course (@pilots-screen).

=== Check rides <course-check>

#idx("Check ride")A check ride ends each phase. You fly everything of the phase alone. The instructor gives the briefing and the debrief only: no calls in flight and no switch highlights. The notebook stays with you.

- From check ride 2 on, one emergency you have already been taught may come at a random time, unannounced. Its steps are on the notebook's #scr("nb_emergency") tab.
- Check rides 3, 5 and 8 are flown at night, the others by day.
- A check ride grades the items of its phase and of the earlier phases that its sortie flies: the tanker's items only with a tanker, the formation phase's only in a formation (check ride 4), the night lighting only at night, a manoeuvre such as the overhead pattern only when the briefing asks for it, and an emergency's items only when that emergency came.
