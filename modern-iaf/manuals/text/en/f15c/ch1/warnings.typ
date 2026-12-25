#import "../src.typ": *

The jet tells the pilot of a fault in three steps of urgency: red warning lights, yellow caution lights and green or white advisory lights, with tones and a voice for the most urgent#to[pages 1-56 and 1-57].

=== Warning lights

The red lights call for action at once. Apart from the gear handle's light they are near the top of the instrument panel: the fire lights (@fire) and #row("lamp_canopy") (@canopy-seat). The gear handle's light is in @gear-warning#to[page 1-56].

Two lights at the up-front display show the threat warning's finding: #row("lamp_rwr_ai") a fighter's radar, #row("lamp_rwr_sam") the radar of a surface-to-air missile (@ew).

=== Caution lights <caution-panel>

A caution calls for action, though less at once. Each caution has its own light on the caution light panel, on the lower right of the instrument panel:

#table(
  columns: (32%, 1fr, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Lights*], [*Meaning*], [*Section*]),
  [L ENG CONTR, R ENG CONTR], [That engine is on its secondary control.], [@engine],
  [OIL PRESS], [The oil pressure of an engine is low.], [@engine],
  [L INLET, R INLET, INLET ICE], [An intake's controller has failed; ice in the left inlet.], [@engine],
  [TOT TEMP HI], [The air is too hot for the engines at this speed.], [@limits-engine],
  [FUEL LOW, #term("Bingo fuel", shown: [BINGO FUEL]), XFER PUMP], [Little fuel in a feed tank; the internal fuel is at the bingo index; a transfer pump has failed.], [@fuel],
  [L BST PMP, R BST PMP, FUEL HOT], [A boost pump has failed; the fuel at the engines is too hot.], [@fuel],
  [L GEN OUT, R GEN OUT], [That generator is off line.], [@electrical],
  [EMER BST ON, BST SYS MAL], [The emergency boost pump runs; it runs on an abnormal source or at low pressure.], [@electrical],
  [HYDRAULIC], [A circuit is shut off or a pump's pressure is low.], [@hydraulic],
  [#term("JFS") LOW], [The pressure of a starter accumulator is low.], [@secondary-power],
  [ANTI-SKID, HOOK], [The anti-skid is off or has failed; the hook is not up and locked.], [@gear],
  [#term("CAS") PITCH, CAS ROLL, CAS YAW], [That axis of the CAS is off.], [@flight-controls],
  [PITCH RATIO, ROLL RATIO], [The ratio is wrong, or its switch is at EMERG.], [@flight-controls],
  [AUTO PLT], [The autopilot has let go.], [@flight-controls],
  [RUD LMTR, SPD BK OUT], [The pedals' limiter does not follow Mach 1.5; the speed brake is not closed.], [@flight-controls],
  [L BLEED AIR, R BLEED AIR, #term("ECS"), WNDSHLD HOT], [A bleed air leak; the avionics' cooling air is too hot or too little; the windshield's anti-ice air is too hot.], [@ecs],
  [OXYGEN], [Less than 2 litres of oxygen are left.], [@canopy-seat],
  [ATTITUDE], [The attitude source is not reliable.], [@instruments],
  [IFF MODE 4], [The transponder does not answer mode 4.], [@radios],
  [AV #term("BIT")], [A built-in test has found a fault.], [@avionics-core],
)
The meanings are the flight manual's#to[pages 3-42 and 3-43].

=== Master caution

#row("lamp_master_caution_0") comes on with a caution light. AV BIT, JFS LOW and SPD BK OUT do not light it. Pressed, it goes out and is ready for the next caution; the caution's own light stays on until its cause is gone. Pressing it also puts out HYDRAULIC and AUTO PLT#to[page 1-56].

=== Advisory lights

The green and white lights show normal states, such as the starter's READY light and the green lights of the gear and the flaps. #row("LT_TEST") lights every warning, caution and advisory light that works, the T/O TRIM light apart#to[pages 1-55 and 1-56].

=== Tones and voice

The headset carries the tones of the gear warning (@gear-warning), the angle of attack and the departure warning (@flight-controls). The voice says each of these twice, and again only after its cause has gone and come back#to[page 1-57]:

- "Warning, engine fire left" or "right";
- "Warning, AMAD fire";
- "Warning, FTIT overtemp left" or "right", above 1,000~°C;
- "Warning, bingo fuel";
- "Warning, fuel low", at most once a minute.

#in-sim[
  - *Lights.* A new caution lights #row("lamp_master_caution_0") and its own light. Pressing MASTER CAUTION puts out AUTO PLT too, and HYDRAULIC until another pump or circuit fails. #row("LT_TEST") held lights every lamp.
  - *Legends without a light.* These fifteen are printed on the panel, with no light behind them: L INLET, R INLET, INLET ICE, TOT TEMP HI, L BST PMP, R BST PMP, FUEL HOT, JFS LOW, RUD LMTR, SPD BK OUT, L BLEED AIR, R BLEED AIR, ECS, WNDSHLD HOT and ATTITUDE.
  - *Voice.* It says "Warning, engine fire left" or "right", "Warning, fuel low" and "Bingo fuel", one call at a time and each once. The test of the fire lights gives the calls of the three fires.
  - *Silence.* #row("RIC_VW_SILENCE") on the audio panel (#key("Voice warnings and tones silenced for a minute")) stops the voice and the tones for one minute. A condition that is still there after it is called again. The gear warning's tone has its own button (@gear).
  - *A hit.* A hit that damages a system lights MASTER CAUTION.
]
