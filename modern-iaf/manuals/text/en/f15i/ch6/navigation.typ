#import "src.typ": *

=== Inertial navigation

The inertial navigation system (#term("INS")) is a ring laser gyro system with no spinning mass. Three gyros (roll, pitch, yaw) and three accelerometers give the primary attitude reference and the continuous present position. It also supplies attitude, heading, velocity and acceleration to the LANTIRN pods, the radar, the AFCS and the central computer#to[section I, "Inertial navigation system (INS)"].

The INS mode knob is on the sensor control panel (#row("INS")). Its positions are OFF, STOR (stored heading), GC (gyrocompass), NAV, IFA (in-flight alignment) and ATT (attitude). The knob must be pulled up before it can be rotated out of NAV#to[section I, "Inertial navigation system (INS)", "INS mode switch"].

+ Set the knob to GC. #then[The UFC calls up the present position source submenu, and the #term("HUD") and the alignment display show the alignment's progress. For about 60 seconds the jet must not move (GC NO TAXI).]
+ Enter the present position if the display asks for it (GC PP REQ): the position must be the actual location of the jet, from the UFC.
+ Wait for GC OK in HUD window 16. #then[A full gyrocompass alignment takes about 4 minutes; STOR, which reuses the last flight's heading, is faster but needs the earlier flight to have ended after a GC alignment, at a ground speed under 8 kt and an error rate under 1 NM per hour. If it is not available, the INS goes to GC by itself.]
+ Set NAV. Setting NAV straight from OFF makes the INS do a GC alignment and then go to NAV by itself.

The present position entered must be the true location; corrections after the jet has moved are made by an update in NAV#to[section I, "Gyrocompass and stored heading alignment and NAV", figures 1-44 and 1-45].

=== Attitude and heading

The attitude heading reference set (AHRS) gives the magnetic heading to the avionics, and is the standby source of roll and pitch if the INS fails; its attitude shows when AHRS is chosen on the ADI. The compass control panel on the right console sets the AHRS (#row("COMPASS_SLAVE"), #row("COMPASS_SYNC"), #row("COMPASS_NS"), #row("COMPASS_LAT"))#to[section I, "Attitude heading reference set (AHRS)"].

=== Air data

The air data computer is described with the instruments (@instruments).

=== TACAN

The TACAN gives the bearing and distance to a ground or shipboard station up to about 300 miles, by altitude, and identifies the station. Except in the air-to-air mode it shows on the HSI, the ADI and the HUD. In the air-to-air mode it gives the line-of-sight distance to another aircraft whose set is tuned 63 channels apart, and the bearing too when that aircraft transmits it. This suits a tanker rendezvous. Up to five aircraft can measure their distance from one lead; the channels are agreed before the flight#to[section I, "Tacan (Tactical Air Navigation) System"]. The TACAN is controlled from the UFC's TACAN submenu: its channel, X or Y, and the modes T/R, receive, and air-to-air#to[section I, "Tacan controls", "Tacan submenu displays"].

=== Instrument landing system

The ILS gives lateral guidance from the localizer and vertical guidance from the glideslope. The localizer's identifier tone is heard in the headset, its volume set on the intercom control panel. The glideslope steering symbols are on the HUD and the ADI; when the glideslope centre is captured the pitch steering bar joins the bank steering bar. MKR flashes over a marker beacon. ILSN and ILST are not available with terrain following on#to[section I, "Instrument landing system"].

=== Steering and the HSI

The steering mode chosen on the HSI (NAV, TACAN, ILS, ground track and others) drives the HUD's steering cues and the ADI's, and appears in HUD window 17 (@hud). The HSI and the ADI are the instrument formats on the displays (@displays)#to[section I, "Navigation displays", figures 1-35 and 1-36].

#in-sim[
  - *INS alignment.* The INS knob has OFF, STOR, GC, NAV, IFA and ATT in the 3D cockpit. The alignment keeps the sim's lengths: STOR 90 seconds and GC 8 minutes. It shows the flight manual's titling in HUD window 16, under the HSI's card and on the present position source submenu: nothing for 7 seconds, NO TAXI for the first minute, then the quality number from 15.9 down to 1.0, and OK when done. PP REQ shows while the stored position is over 2 NM from the base point; HOLD shows while the jet moves, resuming once stopped with the parking brake on. Taking off held, the INS navigates degraded (NAV DEGD) and drifts faster#footnote[The titles' times over the sim's lengths, the quality number's steady fall and the drift's direction are the project's (inferred).].
  - *Present position.* At GC or STOR the UFC calls up the present position source submenu (MENU 2, button 4). A present position typed there (latitude on button 3, longitude on 4) is the INS's position and its base point; on the ground it restarts the alignment as a GC.
  - *Drift.* The INS drifts 0.8 NM an hour once it navigates, times the quality number it started at. The source the steering uses is chosen on the same submenu: MN (the default: the navigator that blends the INS with the Ra'am's GPS, so exact#footnote[That the Ra'am's MN is GPS-aided is inferred from its GPS / INS.]), the INS, the TACAN (its range and bearing from the station's stored coordinates) or air data (A/D, with the wind entered on DATA 1). The HUD, the HSI, the radar formats and the autopilot steer from that position.
  - *Updates.* The update submenus (MENU 2, UPDT, then OFLY, HUD, ALT or TCN) freeze the difference with FRZ, show it in feet or NM and the altitude's, and ENTER puts it into the INS or the MN. With MN as the source, an INS update shows INV.
  - *PVU.* The precision velocity update compares the velocity of the INS or the MN with the radar's measure of the ground speed. In flight, on an air-to-ground radar format:
    + Press push button 8, PVU. #then[The page shows the source's and the radar's ground speed (GS), north (N/S) and east (E/W) velocity side by side, with MN picked and WAIT flashing.]
    + To update the INS, press push button 9, INS, then the TDC's full action (#key("Radar: bug / lock (TMS up)")). #then[TDC INITIATE gives way to WAIT.]
    + Wait 8 seconds. #then[The values show, with ERR, the difference of the two velocities in knots, TDC ACCEPT, and UPD (updates), the number of INS updates accepted.]
    + Press the TDC's full action. #then[With INS, the INS takes the radar's velocity and its position stops drifting (inferred); the position error it has built up stays, for an UPDT submenu to correct. The steering shows it only with the INS as the present position source. With MN, the page's MN error is zero for 5 minutes. The errors settle again.]
    + Press push button 6, PVU, to return to the ground map.
    The MN's velocity error is on this page only: the sim's MN position stays exact. The page is not offered on the ground, and it closes when the radar leaves the air-to-ground modes or no display shows the air-to-ground radar. The 8 seconds and the MN's error are inferred#footnote[TO 1F-15E-1, figure 1-45 and pages 2-25, 2-26 and 2-100.].
  - *TACAN.* The TACAN submenu and its PROGRAM work, with twelve stations, the bases' five loaded. The TACAN shows on the HSI.
  - *TACAN to another aircraft.* A/A on the submenu reads the distance to an aircraft whose set is 63 channels from yours#to[section I, "Tacan", page 1-129]. The tanker answers channel 29Y, with its bearing too; the nearest jet of your flight answers 37Y, with the distance alone, and the HSI's TACAN pointer then turns at 30° a second. The HUD and the ADI show neither (the channels are the sim's own).
  - *ILS and ADF.* ILS (MENU 2) drives the localizer and glideslope scales and steering bars on the HUD and the ADI, and the localizer CDI on the HSI (ILST / ILSN) with the gear handle down. ADF (UHF 1 submenu) shows a bearing symbol on the HSI's card toward the transmitter on UHF 1's frequency within line of sight.
  - *AHRS.* The compass control panel works: #row("COMPASS_SLAVE") selects COMP, DG or SLAVED, #row("COMPASS_NS") and #row("COMPASS_LAT") set the earth-rate correction, and #row("COMPASS_SYNC") synchronises the heading on the HSI (@instruments).
]
