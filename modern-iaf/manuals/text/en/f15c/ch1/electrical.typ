#import "../src.typ": *

The jet's electrical power comes from two main AC generators, one on each engine's accessory gearbox, through two transformer-rectifiers for the DC buses. A hydraulic emergency generator backs them up, the starter's generator gives a little power during a start, and external power can be plugged in on the ground#to[page 1-18A].

=== Main generators

The two generators share the buses between them. If one fails, the other takes its buses too, and either can power the whole jet; an external jamming pod goes to standby on one generator. A generator comes on line by itself with its switch ON, at about 44~% engine #term("RPM"). Its control unit takes it off line on a fault. After the fault clears, the switch is cycled to bring it back; after a low frequency it comes back by itself. L GEN OUT or R GEN OUT is on while that generator is off line#to[pages 1-18A and 1-19].

#facts(
  [#row("GEN_L"), #row("GEN_R")], [The generator control switches on the engine control panel: ON, OFF, lever-locked#to[page 1-19].],
  [#row("EMER_GEN")], [The emergency generator switch: AUTO, MAN, ISOLATE. It is held electrically at ISOLATE#to[page 1-19].],
  [#row("EXT_PWR")], [The external power switch: NORM, RESET (springs back), OFF#to[page 1-20].],
)

=== DC power

The two transformer-rectifiers work together, and either can power the whole DC system. No light shows the failure of one#to[page 1-19].

=== Emergency generator

The emergency generator is driven by a utility hydraulic motor. With the switch at AUTO it starts by itself when a main generator or a main boost pump fails, or both transformer-rectifiers. With one main generator lost it powers the emergency boost pump and the arresting hook only. With both lost it also powers the essential buses#to[page 1-19]. The #term("HUD") is then blank#to[page 3-24].

On the ground, in a start on the jet's own power, it stops by itself 30 seconds after the first main generator comes on line. From then until the second generator is on line, EMER BST ON and BST SYS MAL are both on#to[page 1-19].

MAN starts it by hand. ISOLATE keeps it on the emergency boost pump, the hook and the emergency opening of the slipway door. After a complete electrical failure, ISOLATE and back to MAN may bring it back#to[page 1-20]. The procedure for a failed generator is in @emergency-generator.

=== External power

External power plugs in near the nose wheel well and feeds the buses as a main generator would. It stays on the left generator's buses until that generator comes on line#to[page 1-20].

#in-sim[
  - *Power.* #row("GEN_L") and #row("GEN_R") each bring their own engine's generator on line at 44~% RPM, and give no power by themselves. In a start on the jet's own power the cockpit is dark until the emergency generator comes on at 18~% RPM (@cold-start). With one off line, the other powers every bus.
  - *Emergency generator.* #row("EMER_GEN") at AUTO runs it on the utility hydraulic pumps while a main generator is off line, on the ground until 30 seconds after the first comes on line. At MAN and ISOLATE it runs whenever the pumps turn it. Alone in the air it keeps only the up-front display lit; the HUD, the scopes and the colour display go dark.
  - *External power.* A cold jet stands on a ground power unit. #row("EXT_PWR") at RESET, from where it springs back to NORM, puts it on the buses until the switch goes to OFF or the left generator comes on line. A click goes to RESET; for OFF, press the switch and drag it down.
  - *A hit.* It can stop one generator, or all of them. #then[The radar and the threat warning go; with all generators lost, the weapons, the instruments, the HUD and the jammer go too.]
  - *A failed generator* comes back when its switch goes to OFF and ON 30 seconds or more after the failure (inferred).
  - *Lights.* L GEN OUT, R GEN OUT, EMER BST ON and BST SYS MAL light as described, each with MASTER CAUTION (@warnings).
  - *#term("Not modelled").* The transformer-rectifiers.
]
