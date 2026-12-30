#import "/modern-iaf/manuals/layout/manual.typ": *

#let cmp = scr-text("sec_campaign")

#idx("Campaign")A campaign is a war flown one day at a time. Each day the campaign plans the air force's flights. You lead one of them, and the campaign works out the rest of the day from the war's numbers. A target destroyed stays destroyed and a jet lost stays lost until the war ends. #scr("sec_campaign") on the #scr("missions") screen opens the campaign's own screen (@mission-list-sections).

#emph[Epic Fury] is the war against Iran: 40 days from 28 February 2026, after a prologue on the night of 13–14 April 2024. It needs two maps: Israel and Iran.

=== The #cmp screen <campaign-screen>

#idx("Campaign screen")Each campaign is a card with its number, its title, its theatre and its kind (#scr("cmp_type_day")). At its foot the card shows how far the war has gone, for example #strong(scr-text("cmp_day_of").replace("%d", "12", count: 1).replace("%d", "40", count: 1)), with a bar; once the war has ended, #scr("cmp_won") or #scr("cmp_lost"). A greyed card marked #scr("coming_soon") takes no click and no focus.

The panel under the cards describes the campaign. Before its start it shows #scr("cmp_not_started"), the war's length in days and the story. During the war it shows:

#grid-table(
  (auto, 1fr),
  ([Part], [What it shows]),
  [The day], [The day to fly next and its date, for example #strong(scr-text("cmp_day_date").replace("%d", "3").replace("%s", "2 March 2026")).],
  [#scr("cmp_goals")], [A bar for each goal: how much of it is done (@campaign-end).],
  [#scr("cmp_losses")], [#scr("cmp_jets_lost") and #scr("cmp_aircrew"), counted over the whole air force since the war began; #scr("cmp_home"), a bar of what the enemy's missiles and drones have done to Israel.],
)

The buttons under the panel:

#grid-table(
  (auto, 1fr),
  ([Button], [What it does]),
  [#scr("fc_start")], [Starts a new war and opens the prologue's briefing (@campaign-start). Selecting the card does the same.],
  [#strong(scr-text("cmp_continue").replace("%d", "3"))], [Opens the day to fly (@campaign-day). Selecting the card does the same.],
  [#scr("cmp_start_over")], [Deletes the war. While it is in progress the game asks first: #scr("cmp_start_over_q") The panel then shows #scr("cmp_not_started").],
  [#scr("cmp_open_setup")], [Shown when a map of the campaign is missing: opens the #term("Setup wizard") with that map's row ticked.],
  [#scr("back")], [Back to the #scr("missions") screen.],
)

#idx("Campaign, map")The prologue flies without the maps. A day needs them: with one missing, the card shows #scr("cmp_map_needed"), the panel names the map in place of the goals and losses, and the button that continues the war is greyed until Setup has built it.

=== Starting a war <campaign-start>

#idx("Campaign, start")#idx("Campaign, prologue")

+ On the #cmp screen, select #scr("fc_start").
  #then[A new war starts on day 1. The prologue's briefing opens: #emph[The Great Drone Night], with the F-35I Adir picked.]
+ Fly the prologue: lead an Adir four-ship from Nevatim on the night Iran's drones and missiles flew at Israel, and stop the drones and cruise missiles in your sector. The briefing gives the task (@briefing).
+ Land and stop, or lose your jet.
  #then[The prologue counts, and its #term("debrief") opens (@debrief).]
+ On the debrief, select #scr("back_missions").
  #then[The #cmp screen opens with #strong(scr-text("cmp_continue").replace("%d", "1")).]

A prologue left from the pause menu before you lose your jet does not count: the #cmp screen offers #scr("fc_start") again, which opens the same prologue.

=== The day <campaign-day>

#idx("Campaign, day")#idx("ATO")#strong(scr-text("cmp_continue").replace("%d", "3")) opens the day. Its title is the day and the date. The line under it gives the day's weather (#scr("weather_clear") or #scr("weather_cloudy")), how many flights fly, and your flight's callsign beside your initials.

The list is the day's ATO (air tasking order): every flight of the air force that day, in packages. A package's heading gives its task and its area, and at its end the TOT (time over target), or for a #term("tanker") or a CAP the hours it flies. Each row is one flight: its callsign, its jet and how many fly, its base, its take-off time and #scr("cmp_ready").

#grid-table(
  (auto, 1fr),
  ([Task], [What the flight does]),
  [#scr("cmp_task_sead")], [On day 1, the day's objective. Where another package strikes the same area, goes in 20 minutes before it, so that it meets fewer sites: the Adirs first, then the strike. Each briefing names the other flight and its TOT.],
  [#scr("cmp_task_strike")], [Strikes the day's objective: command posts, factories, an air base's shelters.],
  [#scr("cmp_task_hunt")], [Hunts ballistic-missile launchers in their kill box: they come out of their hides to fire, and the flight strikes them in the open.],
  [#scr("cmp_task_tanker")], [Gives fuel over Iraq to the packages whose targets are far. For the farthest targets some jets refuel again on the way home: the briefing says so.],
  [#scr("cmp_task_cap")], [Patrols over Israel against the enemy's drones, by day.],
)

#idx("Campaign, plan")The campaign plans each day from what still stands. Day 1 strikes the air defences. From day 2 a day has up to two objectives, of different kinds where it can, in this order: launchers, command, air bases, production. An area whose air defences still stand gets a #scr("cmp_task_sead") package before its objective. On some days from day 2 the intelligence sees a large salvo coming. When it is large enough, the day is defensive: it has one objective, and the CAP flies four-ships in turn over two sectors, East and North. On the other days the CAP flies pairs.

#idx("Campaign, leading a flight")You lead one flight. Only a four-ship of a jet the sim flies can be led: the Sufa's strikes and launcher hunts, the Ra'am's strikes and launcher hunts, the Baz's strikes, the Adir's strikes on SAM sites, and on a defensive day the CAP of the Barak, the Ra'am or the Baz. The other rows are dimmed and take no click. The day opens with a flight of the #term("Hangar")'s jet picked, when one can be led. Select a row, or press #keycap("Enter") on it, to lead that flight instead: it becomes Kidon 1 and is marked with your initials, and the other fighter flights are numbered after it.

The panel beside the list describes the flight under the focus or the pointer: its callsign and task, its target, a sketch of its route with the threats' reach and the tanker, and these lines:

#grid-table(
  (auto, 1fr),
  ([Line], [What it gives]),
  [#scr("cmp_load")], [The stores each jet carries, set by the campaign for the task.],
  [#scr("cmp_route")], [The distance from the base to the target.],
  [#scr("cmp_tanker")], [The tanker the flight meets on the way, and where.],
  [#scr("cmp_threats")], [The air defences at the target. A site that moves says on which day it was last seen.],
  [#scr("cmp_jets")], [How many of the flight's jets are ready.],
)

When a flight cannot fly, the panel says why in amber, for example #scr("cmp_refuse_jets")\; when it is the picked flight, #scr("lo_briefing") and #scr("fly") are greyed. #scr("lo_briefing") opens the flight's briefing (@briefing); #scr("fly") loads the flight at once (@loading). Either one makes the flight's jet the Hangar's picked jet.

=== Flying the day's flight <campaign-flight>

#idx("Campaign, flight")Your four-ship starts cold at its parking spot, 15 minutes before the take-off time: start up, taxi and take off at that time (@tower); your wingmen follow you. The route leads to the tanker's track when the package has a tanker (@tanker), to the push point 60 km short of the target, to the target steerpoint, and home. On a launcher hunt the launchers come out of their tunnels by the target steerpoint from about 30 minutes before the TOT: find them in the open with the targeting pod. A CAP four-ship flies to its sector and stops the drones that fly through it.

Near a long-range SAM site that can fire, the route has a decision point 220 km short of the target in place of the push point. There the #term("AWACS") calls: "vector, target" means that the site is out of action, go in; "vector, home plate" means that it can still fire, go home with the bombs. The Adir's strikes on SAM sites run in at 10,500 m from a push point 100 km short, with eight GBU-39 bombs, and each bomb takes its own part of the site, the track radar first. On the run-in hold 500 knots true or more; slower, IN RNG comes too late. Set QTY to 8 on WPN-S, and at IN RNG hold the release until all are away, so the bays are open only for seconds. Order the flight to attack your target and turn for home at once, before 70 km. Against a long-range site the #term("AWACS") calls "vector, home plate" at 72 km.

Around the target stands what the war has left there: its sites and its targets, and an enemy patrol where the area has one. The packages whose TOT comes before your take-off have already flown, and only what they left stands.

The flight counts once you land and stop, or your jet is lost; then the campaign works out the day, and the debrief opens. The flight's targets are its graded items; it passes when one of them is hit, and a CAP when no drone passes its sector. If your jet is lost, the war goes on. Leave the flight from the pause menu before it counts, and nothing changes: the day stays open with the same flights. A day is flown once, so its debrief has #scr("fly_again") greyed.

=== The day's results <campaign-results>

#idx("Campaign, results")#scr("back_missions") on a day's debrief opens the day's results, for example #strong(scr-text("cmp_results").replace("%d", "3")). The line under the title says whether your package hit its target, how many salvos the enemy fired at Israel, and how many of their missiles and drones got through.

Every package of the day flies in TOT order. Your flight's results are what it did in the air; every other flight's results are drawn from the war's chances. A flight's losses grow with the area's standing SAM sites, and are lower for the Adir and after the area's sites were struck that day. A target that moves may have moved before the TOT.

Each row of the list is a flight's target with its result: #scr("res_destroyed"), #scr("res_damaged") or #scr("res_missed"). For a target of many units, such as a group of launchers, the row gives how many of the units the flight met it destroyed, for example #strong(scr-text("cmp_of").replace("%d", "3", count: 1).replace("%d", "8", count: 1))\; it is destroyed when that is half of them or more. A single target is destroyed when half its parts or more are destroyed, and damaged when hit and still standing. A SAM site without its track radar or its launchers is out of action and cannot fire until it is repaired. A CAP's row counts the drones it met and stopped.

The block under the list is #scr("cmp_enemy_day"):

#grid-table(
  (auto, 1fr),
  ([Line], [What it gives]),
  [#scr("cmp_salvos")], [What the enemy fired at Israel: missiles from its standing launchers, and drones, fewer as its production is hit; how many were intercepted and how many landed. The CAP meets the drones first. Arrow and David's Sling meet the missiles, two interceptors a missile, one when their stocks run low; Iron Dome meets the drones.],
  [#scr("cmp_repairs")], [The sites firing again. A damaged target is repaired after three nights.],
  [#scr("cmp_moves")], [The targets that moved before their TOT.],
)

The panel beside it shows the day's targets on a map (a full dot hit, a ring missed), the day's losses, #scr("cmp_home") and #scr("cmp_stock") for each layer. Every night the stocks are refilled a little.

#strong(scr-text("cmp_continue").replace("%d", "4")) opens the next day; #scr("back") goes to the #cmp screen.

=== The goals and the end <campaign-end>

#idx("Campaign, goals")A goal's bar is the share of its targets destroyed, a damaged one counting half. A group of launchers counts each launcher. The air bases are struck too and have no goal.

#grid-table(
  (auto, auto),
  ([Goal], [Met at]),
  [#scr("goal_air_defence")], [80%],
  [#scr("goal_launchers")], [60%],
  [#scr("goal_command")], [60%],
  [#scr("goal_production")], [50%],
)

#idx("Campaign, end")The war ends after the day that decides it:

- It is won when every goal is met at the end of day 40, or earlier when no target is left standing.
- Otherwise it is lost when #scr("cmp_home") reaches 100%, when the air force has lost 40 jets, or when day 40 ends with a goal not met.

The day's results then say #scr("cmp_end_won") or #scr("cmp_end_lost"), and the card shows #scr("cmp_won") or #scr("cmp_lost"). #scr("cmp_start_over") starts the war again.

=== Where the war is kept <campaign-saved>

#idx("Campaign, saved")The war is saved for the pilot at each step: the start, the prologue, a pick, each flown day. Each pilot has their own war (@pilots). Every flight of the war is in the #term("pilot log") with its debrief. #scr("reset_log") on the #scr("pilot") screen deletes the flights and keeps the war; #scr("delete_profile") deletes the war too.
