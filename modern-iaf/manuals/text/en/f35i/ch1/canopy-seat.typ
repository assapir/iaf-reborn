#import "src.typ": *

=== Canopy

The canopy is one piece, hinged at the front#wiki[Cockpit]. #row("CANOPY") opens and closes it.

=== Ejection seat

The seat is the Martin-Baker US16E. It works from the ground at rest ("zero-zero") in a near-level attitude#footnote[Martin-Baker, "US16E", #link("https://martin-baker.com/ejection-seats/us16e/"). #checked]. Pulling the #row("EJECT_HANDLE") ejects. #row("SEAT_SAFE") locks the handle while the jet is on the ground, and #row("MDC") breaks the canopy by hand with its detonating cord (both inferred from their names). When to eject is in @ejection.

=== Life support

An on-board system makes the pilot's oxygen, and the #term("IPP") (@engine) powers it; a backup oxygen supply stands by#wiki[Cockpit]. The same power and cooling system presses, cools and defogs the cockpit#footnote[Interesting Engineering, "40-kilowatt cooling boost for F-35", #link("https://interestingengineering.com/military/40-kilowatt-cooling-boost-for-f-35"). #checked]. #row("CABIN_PRESS") controls the cabin's pressure (inferred from its name), and #row("DEFOG") the warm air on the canopy.

The canopy cannot be jettisoned from the cockpit: the seat's maker lists no canopy jettison but a system that breaks the canopy as the seat fires#footnote[Martin-Baker, "US16E".]. #row("MDC") does the same by hand.

#in-sim[
  - *Canopy.* #key("Canopy") is the CANOPY lever; the canopy takes 10 seconds.
  - *Ejection.* #key("Eject (press 3 times)"), pressed three times within a second, ejects, whatever the SEAT lever's position.
  - *The handle.* Three clicks on #row("EJECT_HANDLE"), each within a second of the one before, with #row("SEAT_SAFE") at ARM #then[eject, as the key does.] At SAFE or MOH the handle moves and nothing happens. A cold jet starts with the lever at SAFE; a hot or airborne start at ARM.
  - *Cabin.* With #row("CABIN_PRESS") at NORM or ALTN the cabin stays at 8,000 ft up to about 23,000 ft (the schedule inferred: the F-16's). At DUMP, or with the IPP switched off (IPP EMER OFF, or the IPP switch), it climbs to the jet's altitude. The backup takes over when the IPP stops, so the pilot always has oxygen.
  - *Fog.* With #row("DEFOG") near MIN, or the IPP shut down, the canopy fogs in a descent, while it is still cold from height #sym.arrow.r *mid-range clears it in 30 seconds, the MAX end in 8* (the times inferred).
  - *#term("Not modelled").* the canopy breaker handle, #row("MDC"), moves and does nothing; how long the backup oxygen lasts (no public source); the messages of the oxygen and cabin systems (their wording is not public), so the display's CABIN legend stays green; #row("SEAT_HEIGHT") and #row("PEDAL_ADJ").
]
