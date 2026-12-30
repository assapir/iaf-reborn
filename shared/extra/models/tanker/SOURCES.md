# The tankers' models

Our own low-poly models, built by `tools/tanker/build.py` in Blender (no free model was on disk;
[modern-iaf/docs/research/air-refuelling.md](../../../../modern-iaf/docs/research/air-refuelling.md) §8.1). Each has its
refuelling boom as separate nodes (`boom_pivot`, `boom`, `boom_inner`, `nozzle`) and two markers for the pilot director
lights (`pdl_l`, `pdl_r`), which `shared/ai/tanker.gd` moves and lights, and a marker for the white navigation light
(`tail_light`, `shared/terrain/night_lights.gd`) at the tail cone's tip. The KC-46A has a white cover there[^p-below]
[^p-side]; on the Re'em the place is inferred (no photograph found shows the lamp). The fuselage is one mesh and the rest
that does not move another; the paint is four images (the fuselage's, the flying surfaces', the engines' cowls' and the
boom's) and on the KC-46A a fifth for the fairing before the boom's hinge. The KC-46A has 12,020 triangles, the Re'em
10,915.

| file | aircraft | dimensions used | source |
|---|---|---|---|
| `kc46.glb` | KC-46A Pegasus (IAF: Gideon), a Boeing 767-2C | 50.5 m long, 47.6 m span, 15.9 m high, a 5.03 m wide fuselage, two engines; the boom 57.5 ft at full extension | Boeing, "KC-46 Pegasus" product page[^boeing46]; the fuselage's width and the 18.62 m tailplane span: Wikipedia, "Boeing 767"[^w767] (taken for the KC-46: inferred); every other measure from the photographs below |
| `reem.glb` | Boeing 707-320C (IAF: Re'em) | 46.6 m long, 44.4 m span, 12.9 m high, a 3.76 m wide fuselage, four engines; the KC-135's boom, 47 ft at full extension | Wikipedia, "Boeing 707"[^w707]; the boom: US Patent 4,129,270[^pat]; every other measure from the photographs below |

Licence: the repository's.

## The KC-46A

Shape, paint and markings follow five photographs of the IAF's first Gideon, No. 301, by the IDF Spokesperson's Unit on
Wikimedia Commons; the boom and the underside follow US Air Force photographs there (all reference only, none shipped).

### How the Gideon was measured

The cameras of four photographs (No. 301 from the left on approach[^g-02], on the runway[^g-03] and taxiing[^g-05],
and from the front right[^g-06]) were solved together with points of the aircraft, held to the published length, span
and tailplane span. The points fall back on the photographs within 2 to 6 pixels (root mean square, pictures 1,600
pixels wide). The figures are the `kc46` tables in `tools/tanker/build.py`; the model was then drawn from the same
cameras and laid over the photographs.

### What the photographs show

| part | what it looks like | photographs |
|---|---|---|
| nacelle | a pale lip and inlet round a dark fan; one wide fan cowl, 3.9 m long; a step with a dark gap facing aft, where the fan's air leaves; the bare-metal core cowl; a brown tail pipe with a round, open, dark end | [^g-02] [^g-03] [^g-05] [^g-06] [^p-side] [^p-below] |
| engine places | 7.8 m from the middle, the inlets 15.9 m aft of the nose, 6.4 m long; the pylon runs from the cowl's top back under the wing | [^g-03] [^g-05] [^g-06] |
| paint | one blue-grey all over, the radome too (only its seam shows); bare-metal leading edges on the wings, the tailplane and the fin | [^g-02] [^g-03] [^g-05] |
| flight deck | three windows a side in white frames; black bars for the receptacle on top of the head | [^g-05] [^g-06] [^g-07] |
| doors | the front doors outlined in black; the exits over the wing and the aft doors in dashed black | [^g-03] [^g-05] [^g-07] |
| markings | a black 301 on both sides of the nose; on the right side a blue star on a white disc aft of it[^g-07]; the serial 25-46421 in a white frame on the fin | [^g-03] [^g-05] [^g-06] [^g-07] |
| underside | a deep fairing round the wing's root, wider than the fuselage; on it the doors of the main gear and the bays, two small vents with light rims and two scoops at its front; a pod behind the wing[^g-03]; three flap track fairings under each wing[^p-below]; the yellow line on the belly up to the boom's fairing; black arcs across the belly; two long slots for the director lights behind the nose | [^p-below] [^p-boom] |
| boom operator's cameras | a teardrop fairing with a round camera in a dark panel, a white plate, a dark window and a strip with two lamps, and the hinge's dark seal; beside it three small blisters a side, a window with a red rim on the left, a camera a side further aft | [^p-below] [^p-boom] |
| wings and tailplane | bare-metal leading edges; the outlines of the slats, the flaps, the ailerons and the elevators; a strake on the engine cowl's inner shoulder | [^p-below] |
| boom | a rounded square tube with its joints, seams and access panels, a wider box at the hinge and a wider open shroud at its end, dark inside; dark grey ruddevators on the shroud, each with a swept plate across its tip; the dark telescope with its range bands on each side (from the nozzle: pale yellow-green, orange, red, orange with black ticks, yellow and green ticks) and a dark rail along each side; the nozzle assembly: a pale green housing with its fitting and light, a dark blue-grey ring, the machined aluminium nozzle with its latches | [^p-boom] [^p-cockpit] |

The blue-grey is sRGB 147, 164, 186 in the model. It reads greyer in the sim, whose light from the ground is warm: at
midday under a clear sky, seen as in the taxiing picture[^g-05], the sunlit side has 19 more blue than red (of 255)
and the shaded side 13. The photographs of No. 301 have about 25 to 45 on the lit sides in clear air[^g-02] [^g-05]
[^g-06] [^g-07] and 0 to 15 in the runway's haze[^g-03]; a US Air Force KC-46A in flight has 4 to 18[^p-side].

### Choices and what is open

- The star follows the picture of the arrival ceremony[^g-07]; on the taxiing aircraft[^g-06] it is not there yet.
- Open, in no photograph found: the left side of the nose once the star was applied, the right side aft of the wing, the
  wings' upper side and the right wing's underside. The model has no roundel there; the left wing's underside has none in
  the photograph[^g-05].
- The number and the serial are in a plain typeface, the aircraft's in a squarer one.
- Inferred: the joints and the spoilers on the wings' upper side, the range bands' lengths, the panel lines' and the belly antenna's places, the nozzle's light.

## The Re'em

Shape, paint and markings follow photographs of the IAF's own 707s on Wikimedia Commons (reference only, none shipped).

### How the Re'em was measured

The cameras of six photographs (No. 275 in flight from the left rear[^r-275], No. 275 from below[^r-below], No. 272 on
approach[^r-272], No. 272 taking off[^r-nellis], No. 260 taking off[^r-260], and an IAF 707-344C from the side[^r-side]) were solved
together with 22 points of the aircraft, held to the published span, length and tailplane span. The points fall back on
the photographs within 3 to 7 pixels (root mean square, pictures 1,024 to 1,920 pixels wide). The figures are the
`reem` tables in `tools/tanker/build.py`; the model was then drawn from the same cameras and laid over the photographs.

### What the photographs show

| part | what it looks like | photographs |
|---|---|---|
| nacelle, front | a thin bare-metal lip round a pale inlet, the fan with a pale spinner; behind the lip a ring of blow-in doors; the fan cowl, 1.7 m long and the widest part | [^r-260] [^r-nellis] [^r-taxi] |
| nacelle, middle | a step with a dark gap facing aft, where the fan's air leaves; then the core cowl, narrower and longer, its underside fuller with the fan's ducts | [^r-275] [^r-272] |
| nacelle, rear | a bare-metal tail pipe that narrows to a round, open, dark nozzle; no plug is seen in it | [^r-275] [^r-272] |
| engine places | 10.3 m and 16.2 m from the middle, the inlets 16.9 m and 21.6 m aft of the nose, 5.6 m long | the six |
| pylons | slim, from the nacelle's top to the wing's leading edge and back under the wing; on three of the four the front carries a rounded fairing with a small inlet, the left outer one has none | [^r-front] [^r-260] [^r-nellis] [^r-275] |
| underside | a fairing round the wing's root that runs out in a point behind the wing[^r-272]; the main gear's doors and the panels round them, worn dark; a pale oval between the two dark strips | [^r-below] [^r-272] |
| wing, below | the ailerons, the outer one and the short one behind the inner engine, are dark; soot at the leading edge inboard of each engine; the tanks' oval covers toward the tip | [^r-below] [^r-below2] |
| wing and tail | a straight leading edge, the trailing edge with a kink by the inner engine; a thin rod aft of each wingtip; the fin with a fillet at its root and a probe forward of its tip; a blunt tail end | [^r-below] [^r-below2] [^r-275] [^r-side] |
| paint | the upper half and the fin white; the lower half grey, the line just under the windows; the wings and the tailplane grey below; the nose's tip black | [^r-nose] [^r-nose2] [^r-nellis] [^r-260] |
| markings | the black number on the nose and the fin; 120 Squadron's badge on the nose; aft of the last door a blue star, on a white disc; doors and exits outlined in yellow; a red stripe on the belly under the wing, right of the middle; no roundel under the wing | [^r-nose] [^r-below] [^r-below2] [^r-260] |
| boom | dark grey, thick at the hinge, slim, a bulge at the ruddevators and a slim open end; the telescope green, yellow with marks, red, then bare metal; on the black ruddevators DESERT on the left one's outer face and the right one's inner face[^r-275], GIANTS on the right one's outer face[^r-below] | [^r-275] [^r-below] |

### Choices and what is open

- The nose follows the photographs of 2007 to 2023: a black tip and the number. In No. 275's picture in flight[^r-275]
  (published by June 2024, its day unknown) the tip is white and no number is seen.
- The badge is a plain blue disc: its drawing is finer than the model shows from a receiver's place.
- The star's disc on No. 275's left side is inferred from its right side[^r-below2] and from No. 260[^r-260].
- The dark band along the tailplane's trailing edge, seen on one side only from below[^r-below], is left out.
- Open, in no photograph found: the wing's upper side (it carries no markings on the model), the left ruddevator's inner
  face (it has no lettering), the nozzle's inside.
- The nozzle assembly at the telescope's end has the KC-46A's shape (inferred).

[^boeing46]: <https://www.boeing.com/defense/tankers-and-transports/kc-46-pegasus>
[^w707]: <https://en.wikipedia.org/wiki/Boeing_707>
[^w767]: <https://en.wikipedia.org/wiki/Boeing_767>
[^pat]: <https://patents.google.com/patent/US4129270A/en>
[^p-side]: "KC-46 Pegasus prepares to refuel C-17 (cropped)", US Air Force, public domain:
  <https://commons.wikimedia.org/wiki/File:KC-46_Pegasus_prepares_to_refuel_C-17_(cropped).jpg>
[^p-below]: "190129-F-ZZ999-002", US Air Force, public domain: <https://commons.wikimedia.org/wiki/File:190129-F-ZZ999-002.JPG>
[^p-boom]: "USAF KC-46A Pegasus Refuels RAAF F-35 Lightning", US Air Force, public domain:
  <https://commons.wikimedia.org/wiki/File:USAF_KC-46A_Pegasus_Refuels_RAAF_F-35_Lightning_(7951709).jpg>
[^p-cockpit]: "KC-46 refuels 480th EFS F-16s during NATO air policing operations", US Air Force, public domain:
  <https://commons.wikimedia.org/wiki/File:KC-46_refuels_480th_EFS_F-16s_during_NATO_air_policing_operations_(7178389).jpg>
[^g-02]: "Boeing KC-46 Gideon 02", No. 301, IDF Spokesperson's Unit, CC BY-SA 3.0:
  <https://commons.wikimedia.org/wiki/File:Boeing_KC-46_Gideon_02.jpg>
[^g-03]: "Boeing KC-46 Gideon 03", No. 301, IDF Spokesperson's Unit, CC BY-SA 3.0:
  <https://commons.wikimedia.org/wiki/File:Boeing_KC-46_Gideon_03.jpg>
[^g-05]: "Boeing KC-46 Gideon 05", No. 301, IDF Spokesperson's Unit, CC BY-SA 3.0:
  <https://commons.wikimedia.org/wiki/File:Boeing_KC-46_Gideon_05.jpg>
[^g-06]: "Boeing KC-46 Gideon 06", No. 301, IDF Spokesperson's Unit, CC BY-SA 3.0:
  <https://commons.wikimedia.org/wiki/File:Boeing_KC-46_Gideon_06.jpg>
[^g-07]: "Boeing KC-46 Gideon 07", No. 301, IDF Spokesperson's Unit, CC BY-SA 3.0:
  <https://commons.wikimedia.org/wiki/File:Boeing_KC-46_Gideon_07.jpg>
[^r-275]: "Boeing 707-3P1C (KC) No.275 Re'em of the Israeli Air Force", Amit Agronov, CC BY-SA 3.0:
  <https://commons.wikimedia.org/wiki/File:Boeing_707-3P1C_(KC)_No.275_Re%27em_of_the_Israeli_Air_Force.jpg>
[^r-272]: "Boeing KC-707 Re'em '272'", Alan Wilson, CC BY-SA 2.0:
  <https://commons.wikimedia.org/wiki/File:Boeing_KC-707_Re%E2%80%99em_%E2%80%98272%E2%80%99_(48644154358).jpg>
[^r-side]: "Israeli Air Force Boeing 707-344C Re'em Freer", Mike Freer, GFDL 1.2:
  <https://commons.wikimedia.org/wiki/File:Israeli_Air_Force_Boeing_707-344C_Re%27em_Freer.jpg>
[^r-below]: "Independence 150421 Reem 01", No. 275, 15 April 2021, Oren Rozen, CC BY-SA 4.0:
  <https://commons.wikimedia.org/wiki/File:Independence_150421_Reem_01.jpg>
[^r-below2]: "Hatzerim 280616 Karnaf Reem 01", No. 275, 28 June 2016, Oren Rozen, CC BY-SA 4.0:
  <https://commons.wikimedia.org/wiki/File:Hatzerim_280616_Karnaf_Reem_01.jpg>
[^r-260]: "IAF in Falcon Strike 21, June 2021. XII", No. 260, 13 June 2021, Amit Agronov, CC BY-SA 3.0:
  <https://commons.wikimedia.org/wiki/File:IAF_in_Falcon_Strike_21,_June_2021._XII.jpg>
[^r-nellis]: "230320-F-UT528-1004 - Red Flag-Nellis 23-2 Operations", No. 272, 20 March 2023, William Lewis, US Air Force,
  public domain:
  <https://commons.wikimedia.org/wiki/File:230320-F-UT528-1004_-_Red_Flag-Nellis_23-2_Operations.jpg>
[^r-nose]: "RamatDavid 020517 Reem 01", No. 275, 2 May 2017, Oren Rozen, CC BY-SA 4.0:
  <https://commons.wikimedia.org/wiki/File:RamatDavid_020517_Reem_01.jpg>
[^r-nose2]: "275 KC-707 Reem 120 Sqdn IDFAF", 21 March 2007, Jerry Gunner, CC BY 2.0:
  <https://commons.wikimedia.org/wiki/File:275_KC-707_Reem_120_Sqdn_IDFAF_(2999888052).jpg>
[^r-taxi]: "KC-707 Reem 120 Sqdn IDFAF", No. 275, 21 March 2007, Jerry Gunner, CC BY 2.0:
  <https://commons.wikimedia.org/wiki/File:KC-707_Reem_120_Sqdn_IDFAF_(2999494818).jpg>
[^r-front]: "IAF TLV 260412 Fuel 01", 26 April 2012, Oren Rozen, CC BY-SA 3.0:
  <https://commons.wikimedia.org/wiki/File:IAF_TLV_260412_Fuel_01.JPG>
