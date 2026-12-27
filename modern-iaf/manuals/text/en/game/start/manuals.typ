#import "/modern-iaf/manuals/layout/manual.typ": *

#idx("Manuals")The game has six manuals. This one, the game manual, describes the game around the jets. Each jet has a flight manual of its own, which describes that jet completely: its systems, its procedures, its limits and its weapons.

#grid-table(
  (auto, 1fr),
  ([Manual], [What it covers]),
  [Modern IAF, game manual], [Setup, the menus, the settings, flying a mission, the training course, the air bases, the #term("tower") and the radio.],
  [#other-manual("f16i")], [The F-16I #scr-text("sufa").],
  [#other-manual("f16d")], [The F-16D #scr-text("barak").],
  [#other-manual("f35i")], [The F-35I #scr-text("adir").],
  [#other-manual("f15i")], [The F-15I #scr-text("raam").],
  [#other-manual("f15c")], [The F-15C #scr-text("baz").],
)

Where this manual refers to a jet's procedure, it links to the section of each jet's manual. A link opens the other manual's file, so keep the six PDF files in one folder.

=== The Manuals screen <manuals-screen>

#idx("Manuals screen")The game opens the manuals itself.

+ On the #term("Hangar"), select #scr("manuals") at the foot of the screen.
  #then[The #scr("manuals") screen lists the five flight manuals and the game manual. Its line reads: #scr-text("manuals_sub")]
+ Select a manual.
  #then[The manual opens in the system's PDF viewer.]
+ Select #scr("back") or press #keycap("Esc") to go back to the Hangar.

A manual whose file is missing is greyed. The flight manuals are in English in both of the game's languages; with the game in Hebrew, the game manual opens in Hebrew (@language).
