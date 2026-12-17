# The 2026 threat set

**Terms:** AAA = anti-aircraft artillery; ARH = active radar homing; BVR = beyond visual range; CLOS = command to
line of sight; IR = infrared; MANPADS = man-portable air-defence system; SAM = surface-to-air missile; SARH =
semi-active radar homing; DLZ = the launch zone (docs/weapons.md §11.2); TEL / TELAR = launcher vehicle (with its own radar); "inferred" = our own reasoning;
"open" = no source found.

Research of 2 November 2026 for Modern IAF (plan.md, item D1). It picks the opposing units the first combat missions
need: SAMs, AAA, fighters, air-to-air missiles and strike targets, with the figures the unit / weapon database
(item D2) takes, and an open-licence model source for each. Every figure is from a public source; numbers that
Iran or its allies publish about their own weapons are marked as claims.

Licence rule for models and data: public domain, CC0, CC BY, GPL-2.0-or-later or a compatible licence; CC BY-SA,
ND and anything taken from a game are out.

## 1. Theatres and opponents

The year so far: the US and Israel struck Iran from 28 February 2026[^w-2026war]; the IDF said it had hit over 200
Iranian air-defence systems by 2 March[^ctp-0302]. A two-week ceasefire covering all fronts, Lebanon included, led to
talks in Islamabad on 11–12 April that ended without agreement[^w-islamabad]. Hezbollah joined the war on 2 March
(the 2026 Lebanon war)[^w-leb2026]. Status since late April: open (no later summary found).

The four home bases face two directions (inferred): Ramat David (north) flies against Lebanon and Syria; Nevatim,
Ramon and Hatzerim (Negev) fly the long-range missions to Iran and Yemen.

### 1.1 Iran
| arm | what it fields in 2026 |
|---|---|
| long-range SAM | S-300PMU-2: four batteries delivered 2016; the last three were reported knocked out in October 2024[^w-s300]; Iran says it replaced the air defences lost in the June 2025 war, with no import named[^deccan]. Bavar-373 (own design), said to be integrated with the S-300 in February 2025[^janes-bavar] |
| medium-range SAM | 3rd Khordad (IRGC), struck in June 2025 and on 28 February 2026[^w-3kh]; 15th Khordad[^rfarda-kh15]; Ra'ad (a Buk-M2EK-like layout with Ta'er-2 missiles)[^w-buk] |
| short-range SAM / AAA | Tor-M1: 29 (IISS 2025), plus the domestic Dezful upgrade[^w-tor]; ZSU-23-4: about 100 (2024)[^w-zsu]; Misagh-2 MANPADS[^w-misagh]; 358 loitering SAM[^w-358] |
| fighters | MiG-29: 18–30; F-14A: about 35 on paper, about 10 flyable before the war, 3–8 lost at Isfahan; F-4D/E about 63; Su-24MK 21–30 (3 lost); F-5E/F 50–60; Mirage F1 17–23; F-7 almost gone; Yak-130 about 8 (one shot down by an F-35I on 4 March 2026)[^aero-iriaf] |
| on order | Su-35: none delivered; about 20 reported built and stored in Russia by July 2026, deliveries 2026–2028 in leaked papers[^aero-iriaf]. A flying F-14 shown on Iranian TV on 10 June 2026 is not independently dated[^aero-iriaf] |
| sea | IRGC fast-attack boats: "about half" destroyed by April; most small craft reported still operational[^toi-boats] |

### 1.2 Hezbollah (Lebanon)
| arm | what it fields |
|---|---|
| SAM | 358 loitering SAM (operator per its infobox)[^w-358]; Hermes 450 and 900 drones shot down in 2024[^newarab-hermes]; SAM launches at IAF aircraft in June 2026, no damage[^nk-hzb] |
| MANPADS / AAA | Strela-2 (probable stockpile), ZU-23-2, S-60, ZSU-23-4 (from Syria)[^w-hzb-eq] |
| other | drones (mostly Iranian designs), rockets and missiles[^w-hzb-eq] |

### 1.3 Syria
| arm | what it fields |
|---|---|
| air defence | the IDF said it destroyed over 90 % of identified strategic SAMs in December 2024[^air-syria]; the Syrian Air Defence Force is presumed dissolved after the fall of the regime[^w-sadf]; Pantsir-S1: 36 until December 2024[^w-pantsir] |
| air force | two MiG-29s reportedly delivered by Russia on 16 May 2026 (one source, unconfirmed)[^tdn-mig29]; surviving Su-22s flying again in August 2026[^et-su22] |

Syria in 2026 is a residual, low-density threat (inferred): remnant SA-6 / SA-8 / ZSU-23-4 and MANPADS, no
integrated network.

### 1.4 Houthis (Yemen)
| arm | what it fields |
|---|---|
| SAM | Barq-1 / Barq-2 (Ta'er-based; claimed 50 / 70 km), Saqr-1 (358) and Saqr-2, Fater-1 (a 3M9 / SA-6 copy), Thaqib-1 / 2 (R-73E / R-27T fired from trucks), Thaqib-3 (R-77, not confirmed in service), SA-6 and SA-2 from 2014 stocks[^twz-houthi] |
| record | many US MQ-9s shot down, the 358 most often named[^militarnyi-mq9]; no report of a SAM fired at an Israeli jet over Yemen found (open) |
| targets | ports, power and the Sanaa area, struck by Israel in 2024–2025[^nbc-hodeidah][^almonitor-sanaa] |

### 1.5 Hamas (Gaza)
| arm | what it fields |
|---|---|
| MANPADS | Strela-2 held by at least three Gaza groups (2013)[^lwj-strela]; an Iranian Misagh-1 seen in a video[^seznam-misagh] |
| other | tunnels: under the October 2025 ceasefire the IDF kept destroying those on its side of the "yellow line"[^newarab-tunnels] |

### 1.6 Iraq-based militias
| arm | what it fields |
|---|---|
| SAM | 358 (the Islamic Resistance in Iraq is a listed operator)[^w-358] |
| strike | one-way attack drones, Kataib Hezbollah leading[^wi-kh]; a drone fired at Israel was intercepted by Jordan in October 2026[^jp-jordan] |

## 2. Surface-to-air

| system | operator 2026 | radars (band) | range / altitude | missile speed | guidance | per unit / salvo | reaction |
|---|---|---|---|---|---|---|---|
| S-300PMU-2 | Iran (status uncertain) | 64N6E2 search (band open); 30N6E2 fire control I/J, 6 targets[^w-s300] | 3–200 km / 0.01–27 km[^w-s300] | 1,900 m/s (table, "less reliable")[^w-s300] | command + seeker-aided ground guidance[^w-s300] | 12 TELs, 3 s between launches[^w-s300] | open |
| Bavar-373 | Iran | phased array on a ZAFAR truck (band open)[^w-bavar] | open (Iranian claims only) | open | open | tracks 200 (claim)[^w-bavar] | open |
| 3rd Khordad | Iran (IRGC) | TELAR X-band phased array; Bashir S-band search, 350 km[^w-3kh] | Ta'er-2B 50–105 km / 25–30 km[^w-3kh] | open | open | 4 targets, 2 missiles each, 3 + 6 missiles per battery[^w-3kh] | open |
| 15th Khordad | Iran | detects 150 km, tracks 120 km[^janes-kh15] | 7–75 km (claim)[^csis-kh15]; Sayyad-3 120 km[^rfarda-kh15] | open | open | 6 targets (claim)[^gs-kh15] | open |
| Buk-M2E / Ra'ad | Iran (Ra'ad); Syria (destroyed) | 9S18M1-3 search, 160 km; TELAR PESA[^w-buk] | 3–45 km / 15 m–25 km[^w-buk] | Mach 4, 24 g[^w-buk] | SARH[^w-buk] | 4 targets[^w-buk] | 5 s[^w-buk] |
| 2K12 Kub (SA-6) / Fater-1 | Houthis, Syria remnants | 1S91 G/H band, 75 km acquisition[^w-kub] | 24 km / 0.1–14 km[^w-kub] | Mach 2.8[^w-kub] | command + SARH[^w-kub] | 3 missiles per TEL[^w-kub] | 22–28 s[^w-kub] |
| 9K33 Osa (SA-8) | Syria remnants | search C or H band; J-band fire control[^w-osa] | 15 km / 0.01–12 km[^w-osa] | 1,020 m/s[^w-osa] | radio CLOS, optical backup[^w-osa] | 6 per TELAR[^w-osa] | 26 s[^w-osa] |
| Tor-M1 | Iran (29) | F-band search 25 km; G/H-band PESA track 20 km[^w-tor] | 1.5–12 km / 6 km[^w-tor] | 850 m/s, 30 g[^w-tor] | radio command[^w-tor] | 2 targets, 4 missiles, 8 ready[^w-tor] | 5–8 s[^w-tor] |
| Pantsir-S1 | Syria (former) | UHF PESA search 32–36 km; EHF track 24–28 km; IR tracker[^w-pantsir] | 18 km / 15 km; guns 4 km / 3 km[^w-pantsir] | 1,300 m/s at booster burnout[^w-pantsir] | radio / optical command[^w-pantsir] | 3 targets by radar + 1 by optics, 4 missiles[^w-pantsir] | 4–6 s (guns 1–2 s)[^w-pantsir] |
| 358 / Saqr | Hezbollah, Houthis, Iraq militias, IRGC | none: imaging IR or optical seeker[^w-358] | open | open (turbojet cruise)[^w-358] | IR, GPS-aided inertial[^twz-houthi] | open | open |
| Misagh-2 | Iran, Houthis, Syria[^w-misagh] | none | 6 km / 5 km[^w-misagh] | 850 m/s[^w-misagh] | IR, fire and forget[^w-misagh] | 1 | open |
| ZSU-23-4 | Iran (~100), Syria, Hezbollah[^w-zsu][^w-hzb-eq] | RPK-2 Ku band, 20 km[^w-zsu] | effective 2.5 km / 1.5 km; max 7 / 5.1 km[^w-zsu] | 970–980 m/s, 3,400–4,000 rounds/min[^w-zsu] | radar / optical gun laying | 4 barrels | open |

**First set for the sim:**
1. **S-300PMU-2:** the long-range threat on the Negev bases' Iran missions; the best public figures of any long-range
   system (range, altitude, radar bands, launch interval).
2. **3rd Khordad:** Iran's own medium-range system, in combat in 2025 and 2026; radar bands and fire-unit capacity
   published; missile speed open (inferred: use a Ta'er-2B speed of the Buk class, Mach 4, until a figure is found).
3. **Tor-M1:** Iran's point defence around the targets; full figures.
4. **2K12 Kub / Fater-1:** the radar SAM on Yemen missions and the Syrian remnant; full figures except the g limit.
5. **Misagh-2:** the MANPADS every opponent holds in some form; full figures.
6. **ZSU-23-4:** the AAA that low-level attacks meet; full figures.

Deferred: Bavar-373 and 15th Khordad (only Iranian claims), the 358 (no performance figures), Pantsir-S1 (good data,
but Syria's were destroyed and Iran is not an operator), Buk / Ra'ad (Iran's Ra'ad has no own figures).

## 3. Air

| type | 2026 status | figures |
|---|---|---|
| MiG-29A (9.12) | Iran's largest fighter fleet (18–30), no war loss documented[^aero-iriaf]; Syria two (unconfirmed)[^tdn-mig29] | Mach 2.3+ at altitude, +9 g, ceiling 18,000 m, climb 330 m/s, N019 radar[^w-mig29] |
| F-14A | about 10 flyable before the war, 3–8 lost at Isfahan, survivors unknown[^aero-iriaf][^twz-f14] | F-14D: Mach 2.34 at 40,000 ft, Mach 1.2 at sea level, +7.5 g, ceiling 53,000 ft[^w-f14]; F-14A (TF30) figures open |
| F-4D/E | about 63, Iran's main strike fleet[^aero-iriaf] | open (not yet looked up) |
| Su-24MK | 21–30, 3 lost[^aero-iriaf] | open |
| Su-35SE | not delivered[^aero-iriaf] | not needed until it arrives (inferred) |

| missile | user | range | top speed | seeker | weight | g |
|---|---|---|---|---|---|---|
| R-73 / R-73E | Iran (MiG-29, F-14)[^w-r73][^aero-iriaf] | 30 km | Mach 2.5 | cooled IR, ±40° (E: ±45°) off boresight | 105 kg | open[^w-r73] |
| R-27R | Iran (MiG-29)[^w-r27] | 73 km | Mach 4.5+ ("citation needed") | SARH | 253 kg | launch < 5 g[^w-r27] |
| R-27T | Iran; Houthis as Thaqib-2[^w-r27][^twz-houthi] | 40–63 km | as R-27R | IR | 253 kg | launch 0–7 g[^w-r27] |
| AIM-54A | Iran (F-14) | 135 km | Mach 4.3 | SARH midcourse, ARH from 18 km | 443 kg | open[^w-aim54] |
| Fakour-90 | Iran (F-14) | 150 km (claim) | Mach 5 (claim) | inertial + data link, ARH | 450 kg | open[^w-fakour] |

Iran's AIM-54 stock: 274 delivered before 1979, fewer than 50 operational in 1987, today's stock open[^w-aim54]. R-77:
no Iranian air use found; Houthi Thaqib-3 only (open).

**First set:** **MiG-29A with R-73 and R-27R** (the most numerous and best-documented opponent); **F-14A with AIM-54A**
(the long-range BVR threat, whatever few survive; Fakour-90 as a later variant once figures beyond Iranian claims
exist); **F-4E** as a strike / intercept target once its figures are sourced.

## 4. Ground and sea targets

- Ballistic-missile launchers and their shelters (Iran; about 300 launchers struck by 3 March 2026)[^ctp-0303].
- Air-defence sites and radars (§2)[^ctp-0302].
- Parked aircraft and hardened shelters at airbases (Isfahan, Tabriz, Hamadan)[^aero-iriaf].
- Rocket and drone launchers in south Lebanon[^olj-launchers].
- Tunnel shafts and underground sites (Gaza)[^newarab-tunnels].
- Ports, fuel and power plants (Hodeidah, Sanaa)[^nbc-hodeidah][^almonitor-sanaa].
- Drone launch and storage sites (Iraq, Lebanon, Yemen)[^wi-kh].
- Fast-attack and mine-laying boats (Strait of Hormuz)[^toi-boats].

## 5. Open model sources

Sketchfab hits are from its search API with the "downloadable" and licence filters, 2 November 2026; the licence is
the uploader's label. Models marked "War Thunder" or made from game files are out under the licence rule, and each
remaining model needs a provenance check before use (inferred). Wikimedia Commons photos are for our own modelling:
each file's licence is on its page; Russian Ministry of Defence files are CC BY 4.0[^c-milru] and Tasnim's site
content is CC BY 4.0[^tasnim].

| unit | 3D model (licence) | photos for own modelling |
|---|---|---|
| S-300PMU-2 | "S-300 5P85 Launcher with 9M83 Missiles", xFORTUNAx (CC BY)[^sf-s300]; the 9M83 is the S-300V missile, not the 48N6 (inferred: a base to rework) | Commons "S-300PMU2", 57 files[^c-s300] |
| 3rd Khordad | "Iranian Sevom Khordad SAM", 42manako (CC BY)[^sf-3kh] | Commons category: open |
| Tor-M1 | "9K331 Tor-M1", 42manako (CC BY)[^sf-tor] | Commons category: open |
| 2K12 Kub | "1S91 Straight Flush radar" and "2T7 transloader", 42manako (CC BY)[^sf-kub]; "2K12 Kub", ultrakill (CC BY)[^sf-kub2] | Commons "2K12 Kub", 11 files[^c-kub] |
| Misagh-2 | none found | Commons "Misagh-2", 13 files[^c-misagh] |
| ZSU-23-4 | "Lowpoly Zsu-23-4", S1Priv (CC BY)[^sf-zsu] | Commons "ZSU-23-4 Shilka", 34 files[^c-zsu] |
| MiG-29A | FlightGear FGAddon "Mig-29" (9.12): README says GPL version 2 without "or later"; FGAddon's policy is GPLv2+ since August 2015[^fg-addon]. Usable only once the author confirms "or later" (open)[^fg-mig29]. Sketchfab "Mig 29 (9-13)", Rifeor (CC BY)[^sf-mig29] | Commons "MiG-29 (9.12) in Iranian service"[^c-mig29] |
| F-14A | FlightGear "f-14b" (holds an f-14a variant): the FlightGear wiki lists GPLv2+[^fg-f14wiki], but the README's licence section says only "released for use with FlightGear", © Richard Harrison (open: needs the author's GPL-2.0-or-later statement)[^fg-f14]. Sketchfab "Grumman F-14B Tomcat", ioai25312 (CC BY)[^sf-f14] | Commons "AIM-54 Phoenix in Iranian service"; Iranian F-14 category: open |
| F-4E | FlightGear "McDonnell-F-4-Phantom": a GPL version 2 COPYING file, "or later" open[^fg-f4] | Commons "F-4 Phantom II in service with Iran"[^c-f4] |
| R-73 | "R-73 Vympel", Jeyhun1985 (CC BY)[^sf-r73] | open |
| R-27, AIM-54 | none found (open) | Commons "AIM-54 Phoenix in Iranian service", "Fakour-90"[^c-aim54] |

Provenance check (2026-11-17, [research/models-catalogue.md](research/models-catalogue.md) §3.5): the uploader
42manako marks one of its models "Model ripped from Squad", a commercial game, so its 3rd Khordad, Tor-M1, 1S91 and
2T7 models above stay out until each one's provenance is shown. The catalogue lists the other target and airbase
models found. The models in use ([../../docs/credits.md](../../docs/credits.md)): the MiG-29A from another FlightGear
MiG-29 9-12 (Mercenary_Mercury's on GitHub, GPL-3.0); the S-300 launcher and a Tor-M1 by xFORTUNAx and the
ZSU-23-4 above, from Sketchfab (CC BY 4.0).

## 6. Recommendation

Build in this order (inferred: the SAMs first, since every strike mission meets them; fighters second):

| # | name | class | range | speed | seeker / radar | g limit | sources |
|---|---|---|---|---|---|---|---|
| 1 | S-300PMU-2 (48N6E2) | long-range SAM | 3–200 km, 10 m–27 km | 1,900 m/s | 64N6E2 search; 30N6E2 I/J fire control; command + SAGG | open | [^w-s300] |
| 2 | 3rd Khordad (Ta'er-2B) | medium SAM | 50–105 km, to 25–30 km | open (Mach 4, inferred) | X-band TELAR, S-band Bashir 350 km | open | [^w-3kh] |
| 3 | Tor-M1 (9M331) | short SAM | 1.5–12 km, to 6 km | 850 m/s | F-band search 25 km, G/H-band track 20 km; radio command | 30 | [^w-tor] |
| 4 | ZSU-23-4 | AAA | 2.5 km effective, 1.5 km up | 970–980 m/s rounds | Ku-band RPK-2, 20 km | n/a | [^w-zsu] |
| 5 | Misagh-2 | MANPADS | 6 km, to 5 km | 850 m/s | IR | open | [^w-misagh] |
| 6 | 2K12 Kub (3M9) | medium SAM | 24 km, 0.1–14 km | Mach 2.8 | G/H-band 1S91; SARH | open | [^w-kub] |
| 7 | MiG-29A | fighter | 700–900 km combat range | Mach 2.3+ | N019 | +9 | [^w-mig29] |
| 8 | R-73 | IR AAM | 30 km | Mach 2.5 | cooled IR, ±40° | open | [^w-r73] |
| 9 | R-27R | radar AAM | 73 km | Mach 4.5+ (uncited) | SARH | launch < 5 | [^w-r27] |
| 10 | F-14A | interceptor | open (F-14D escort 932 km) | Mach 2.34 (F-14D) | AWG-9 (range open) | +7.5 | [^w-f14] |
| 11 | AIM-54A | radar AAM | 135 km | Mach 4.3 | SARH, ARH last 18 km | open | [^w-aim54] |

Open before item D2 can close: every g limit marked open, the 3rd Khordad missile speed, the S-300 reaction time,
the F-14A (TF30) figures, the AWG-9 and N019 ranges, and a licence statement from the FlightGear MiG-29 and F-14
authors.

§7 lists the set's unit and weapon records, drafts and approved, with their figures, sources and open points (item D2,
2026-11-03).

## 7. The records (drafts)

**Status: every record here is a draft, pending the user's decision** (item D2, 2026-11-03), **except four approved
with the MiG-29 on 2026-11-22** (the user, 21 Nov: "Ok, do it", ai-plan.md K2): `mig29a`, `r-73`, `r-27r` and `30mm`,
in `modern-iaf/data/db/units` and `weapons`, and the Yak-130 (`yak130`) with the campaign on 2026-12-10 (the user, 6 Dec:
"if they are then yes, we need them", campaign-plan.md §1). The records hold the
threat set that §6 recommends, in the unit and weapon formats of
[data-formats.md](data-formats.md) §3 and §4. They sit in `modern-iaf/data/db/drafts/`, which `iaf-sim db` does not
read, so nothing in `assets/` changes until the user approves them. Approving a record is one move and one edit
(data-formats.md §11).

The approved R-73 and R-27R carry the physical missile's motor in their motion, and the S-300 and Tor sites fire
their own 48N6E2 and 9M331, defined with the sites in `crates/iaf-ai/src/site.rs` from the figures below
(docs/real-weapons.md §2.1). The drafts hold chase-motion fields; a draft approved later takes the physical fields of
its site's missile.

Every figure in a record names its source (data-formats.md §1). The sources below are the records' own footnotes,
read on 2026-11-03.

### 7.1 Units

| unit (file) | role | class, type | key figures | sources | open | model source (§5) |
|---|---|---|---|---|---|---|
| MiG-29A 9.12 (`mig29a`, approved) | fighter | `fighter`, 1020 (ours; the 1998 MiG-29 keeps 180) | Mach 2.3, 18,000 m, +9 g, 700 km combat range; GSh-30-1 150 rounds; 2 R-27R + 4 R-73 | [^w-mig29] | N019 range; chaff / flare counts (60 held); the stations | in use: the FlightGear MiG-29 9-12 (GPL-3.0, shared/extra/models/mig29/) |
| Yak-130 (`yak130`, approved) | trainer, on patrol as a fighter | `fighter`, 1030 (ours) | Mach 0.93, 12,500 m, +8 g, 2,100 km range; 2 R-73; no gun, no radar | [^w-yak130] | chaff / flare counts (60 held); the R-73s' count (2, inferred); the stations | the FlightGear Yak-130 (GPL-3.0, shared/extra/models/yak130/) |
| F-14A (`f14a`) | interceptor | `fighter`, 1010 (ours) | Mach 2.34, 16,154 m, +7.5 g (all F-14D); M61A1 675 rounds; 4 AIM-54A | [^w-f14] | the F-14A (TF30) figures; AWG-9 range; range; Iran's AIM-54 stock; an own flight-model row; type 1010's place in the type-keyed tables (§7.4) | FlightGear "f-14b" (licence open); Sketchfab "Grumman F-14B Tomcat" (CC BY) |
| S-300PMU-2 TEL (`s300-tel`) | long-range SAM launcher | `radar_sam`, 310 | 3–200 km, 10 m–27 km; sensor 200 km held; four 48N6E2 | [^w-s300] | vehicle size (6 m held); missiles per TEL (4 inferred); the 30N6E2's range | Sketchfab "S-300 5P85 Launcher" (CC BY, a 9M83 to rework) |
| 30N6E2 (`s300-30n6e2`) | S-300 fire-control radar | `radar_sam`, 310 | I/J band, 6 targets; 200 km held | [^w-s300] | range; vehicle size | as the TEL; Commons "S-300PMU2" photos |
| 64N6E2 (`s300-64n6e2`) | S-300 search radar | `ground_radar`, −1 | — | [^w-s300] | range and band; vehicle size | Commons "S-300PMU2" photos |
| 3rd Khordad TELAR (`khordad3-telar`) | medium SAM launcher | `radar_sam`, 320 | 105 km, to 30 km; sensor 105 km held; three Ta'er-2B | [^w-3kh] | minimum range; X-band radar range; vehicle size | Sketchfab "Iranian Sevom Khordad SAM" (CC BY; 42manako: out until provenance is shown, §5) |
| Bashir (`khordad3-bashir`) | 3rd Khordad search radar | `ground_radar`, −1 | S band, 350 km | [^w-3kh] | vehicle size | own modelling (no source found) |
| Tor-M1 (`tor-m1`) | short SAM TELAR | `radar_sam`, 330 | 1.5–12 km, to 6 km; search 25 km; eight 9M331 | [^w-tor] | — | in use: Sketchfab "Tor-M1 SAM with 9M331 Missiles (Animated)", xFORTUNAx (CC BY 4.0); 42manako's "9K331 Tor-M1" stays out (§5) |
| Kub 2P25 / Fater-1 (`kub-2p25`) | medium SAM launcher | `radar_sam`, 320 | 4–24 km, 50–14,000 m; sensor 75 km (the 1S91's); three 3M9 | [^w-kub] | vehicle size (3.5 m held) | Sketchfab "2K12 Kub" (CC BY), "2T7 transloader" (CC BY; 42manako: out until provenance is shown, §5) |
| 1S91 (`kub-1s91`) | Kub radar | `radar_sam`, 320 | G/H band, 75 km | [^w-kub] | vehicle size | Sketchfab "1S91 Straight Flush radar" (CC BY; 42manako: out until provenance is shown, §5) |
| ZSU-23-4 (`zsu-23-4`) | AAA | `aaa`, 360 | 2.5 km, 1.5 km up; Ku band 20 km; 2,000 rounds | [^w-zsu] | reaction time; the rate of fire (no field) | Sketchfab "Lowpoly Zsu-23-4" (CC BY) |
| Misagh-2 team (`misagh-2-team`) | MANPADS | `ir_sam`, −1 | 6 km, to 5 km; sensor 10 km (inferred); one missile | [^w-misagh] | a sourced sensor range | none found; Commons "Misagh-2" photos |

### 7.2 Weapons

| weapon (file) | kind, generation | key figures | power / blast | sources | open | model source |
|---|---|---|---|---|---|---|
| 48N6E2 (`48n6e2`) | `radar_sam`, 4 | 1,900 m/s, 3–200 km, 10 m–27 km, 1,900 kg, 180 kg warhead; 3 s between launches | 400 / 31 m | [^w-s300] | reaction time; g limit; the speed's reliability | as the TEL |
| Ta'er-2B (`taer-2b`) | `radar_sam`, 5 (ours) | 105 km, to 30 km; the 9M317's Mach 4, 715 kg and 70 kg warhead held | 400 / 22 m held | [^w-3kh], [^w-taer2], [^w-buk] | speed, weight, warhead, reaction time, launch interval, g limit | as the TELAR |
| 9M331 (`9m331`) | `radar_sam`, 3 | 850 m/s, 1.5–12 km, 6,000 m, 30 g, 167 kg, 15 kg warhead; reaction 6.5 s | 400 / 13 m | [^w-tor] | launch interval | as the TELAR |
| 3M9 (`3m9`) | `radar_sam`, 1 | Mach 2.8, 4–24 km, 50–14,000 m, 599 kg, 59 kg warhead; reaction 25 s | 400 / 21 m | [^w-kub] | launch interval; g limit | as the TEL |
| Misagh-2 (`misagh-2`) | `ir_sam`, 4 | 850 m/s, 6 km, 5 km, 12.74 kg, 1.42 kg warhead | 250 / 6 m | [^w-misagh] | reaction time; g limit; whether the weight holds the tube | none |
| R-73 (`r-73`, approved) | `ir_missile`, 4 | Mach 2.5, 30 km, 105 kg, 7.4 kg warhead | 400 / 11 m | [^w-r73] | g limit | Sketchfab "R-73 Vympel" (CC BY) |
| R-27R (`r-27r`, approved) | `semi_radar_missile`, 3 | Mach 4.5 (uncited), 73 km, 253 kg, 39 kg warhead | 400 / 18 m | [^w-r27] | a cited speed; g limit | none found |
| AIM-54A (`aim-54a`) | `radar_missile`, 2 | Mach 4.3, 135 km, 454 kg, 60 kg warhead | 400 / 21 m | [^w-aim54] | g limit | none found |
| 23 mm (`23mm`) | `gun`, 1 | 975 m/s; fires within 2.5 km | 100 / 5 m | [^w-zsu] | the round's drag | — |
| 30 mm (`30mm`, approved) | `gun`, 2 | 860 m/s | 200 held / 5 m | [^w-gsh30] | a per-round damage figure | — |

### 7.3 The rules the drafts follow

These choices are ours (inferred); each record's `notes` repeats the one it uses.

- **Generation** keys a weapon's weapons.ibx section (`generation · 1000 + type`), and the compiler refuses two
  weapons on one section (data-formats.md §4). The drafts take the generation of their service year (weapons.ibx's
  3 = 1983–1995, 4 = from 1995) where that section is free. Three take another:
  - The R-73 (in service 1984) takes 4, since the AIM-9M holds 3570.
  - The Ta'er-2B takes 5 (ours), since the 48N6E2 holds 4630.
  - The guns take 1 (23 mm) and 2 (30 mm) beside the 20 mm's 0.
  A SAM's or gun's generation keys nothing else. The player's IR seeker reads a missile's generation (docs/weapons.md
  §5.1), so the R-73 would get generation 4's 70° cone if the player ever carried it.
- **Motion:** a = 120 m/s² (the AIM-9M record's) and β = a / the top speed. Every drafted missile holds `burn`, so
  `missile.rs` takes its launch zone from the distance the motion really travels, as with Weapon data Real
  (docs/real-weapons.md §2). The burn:
  - a SAM's gives a launch zone from rest equal to its published range, since a site fires from its pose at speed 0
    (docs/ai.md §14). The drafts test checks each zone within 2 % of `range_km`.
  - an air-to-air missile's flies its published range from 250 m/s before its flight ends 6 s after the burn
    (`missile.rs real_burn`, the AIM-9M's rule).
- **Reaction and launch interval:** weapons.ibx's `_reactionTime` and `_fireReleaseInterval` (the ground units'
  first shot and the time between shots, `combat.gd`), in a SAM's motion where a source gives one (the middle of a
  range). Where none does, the reader's defaults hold (10 s and 0.5 s), and the notes say "open".
- **Power:** 400, so one hit destroys a fighter of strength 300, as the AIM-9M. The Misagh-2 gets 250, so one hit
  damages and two destroy (a 1.42 kg warhead).
- **Blast edge** (`blast_m`): no lethal radius is published for these missiles. The edge is the AIM-9A / B's 9 m for a
  4.5 kg warhead[^ds-aim9] times the cube root of the warhead mass ratio (blast scaling).
- **Strength:** fighters 300 (our damage scale, data-formats.md §6). Every vehicle and radar is held at 300 too,
  until D2 calibrates the scale for ground units. The MANPADS team has 100 (one 20 mm hit).
- **Sensor reach:** the unit's `radar_km`, compiled into its Objects row, which the AI takes before the type code's
  range (docs/ai.md §14). A launcher holds its battery's radar reach: the 1S91's 75 km for the Kub; for the S-300 and
  the 3rd Khordad the radar's range is open and the missile's range is held.
- **Type codes:** the shared code keys the RWR symbol and the SPO-15 lamp on the type (docs/rwr.md). The drafts take
  the 1998 game's code of the closest system:
  - SA-5 310 for the S-300;
  - SA-6 320 for the Kub and the 3rd Khordad;
  - SA-8 330 for the Tor;
  - 360 for the ZSU;
  - −1 for the search radars and the MANPADS (no radar glyph).

  A battery's radars share its launchers' code. The HARM sensor and Extras "RWR: Real" find a class-8 radar by
  "RADAR" in its placed name (`harm.rs` `radar_class`, docs/rwr.md §7), so a mission names the 30N6E2 and 1S91
  sites with it and the launchers without it, so one battery shows one symbol.
- **What the records hold:** our own figures, from the sources above, and the 1998 game's type codes for the RWR
  symbol and the type-keyed tables (the licence rule above keeps every figure public).

### 7.4 What is left

- **The user's decision:** approve, change or drop each record (data-formats.md §11).
- **Open figures:** the list per record above, and §6's open list (every g limit, the 3rd Khordad
  missile's speed, the S-300's reaction time, the F-14A's TF30 figures, the AWG-9 and N019 ranges).
- **Not taken by any reader yet:** the rate of fire (no field: the ZSU's stays in `notes`), and the figures
  `range_km` … `warhead_kg` other than `radar_km`, which are checked for sources only.
- **Type 1010 (the F-14A):** the type-keyed tables have no row for it. An approved F-14A would have no RWR symbol
  (`cockpit.gd` `RWR_GLYPH`: aircraft 100–200), no SPO-15 lamp (`rwr.rs` `spo15_type`: 100–210), and no flight-model
  row, so it could not fly. Either it takes a 1998 code in 100–200 (the RWR would then show that jet's symbol) or
  these tables get a row for 1010 (open, the user decides).
- **Models:** the S-300 TEL, the Tor-M1 and the ZSU-23-4 drafts carry our models (`shared/extra/models/`,
  docs/credits.md); the other records' `model` is empty. The model sources are in §7.1 and §5, and the
  FlightGear licences are open.
- **Flight models:** the MiG-29A and the Yak-130 fly on their own 6-DoF data (`sixdof/jets.rs`, flight-model.md §9.21,
  §9.23); the F-14A needs
  its own flight model before a mission can fly it.
- **Missions:** the S-300, Tor, ZSU and shoulder-fired sites that missions place run on
  `crates/iaf-ai/src/site.rs`'s own figures (docs/ai.md §15); these records are not read. An approved record would serve
  the mission editor's red flights (`set_red_flight`).

[^w-2026war]: Wikipedia, "2026 Israeli–United States strikes on Iran", https://en.wikipedia.org/wiki/2026_Israeli%E2%80%93United_States_strikes_on_Iran (strikes began 28 February 2026).
[^ctp-0302]: Critical Threats, "Iran Update Evening Special Report: March 2, 2026", https://www.criticalthreats.org/analysis/iran-update-evening-special-report-march-2-2026 (over 200 air-defence systems targeted; air superiority over Tehran).
[^ctp-0303]: Critical Threats, "Iran Update Evening Special Report, March 3, 2026", https://www.criticalthreats.org/analysis/iran-update-evening-special-report-march-3-2026 (about 300 launchers destroyed, IDF assessment).
[^w-islamabad]: Wikipedia, "Islamabad Talks", https://en.wikipedia.org/wiki/Islamabad_Talks (11–12 April 2026, during the two-week ceasefire; no agreement).
[^w-leb2026]: Wikipedia, "Timeline of the 2026 Lebanon war", https://en.wikipedia.org/wiki/Timeline_of_the_2026_Lebanon_war (began 2 March 2026).
[^w-s300]: Wikipedia, "S-300 missile system", https://en.wikipedia.org/wiki/S-300_missile_system (PMU-2: 3–200 km, 0.01–27 km, 1,900 m/s, 30N6E2 I/J band 6 targets, 12 TELs, 3 s launch interval, comparison-table figures "less reliable", among them the missile mass and the 180 kg warhead; Iran: four batteries 2016, last three disabled October 2024).
[^deccan]: Deccan Herald, "Iran says it has replaced air defences damaged in war with Israel", https://www.deccanherald.com/world/iran-says-it-has-replaced-air-defences-damaged-in-war-with-israel-3639174 (July 2025, Defah Press).
[^janes-bavar]: Janes, "Iran claims to have integrated S-300 components with indigenous Bavar-373", https://www.janes.com/osint-insights/defence-news/weapons/iran-claims-to-have-integrated-s-300-components-with-indigenous-bavar-373.
[^w-bavar]: Wikipedia, "Bavar-373", https://en.wikipedia.org/wiki/Bavar-373 (phased-array radar on a ZAFAR truck; 200 targets tracked, Iranian claim; no range, speed or guidance figures).
[^w-3kh]: Wikipedia, "3rd Khordad", https://en.wikipedia.org/wiki/3rd_Khordad (IRGC; TELAR X-band, Bashir S-band 350 km; Ta'er-2B 50–105 km, 25–30 km altitude; 3 per TELAR; 4 targets, 2 missiles each; struck June 2025 and 28 February 2026).
[^rfarda-kh15]: Radio Farda, "Iran showcases new surface-to-air missiles", https://en.radiofarda.com/a/iran-showcases-new-surface-to-air-missiles/29989861.html (Sayyad-3 120 km, Sayyad-2 75 km, citing Tasnim).
[^janes-kh15]: Janes, "Iran unveils new SAM system", https://www.janes.com/defence-news/news-detail/iran-unveils-new-sam-system (15th Khordad: detection 150 km, tracking about 120 km).
[^csis-kh15]: CSIS Missile Threat, "Iran Displays New Khordad 15 Missile Defense System", https://missilethreat.csis.org/iran-displays-new-khordad-15-missile-defense-system/ (up to 75 km against aircraft).
[^gs-kh15]: GlobalSecurity, "Iran Unveils New Air Defence System Capable of Intercepting 6 Targets at Once", https://www.globalsecurity.org/wmd/library/news/iran/2019/iran-190609-sputnik01.htm.
[^w-buk]: Wikipedia, "Buk missile system", https://en.wikipedia.org/wiki/Buk_missile_system (M2E 9M317: 45 km, 15 m–25 km, Mach 4, 715 kg, 70 kg warhead, 24 g, SARH, 4 targets, 5 s; 9S18M1-3 160 km; Iran's Ra'ad under "Copies"; Syrian use 2018–2021).
[^w-kub]: Wikipedia, "2K12 Kub", https://en.wikipedia.org/wiki/2K12_Kub (1S91 G/H band 75 km; 3M9 24 km, 0.1–14 km (50–14,000 m), Mach 2.8, 599 kg, 59 kg warhead, command + SARH; 3 per TEL; 22–28 s; Fater-1 upgrade in Houthi service).
[^w-osa]: Wikipedia, "9K33 Osa", https://en.wikipedia.org/wiki/9K33_Osa (9M33M3 15 km, 12 km, 1,020 m/s, radio CLOS, 6 per TELAR, 26 s; the article's radar bands conflict).
[^w-tor]: Wikipedia, "Tor missile system", https://en.wikipedia.org/wiki/Tor_missile_system (TELAR 7.5 m; F-band 25 km, G/H-band 20 km; 12 km, 6 km, 850 m/s, 30 g, 9M331 167 kg, 15 kg warhead, radio command; M1 2 targets 4 missiles, 8 ready; 5–8 s; Iran 29, IISS 2025).
[^w-pantsir]: Wikipedia, "Pantsir missile system", https://en.wikipedia.org/wiki/Pantsir_missile_system (S1 radars, 57E6 18 km, 15 km, 1,300 m/s, command guidance, 4–6 s; Syria 36 until December 2024).
[^w-zsu]: Wikipedia, "ZSU-23-4 Shilka", https://en.wikipedia.org/wiki/ZSU-23-4_Shilka (6.535 m; RPK-2 Ku band 20 km; 2,000 rounds, 3,400–4,000 rounds/min; 970–980 m/s; ranges; Iran about 100 in 2024).
[^w-misagh]: Wikipedia, "Misagh-2", https://en.wikipedia.org/wiki/Misagh-2 (6 km, 5 km, 850 m/s, IR fire and forget, 12.74 kg, 1.42 kg HE warhead; operators Iran, Syria, Houthis, Libya, Russia).
[^w-358]: Wikipedia, "358 missile", https://en.wikipedia.org/wiki/358_missile (operators Houthis, Hezbollah, Islamic Resistance in Iraq, IRGC; booster + turbojet; imaging IR or optical seeker; no performance figures).
[^aero-iriaf]: AeroCorner, "Iran's Air Force in 2026: Every Aircraft It Still Flies", 16 September 2026, https://aerocorner.com/blog/iran-air-force/ (fleet estimates and documented 2026 losses; Su-35 status; MiG-29 with R-27R and R-73; F-14 with AIM-54).
[^twz-f14]: The War Zone, "Iranian F-14 Tomcats Meet Their Doom In Israeli Airstrikes", https://www.twz.com/air/iranian-f-14-tomcats-meet-their-doom-in-israeli-airstrikes (at least two, possibly three destroyed at Isfahan in satellite images).
[^toi-boats]: The Times of Israel, "Report: Majority of small vessels used by IRGC to man Strait of Hormuz still operational after weeks of war", https://www.timesofisrael.com/liveblog_entry/report-majority-of-small-vessels-used-by-irgc-to-man-strait-of-hormuz-still-operational-after-weeks-of-war/.
[^newarab-hermes]: The New Arab, "Hezbollah downs Israeli drone over southern Lebanon", https://www.newarab.com/news/hezbollah-downs-israeli-drone-over-southern-lebanon.
[^nk-hzb]: NewKerala, "Israeli military says Hezbollah launches surface-to-air missiles at air force aircraft", https://www.newkerala.com/news/a/israeli-military-says-hezbollah-launches-surface-to-air-missiles-air-468.htm (June 2026; no damage).
[^w-hzb-eq]: Wikipedia, "List of military equipment of Hezbollah", https://en.wikipedia.org/wiki/List_of_military_equipment_of_Hezbollah (ZU-23-2, S-60, ZSU-23-4, Strela-2 "probable stockpile"; the list is marked incomplete).
[^air-syria]: News On AIR, "Destroyed over 90% of Syria's surface-to-air missile systems: Israel", https://newsonair.gov.in/destroyed-over-90-of-syrias-surface-to-air-missile-systems-israel (December 2024, IDF figure).
[^w-sadf]: Wikipedia, "Syrian Air Defence Force", https://en.wikipedia.org/wiki/Syrian_Air_Defence_Force.
[^tdn-mig29]: The Defense News, "Russia Begins Rebuilding Syrian Armed Forces With Two MiG-29 Deliveries to Syrian Air Force", https://www.thedefensenews.com/Russia-Begins-Rebuilding-Syrian-Armed-Forces-With-Two-MiG-29-Deliveries-to-Syrian-Air-Force/ (16 May 2026; no second source found).
[^et-su22]: The EurAsian Times, "Syrian Su-22 jets fly again", https://www.eurasiantimes.com/syrian-su-22-jets-fly-again-after-historic-2017-shootdown-by-us-navys-f-a-18e-super-hornet/ (August 2026).
[^twz-houthi]: The War Zone, "What Air Defenses Do The Houthis In Yemen Actually Have?", 23 April 2025, https://www.twz.com/news-features/what-air-defenses-do-the-houthis-in-yemen-actually-have (Barq, Saqr, Fater-1, Thaqib-1/2/3, SA-6, SA-2; 358 passive IR with GPS-aided inertial navigation).
[^militarnyi-mq9]: Militarnyi, "Houthis shoot down American MQ-9 Reaper drone", https://militarnyi.com/en/news/houthis-shoot-down-american-mq-9-reaper-drone/.
[^nbc-hodeidah]: NBC News, "Israel shoots down a missile fired from Yemen hours after a deadly Israeli strike on Houthi rebels", https://www.nbcnews.com/news/world/israel-shoots-down-missile-fired-from-yemen-rcna162905 (Hodeidah, July 2024, F-15 and F-35).
[^almonitor-sanaa]: Al-Monitor, "Israel strikes Yemeni capital Sanaa", https://www.al-monitor.com/originals/2025/08/israel-strikes-yemeni-capital-sanaa (August 2025).
[^lwj-strela]: Long War Journal, "Number of Gaza terror groups possess Strela 2 MANPADS", https://www.longwarjournal.org/archives/2013/09/number_of_gaza_terro.php.
[^seznam-misagh]: Seznam Zprávy, "Hamas v protivzdušné obraně využívá íránské zbraně", https://seznamzpravy.cz/clanek/zahranicni-video-hamas-v-protivzdusne-obrane-vyuziva-iranske-zbrane-238219 (Misagh-1 in a video; undated in the search result).
[^newarab-tunnels]: The New Arab, "Israel says it killed 40 Hamas fighters trapped in tunnels under Gaza's Rafah", https://www.newarab.com/news/israel-says-it-killed-40-hamas-fighters-trapped-under-gaza.
[^wi-kh]: The Washington Institute, "Kataib Hezbollah Leads Drone Warfare Inside Iraq", https://www.washingtoninstitute.org/policy-analysis/kataib-hezbollah-leads-drone-warfare-inside-iraq.
[^jp-jordan]: The Jewish Press, "Jordan intercepts armed drone fired at Israel by Iran-backed Iraqi militia", https://jewishpress.com/jordan-intercepts-armed-drone-fired-at-israel-by-iran-backed-iraqi-militia/ (October 2026).
[^olj-launchers]: L'Orient Today, "Israel says it struck Hezbollah launchers in Lebanon", https://today.lorientlejour.com/article/1499675/israel-says-it-struck-hezbollah-launchers-in-lebanon.html.
[^w-mig29]: Wikipedia, "Mikoyan MiG-29", https://en.wikipedia.org/wiki/Mikoyan_MiG-29 (span 11.36 m, Mach 2.3+, 18,000 m, +9 g, 330 m/s, N019, GSh-30-1 150 rounds, 700–900 km combat range with 2 R-27 and 4 R-73).
[^w-f14]: Wikipedia, "Grumman F-14 Tomcat", https://en.wikipedia.org/wiki/Grumman_F-14_Tomcat (F-14D specifications: Mach 2.34 at 40,000 ft, Mach 1.2 at sea level, +7.5 g, 53,000 ft, 932 km escort range, span 19.54 m unswept, M61A1 675 rounds; Iran: 10 operational before the 2026 war, per Tom Cooper).
[^w-r73]: Wikipedia, "R-73 (missile)", https://en.wikipedia.org/wiki/R-73_(missile) (30 km, Mach 2.5, cooled IR, ±40° / ±45° (E), 105 kg, 7.4 kg warhead; Iran an operator, F-14 a launch platform).
[^w-r27]: Wikipedia, "R-27 (air-to-air missile)", https://en.wikipedia.org/wiki/R-27_(air-to-air_missile) (R-27R 73 km SARH, launch < 5 g; R-27T 40 / 63 km IR, 0–7 g; 253 kg, 39 kg warhead; Mach 4.5–5.8 "citation needed"; Iran R-27T and R-27R).
[^w-aim54]: Wikipedia, "AIM-54 Phoenix", https://en.wikipedia.org/wiki/AIM-54_Phoenix (A/B 135 km, Mach 4.3, 443 kg (1,000–1,040 lb), 133 lb warhead; SARH midcourse, active from about 18 km; Iran 274 delivered, under 50 operational 1987).
[^w-fakour]: Wikipedia, "Fakour-90", https://en.wikipedia.org/wiki/Fakour-90 (150 km, Mach 5, inertial + data link + ARH, 450 kg; F-14 only in service; Iranian figures).
[^c-milru]: Wikimedia Commons, "Template:Mil.ru", https://commons.wikimedia.org/wiki/Template:Mil.ru (CC BY 4.0).
[^tasnim]: Tasnim News Agency, "About us", https://tasnimnews.ir/en/about (all content CC BY 4.0; one Commons note says images without a photographer's watermark may fall outside it).
[^fg-addon]: FlightGear wiki, "FGAddon", https://wiki.flightgear.org/FGAddon (policy changed from GPLv2-only to GPLv2+ in August 2015).
[^fg-mig29]: FlightGear FGAddon, "Mig-29" README.txt and COPYING.txt, https://sourceforge.net/p/flightgear/fgaddon/HEAD/tree/trunk/Aircraft/Mig-29/ ("distributed under the GNU GENERAL PUBLIC LICENSE Version 2"; 9.12 Fulcrum-A; public information only).
[^fg-f14wiki]: FlightGear wiki, "Grumman F-14 Tomcat", https://wiki.flightgear.org/F-14 (GPLv2+, JSBSim, variants f-14a, f-14b, f-14bs).
[^fg-f14]: FlightGear FGAddon, "f-14b" README.md, https://sourceforge.net/p/flightgear/fgaddon/HEAD/tree/trunk/Aircraft/f-14b/ ("This aircraft is released for use with FlightGear Flight Simulator. Copyright (C) 2014-2026 Richard Harrison and contributors").
[^fg-f4]: FlightGear FGAddon, "McDonnell-F-4-Phantom" COPYING, https://sourceforge.net/p/flightgear/fgaddon/HEAD/tree/trunk/Aircraft/McDonnell-F-4-Phantom/ (GPL version 2 text; YASim; status Alpha).
[^sf-s300]: Sketchfab, "S-300 5P85 Launcher with 9M83 Missiles", https://sketchfab.com/3d-models/none-da2204450fda471a949e4100e62e14a4 (CC Attribution).
[^sf-3kh]: Sketchfab, "Iranian Sevom Khordad SAM", https://sketchfab.com/3d-models/none-ca18f97aeb6a4aaf992a973d513de306 (CC Attribution).
[^sf-tor]: Sketchfab, "9K331 Tor-M1", https://sketchfab.com/3d-models/none-3098265903054ae8b8bdc1536835c3db (CC Attribution).
[^sf-kub]: Sketchfab, "1S91 'Straight Flush' radar", https://sketchfab.com/3d-models/none-5459981a38604808ae4b8ab6aa586e89, and "2T7 transloader for 2K12 Kub", https://sketchfab.com/3d-models/none-31f1cb3da176406a86d9cf473fcfc23e (CC Attribution).
[^sf-kub2]: Sketchfab, "2K12 Kub", https://sketchfab.com/3d-models/none-4e2e8506c9e546b3b7da1554db8185bc (CC Attribution).
[^sf-zsu]: Sketchfab, "Lowpoly Zsu-23-4", https://sketchfab.com/3d-models/none-53bea8003bfc4a80b429d4f1f5d9206c (CC Attribution).
[^sf-mig29]: Sketchfab, "Mig 29 (9-13)", https://sketchfab.com/3d-models/none-2c8a8f454fa04a8b914aa9a227f67bbe (CC Attribution; the 9.13 is the humped-back 9.12 successor, inferred close enough for an Iranian 9.12).
[^sf-f14]: Sketchfab, "Grumman F-14B Tomcat", https://sketchfab.com/3d-models/none-50285312fae748b3811b9cb7804cab29 (CC Attribution).
[^sf-r73]: Sketchfab, "R-73 Vympel", https://sketchfab.com/3d-models/none-84000c961dd64dc0b4ff276dbe5b134b (CC Attribution).
[^c-s300]: Wikimedia Commons, "Category:S-300PMU2", https://commons.wikimedia.org/wiki/Category:S-300PMU2.
[^c-kub]: Wikimedia Commons, "Category:2K12 Kub", https://commons.wikimedia.org/wiki/Category:2K12_Kub.
[^c-misagh]: Wikimedia Commons, "Category:Misagh-2", https://commons.wikimedia.org/wiki/Category:Misagh-2.
[^c-zsu]: Wikimedia Commons, "Category:ZSU-23-4 Shilka", https://commons.wikimedia.org/wiki/Category:ZSU-23-4_Shilka.
[^c-mig29]: Wikimedia Commons, "Category:MiG-29 (9.12) in Iranian service", https://commons.wikimedia.org/wiki/Category:MiG-29_(9.12)_in_Iranian_service.
[^c-f4]: Wikimedia Commons, "Category:F-4 Phantom II in service with Iran", https://commons.wikimedia.org/wiki/Category:F-4_Phantom_II_in_service_with_Iran.
[^c-aim54]: Wikimedia Commons, "Category:AIM-54 Phoenix in Iranian service", https://commons.wikimedia.org/wiki/Category:AIM-54_Phoenix_in_Iranian_service, and "Category:Fakour-90", https://commons.wikimedia.org/wiki/Category:Fakour-90.
[^w-yak130]: Wikipedia, "Yakovlev Yak-130", https://en.wikipedia.org/wiki/Yakovlev_Yak-130 (span 9.84 m, 1,060 km/h, Mach 0.93, 12,500 m, +8 / −3 g, range 2,100 km; the R-73; the gun a pod; the radar only on the Yak-130M; read 2026-12-10).
[^w-taer2]: Wikipedia, "Taer 2", https://en.wikipedia.org/wiki/Taer_2 (50 km, ceiling 25–27 km, citing Deagel).
[^w-gsh30]: Wikipedia, "Gryazev-Shipunov GSh-30-1", https://en.wikipedia.org/wiki/Gryazev-Shipunov_GSh-30-1 (860 m/s).
[^ds-aim9]: designation-systems.net, "Raytheon AIM-9 Sidewinder", https://www.designation-systems.net/dusrm/m-9.html (AIM-9A / B effective kill radius about 9 m).
