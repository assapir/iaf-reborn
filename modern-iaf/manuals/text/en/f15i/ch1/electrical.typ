#import "src.typ": *

The jet's electrical power comes from two main AC generators, one on each engine's accessory gearbox, through three transformer-rectifiers for the DC buses. A hydraulic emergency generator backs them up, the starter's generator gives a little power during a start, and external power can be plugged in on the ground#to[section I, "Electrical power supply system"].

=== Main generators

The two generators share the buses between them; if one fails, the other takes its buses too, and either can power the whole jet. A generator comes on line by itself with its switch ON, at about 56~% engine #term("RPM"). Its control unit takes it off line on a fault; after the fault clears, its switch is cycled to bring it back, except after a low frequency, when it comes back by itself. L GEN or R GEN lights while that generator is off line#to[section I, "AC electrical power"].

#table(
  columns: (auto, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  [#row("GEN_L"), #row("GEN_R")], [The generator control switches on the engine control panel: ON, OFF, lever-locked#to[section I, "Generator control switches"].],
  [#row("EMER_GEN")], [The emergency generator switch: AUTO, MAN, ISOLATE (held there electrically)#to[section I, "Emergency generator control switch"].],
  [#row("EXT_PWR")], [The external power switch: NORM, RESET (springs back), OFF#to[section I, "External power control switch"].],
)

=== DC power

Two of the transformer-rectifiers work together, and either can carry all the DC buses. The third, the essential one, works by itself. No light shows the failure of a single transformer-rectifier#to[section I, "DC electrical power"].

=== Emergency generator

The emergency generator is driven by a utility hydraulic motor. With EMER GEN at AUTO it starts by itself when a main generator or a main fuel boost pump fails, or both main transformer-rectifiers. With one main generator lost it powers the emergency buses only: the emergency boost pump, the arresting hook, the emergency opening of the refuelling door, and the control augmentation system. With both lost it also powers the essential buses#to[section I, "Emergency generator"]. On the ground, during a start on the jet's own power, it stops by itself 30 seconds after the first main generator comes on line; until the second generator is on line, EMER BST ON and BST SYS MAL show that it is working#to[section I, "Emergency generator"].

At ISOLATE it powers only the emergency boost pump, the hook, the refuelling door's emergency opening and the engine monitor display; the rear cockpit loses its power and intercom. After a total electrical failure, ISOLATE and back to MAN may bring it back#to[section I, "Emergency generator control switch"].

=== External power

External power plugs in near the nose wheel well and feeds the buses as a main generator would#to[section I, "External electrical power"]. The seven ground power switches on the left console choose which groups of systems may run on it#to[section I, "Ground power switches"].

#in-sim[
  - *Power.* #row("GEN_L") and #row("GEN_R") each bring their own engine's generator on line at 57~% #term("RPM")\; with one off line the other powers every bus. The switches give no power by themselves: on a start without external power the cockpit is dark until the emergency generator comes on at 18~% RPM (the real one at 15 to 17~% during a start). A failed generator comes back when its switch is cycled, once its fault is over (30 seconds, inferred).
  - *Emergency generator.* #row("EMER_GEN") at AUTO runs it on the utility hydraulic pumps while a main generator is off line, on the ground until 30 seconds after the first comes on line; at MAN and ISOLATE whenever the pumps turn it.
  - *Emergency generator alone.* In the air with both main generators off line, only the front #term("MPCD") and the engine monitor display are lit: the MPCD shows the ADI, whatever was selected, and the cautions. The MPDs, the UFC and the #term("HUD") are dark#footnote[TO 1F-15E-1, page 3-23.].
  - *External power.* A cold jet stands on the shelter's ground power unit. #row("EXT_PWR") at RESET, which springs back to NORM, puts it on the buses until OFF or until the left generator comes on line. A click from NORM goes to RESET; for OFF, press the switch and drag down. #row("GND_PWR_MPDP") at ON lights the displays on external power alone; the other ground power switches keep their positions.
  - *A hit.* It can stop the main generator, or all the generators. #then[The radar and the threat warning go; with all generators lost, the weapons, the instruments, the #term("HUD") and the jammer go too.]
  - *Cautions.* A generator off line lights its L GEN or R GEN light; the emergency generator running lights EMER BST ON, and on the ground with one generator on line after the emergency generator has shut off, EMER BST ON and BST SYS MAL light together. Each lights MASTER CAUTION (@warnings).
  - *#term("Not modelled").* The transformer-rectifiers.
]
