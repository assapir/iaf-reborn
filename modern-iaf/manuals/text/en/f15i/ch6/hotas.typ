#import "src.typ": *

The F-15E's stick and throttles carry the switches that work the sensors, the weapons and the displays, so that the crew's hands stay on them. The front stick holds the weapon release button, castle switch, trim switch, gun trigger, nosewheel steering button, paddle switch and auto acquisition switch. The throttles hold the communications switch, BOAT switch, speed brake switch, weapon mode select switch, COOLIE switch, target designator controller (TDC), laser fire button, thumbwheel and pinky switch#to[section I, "Front cockpit controls", figures 1-13 and 1-14, pages 1-45 to 1-51].

=== The stick

#grid-table((24%, 1fr), ([Switch], [Action]),
  [Weapon release button], [Pressed: the weapon system's release and consent#to[figure 1-13 sheet 2, page 1-45]. With the VTRS selected, the programmed recording enable.],
  [Castle switch], [Forward or aft scrolls the displays. Aft, left or right scrolls the formats of the #term("MPCD"), the left #term("MPD") or the right MPD. Pressed and released, then moved within two seconds toward a display or the #term("HUD"), it takes command of the display (@displays). With the NAV FLIR on, with the throttle's COOLIE switch down, it snaps the look down, up, left or right. With the MASTER CAUTION light pressed at the same time, aft, left and right choose the MPCD, the left MPD or the right MPD (the caution control)#to[figure 1-13 sheet 2, page 1-45; section I, "Take command operation"].],
  [Trim switch], [Nose down or up, left or right wing down; pressed, the countermeasures dispenser's manual program 1#to[figure 1-13 sheet 2, page 1-45].],
  [Gun trigger], [The first detent starts the camera video; the second fires the gun; releasing stops the gun and the camera#to[figure 1-13 sheet 2, page 1-45].],
  [Nosewheel steering button], [On the ground, held: the manoeuvre mode of the nosewheel steering. In the air, pressed and released: cage or uncage an air-to-air weapon or a guided air-to-ground weapon#to[figure 1-13 sheet 4, page 1-47].],
  [Paddle switch], [Pressed: the AFCS disengages the autopilot; with the weight on the wheels it ends the AFCS test. Held: the terrain-following control stick override in the air, the nosewheel steering disengaged on the ground#to[figure 1-13 sheet 4, page 1-47].],
  [Auto acquisition switch], [A five-way switch whose action follows the format the pilot works. On the air-to-air radar: forward the search's scan and high data rate choice, aft the vertical scan, down the mode reject. On the TSD: forward the smaller cue footprint, aft the larger, down the return to the present position map. On the targeting FLIR: forward the narrow or wide field of view, aft the return to cue, down track or untrack. On a guided air-to-ground weapon: forward cage or uncage, down slew enable, released the track command. On the A/G HUD: aft steps the delivery mode (AUTO, CDIP, DIRECT)#to[figure 1-13 sheet 3, page 1-46].],
)

=== The throttles

#grid-table((24%, 1fr), ([Switch], [Action]),
  [Communications switch], [Forward: transmit on radio 1 or radio 3; aft: transmit on radio 2 or radio 4#to[figure 1-14 sheet 2, page 1-49].],
  [BOAT switch], [Forward on the air-to-air radar and on a guided air-to-ground weapon: missile reject. Aft: undesignate the target; on the HRM, RBM and BCN set, undesignate the target or the PSL#to[figure 1-14 sheet 2, page 1-49].],
  [Speed brake switch], [Forward retracts; aft extends; the centre holds#to[figure 1-14 sheet 2, page 1-49].],
  [Weapon mode select switch], [Forward: the medium-range missiles (MRM); centre: the short-range missiles (SRM); aft: the gun#to[figure 1-14 sheet 2, page 1-49].],
  [COOLIE switch], [Up: on the targeting FLIR and the ground radar's formats, the next point of the sequence; on the air-to-air radar, a quick step. Down: on the air-to-air radar, the missile boresight and the gun sight stiffen, and the look into the turn is enabled; on a guided weapon, the weapon boresight. Inboard: the EWWS and NCTR activate. Outboard: the IFF interrogates#to[figure 1-14 sheet 3, page 1-50].],
  [Target designator controller (TDC)], [Pressed, it enables the control of the format it works: the line of sight of the targeting FLIR, the cursor of the HRM and RBM, the radar's acquisition symbol or its search mode, the range and bearing line of the TSD, or the HUD's circle or diamond. Released, it designates the target or commands the cue#to[figure 1-14 sheet 3, page 1-50].],
  [Laser fire button], [Pressed and released: on the targeting FLIR the laser fires or stops; on the HRM and RBM the picture freezes or unfreezes; on the HUD the velocity vector cages or uncages (in the NAV or INST master mode); on the TSD the track or untrack#to[figure 1-14 sheet 4, page 1-51].],
  [Thumbwheel], [Rotated: the radar's elevation and rate control#to[figure 1-14 sheet 4, page 1-51].],
  [Pinky switch], [Up: the countermeasures dispenser's manual program 2 (semiautomatic); down: manual program 1#to[figure 1-14 sheet 4, page 1-51].],
)

The rear cockpit's stick has a paddle switch, a weapon release button, a trim switch and an air refuelling release button; its trigger does not work#to[section I, "Control stick"]. The rear cockpit is #term("not modelled").

#in-sim[
  - The stick and the throttle are drawn and move: the stick tilts with the sim's stick keys or the joystick, and both throttles slide together with the throttle keys or the joystick's axis. Each switch on the grips is drawn and is pressed while a key of its function is held; the thumbwheel turns with the antenna elevation keys.
  - Each switch works on the key of the same function; the Keys screen's label names the F-15 switch:
    #table(columns: (30%, 1fr), stroke: none, inset: (x: 5pt, y: 6pt),
      fill: (_, y) => if calc.even(y) { paper },
      table.header[*Switch*][*Key*],
      [Castle switch], [The DMS keys for moves, and #key("Castle switch pressed") (@displays). With #key("MASTER CAUTION (held; F-15I: with the castle switch, moves the MPD cautions)") held, left, right or aft moves the cautions to that display (@warnings).],
      [Weapon mode select], [#key("Dogfight (DGFT)") for SRM, #key("Missile override (MSL OVRD)") for MRM, and #key("Weapon mode select GUN") for GUN.],
      [BOAT switch], [Forward (missile reject): #key("Next air-to-air weapon"). Aft (undesignate): #key("Radar: drop bug / lock (TMS down)").],
      [TDC], [The cursor keys; on the radar or the targeting FLIR in command (with neither: snap-look while the navigation FLIR's picture is on the HUD, else the targeting FLIR while its picture runs, else the radar), released: #key("Radar: bug / lock (TMS up)").],
      [Thumbwheel], [#key("Radar antenna up (hold)") and #key("Radar antenna down (hold)").],
      [COOLIE switch], [Up: #key("Next waypoint"). Down: #key("Radar boresight (hold)") (missile boresight, inferred). Outboard: #key("AIFF: scan interrogation (TMS left)"). Inboard: #key("NCTR / EWWS activate (COOLIE inboard)"), each when its wall switch is enabled.],
      [Nosewheel steering button], [#key("Missile seeker: UNCAGE / CAGE").],
      [Laser fire button], [#key("Laser designator").],
      [Pinky switch], [#key("CMDS program (1-4)"), #key("Drop chaff") and #key("Drop flares").],
      [Auto acquisition switch], [#key("Radar submode / ACM pattern"). Forward: #key("Radar: HDR TWS / RAM (TMS forward)") (high data rate in TWS, raid assessment in long-range search, SS and BST in short air combat mode).],
      [Communications switch], [The radio menu's key (#other("game", "tower")).],
    )
  - #key("Gun trigger"), #key("Release selected weapon"), #key("Speedbrakes open / close") and #key("Speedbrakes close") work the trigger, weapon release button and speed brake switch.
  - The pinky switch down, or the trim switch pressed, runs countermeasure program 1; the pinky switch up runs program 2. The gun trigger's first detent records the HUD while held.
  - #key("Roll trim left"), #key("Roll trim right"), #key("Pitch trim nose up") and #key("Pitch trim nose down") work the trim switch (@flight-controls).
]
