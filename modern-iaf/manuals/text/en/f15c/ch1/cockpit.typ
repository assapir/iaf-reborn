#import "../src.typ": *

This section lists every panel of the #jet.name's cockpit and names everything on it: each control, light, gauge and display. Each panel has its own table, with a number on every item. A number belongs to its item for good: the manual refers to a control by its number, and every such reference is a link to the control's row.

A row gives the item's label as the panel writes it, the words behind its initials, its positions, what it does, and after *In the sim* what the sim does with it. The last column is its state in the sim:

#table(
  columns: (auto, 1fr),
  stroke: none,
  inset: (x: 0pt, y: 4pt),
  column-gutter: 10pt,
  chip(ui.statuses.works, colour: green, filled: true), [The item does its real job.],
  chip(ui.statuses.partly, colour: amber), [Only a part works: a light, or one of the positions.],
  chip(ui.statuses.moves, colour: muted), [The control moves and keeps its position; nothing else happens.],
  chip(ui.statuses.at("none"), colour: muted), [A legend with no light behind it.],
)

An item marked #term("not modelled") has no system behind it in the sim.

The panels follow photographs of two upgraded jets, one of about 2005#isradecal and one of 2024#twz-cockpit. Where the upgrade left a panel alone, its words and places are the F-15C's#to[foldout section, the cockpit's panels]. The display in the middle of the panel follows its maker's picture#ufcd-src. No source shows the use of some of the new switches; they are in the list at the end of this section.

#control-tables()

=== Controls with no function in the sim <cockpit-no-function>

#block(sticky: true)[These controls move and keep their position, and nothing in the sim follows them. No procedure in this manual uses them.]

#block(sticky: true)[*The real use is known; the sim has no system for it:*]

#facts(
  [#row("RAMP_L"), #row("RAMP_R")], [Lock the inlets' ramps (@engine).],
  [#row("ANTI_ICE_WSHLD"), #row("ANTI_ICE_PITOT"), #row("ANTI_ICE_ENG")], [Keep ice off the windshield, the pitot probes and the engines (@ecs).],
  [#row("PEDAL_ADJ")], [Frees the rudder pedals to fit the pilot.],
  [#row("UHF_ANT")], [Selects the radio's antenna.],
  [#row("BAZ_ADI_L")], [Trims the attitude indicator's ball.],
  [#row("BAZ_BIT_SEL"), #row("BAZ_BIT_INIT")], [Select and start a system's test (@avionics-core).],
)

#block(sticky: true)[*No public source gives the use:*]

#facts(
  [Front panel], [The switch under MASTER ARM #row("BAZ_PANEL_SW"), #row("BAZ_ADI_R"), the rockers under the colour display #row("BAZ_MFD_ROCKER_1"), #row("BAZ_UFCD_BOTTOM3"), #row("BAZ_UFCD_ROCKER_2"), #row("BAZ_UFCD_ROCKER_3")],
  [Right wall], [#row("BAZ_CM_GUARD_GUARD"), #row("BAZ_CM_GUARD")],
  [Left console], [#row("BAZ_RDR_SPL"), #row("BAZ_RDR_CONTR"), the panel of four switches #row("BAZ_FOUR_1"), #row("BAZ_BIT_MODE"), #row("BAZ_DL_2"), #row("BAZ_REC_1"), #row("BAZ_PWR_1"), #row("BAZ_FREQ_KNOB")],
  [Right console], [The navigation panel's keys #row("BAZ_NAV_11"), button #row("BAZ_NAV_RDY") and knobs #row("BAZ_NAV_DATA"), #row("BAZ_NAV_MODE"), #row("BAZ_NAV_INT")\; the blank panel's knob #row("BAZ_BLANK_KNOB") and switch #row("BAZ_BLANK_SW")\; the switches by the brown caps #row("BAZ_LAMPS_1")\; the knobs under three windows #row("BAZ_WIN_1")\; the two small switches #row("BAZ_SMALL_1")],
)
A row that names several alike controls stands for all of them.
