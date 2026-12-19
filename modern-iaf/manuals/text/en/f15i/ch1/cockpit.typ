#import "src.typ": *

This section shows every panel of the #jet.name's front cockpit and names everything on it: each control, light, gauge and display.

The first figure shows the whole cockpit with each panel's figure number. Each panel then has its own figure, with a number on every item, and a table under it. A number belongs to its item for good: the manual refers to a control by its figure and its number, and every such reference is a link to the control's row.

A row gives the item's label as the panel writes it, the words behind its initials, its positions, what it does, and after *In the sim* what the sim does with it. The last column is its state in the sim:

#table(
  columns: (auto, 1fr),
  stroke: none,
  inset: (x: 0pt, y: 4pt),
  column-gutter: 10pt,
  chip(ui.statuses.works, colour: green, filled: true), [The item does its real job.],
  chip(ui.statuses.partly, colour: amber), [Only a part works: a light or a caution, or one of the positions.],
  chip(ui.statuses.moves, colour: muted), [The control moves and keeps its position; nothing else happens.],
  chip(ui.statuses.at("none"), colour: muted), [A light, gauge or display that the sim does not drive. A light comes on in the lamp test only.],
)

An item marked #term("not modelled") has no system behind it in the sim.

The panels and their items are the F-15E's front cockpit, from the flight manual's foldout illustrations#to[foldout section, the front cockpit's panels]. The F-15I's own cockpit is not public in detail; where its displays or controls differ, the figure follows the cockpit of the sim. The rear cockpit is #term("not modelled").

#control-tables()
