#import "src.typ": *

#to-line

=== Inertial navigation

The inertial navigation system (#term("INS")) is a ring laser gyro system with no spinning mass. Three gyros (roll, pitch, yaw) and three accelerometers give the primary attitude reference and the continuous present position. It also supplies attitude, heading, velocity and acceleration to the LANTIRN pods, the radar, the AFCS and the central computer#to[section I, "Inertial navigation system (INS)"].

The INS mode knob is on the sensor control panel (#row("INS")). Its positions are OFF, STOR (stored heading), GC (gyrocompass), NAV, IFA (in-flight alignment) and ATT (attitude). The knob must be pulled up before it can be rotated out of NAV#to[section I, "Inertial navigation system (INS)", "INS mode switch"].

+ Set the knob to GC. #then[The UFC calls up the present position source submenu, and the #term("HUD") and the alignment display show the alignment's progress. For about 60 seconds the jet must not move (GC NO TAXI).]
+ Enter the present position if the display asks for it (GC PP REQ): the position must be the actual location of the jet, from the UFC.
+ Wait for GC OK in HUD window 16. #then[A full gyrocompass alignment takes about 4 minutes; STOR, which reuses the last flight's heading, is faster but needs the earlier flight to have ended after a GC alignment, at a ground speed under 8 kt and an error rate under 1 NM per hour. If it is not available, the INS goes to GC by itself.]
+ Set NAV. Setting NAV straight from OFF makes the INS do a GC alignment and then go to NAV by itself.

The present position entered must be the true location; corrections after the jet has moved are made by an update in NAV#to[section I, "Gyrocompass and stored heading alignment and NAV", figures 1-44 and 1-45].

=== Attitude and heading

The attitude heading reference set (AHRS) gives the magnetic heading to the avionics, and is the standby source of roll and pitch if the INS fails; its attitude shows when AHRS is chosen on the ADI. The compass control panel on the right console sets the AHRS (slaved or free)#to[section I, "Attitude heading reference set (AHRS)"].

=== Air data

The air data computer is described with the instruments (@instruments).

=== TACAN

The TACAN gives the bearing and distance to a ground or shipboard station up to about 300 miles, by altitude, and identifies the station. Except in the air-to-air mode it shows on the HSI, the ADI and the HUD. In the air-to-air mode it gives the line-of-sight distance to another aircraft whose set is tuned 63 channels apart, and the bearing too when that aircraft transmits it. This suits a tanker rendezvous. Up to five aircraft can measure their distance from one lead; the channels are agreed before the flight#to[section I, "Tacan (Tactical Air Navigation) System"]. The TACAN is controlled from the UFC's TACAN submenu: its channel, X or Y, and the modes T/R, receive, and air-to-air#to[section I, "Tacan controls", "Tacan submenu displays"].

=== Instrument landing system

The ILS gives lateral guidance from the localizer and vertical guidance from the glideslope. The localizer's identifier tone is heard in the headset, its volume set on the intercom control panel. The glideslope steering symbols are on the HUD and the ADI; when the glideslope centre is captured the pitch steering bar joins the bank steering bar. MKR flashes over a marker beacon. ILSN and ILST are not available with terrain following on#to[section I, "Instrument landing system"].

=== Steering and the HSI

The steering mode chosen on the HSI (NAV, TACAN, ILS, ground track and others) drives the HUD's steering cues and the ADI's, and appears in HUD window 17 (@hud). The HSI and the ADI are the instrument formats on the displays (@displays)#to[section I, "Navigation displays", figures 1-35 and 1-36].

#in-sim[
  - The INS knob has OFF, STOR, GC, NAV, IFA and ATT in the 3D cockpit and works as the sim's alignment: STOR takes 90 seconds and GC 8 minutes, and NAV after the alignment (#term("INS")\; the sim's INS sections are the cold start's, @cold-start)#footnote[The start's times are the sim's own: its flight model and its checklist card (inferred).].
  - The AHRS, the TACAN, the ILS and the steering modes have no panel, no display and no format in the jet yet. #nig The F-15E's TACAN and ILS formats are in the flight manual (figures 1-35 and 1-36) and are waiting for the display frame (@displays).
  - #term("Not modelled"): the present position entry, the alignment displays, the update modes, the AHRS and its compass panel, the TACAN, the ILS and the steering.
]
