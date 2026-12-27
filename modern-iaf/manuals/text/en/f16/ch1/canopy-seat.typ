#import "src.typ": *

=== Canopy

One canopy covers both seats. It is hinged at its aft end; #row("CANOPY_SWITCH") opens and closes it and the yellow #row("CANOPY_SPIDER") locks it. The red #row("lamp_canopy_0") warning light is on while the canopy is not locked#fm[pages 1-157 and 1-160]. The light must be out before the take-off roll: the air can tear an unlocked canopy off (inferred). #row("CANOPY_JETT"), the T-handle, throws the canopy off and leaves both seats in the jet: a button in either end is pressed and the handle pulled#fm[pages 1-160 and 1-161]. What to do without a canopy is in @emergency-cockpit.

=== Ejection seat

Each seat is an ACES II ejection seat. Pulling #row("EJECT_HANDLE"), between the pilot's legs, jettisons the canopy and fires the seat. The ejection safety lever locks the handle; the #row("lamp_caution_seat_not_armed_0") caution light is on while it is locked#fm[page 1-161]. When the front pilot pulls the handle, both seats go: the rear first, the front 0.4 seconds later#fm[page 1-220]#if sufa [ (the F-16D's manual; that the F-16I does the same is inferred)]. When to eject is in @ejection.

=== Oxygen

The pilot breathes through a mask from a regulator. This cockpit has the #row("anim120") quantity indicator of the jets that carry liquid oxygen#fm[page 1-177 and figure 1-71, pages 1-177 to 1-179]. The regulator has three levers#fm[figure 1-71, page 1-178]: #row("PBG"), the supply lever (PBG, pressure breathing during high g; ON; OFF), #row("O2") (NORM mixes cabin air with oxygen, 100~% gives pure oxygen) and #row("EM-NO-TE") (EMER gives pure oxygen under pressure, also for the pilot's leak check of the mask; TEST MASK does the same for the ground crew's test). The #row("lamp_caution_oxy_low_0") caution light comes on with less than half a litre of oxygen left or a low pressure in the system#fm[figure 1-71, page 1-179].

=== Cabin air

Air bled from the engine pressurises and cools the cockpit and cools the avionics. #row("AirSource_knob") has four positions#fm[page 1-81]\; what DUMP and RAM are used for is inferred:

#table(
  columns: (auto, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  [OFF], [No bleed air: no pressure and no cooling.],
  [NORM], [Pressure and cooling. The position for flight.],
  [DUMP], [The cabin's pressure is let out; cooling goes on. For smoke or fumes.],
  [RAM], [Outside air through a scoop, with no bleed air: no pressure. For a fault of the bleed air.],
)

The #row("TEMP_knob") knob sets the temperature: AUTO holds 10 to 27~°C, MAN sets the hot air's valve by hand, and TEMP OFF stops the hot air, so the cockpit gets air of about 2~°C#fm[page 1-81]. #row("DEFOG") moves the air between the outlets behind the seat (MIN) and the front of the canopy (MAX)#fm[pages 1-81 and 1-82]. Fog forms when the moist cabin air meets a cold canopy; in flight MAX clears it fastest. The lever stays at mid-range for a normal flight#fm[section II, "Before starting engine"].

#row("anim104") shows the cabin's own altitude. The #row("lamp_caution_cabin_press_0") caution light comes on when it passes 27,000 ft#fm[page 1-82]: descend, and check the oxygen. The #row("lamp_caution_equip_hot_0") caution light means that the avionics get too little cooling air; without cooling they overheat (inferred).

#in-sim[
  - *Canopy.* Hold #row("CANOPY_SWITCH") at CLOSE until the canopy is down (10 seconds for the whole travel), then put #row("CANOPY_SPIDER") down. #sym.arrow.r *CANOPY goes out.* To open, lift the handle and hold the switch at OPEN. #key("Canopy") does the whole sequence either way.
  - *Oxygen.* Hold #row("SW_TEST_OXY") at OXY QTY #sym.arrow.r *the LIQUID OXYGEN pointer runs toward 0, and below 0.5 litre OXY LOW and MASTER CAUTION light*; let go #sym.arrow.r *the pointer returns and OXY LOW goes out*#fm[figure 1-71, page 1-179].
  - *Canopy jettison.* A click on #row("CANOPY_JETT") pulls it #sym.arrow.r *the canopy flies off, #row("lamp_canopy_0") lights and the cabin climbs to the jet's altitude.* It cannot be put back.
  - *The regulator.* #row("PBG") at PBG or ON gives oxygen and at OFF none. #row("O2") at 100~% and #row("EM-NO-TE") at EMER or TEST MASK use the oxygen faster. Five litres last the two pilots more than 10 hours at NORM and more than 4 at 100~%. The levers start at ON and NORM.
  - *No oxygen.* With the supply at OFF or the converter empty, the view narrows above a cabin altitude of 10,000 ft and the pilot then passes out: after 5 minutes at 22,000 ft, 1 minute at 30,000 ft. Oxygen, or a cabin below 10,000 ft, brings the pilot back.
  - *Ejection.* #key("Eject (press 3 times)"), pressed three times within a second, ejects. Three pulls of #row("EJECT_HANDLE") do the same.
  - *Cabin.* CABIN PRESS ALT follows the jet up to 8,000 ft, stays there up to about 23,000 ft and rises above that. With AIR SOURCE at OFF, DUMP or RAM it follows the jet all the way. #sym.arrow.r *CABIN PRESS lights above a cabin altitude of 27,000 ft.* *EQUIP HOT lights* with AIR SOURCE at OFF, or at RAM below 70 kt, once the avionics have power. A line of text tells when the cockpit is hot or cold.
  - *Fog.* With #row("DEFOG") near MIN, or AIR SOURCE at OFF or RAM, the canopy fogs in a descent, while it is still cold from height #sym.arrow.r *mid-range clears it in 30 seconds, the MAX end in 8* (when it fogs and the times are inferred).
  - *#term("Not modelled").* The seat's safety lever, which stays at ARMED, and SEAT NOT ARMED; the canopy's seal; a canopy lost to the air, and the wind and drag without one; the emergency oxygen bottle; pressure breathing under g; the outside tanks' transfer, which needs AIR SOURCE at NORM or DUMP in the real jet; the avionics do not fail from heat.
]
