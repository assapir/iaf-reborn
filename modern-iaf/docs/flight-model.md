# Modern IAF flight model

**Terms:** FM = flight model; FM-0 = this step: our own data in the 1998 model's file formats, read by today's
`crates/iaf-flight`; 6-DoF = the own six-degrees-of-freedom model (item C2, §9); AB = afterburner; CD0 = drag
coefficient at zero lift; CL = lift coefficient; K = lift-dependent drag factor (CD = CD0 + K·CL²); α = angle of
attack; lef = the F-16's leading-edge flap; REAL row = a jet's row of public figures in
`crates/iaf-flight/src/data_set.rs`; "inferred" = our own reasoning; "open" = a figure still to find; "model constant" = a
gain of the 1998 model's own channels, the loader's built-in value.

The sim's jets fly the own 6-DoF (§9) on the data `iaf-sim fm` writes (§1–§4). FM-0 is item C1 of
[plan.md](plan.md). It gives the sim's four jets flight data made from NASA TP-1538[^tp1538] and
from the public figures already collected for the game's Real data set. The original game keeps its own data and
behaviour.

```sh
cargo run --release -p iaf-setup --bin iaf-sim -- fm    # writes assets/converted/own/resource/md/{bd.ibx,f16.dat,f15.dat}
IAF_INSTALL=$PWD/assets/converted/own cargo test --release -p iaf-flight --test validation -- --nocapture
IAF_JET=F-16I IAF_INSTALL=$PWD/assets/converted/own cargo test --release -p iaf-flight --test validation -- --nocapture
```

## 1. How the sim's jets get their data

`iaf-sim fm` (`crates/iaf-tools/src/sim_fm0.rs`; the setup step `sim-fm`, and part of `iaf-sim all`) writes a
`bd.ibx` with two sections and one envelope file each, in the formats of
[docs/flight-model.md](../../docs/flight-model.md) §1 and §3. `iaf_flight::load` reads them unchanged. The file sets
every key the loader reads, each with its source as a comment.

Its arithmetic is Python's (compensated sums, rounding ties to even); the files' comments name `iaf-sim fm`. The test
`sim_fm0::tests::output_matches_fixture` holds the SHA-256 of the output.

| sim jet | flies as (type, `data_set::TYPES`) | own section | on top: REAL row |
|---|---|---|---|
| F-16D Barak | `F-16` | `[F-16]` (`f16.dat`) | "F-16" (F-16D Block 30/40, F110-GE-100) with the Real data set |
| F-16I Sufa | `F-16I` (an F-16 with Extras "F-16 version" = Sufa) | `[F-16]` | "F-16I", always |
| F-35I Adir | `F-35I` | `[F-16]` | "F-35I", always: derived from the F-16 set and its published performance |
| F-15I Ra'am | `F-15I` (an F-15 with "F-15 version" = Ra'am) | `[F-15]` (`f15.dat`) | "F-15I", always |

`[F-16]` is the F-16D Block 40 (the Barak) with TP-1538's aerodynamics. `[F-15]` is the F-15I with the F-15E's
figures. A REAL row replaces the fields it sets (weights, thrust level, fuel flow, CD0, wave drag, roll, g limits,
stall floor, ceiling, nose-wheel steering; [docs/real-aircraft.md](../../docs/real-aircraft.md) §2) and keeps the
section's other keys.

The game reads `<own_dir()>/resource/md`: `converted/own/resource/md` in the sim (item A1). The player's jet picks its
type by its bdb type code on the own `bd.ibx` (`Settings.fm_section`, `iaf_flight::fm_name_in`: 100 the F-16, 110 the
F-15, 1000 the F-35I), then the F-16 / F-15 switches the Sufa or the Ra'am, as in the table above. A code whose
section the own `bd.ibx` lacks (the 1998 jets) flies as the F-16, with a warning.

## 2. What TP-1538 gives

TP-1538 (Nguyen et al., NASA Langley, 1979) is a piloted simulator study of the F-16 at high α. Its tables come from
low-speed wind-tunnel tests of F-16 models. Used here:

| table | what FM-0 takes |
|---|---|
| I, mass and dimensions | span 30 ft (9.144 m), wing area 300 ft² (27.87 m²) |
| III, `CX(α, β, δh = 0°)` and `CZ(α, β, δh = 0°)` | lift and drag with the lef down (25°), at β = 0: CL at the α limit |
| III, `CX,lef(α, β)` and `CZ,lef(α, β)` | lift and drag with the lef up (0°), at β = 0: the cruise drag polar |
| III, `ΔCX,sb(α)` | the speed brake's drag (60°) |
| VI, thrust values | idle, military and maximum installed thrust, Mach 0.2–1.0, sea level to 50,000 ft |
| text and appendix A | the α limiter at 25°; control system A commands up to 308 deg/s of roll |
| appendix C | buffet from α ≈ 15° |

Appendix B weights the lef increment by `(1 − δlef / 25)`: so the base tables are the flap fully down, and the
`,lef` tables are the flap up. The values used (β = 0):

| α | CX lef up | CZ lef up | CX lef down | CZ lef down |
|---|---|---|---|---|
| −10° | | | −0.09820 | 0.69200 |
| 0° | −0.02020 | −0.10000 | −0.04890 | −0.02500 |
| 5° | −0.00330 | −0.42800 | −0.00660 | −0.36700 |
| 10° | 0.00990 | −0.77400 | 0.04900 | −0.75000 |
| 15° | | | 0.10720 | −1.11200 |
| 25° | | | 0.13000 | −1.65800 |

Table VI, maximum thrust (lbf; idle and military in `sim_fm0.rs`):

| Mach | SL | 10,000 ft | 20,000 ft | 30,000 ft | 40,000 ft | 50,000 ft |
|---|---|---|---|---|---|---|
| 0.2 | 21,420 | 15,700 | 11,225 | 7,323 | 4,435 | 2,600 |
| 0.4 | 22,700 | 16,860 | 12,250 | 8,154 | 5,000 | 2,835 |
| 0.6 | 24,240 | 18,910 | 13,760 | 9,285 | 5,700 | 3,215 |
| 0.8 | 26,070 | 21,075 | 15,975 | 11,115 | 6,860 | 3,950 |
| 1.0 | 28,886 | 23,319 | 18,300 | 13,484 | 8,642 | 5,057 |

## 3. How the numbers are made

**Lift and drag** (CL = CX·sin α − CZ·cos α, CD = −CX·cos α − CZ·sin α):
* CL at the α limit, lef down: 1.558 at 25°. At −10°: −0.664 (the negative limit: inferred, open). At 15° (buffet
  onset): 1.102, so `StartVibsG` = 1.558 / 1.102 = 1.41: the shake starts when less than 1.41 g is left.
* The model's drag is CD0 + K·CL² with K = 1 / (π·b²/S·0.85) = 0.125 from the span and area. CD0 = 0.0184: the mean
  of CD − K·CL² at α 0° and 5°, lef up. The fit at 10°: model 0.091, TP-1538 0.125 (the model's K is too low at
  high CL; the 6-DoF uses the tables).
* The F-15I: CL 1.205 from the F-15E's power-off stall, 155 KCAS at 59,665 lb, flaps up (TO 1F-15E-1[^to-f15e], the F-15I
  REAL row). CD0 0.042 is the F-15I REAL row's (a value fitted to top speed; an F-15 drag polar is open).

**Thrust.** The model's table has four corners: Mach 0 and 1.2, sea level and 20 km, linear in both. Each corner
holds two values, "0" and "1"; the throttle's k picks a point on the line between them: idle k = 0.05, military
k = 0.6, full AB k = 1 ([docs/flight-model.md](../../docs/flight-model.md) §4.1). TP-1538's maximum and military
tables are fitted to it in two steps:
1. the sea-level corners by least squares on the sea-level row (2 % worst, so take-off and climb follow TP-1538);
2. the 20 km corners by least squares of the relative error over 10,000–50,000 ft, each at least zero.

Without the bound the fit puts the 20 km corners below zero (a line through sea level and 50,000 ft crosses zero
before 20 km), and above ~55,000 ft full AB would give less than idle, then negative thrust. With the bound all four
20 km values are zero: thrust falls linearly to zero at 20 km (65,600 ft), and full AB ≥ military ≥ idle everywhere.
The price is too much thrust aloft:

| altitude | SL | 10,000 ft | 20,000 ft | 30,000 ft | 40,000 ft | 50,000 ft |
|---|---|---|---|---|---|---|
| max thrust, worst error | +2 % | +15 % | +30 % | +56 % | +85 % | +92 % |
| military thrust, worst error | +2 % | +19 % | +41 % | +73 % | +103 % | +118 % |

The worst errors are at Mach 0.2–0.4; at Mach 1.0 they are smaller (40,000 ft: max +28 %, military +23 %). The fitted shape is scaled
so the sea-level static corner is the engine's published rating (the F-16D: 29,000 lbf with AB, military 0.59 of it,
the F110-GE-100 in docs/real-aircraft.md §2; the F-15I: 2 × 29,160 / 2 × 17,800 lbf, the F100-PW-229). The F-15I
uses the F-16's (F100-class) shape (inferred).

The "0" value serves both idle (k = 0.05) and military (k = 0.6): at each corner it is the least-squares value of the
two settings (idle from TP-1538's idle table, scaled like maximum). At 20 km idle is held at zero with the others.
The remaining errors at sea level, F-16D (TP-1538 × the same scales):

| F-16D at sea level, lbf | Mach 0 | 0.2 | 0.4 | 0.6 | 0.8 | 1.0 |
|---|---|---|---|---|---|---|
| idle, model | +2,741 | +621 | −1,499 | −3,619 | −5,739 | −7,859 |
| idle, TP-1538 | | +960 | +91 | −1,543 | −4,084 | −5,445 |
| military, model | 17,943 | 18,654 | 19,364 | 20,074 | 20,784 | 21,494 |
| military, TP-1538 | 17,110 (the rating) | 16,605 | 16,513 | 16,552 | 16,225 | 15,295 |

Military is 5 % high standing still, 12 % at Mach 0.2, 21 % at Mach 0.6 and 41 % at Mach 1.0, and rises with Mach
where TP-1538's falls a little. Idle is close at take-off and approach speeds (about +100 lbf at 165 kt against
TP-1538's +700) and up to 2,400 lbf too low at Mach 0.6–1.0. The model's two values per corner cannot hold idle,
military and maximum all three; C2's engine model replaces the table.

**Tested and dropped (2026-11-02): military exact at every corner.** The "0" value set from military and maximum
alone ("0" = (military − 0.6 · max) / 0.4) makes military follow TP-1538 exactly, and leaves idle far too low:

| F-16D idle at sea level, lbf | Mach 0.2 | 0.6 | 1.0 | 165 kt |
|---|---|---|---|---|
| exact-military fit | −3,736 | −12,729 | −21,723 | about −4,900 |
| TP-1538 | +960 | −1,543 | −5,445 | about +700 |

Idle then brakes the jet in flight, which the MVP's start-up, take-off and landing missions feel (an idle approach
loses speed fast). The joint fit's transonic military error matters only above the MVP's speeds and waits for C2. So
the joint fit stays; this fit is not to be retried.

**Envelope** (minimum speed per g and altitude, `f16.dat` / `f15.dat`): Vmin = √(2·g·W / (ρ·S·CL)), with W = empty +
internal fuel (24,900 lb; the F-15I 59,665 lb) and ρ from the model's atmosphere ([docs/flight-model.md](../../docs/flight-model.md)
§2); a row every 5,000 ft. Each g's ceiling is the highest altitude where full-AB thrust equals the drag at that g,
found by bisection over altitude, searched over Mach ≤ 1.0 (TP-1538's thrust range). The g = 0 row holds the 0.1 g speed, because the format needs
rising speeds (inferred), and a ceiling of 65,000 ft (the model's 20 km top).

| g | −3 | −2 | −1 | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| F-16 ceiling, ft | 33,500 | 41,900 | 56,400 | 65,000 | 60,800 | 53,400 | 46,300 | 40,100 | 34,700 | 29,800 | 25,300 | 21,100 | 17,200 |
| F-15I ceiling, ft | | 33,100 | 47,500 | 65,000 | 58,500 | 49,400 | 41,200 | 34,100 | 27,700 | 21,700 | 16,100 | 10,600 | |

The REAL rows then move the 1 g ceiling to the published service ceiling (50,000 / 60,000 ft) and set a stall floor.

## 4. Every key, with its source

Both sections; `sim_fm0.rs` writes the same list with the source beside each value.

| key | `[F-16]` | `[F-15]` | source |
|---|---|---|---|
| EmptyWeight | 19,100 lb | 37,000 lb | REAL rows: F-16D[^aeroweb]; F-15E with CFTs[^to-f15e] |
| MaxWeight | 42,300 lb | 81,000 lb | Block 50/52[^f16net-b50]; the Block 40 shares it (inferred). F-15E[^to-f15e] |
| FuelWeight | 5,800 lb | 22,665 lb | REAL rows: F-16D 870.4 US gal[^f16net-fuel]; F-15E 12,915 + 2 × 4,875 lb[^to-f15e] |
| FuelFlowAtMaxThrust | 16.5 lb/s | 31.42 lb/s | REAL rows (F-15I: TSFC 1.94, inferred) |
| WingArea | 300 ft² | 608 ft² | TP-1538 table I; Wikipedia F-15E[^wp-f15e] |
| WingSpan | 30 ft | 42.8 ft | TP-1538 table I; USAF F-15E fact sheet[^usaf-f15e] |
| MaxRollRate | 308 deg/s | 200 deg/s | TP-1538 control system A; F-15: inferred (the middle of the 180–220 in docs/real-aircraft.md; open) |
| RollAccel, StopAccel | 900 deg/s² | 670 deg/s² | REAL F-16 row (FLCS time constant ~0.3 s); F-15: inferred, the same 0.3 s |
| MaxG, MinG | +9 / −3 | +8.1 / −2.0 | +9: the USAF F-16 fact sheet[^usaf-f16]; −3: inferred (open). F-15E with CFTs, OWS off, fig. 5-7[^to-f15e] |
| PlaneDragIndex | 184 | 420 | TP-1538 (§3); REAL F-15I row (fitted) |
| SpeedBrakesDragIndex | 358 | 358 | TP-1538 ΔCX,sb at α 5°, 60°; the F-15 takes the F-16's (inferred) |
| LandingGearDragIndex | 200 | 200 | inferred: ΔCD 0.02 (open) |
| FlapsDragIndex | 150 | 150 | inferred: ΔCD 0.015 (open) |
| FlapsLiftCoef | 0.1 | 0.1 | inferred: +10 % lift (open) |
| LandingHookDragIndex | 10 | 10 | inferred: ΔCD 0.001 |
| WheelsBrakeDragIndex | 4,000 | 4,000 | inferred: braking friction 0.4 on a dry runway |
| MaxPosAlpha | 25° | 25° | TP-1538 α limiter; the F-15 takes it (inferred) |
| LimitAlphaVisual | 15° | 15° | model constant: the shown α's limit (below) |
| MaxNegAlpha | −10° | −10° | inferred (open) |
| StartVibsG | 1.41 | 1.41 | TP-1538 buffet onset (§3); the F-15 takes it (inferred) |
| OverGThresh | 8.5 | 7.6 | inferred: Betty's "over G" 0.5 g before the limit (the call needs g above it, and g stops at MaxG) |
| HasAfterBurner, UseFlightLimits | 1 | 1 | facts |
| Thrust…0 / Thrust…1 (8 keys) | §3 | §3 | TP-1538 table VI, scaled to the ratings |
| MaxBeta 10, BetaRate 10, G_Rate 5, G_RateForAoa 1, MaxAlphaRate 2.5, AlphaStopAccel 0.1, AlphaStartAccel 0.5, AlphaK 8, AlphaBeta 0.1, RudderK 5, RudderBeta 0, RudderStartAccel 0.5, RudderStopAccel 0.5, StartMoveStickCenterG 2, MapCenterStick 0 | | | model constants: the loader's built-in values (`crates/iaf-flight/src/params.rs`), written out. The real g onset rate and maximum sideslip are open |

**LimitAlphaVisual.** The α the model shows (nose attitude) is clamped to min(MaxPosAlpha, LimitAlphaVisual); lift
comes from the commanded g either way. In the Sufa's validation turn (420 kt, 10,000 ft, 6.3 g) α reads 14.8° with 15
and 24.5° with 25; TP-1538's lift curve puts that point at about 21° (CL ≈ 1.40, inferred). The loader's 15 is kept;
raising it is open (§8).

**Inferred figures, all in one list:** MinG −3 (F-16); the Block 40's 42,300 lb; the F-15's roll rate 200 deg/s and
roll acceleration 670 deg/s²; the F-15's speed brake, α limit, buffet ratio and thrust shape from the F-16; gear,
flap, flap-lift, hook and wheel-brake values; MaxNegAlpha −10°; OverGThresh 0.5 g below the limit; the g = 0 envelope row
and its 65,000 ft ceiling; the F-15I's negative CL (TP-1538's ratio); the F-35I's whole airframe from the F-16
section under its REAL row.

## 5. Validation results

`IAF_INSTALL=$PWD/assets/converted/own cargo test --release -p iaf-flight --test validation` (2026-11-02). The test
measures each jet against the public ranges in `crates/iaf-flight/tests/validation.rs`; "ok" is inside, "close"
within 10 %, "OFF" further. The F-16 rows' reference is the F-16C Block 30/40, so the D's smaller fuel tank reads
OFF there.

**F-16D Barak, the own `[F-16]` alone (Original data set)**

| test | FM-0 | public figure | verdict |
|---|---|---|---|
| empty weight | 19,100 lb | ~19,000 lb | ok |
| internal fuel | 5,800 lb | ~7,000 lb (the F-16C) | OFF |
| thrust SL static, military / full AB | 17,943 / 29,000 lbf | ~17,000 / 28,900 lbf (F110-GE-100) | close / ok |
| 1 g stall speed, SL | 125 kt | ~120–130 kt | ok |
| 1 g ceiling (envelope) | 60,800 ft | above 50,000 ft | OFF |
| max roll rate | 308 deg/s | 180–240 deg/s (docs/real-aircraft.md §8.2) | OFF |
| max level speed, SL / 40,000 ft | Mach 2.34 / Mach 3.41 | Mach 1.2 / Mach 2.0 | OFF / OFF |
| roll 0→90° | 0.52 s | ≤1.0 s (MIL-STD-1797 Level 1)[^tp-f16xl] | ok |
| instantaneous turn, 420 kt, 10,000 ft | 24.6 deg/s at 9.0 g | ~20–26 deg/s at 9 g | ok |
| climb (Ps), SL, 350 kt, full AB | 49,408 ft/min | ~50,000 ft/min | ok |
| fuel flow military / full AB | 10,989 / 59,399 lb/h | 9,000–12,000 / 50,000–65,000 lb/h | ok / ok |

**F-16D Barak with its REAL row (the sim's Barak with real data)**

| test | FM-0 | public figure | verdict |
|---|---|---|---|
| thrust SL static, military / full AB | 17,941 / 28,996 lbf | ~17,000 / 28,900 lbf | close / ok |
| 1 g stall speed / ceiling | 125 kt / 50,000 ft | ~120–130 kt / above 50,000 ft | ok / ok |
| max roll rate, roll 0→90° | 240 deg/s, 0.63 s | 180–240 deg/s (§8.2 of docs/real-aircraft.md), ≤1.0 s (MIL-STD-1797 Level 1)[^tp-f16xl] | close / ok |
| max level speed, SL / 40,000 ft | Mach 1.63 / Mach 2.36 | Mach 1.2 / Mach 2.0 | OFF / OFF |
| instantaneous turn | 24.3 deg/s at 8.0 g | ~20–26 deg/s | ok |
| climb (Ps), SL | 49,397 ft/min | ~50,000 ft/min | ok |
| fuel flow military / full AB | 10,989 / 59,399 lb/h | in range | ok / ok |

**F-16I Sufa**

| test | FM-0 | public figure | verdict |
|---|---|---|---|
| empty weight / internal fuel | 20,500 / 8,850 lb | 19,420–19,840 + 900 / 5,800 + 3,050 lb | ok / ok |
| thrust SL static, military / full AB | 18,332 / 29,160 lbf | 17,800 / 29,160 lbf (F100-PW-229) | close / ok |
| 1 g stall speed / ceiling | 128 kt / 50,000 ft | ~128 kt (inferred) / above 50,000 ft | ok / ok |
| max roll rate, roll 0→90° | 240 deg/s, 0.63 s | 180–240 deg/s (§8.2 of docs/real-aircraft.md), ≤1.0 s (MIL-STD-1797 Level 1)[^tp-f16xl] | close / ok |
| max level speed, SL | Mach 1.17 | ~Mach 1.2 | ok |
| max level speed, 40,000 ft | Mach 1.69 | Mach 1.89 sustained .. 2.05 | OFF |
| instantaneous turn | 20.4 deg/s at 6.7 g | ~20.9 deg/s at 7.8 g (uncertain) | ok |
| climb (Ps), SL | 35,531 ft/min | (no public figure) | - |
| fuel flow military / full AB | 13,500 / 56,599 lb/h | ~13,500 / ~56,600 lb/h (inferred) | ok / ok |

**F-35I Adir**

| test | FM-0 | public figure | verdict |
|---|---|---|---|
| empty weight / internal fuel | 29,300 / 18,250 lb | 29,300 / 18,250 lb | ok / ok |
| thrust SL static, military / full AB | 28,703 / 43,000 lbf | 25,000–28,000 / 40,000–43,000 lbf | close / ok |
| 1 g stall speed / ceiling | 134 kt / 50,000 ft | 121–147 kt (134 kt inferred, §9.19) / 50,000 ft | ok / ok |
| max level speed, SL | Mach 1.07 (705 kt) | ~700 kt (Mach 1.06) | ok |
| max level speed, 40,000 ft | Mach 1.35 | Mach 1.6 | OFF |
| fuel flow military / full AB | 21,996 / 86,001 lb/h | ~20,000–25,000 / ~86,000 lb/h | ok / ok |

**F-15I Ra'am**

| test | FM-0 | public figure | verdict |
|---|---|---|---|
| empty weight / internal fuel | 37,000 / 22,665 lb | 37,000 / 22,267–22,665 lb | ok / ok |
| thrust SL static, military / full AB | 36,839 / 58,320 lbf | 2 × 17,800 / 2 × 29,160 lbf | close / ok |
| 1 g stall speed / ceiling | 155 kt / 60,000 ft | 155 KCAS[^to-f15e] / 60,000 ft | ok / ok |
| max level speed, 40,000 ft | Mach 1.61 | ~Mach 2.0 (secondary) | OFF |
| roll 0→90° | 0.72 s | (no public figure) | - |
| fuel flow military / full AB | 27,003 / 113,098 lb/h | ~27,000 / ~113,100 lb/h (inferred) | ok / ok |

Every jet also reads OFF on "neutral stick, 60 s at 10,000 ft" without better physics: the 1998 model's 1 g hold
climbs with neutral stick, on the original data too (+1,400 to +4,300 ft). With better physics every jet holds
altitude ("ok").

**Why the OFF rows are OFF** (the data is as derived; none of it was fitted to the test):
* **Top speed at 40,000 ft, too low (Sufa, F-35I, F-15I).** The REAL rows' fitted fields belong to the 1998 table's
  shape: `alt_thrust` (F-35I × 1.4, F-15I × 2.4) multiplies the 20 km corners, which are zero on the own table, so it
  leaves them at zero; `cd0` and `wave_drag` are fits as well. The Sufa's `cd0` 0.0555 is the 1998 PlaneDragIndex + 1 %
  (docs/f16i.md §1), three times TP-1538's 0.0184. TP-1538's thrust ends at Mach 1.0 and the model's table stays
  flat above Mach 1.2, so supersonic thrust aloft stays at its Mach 1.2 value.
* **Top speed too high (Barak).** TP-1538's low-speed CD0 with the F-16 row's wave drag 0.02 (fitted on the 1998
  CD0 0.055) leaves too little drag above Mach 1, and the bounded table gives too much thrust at 40,000 ft: Mach 1.63
  at sea level, Mach 2.36 at 40,000 ft. The own section alone holds CD0 only (the transonic drag rise is a REAL-row
  field): Mach 2.34 / 3.41.
* **1 g ceiling 60,800 ft (Barak, own section alone).** The thrust aloft is too high (§3); the REAL row sets 50,000 ft.
* **Internal fuel (Barak).** The reference row is the F-16C; the D's 5,800 lb is right.
* **Military thrust "close" (every jet).** One "0" value serves idle and military (§3).

## 6. The one change to shared code

`data_set.rs`: the F-16 REAL row's `Thrust::Scale(1.5)` became `Thrust::StaticAb(28_995.6)`, the original's
19,330.4 lbf × 1.5 written as an absolute value. On the 1998 data (v1.0 and v1.1 hold the same 19,330.4) the scale is
1.5 bit for bit: the validation report of the original data is identical before and after. On the own `[F-16]` the
relative scale would have given 43,500 lbf. On the own data (an install path ending in `converted/own`) the
validation harness skips the types the own `bd.ibx` lacks; any other install must load every type.

## 7. A real flight on the own data

The game reads the own data through an environment switch: `IAF_ASSETS_DIR` points it at an assets folder whose
`install/resource/md` is a link to `converted/own/resource/md` and whose other entries link to the real `assets/`.
One flight (2026-11-02, on the data as shipped, real render, `IAF_DEFAULT_SETTINGS=1`, so better physics off,
`--path iaf-reborn`): the Sufa (Extras "F-16 version" = Sufa) in mission 311 at Ramat David, full afterburner from
its start point, the stick pulled at 150 kt, the gear up 3 s after lift-off, level at 4,000 ft to the top speed, then
military. A scratch script flew it; the numbers are from the blackbox (`tools/flight_timeline.py`).

| item | flight | public figure / validation |
|---|---|---|
| mass at start | 20,509 kg (45,210 lb with the mission's load), fuel 8,850 lb | the F-16I row |
| lift-off | 169 kt, 17.2 s after brake release, 656 m (2,150 ft) of roll | F-16I figure open; 1.3 × the 128 kt stall floor = 166 kt (inferred) |
| climb-out | up to 8,000 ft/min at 170–250 kt, 30° pitch | (no public figure at this speed) |
| top speed, full AB, 4,000 ft | 666 kt, Mach 1.02, steady after ~170 s | ~Mach 1.2; the validation (better physics) 777 kt, Mach 1.17 at sea level |
| level speed, military, 4,000 ft | 476 kt, Mach 0.73 | (no public figure) |

The flight's top speed is lower than the validation's. The validation flies with better physics (its flight-path
hold), the flight without, at 4,000 ft and with the mission's load (15,860 lb above the clean jet); which of these
makes the difference is open. The mission's training setup kept the fuel constant, so the fuel burn is open. The
script's 450 kt climb waited for the jet to slow to 450 kt at military, which it does not (476 kt). The flight on the
dropped exact-military fit (§3) climbed 17,900 ft/min at 450 kt from 4,000 ft.

## 8. Open

* The F-35I's and F-15I's REAL rows hold fits for the 1998 thrust shape (`alt_thrust`, `cd0`, `wave_drag`) and the
  Sufa's `cd0` is the 1998 value + 1 %; on the own data the top speeds at altitude miss (§5). The rows also serve
  the original game, so FM-0 leaves them. The sim's jets fly the 6-DoF (C2, §9), which uses TP-1538's tables and an engine
  model in place of the 2 × 2 thrust table and the CD0 + K·CL² drag; these fits hold for the 1998 model on this data.
* The thrust table: zero at 20 km and too much thrust aloft; military high in the transonic range (§3), in the 1998 model on this data.
* The Barak's REAL row on the own data: Mach 1.63 at sea level and Mach 2.36 at 40,000 ft (public 1.2 / 2.0). Its
  wave drag 0.02 was fitted on the 1998 CD0 0.055. The row is not refitted: it also serves the original game's Real
  flight data, where it is in range.
* LimitAlphaVisual stays 15 (the loader's): the shown α stops at 15° where TP-1538's lift curve puts a 6.3 g, 420 kt
  turn at about 21° (inferred, §4).
* The 1998 handling gains (MaxBeta, BetaRate, G_Rate, G_RateForAoa, the α and rudder channel gains,
  StartMoveStickCenterG, MapCenterStick) are the loader's built-in values: open for the user to decide.
* Figures still to find: the F-16's negative g and α limits, the gear / flap / hook / brake drag, the g onset rate, the
  maximum sideslip, the F-15's roll rate, speed brake and α limit.
* `[Autopilot]` (the AI's and the player's autopilot gains): the autopilot runs on its built-in values
  ([docs/autopilot.md](../../docs/autopilot.md)).
* The AI types: the MiG-29A and the Eitam's G550 fly the 6-DoF through `data_set.rs` rows on the `[F-16]` section
  (§9.21, §9.22); the own `bd.ibx` has no section for any other AI aircraft, so it fails to load on the own data (the
  threat set is item D1 / D2).

## 9. C2: the own 6-DoF

Stage (a) of item C2 is the core of the sim's own six-degrees-of-freedom model: TP-1538's aerodynamic tables, the
report's coefficient build-up and a quaternion rigid body, with trim tests (§9.1–9.5). Stage (b) adds the engines,
the gear and the four jets' data (§9.7–9.10). Stage (c) adds the control system and puts it behind `IafFlight`: the
sim's jets fly it (§9.6, §9.11–9.14). The original game's model and its tests are
unchanged.

```sh
cargo test -p iaf-flight --lib sixdof                     # the rigid body and the interpolation
cargo test -p iaf-flight --test sixdof -- --nocapture     # the trim points, printed against their sources
```

| file | what it holds |
|---|---|
| `crates/iaf-flight/src/sixdof/tables/data.rs` | TP-1538 Table III, every table, in units of 10⁻⁵, laid out like the printed page |
| `crates/iaf-flight/src/sixdof/tables.rs` | the breakpoints and the interpolation |
| `crates/iaf-flight/src/sixdof/aero.rs` | appendix B's total coefficients; appendix A's flap schedule |
| `crates/iaf-flight/src/sixdof/body.rs` | the airframe (Table I), the quaternion rigid body, the RK4 integrator |
| `crates/iaf-flight/tests/sixdof.rs` | the trim tests |

### 9.1 The tables and how they were transcribed

TP-1538's Table III[^tp1538] fills printed pages 45–91 (PDF pages 51–97 of the NTRS scan). Every table in it is in
`data.rs`, each with a comment naming the table and its printed page:

| coefficient | tables (printed page) |
|---|---|
| CX | CX(α, β, δh) at δh −25, −10, 0, 10, 25° (45–49); CX,lef(α, β) (50); ΔCX,sb(α), CXq(α), ΔCXq,lef(α) (51) |
| CZ | CZ(α, β, δh) at the same five δh (52–56); CZ,lef (57); ΔCZ,sb, CZq, ΔCZq,lef (58) |
| Cm | Cm(α, β, δh) at the five δh (59–63); Cm,lef (64); ΔCm,sb(α), ΔCm(α), ηδh(δh) (65); Cmq, ΔCmq,lef (66); ΔCm,ds(α, δh) (67) |
| CY | CY(α, β) (68); CY,lef (69); CY,δa=20° (70); CY,δa=20°,lef (71); CY,δr=30° (72); CYr, ΔCYr,lef, CYp, ΔCYp,lef (73) |
| Cn | Cn(α, β, δh) at δh −25, 0, 25° (74–76); Cn,lef (77); Cn,δa=20° (78); Cn,δa=20°,lef (79); Cn,δr=30° (80); Cnr, ΔCnβ, ΔCnδa (81); ΔCnr,lef, Cnp, ΔCnp,lef (82) |
| Cl | Cl(α, β, δh) at δh −25, 0, 25° (83–85); Cl,lef (86); Cl,δa=20° (87); Cl,δa=20°,lef (88); Cl,δr=30° (89); Clr, ΔClβ, ΔClr,lef (90); Clp, ΔClp,lef (91) |

Breakpoints: α −20…90° (−20…45° for the `,lef` tables), β −30…30°, δh as listed. About 13,000 values.

**How.** The scan is a line printer's output, legible at 200 dpi, but its text layer (OCR) is unusable. The values
were taken from a typed copy of the same tables, the University of Minnesota F-16 package[^umn], and every value was
then compared with the scan, digit by digit, by reading enlarged crops of each page. Three changed digits were planted
in the candidates of each page as a control: every one of them was found. Where the scan and the typed copy differ,
the scan wins:
* **The lateral tables (CY, Cn, Cl and their flap, aileron and rudder versions).** The typed copy adds a constant per
  α to every value of a row: the base table's value at β = 0 (an asymmetry term). The report prints these tables with
  0 at β = 0 (CY, Cn, Cl and their `,lef` tables), and its aileron and rudder tables without the shift. The model
  takes the printed values; the asymmetry, which the report models separately in some of its deep-stall runs
  (figures 51 and 52), is left out.
* **Damping derivatives at high α.** The typed copy's Cmq (α ≥ 25°), Cnr (α ≥ 15°), Cnp (α ≥ 10°) and Clp
  (α ≥ 30°) are other data; the report's printed values are used.
* **One digit** in the big tables: CX(α −15°, β +8°, δh −25°) is −.18460 on the page (the typed copy −.18480).
* **Five tables are not in the typed copy** (ΔCX,sb, ΔCZ,sb, ΔCm,sb, ΔCm,ds, ΔCnδa): transcribed from the scan,
  read twice independently.

The checks: pages 45–64 and 68–80 (CX, CZ, Cm, CY, Cn) by reading against the candidate, Cn and CY also by a full second
transcription, which matched the shift-corrected copy in every cell; the Cl pages (83–89) by one reading, which found 19
of its 21 planted digits (the two it missed are right in the data: checked on the scan). One cell is crossed by a
printed rule: Cl,δa=20°,lef(α 30°, β 0°) reads −.02220 (−.02290 not ruled out). Otherwise no page was illegible. Values
that look odd but are printed so, kept as printed: Cm,lef(α 25°, β −6°) = −.16070 (its neighbours −.06480 and −.05580:
probably a typo in the report), CX(α 80°, β +10°, δh 0°) = .07090, CZ(α −10°, β −8°, δh −25°) = .88880, Clr(α 35°) =
.10000 between .68000 and .44700.

**Interpolation.** The report gives the tables, not how to read between their points. The model interpolates
linearly in α, β and δh and holds the end values outside the tables (inferred).

### 9.2 The build-up (appendix B)

`aero::coefficients` sums the tables as appendix B's equations (printed pp. 37–40) do: each coefficient is its
(α, β, δh) table, plus the flap increment weighted by (1 − δlef/25), the speed brake by δsb/60, the aileron
increments by δa/20 and the rudder's by δr/30, the rate terms with c̄/2V (pitch) and b/2V (roll, yaw), the c.g.
shift from the data's 0.35 c̄ (CZ into Cm, CY into Cn) and ΔCm(α), ΔCm,ds(α, δh), ΔCnβ(α)·β, ΔClβ(α)·β. Choices the
report leaves open (inferred): the `,lef` tables end at α 45°, so above 45° their increments hold the 45° values
(the flap is fully down there and the increments' weight is 0); ΔCnβ and ΔClβ multiply β in degrees (the tables'
unit). Table III's ΔCnδa(α) is in `data.rs`, but appendix B's equations do not use it, so the model leaves it out.
The speed brake's ΔCX,sb and ΔCZ,sb are in `data.rs` but not flown: a drag along the flow replaces them (§9.17).
The flap schedule of appendix A (printed p. 34) is `lef_schedule`: δlef = 1.38 α − 9.05 q̄/ps + 1.45, limited to
0–25°, without its lag filters (they are stage (c)'s flight control system).

TP-1538's data are low-speed wind-tunnel data: no Mach effects. Compressibility is open for stage (c).

### 9.3 The rigid body

`body.rs` integrates appendix B's equations of motion in body axes (x forward, y right, z down) over a flat earth in
north-east-down axes:
* forces: m (u̇, v̇, ẇ) = F + m·g_body − m·ω × v;
* moments: J ω̇ = M − ω × (J ω + H), with J holding the xz product of inertia and H the engine's angular momentum
  along the body x axis (the report's 160 slug-ft²/s). Its gyroscopic terms are appendix B's − H r / Iy in pitch and
  + H q / Iz in the yaw equation; that equation also holds Ixz ṗ, so solved for the rates the yaw term is
  ṙ = Ix H q / Γ and the roll term ṗ = Ixz H q / Γ, with Γ = Ix Iz − Ixz²;
* attitude: a unit quaternion, q̇ = ½ q ⊗ (0, ω), renormalised after each step. No attitude is singular; only the
  Euler angles read out of it are, at θ = ±90°. The report itself "used quaternions to allow continuity of attitude
  motions".

The mass data are TP-1538 Table I's (printed p. 43): 20,500 lb, Ix 9,496, Iy 55,814, Iz 63,100, Ixz 982 slug-ft²,
span 30 ft, area 300 ft², chord 11.32 ft, reference c.g. 0.35 c̄, converted to SI.

**Integrator.** The game steps its flight model once per rendered frame with the frame's time (variable, about 1/60 s;
`shared/terrain/terrain_view.gd` calls `flight.step(delta)`). `Body::step` cuts a frame into equal fourth-order
Runge-Kutta steps of at most 1/120 s, so the result does not depend on a carried remainder. A frame longer than 0.25 s
(a hitch) is cut to 0.25 s, as `IafFlight::step` does for the original model; a frame time that is not a positive number
changes nothing. 1/120 s is inferred: well inside RK4's stability for the fastest modes (the roll mode, about 0.15 s at
high dynamic pressure, and the report's 0.0495 s surface actuators that stage (c) adds).

Its tests (`cargo test -p iaf-flight --lib sixdof`): free fall (½ g t²), a steady turn back to its start after one
circle, a loop through the vertical back to the start attitude, a torque-free tumble that keeps its energy and
angular momentum to 10⁻⁷ over 60 s, the gyroscopic moment against appendix B's formula, and a frame split equal to
its steps one by one.

### 9.4 Trim results

TP-1538 tabulates no trim points. It states its trims in the text (printed p. 19, from figure 10 at c.g. 0.35 c̄),
and the Stevens & Lewis F-16 model[^stevens-lewis], built on a reduced set of the same NASA data (no leading-edge
flap), publishes a wings-level trim. The tolerances were set before the first run.

| trim point | the model | source | tolerance |
|---|---|---|---|
| static margin, α 0–10°, configuration fixed (flap up) | −3.9 % c̄ | about −4 % (TP-1538 p. 19) | −2 … −6 % |
| trim α at δh = −25° (full nose up), flap down | 65.8° | 66° (TP-1538 p. 19) | ±3° |
| stable deep-stall trim α at δh = +25° (full nose down) | 58.6°, dCm/dα −0.0084/deg (stable) | 60°, "weak but stable" (TP-1538 p. 19) | ±3°, slope < 0 |
| α of maximum CL, δh = 0, flap down | 36° (CL 1.894) | near 35° (TP-1538 p. 19) | ±5° |
| wings-level trim, 502 ft/s, sea level, c.g. 0.35 c̄: α | 2.161° | 2.115° (Stevens & Lewis) | ±0.5° |
| the same: stabilator | −0.598° | −0.759° (Stevens & Lewis's elevator) | ±1.5° |
| the same: thrust | 2,196 lbf | (throttle 0.1385 in their engine model) | — |
| the trim flown 2 s open loop | α within 0.0001°, height within 1 mm | (equilibrium) | 0.01°, 5 cm |

The 502 ft/s trim flies the flap on appendix A's schedule (3.1° there). The trim is checked on the full rigid body:
all accelerations zero.

**Tested and corrected (2026-11-03): the static margin's measurement.** The first run measured −dCm/dCL with the
flap moving on its schedule (1° to 15° over α 0–10°): −0.4 %. That mixes the flap's own pitching moment into the
slope; static stability holds the configuration fixed. With the flap held at 0°, 10° or 25° the margin is −3.9 %,
−3.3 % and −2.4 % (α 0–10°), −3.8 % at α −5…5° for all three: the test holds the flap up.

### 9.5 Inferred figures, all in one list

Linear interpolation and end-value hold outside the tables; the `,lef` increments held at α 45° above 45°; ΔCnβ and
ΔClβ per degree of β; ΔCnδa left out (appendix B does not use it); the asymmetry term of the typed copy left out (the
report prints the tables without it); the flap schedule without its lag filters (stage (c) adds them); the integrator
step of 1/120 s; the inertia, chord and weights in SI from the report's U.S. values (its own SI values are these,
rounded).

### 9.6 Stage (c), and what is open

Stage (c) is done (§9.11–9.15): the control system, the switch, the state in the game's frame, fuel burn, Mach effects
(inferred) with the wave drag fit to the published top speeds, the validation rows on the 6-DoF, the frame-cost
budget, a real flight. Open:
* **A sourced drag rise**: the wave drag is a fit to public performance, not a sourced table (§9.15); a public F-16
  drag-rise and high-Mach thrust table replaces it when one turns up.
* **The flaps' aerodynamics**: TP-1538 has no trailing-edge flap data; the flaps' increments are inferred (§9.16).
* **The player's autopilot on the 6-DoF** (2026-11-14, test `player_autopilot_flies_the_sims_three_jets`, the own
  data and the own airbases): on the Barak, the Sufa and the Adir, level holds the height within 1.3 m for 60 s, NAV
  passes a waypoint 90° off the nose 1,000 m higher within 1.1–1.3 km (its pass radius is 1,852 m) at 8–10 m of its
  height, and NAV to a landing waypoint lands on Ramat David's centreline and stops, sinking 2.0–2.6 m/s at the
  touchdown (2026-11-16: Barak 2.6, Sufa 2.5, Adir 2.0; the test asserts under 3 m/s).
  LEVEL and NAV (mode 0) fly the circuit's path law and bank limit (`autopilot::REAL_CIRCUIT`, below): the bank and
  the g stay inside the lift of 15° α, so the Adir's turns on a route keep its speed. Past its last steerpoint the jet
  flies wings level. Test `sim_fm0::tests::the_sim_jets_fly_a_route_on_nav`: on NAV over four steerpoints at
  15,000 ft the Barak, the Sufa and the Adir stay above 300 kt and under 15.5° α, and after a last steerpoint passed
  in a 45° bank they level the wings within 5° and hold the height within 300 m.
  **The real final** (2026-11-16, `autopilot::REAL_FINAL`): on the 6-DoF (its `ApView::final_speed` set with the gear
  down) the autopilot flies a 3° glide path (inferred: the usual ILS glide slope[^aim-gs]; the F-16 manual gives no
  angle) at the speed of 13° α, the manual's on-speed α ("arrive on final at 11 or 13 degrees AOA", T.O. GR1F-16CJ-1
  p. 2-23, figure 2-3[^to-f16cj]; the F-35A's 13° in the Eglin accident report[^asf20]), computed from the jet's own
  aerodynamics at its weight, height, flaps and speed brake (`sixdof::flight::approach_speed`, the function the
  approach-speed test checks against figure 2-3). The speed law's error is summed (0.2 /s), the path held by a
  gain the same both sides of it (0.1° of flight path per m, damping 1.0 per deg/s) and the flare starts at
  6 s × (sink − 1.5 m/s), about 15 m (the original's 2 s). The Barak's final: 146 kt, α 12.8°, 3.9 m/s of sink. The
  original model keeps the original's 6° final.
  Before (2026-11-15): the original's 6° final at 185–195 kt, 8–12 m/s of sink, touched at 9.6 / 4.3 / 6.8 m/s: at
  that speed with the gear down the 6-DoF's g takes about a second to follow the flare's command. Tested and dropped
  then (2026-11-15/16): the flare acting on the height 0.3–1.0 s ahead (7.7–8.7 m/s, 1.0 s ballooned and crashed), the
  flare started at 3.5 s of sink (4.6 m/s), a constant-deceleration flare (1.8–2.4 m/s next to crashes). Swept on the
  real final (2026-11-16, Barak / Sufa / Adir, the diag flight of the test): the flare's time 2–5 s gave 2.7–4.1 m/s,
  6 s 1.9–2.2, 7–8 s ballooned the Adir 300 m short; the original's path gains (0.3 above / 0.03 below, damping 0.5)
  cycled ±2 m/s about the path and touched at 3.4–9 m/s; damping 0.5 with a symmetric gain 3.3–6.8 m/s.
  **The circuit's legs** (2026-11-18, `autopilot::REAL_CIRCUIT`, test `landing_circuit_on_the_sixdof`): on the 6-DoF
  the legs before the final fly their own laws; the original model keeps the original's circuit.
  * The path law asks the load factor that closes its flight-path error in 5 s (`PATH_TAU`), ticks every 0.1 s as
    the final does, and never asks less than 0 g (inferred). The 6-DoF's g takes 0.8–0.9 s (450 kt) to 2.0–2.3 s
    (220 kt, gear down) to reach 63 % of a commanded step (test `sixdof_g_follows_a_command`); a path error through
    such a lag is damped at 0.7 when it closes in twice that time (inferred: the second-order loop of an integrator
    and a first-order lag). The original's law asks 20 g per radian of error and holds its stick for 0.2–3 s.
  * The bank and the g stay inside the lift the wing gives at 15° α at the jet's speed and weight: below 15° the
    F-16's control system commands g, above it its limiter takes over[^to-f16a]. The original's turns bank to 80°
    and 60° (5.8 g and 2 g).
  * The gear-down legs fly no slower than the level speed of 11° α, the faster of the manual's two approach
    αs[^to-f16cj]: the turn to the final then has the lift of 15° over 11° α, a bank near 40°. The original's
    140 kt for that turn is below the 15° speed of every jet at full internal fuel (the Barak's 158 kt to the
    Ra'am's 200 kt).
  * The speed law sums its error (0.2 /s, as the final's, while its lever is inside its travel), and ChangeAlt
    holds the next leg's speed. The original's law rests at a 0.7 lever, where the 6-DoF flew 30–45 kt fast, and
    its ChangeAlt sends no throttle: the lever stayed at the 0.1 the turn before it ends with.
  * The final starts where the base turn ends, about 7 km out at 300 m, on World scale Real's centreline law
    (`align_bank`), and flies level until the 3° path comes down to it. The original's CH5 leg ends about 1 km before
    the lineup, where the 3° path is 50 m up.

  Before (2026-11-18, a sweep of 24 flights at Modern IAF's Ramat David: the four jets, three weights, entries from
  55 km at 2,000 m and from 20 km at 300 m): 12 crashed and 8 more touched at 5–30 m/s. On the legs the path swung ±20° at −1.2 to +3.6 g every 5–8 s from 230 kt down; the Adir at
  21.6 t left CH1's 80° bank in a deep stall (α 43–50°, 150 kt) and fell from 2,000 m; the Sufa at 13.3 t came to
  the final at 173 kt, 108 m up and sinking 13 m/s, and hit at 22 m/s. Now all land on the runway and stop on it:

  | jet | weight | touchdown | sink | pitch | stops past the lineup |
  |-----|--------|-----------|------|-------|-----------------------|
  | Barak | 9.5 t / 11.3 t / 14.3 t | 128 / 139 / 154 kt | 2.6 / 2.6 / 2.7 m/s | 13.5° / 14.2° / 14.9° | 683 / 791 / 929 m |
  | Sufa | 10.5 t / 13.3 t / 16.3 t | 134 / 150 / 165 kt | 2.5 / 2.5 / 2.9 m/s | 13.9° / 14.7° / 15.0° | 751 / 920 / 1,062 m |
  | Adir | 15.8 t / 21.6 t / 24.6 t | 132 / 152 / 159 kt | 2.4 / 1.5 / 0.8 m/s | 14.2° / 17.4° / 19.2° | 717 / 985 / 1,087 m |
  | Ra'am | 19.9 t / 27.1 t / 30.1 t | 134 / 156 / 162 kt | 2.5 / 2.4 / 2.5 m/s | 13.8° / 14.9° / 15.2° | 715 / 948 / 1,013 m |

  The 1998 game reaches these laws only with Physics "Flight model" on 6-DoF, for the player's Sufa, Ra'am and
  F-35I ([deviations.md](../../docs/deviations.md) §2); its AI jets and every jet on the original model fly the
  original's circuit. The test lands those three jets at the 1998 Ramat David too: 132–164 kt, 1.5–2.7 m/s of sink.
  **The flare's sum on the 6-DoF** (2026-11-19, `autopilot::FLARE_LAG_6DOF`): the flare (§2.3 of
  docs/autopilot.md, `Landing::flare`) sums the sink's error left once the jet's present vertical acceleration has
  acted for 2 s, the 6-DoF's g lag with the gear down (test `sixdof_g_follows_a_command`). Before, it summed the
  whole error: the 1998 game's Adir with 3 t of stores (24.6 t) entered the flare at 173 kt sinking 4.7 m/s, its g
  followed the pull slowly, and the sum reached its 3 m/s² limit. The jet arrested its sink 0.2 m over the runway at
  20° α, the sum still pulling, ballooned to 2.8 m, and dropped 400 m on at 136 kt and 4.05 m/s. Now it touches at
  160 kt and 1.5 m/s with no rise, and every case of the test lands under 3.05 m/s (the Sufa with 3 t at 2.7–2.8 m/s,
  was 2.7–2.9). Tried and dropped then (the test's 21 landings): no sum (the Sufa with 3 t at 3.3 m/s), a sum of
  0.2 /s² (3.1), a sum only while the error is under 0.5–1 m/s (3.2–3.3), the pull's sum dropped once climbing
  (the Adir still at 3.6–3.9), a lower gain of 0.5–1 /s (2.8–4.2 for the Adir). The original model's flare is
  unchanged.

  The weights: 30 % of the internal fuel (a landing weight), full internal fuel, full fuel with 3 t of stores. The
  limits the test holds: a sink under the gear's design 10 ft/s (3.05 m/s, [damage.md](../../docs/damage.md) §5.2),
  a touchdown no faster than the final's speed, a stop on Ramat David's 2,934 m runway within its 44 m width (all
  on the centreline), and at every weight a pitch under the tail strike's 15°.
  **The heavy final and the flare's pitch ceiling** (2026-11-25, `Jet::final_alpha_at`, `autopilot::FLARE_PITCH_MAX`):
  above the landing weights the flare had ended at 15–19° of pitch (the Adir at full fuel 16.6°, with 3 t 17.7°),
  past the 15° of the tail strike. Now the final's α falls from 13° at a landing weight (30 % of the internal fuel)
  to 12° at full internal fuel and above, inside the manual's two ("arrive on final at 11 or 13 degrees AOA",
  T.O. GR1F-16CJ-1 p. 2-23; 12° inferred: the pitch the heavier flare needs), and the flare stops pulling at
  14.5° of pitch, under the tail strike's 15° (the struts' press lowers the tail: §9.12 "The tail strike"), with a
  0.8 s lead on the pitch rate (its sum holds meanwhile; the Ra'am's at 13°, §9.24). Every
  case touches at 13.2–14.6° of pitch and 1.3–2.7 m/s of sink (the Sufa with 3 t: 14.4°, 1.75 m/s; the Adir at full
  fuel 14.4°, 1.5 m/s), the heavy finals 8–16 kt faster. Tried and dropped (the test's 21 landings): the ceiling
  alone at 13°–14.5° with gains of 20–100 /s² and leads of 0.5–1 s (the Sufa with 3 t at 3.1–4.4 m/s, the Adir
  still at 15.0°); a heavy final at 11° (pitch 8–11°, but the heavy finals at 177–190 kt floated 270 m and the 1998
  game's Sufa with 3 t touched at 3.26 m/s). The original model's flare is unchanged.
  The touchdown passes also because the game keeps
  the original's landing limits while the autopilot lands, on both models (`set_ap_landing`). "No stalls" and "No
  spins" reach only reborn's model: the 6-DoF has no scripted stall or spin to block, and the sim fixes both off.
* **Not modelled, one plain log line per run when the game asks** (`IafFlight`, no warning): the drag chute. No F-16
  or F-35 has a drag chute: their definitions say `"drag_chute": false`, so the flight never asks for one, and the
  sim's key table has no drag chute key
  (`terrain_view.gd`). Also not
  modelled: Better physics' flight-model options other than ground effect, the gusts, the stores' moment and the roll
  trim (§9.12): they change the original model, which the sim's player never flies (the sim sets `wind` and the
  original's bug fixes on, [weapons.md](weapons.md) §4);
  Stevens & Lewis's turn trims (the book's tables were not available).

### 9.7 The engines (stage (b))

`sixdof/engine.rs` is TP-1538's own powerplant model, scaled per engine:
* **Thrust.** Table VI (printed p. 93): installed idle, military and maximum thrust of the simulation's F-16 engine (the
  F100-PW-200), Mach 0.2–1.0, sea level to 50,000 ft, interpolated bilinearly. Below Mach 0.2 the line through Mach 0.2
  and 0.4 is carried to Mach 0; above Mach 1.0 the Mach 1.0 value holds; above 50,000 ft the 50,000 ft value falls with
  the density (all three inferred: the table ends there). The report has no Mach 0 row (checked on the scan, printed p.
  93). Stevens & Lewis's version of the table has one, as the code review quoted it (12,680 / 20,000 / 1,060 lbf
  military / maximum / idle at sea level), from another source (the book not read); ours carries the report's Mach 0.2
  and 0.4 rows down to Mach 0 (12,750 / 20,140 / 1,210 lbf). Each engine scales the table so its sea-level static values
  (Mach 0) are its public ratings: idle and military by the military ratio, maximum by the maximum ratio (inferred, as
  FM-0's fit).
* **Spool.** Figure 66 (printed pp. 218–220): the throttle's travel gives a commanded power (military at 77 % of
  the travel, 50 % power; maximum 100 %); the power follows through a first-order lag whose rate is 1/s for steps up
  to 25 % and falls to 0.1/s for steps of 50 % or more, and 5/s inside the afterburner range; for a command above military from below
  it the target is 60 % until military is reached. Military itself (the game's lever 0.74, a joystick's afterburner
  detent) is dry: its command is exactly 50 % and the power settles on it from below (figure 66's own 64.94·0.77 = 50.004 would put military in the afterburner range and light the burner with the lever in its detent). Thrust is idle → military over 0–50 % power, military → maximum over
  50–100 %. Each engine stretches the lag so its idle → military time (to 95 % of military thrust, the way the public
  figures are taken, docs/flight-model.md §10.2) is its public one; figure 66's own is 3.88 s (to maximum 4.78 s).
* **Angular momentum.** Appendix B's 160 slug-ft²/s, taken as the value at military (inferred), × the engine's
  military scale, × the spool speed: 60 % at idle to 100 % at military, the 1998 gauge's line (inferred). It feeds
  the rigid body's gyroscopic term through `Jet::airframe(&engine)`, a per-flight copy (the jet's definition stays
  unchanged).
* **Shutdown.** The throttle to OFF (training.md §7.2) cuts the fuel: no thrust and no fuel flow at once (the power
  winds down to idle and stays there, as a stopped engine's), and the RPM shown is the start sequence's run-down
  (`start.rs` `Phase::Rundown`): e^(−t / 15 s) from the RPM at the cut, stopped below 1 % (61 s from idle, inferred).
  In the air the RPM falls to 0 as on the ground (open: the windmill RPM).
* **Flame-out.** An empty tank flames out an engine that is lit or running (`SixDof::step`, `Start::flame_out`,
  2026-11-18): the same run-down as the fuel cut, with the throttle where it is, so the ENGINE light, the generators'
  lamps and the dark displays follow as after a shutdown (training.md §7.2). A start with an empty tank cranks to
  light-off and runs down again. Test: `sixdof.rs` `an_empty_tank_flames_the_engine_out`.
* **Frames.** `Engine::step` follows the rigid body's frame rules: a frame time that is not a positive number changes
  nothing, a frame is cut to 0.25 s and taken in steps of at most 1/120 s, each step the lag's exact solution at its
  rate (no overshoot, even at the F100-PW-229's 6.8/s in the afterburner range).

| engine (jets) | military / maximum, lbf | idle → military | source |
|---|---|---|---|
| F100-PW-200, TP-1538's own (the reference F-16A) | Table VI (static 12,750 / 20,140 installed) | 3.88 s | TP-1538 Table VI, figure 66 |
| F110-GE-100 (F-16D Barak) | 17,110 / 29,000 | 3.0 s | ratings: docs/real-aircraft.md §2 as FM-0; time: the F100's (`spool::ENGINES` type 100, inferred) |
| F100-PW-229 (F-16I Sufa, F-15I Ra'am × 2) | 17,800 / 29,160 | 3.0 s | ratings: Pratt & Whitney[^pw-f100]; time: the -220's 3 s[^tm4320] (inferred for the -229); to maximum 3.5 s against the F-15E's "less than 4 s"[^usaf-f15e] |
| F135-PW-100 (F-35I Adir) | 28,000 / 43,000 | 4.9 s | ratings: the F-35I row[^w-f135]; idle → maximum 6.0 s, Pratt & Whitney's "about 6 s"[^pw135], figure 66's shape stretched to it |

**A correction of the brief:** the brief names the F110-GE-129 for the Barak. The Barak is an F-16D Block 40, whose
engine is the F110-GE-100 (FM-0's choice, docs/real-aircraft.md §2); the -129 is the Block 50's. The model takes the
-100 (agreed with the orchestrator, 2026-11-03).

### 9.8 The gear (stage (b))

`sixdof/gear.rs`: three struts (nose, two mains). Each is a spring and damper along the world vertical at its
wheel's contact point; the tyre's forces lie in the runway plane: rolling friction 0.02 (inferred), braking friction 0.51 × the
pedal on the mains, side grip 0.55 (the tyre's peak, below), each growing linearly
from zero over a slip band of 0.03 m/s so nothing chatters; above walking pace the side force grows with the tyre's
slip angle and reaches the grip at 8° (a tyre's cornering stiffness; inferred). A braked tyre that stops sticks to its spot through a stiff
tangential spring until the pull exceeds its braking friction, so a braked jet stands against its idle thrust
(`Anchors`, kept by the flight with its engine and updated once per frame; a braked jet moves less than 1 mm in 10 s).
The forces act at the compressed wheel (the strut gives along its body z axis, inferred). A wheel pointing straight
up or down (a nose- or tail-first impact) gets the runway's push and no tyre force. The nose wheel steers (±32°, the
F-15I ±45°: the 1998 Real rows) at any speed: the F-16's steering has no speed schedule. The pilot engages it with a
button, "Use NWS until rudder is effective (approximately 70 knots)", "NWS should not be engaged above taxi speed
unless required"[^to-f16a]; the game has no NWS button, so the pedals engage it, and below taxi speed (30 kt,
inferred) it stays engaged: there centred pedals steer the nose wheel straight. Above 30 kt, with the pedals centred
(under 2 % of their travel) the nose wheel castors, rolling along its path with no side force (inferred). With the steering held
straight under full antiskid braking (the main tyres keep 0.15 of side grip, below) the jet yawed away into a ground
loop; the castoring nose wheel leaves it running straight on its mains (2026-11-16).

Springs: an oleo strut is an air spring, stiffest at its static point. Serviced to the common rule of thumb (its gas
compresses 4:1 from fully extended to static[^avweb]), its gas column at static is a third of its static compression,
and its stiffness there n·F / column (n = 1.1). With 0.15 m of static compression that is a linear sag of 0.15 / 3.3
= 0.045 m at the jet's reference weight (`jets::STRUT_SAG`), damping ratio 0.6; 12 % of the weight on the nose wheel
(all inferred: no public strut data). Until 2026-11-16 the sag was a linear 0.15 m: the soft struts let the body lean
out about 7° in a hard ground turn, and full pedal at 40–140 kt rolled the F-16 over its outer main wheel.

**Hops on Nevatim's runway** (2026-11-16, `test_mvp` F-35I take-off: "sink rate" at 161 kt, Mac headless). The
sim's terrain under the runway is the elevation data as it is, not a graded runway: its slope changes between 0.6 %
and 1.8 % within a few metres. At 118 kt and at 161 kt such a crest throws the Adir off its wheels for one frame
(0.1 g), and the roll sees up to 2.9 g; Ramon's runway gives the Sufa at most 1.6 g. The test's scripted pilot started
its 2 s gear-up wait at the first hop, so the gear moved during the second hop and the jet met the runway again with
the gear in transit: the limit is then a quarter of 4 m/s, and 1.6 m/s crashed it. The jet had not rotated yet; the
F-35I figures (α limit, stall speed) play no part. Fixed in the test: the wait restarts on every ground contact (gear
up with a positive climb), and the take-off now fails on any wheel back on the ground after gear up or on any
descent from 1 s to 8 s after it (all three jets; the least climb there: the F-35I about 1,000 fpm, the Sufa 84–140
fpm, where the test's pitch hold lets the nose sag to 5°). Fixed in the terrain on 2026-11-16: the bases are graded
([terrain.md](terrain.md) §16), and the test is strict again: the gear-up wait starts at the first airborne frame,
and the take-off fails on an airborne frame below the rotation speed or any wheel back on the ground after lift-off. The
scripted pitch hold's gain went from 0.05 to 0.1 per degree: off Ramon's graded runway the Sufa's nose sagged to 4°
after gear up and it sank 120 fpm; at 0.1 its least climb there is 370–590 fpm.
Tested and dropped (2026-11-16): the strut as the air spring itself (F·(column / gas length)^1.1, 0.15 m of stroke to
static, a fifth of the load fully extended) kept the wheels on the 118 kt crest but not the 161 kt one, and full pedal
at 50 kt then rolled the Barak over (74°): the inner strut stays loaded, the lean doubles to about 4°. Counting a
touching tyre as on the ground (not only a loaded one) changed nothing: the hops leave the runway.

**Full pedal on the runway** (2026-11-16, the user's report: full pedal skidded the jet from about 60 kt). Test
`full_pedal_steers_at_taxi_speed_and_never_tips` (`sixdof/flight.rs`): at 6 kt full pedal turns the Barak, the Sufa
and the Adir on the nose wheel's 32° within 25 % of the kinematic rate (29 / 28 / 20 deg/s against 27.5 / 27.5 /
18.4 deg/s); at 30–140 kt it yaws hard (the rudder and the steered nose wheel, up to 0.55 g of side grip: sideslip
7–16°), and the jet leans at most 2° (the F-16s) and 0.7° (the Adir), never over (bound 10°). On the 6-DoF the
keyboard's rudder keys move the pedals to full over 1 s instead of at once (`terrain_view.gd` `PEDAL_RAMP_S`,
docs/controls.md); a rudder axis stays direct.

**Taxi steering and braking pitch** (2026-11-17, the user on the Sufa at Ramon: the jet "keeps moving after I
release" the pedals, turning, and it "lean to much forward and backward on the ground when pressing the breaks").
Measured in the 6-DoF (Mac, `cargo test`), full pedal 2 s then released, and the brake switch on to a full stop at
idle:

* **The turn ran on.** Centred pedals let the nose wheel castor at every speed. A castoring nose wheel gives no side
  force, and the main wheels stand only 0.5 m behind the c.g., so nothing stopped the jet's yaw: at 10 kt the Sufa
  still turned at 13 deg/s 2 s after the release and 2.6 deg/s 6 s after. The keyboard's rudder keys also took 1 s to
  bring the pedals back. Fixed: below 30 kt the steering stays engaged and the nose wheel follows the pedals back to
  straight at once (`flight.rs` `NWS_TAXI_KT`); the keys spring the pedals back over 0.25 s (`PEDAL_CENTRE_S`,
  [controls.md](../../docs/controls.md)). The trim is untouched: the steering never writes it. The yaw now falls as
  fast as the nose tyre's side grip turns the jet's yaw momentum (the grip grows with the slip angle up to 8°, above):

  | jet | 10 kt: yaw at release, +1 s, +2 s, +5 s | 20 kt: the same |
  |---|---|---|
  | F-16D Barak | 29.1, 8.3, 1.7, 0.03 deg/s | 23.4, 9.9, 4.3, 0.43 deg/s |
  | F-16I Sufa | 29.1, 8.3, 1.5, 0.02 deg/s | 23.5, 9.9, 4.2, 0.40 deg/s |
  | F-35I Adir | 22.9, 3.3, 0.2, 0.00 deg/s | 23.0, 5.9, 1.5, 0.04 deg/s |
  | F-15I Ra'am | 17.5, 5.2, 1.0, 0.02 deg/s | 15.1, 6.9, 3.2, 0.38 deg/s |

  At 20 kt the slower fall is the tyres' own: with less slip angle per deg/s of yaw the nose tyre pushes less. Why not
  30 kt and above: held straight under full braking, the jet ground-loops from 40 kt (the braked mains keep 0.15 of
  side grip); from 30 kt and below it stops straight. Test `centred_pedals_stop_the_ground_turn`.
* **The rock.** The brake switch stepped the brakes from none to full, and the struts damped extension as softly as
  compression (damping ratio 0.6 per strut, about 0.3 in the jet's pitch). The F-16s' nose dipped 1.22–1.24° (the
  braked attitude is 0.88°: a 40 % overshoot); at the stop the braking force vanished and the nose came back up 0.4°
  past level and rocked three times, 1.3 s to settle within 0.1°; the Adir 0.61° and 0.17°, the Ra'am 0.85° and
  0.29°. The reborn model's inferred figure is about a degree under firm braking (8° per g limited to 2°,
  [docs/flight-model.md](../../docs/flight-model.md) "Brake pitch"); the dip itself was in range, the overshoot and
  the rock were not. Fixed: the brakes ramp from off to full and back over 0.5 s (`BRAKE_RAMP_S`, inferred: a pilot's
  press on the pedals), and an extending strut damps four times harder than a compressing one (`gear.rs` `REBOUND`,
  inferred: an oleo's smaller return orifice). Now from 10, 20 and 40 kt the Barak and Sufa dip 0.98–1.01°, the Adir
  0.50°, the Ra'am 0.69°; none comes back up past level (0.00°), and each is within 0.01° of its standing attitude 1 s
  after the stop. Test `braking_dips_the_nose_and_settles_without_rocking`.
* **Side effects on take-off and landing.** A brake held through touchdown builds up over 0.5 s, and a bounce starts
  that build-up again; brake release at full power starts the roll 0.3–0.5 s later; the harder extension damping
  also acts at rotation, lift-off and touchdown bounces; below 30 kt with the pedals centred the nose wheel holds
  straight on the take-off roll and the end of the landing roll. The take-off, landing, crosswind and full-pedal
  tests still pass unchanged.

**The drawn wheels** (2026-11-15, the user: "the wheels of the plane are not strictly above ground but half on
it"). The struts' lengths come from the jet's model: the game passes the model's `height` helper (its tyres' bottoms
below the c.g.; `IafFlight.set_gear_clearance`), and the gear stands there at the flight's weight on level ground
(`Gear::set_static_height`: each strut extended by its static sag, the loads shared by the wheels' places along the
body; set again each frame as fuel burns and stores leave). Before, the struts stood at the jets.rs c.g. height less
the sag at a heavier weight: the F-16s' tyres 11 cm into the apron. The ground under each wheel is the terrain's plane
under the c.g. (`IafFlight.set_ground_slope`, the height's rise per metre east and north from the terrain's heights
3 m to each side; `Gear::ground_slope`): on a sloping apron the wheels each meet the ground under themselves (the
F-35I at Nevatim stood 14 cm off the ground on one wheel). Guard: `modern-iaf/tests/test_wheels.gd`, each jet at its
base, parked, taxiing and lined up on the runway, every tyre within 6 cm of the ground.

**Weight on wheels** (2026-11-18, the Mac's headless `test_mvp`: the Adir's take-off check "off once" failed every run,
the Barak's once; the on-ground state dropped and came back during the roll). Cause: the game gives the ground height
under the c.g. once a frame, and the gear kept that height under the c.g. as the jet rolled on until the next frame.
On a sloping runway the ground then moved in steps: at 130 kt on Nevatim's runway (falling 1.3 %) it dropped 2 cm
each frame, more than the struts' compression there, so every frame the wheels left the runway and fell back on it;
the damper also read the jet's sink along the slope as the strut compressing. One roll counted up to 168 touchdowns.
The extension damping of 2026-11-17 (`REBOUND`) plays no part: at × 1 the same roll counts 167. Fixed in `gear.rs`:
* the ground is a plane through the spot where its height was taken (`Gear::ground_at`), so it stays in place between
  two readings;
* a strut's damper works on the strut's own compression rate, the wheel's sink against the sloping ground;
* weight on wheels is a compressed strut (`Gear::on_ground`), not a strut load above zero: the damper takes the load
  off an extending strut before its wheel leaves the runway.

Test `weight_on_wheels_changes_once_at_lift_off`: every jet at its reference weight and with a mission's stores
(+ 24 %), on a level, a falling and a rising 1.3 % runway, at 24 and 60 frames a second, leaves the runway once and
counts no touchdown. The ground-handling tests above also run at the mission weight: the released turn stops a
little sooner (the Sufa 1.3 deg/s at 10 kt and 4.1 at 20 kt, 2 s after release), and the nose dips in proportion to
the weight on the same struts (the F-16s 1.3°; a window run on the Mac at 16.5 t measured 1.24–1.31°). That run's
yaw rates (1.8 and 4.9 deg/s) are higher than the test's because the rudder keys take 0.25 s to centre
(`PEDAL_CENTRE_S`), where the test centres the pedals at once (inferred from the test's decay between 1 s and 2 s).

**Tyre friction and the antiskid (2026-11-15).** No public figure gives the F-16's or the F-35's tyre friction; the
model takes NASA's antiskid tests on a DC-9 main-gear tyre (inferred for a fighter's): on the dry runway the tyre's
peak drag-force friction coefficient is about 0.55, and the antiskid holds the braked tyre near that peak, averaging
0.91–0.93 of it[^tp1051]. Full brakes give 0.92 × 0.55 = 0.51 (FM-0's figure: 0.4). Braking and cornering share the
peak (a friction circle): a fully braked tyre keeps at most √(0.55² − 0.53²) ≈ 0.15 of side grip, as the side force
falls during antiskid braking in the same tests. No wet or icy runway: the missions fly in dry weather.

**Crosswind.** The flight manual leaves the crosswind limits to its performance supplement (T.O. 1F-16A-1-1, not
public); the F-16's commonly quoted limit is 25 kt on a dry runway (secondary: Falcon BMS forum, citing Joe Bill
Dryden's "Semper Viper" crosswind tests)[^bms-xwind]. Test `crosswind_take_off_and_landing_track_the_centreline`
(`sixdof/flight.rs`): the Barak and the Sufa in 25 kt straight across, a maximum-power take-off and a landing roll
from 140 kt to a stop, a pilot on the pedals (rudder and nose-wheel steering) and the stick: at most 1.8 / 1.4 m off
the centreline on the take-off and 3.6 / 3.4 m on the landing roll (bound 5 m, a quarter of a 45 m runway's half
width; with the stiffer struts of 2026-11-16 the test's pilot needed twice the pedal gains).

**The autopilot's taxi turns** (`SixDof::set_pivot`, motion 0x16). The original model flies a scripted 30 m arc at
the speed it has. The 6-DoF turns on its wheels: the nose wheel steers toward the target heading on that 30 m
radius, wider where half the side grip cannot hold it at the speed, and above 11 m/s (21 kt: `PIVOT_FAST` 1.5 on
the radius's grip speed squared, 9.0 m/s) the brakes slow it, straight (all inferred): a braked main tyre keeps little
side grip, and turning under full brakes ground-looped the jet backwards onto its tail (2026-11-16); braking from the
radius's own 9.0 m/s held the jet there against its idle thrust and swung its turns 23 to 93 m off the taxiways
(2026-11-29). Test `taxi_pivot_turns_on_the_wheels`: from 10 m/s a 90° turn ends within 10 s, 15–60 m on, the
heading and the position smooth. The AI jets on the original model keep their arc.

### 9.9 The jets' data (stage (b))

`sixdof/jets.rs`. The aerodynamics are TP-1538's F-16 tables for every jet, on each jet's own wing area, span and
chord (labelled, as FM-0).

| jet | reference weight | wing, span | inertia | gear: wheelbase, track, c.g. height | engines |
|---|---|---|---|---|---|
| F-16 (TP-1538) | 20,500 lb (Table I) | 300 ft², 30 ft | Table I | 13.2 ft, 7.75 ft, 1.75 m | F100-PW-200 |
| F-16D Barak | 24,900 lb: 19,100 empty + 5,800 fuel (FM-0) | 300 ft², 30 ft | Table I × weight | as the F-16 | F110-GE-100 |
| F-16I Sufa | 29,350 lb: 20,500 + 8,850 (FM-0) | 300 ft², 30 ft | Table I × weight | as the F-16 | F100-PW-229 |
| F-35I Adir | 47,550 lb: 29,300 + 18,250 (FM-0) | 460 ft², 35 ft[^lm-f35] | Table I × weight × (35/30)² | 19.75 ft, 14.24 ft[^mason-f35], 2.0 m | F135-PW-100 |
| F-15I Ra'am | 59,665 lb: 37,000 + 22,665 (FM-0) | 608 ft², 42.8 ft (FM-0) | Table I × weight × (42.8/30)² | 17.78 ft[^sac-f15], 9 ft[^to-f15e], 2.1 m | 2 × F100-PW-229 |

The F-16's wheelbase 13.2 ft is the 1998 Real row's (`data_set.rs`). Inferred: the F-16's track 7.75 ft (open), every
c.g. height, every jet's inertia but TP-1538's (scaled by weight and span²), the chord of the F-35I (14.9 ft) from the F-16's ratio of chord to area / span (the F-15I's own 15.94 ft since
2026-12-14, §9.24), the thrust line through the c.g., twin engines
turning the same way.

### 9.10 Stage (b) results

`cargo test -p iaf-flight --test sixdof -- --nocapture` (2026-11-03). Tolerances set before the first run.

| test | the model | source | tolerance | verdict |
|---|---|---|---|---|
| static thrust, all three rated engines | the ratings to 0.1 % | the ratings above | 0.1 % | ok |
| idle → military, F110 / F100-PW-229 | 3.00 / 3.00 s | 3 s (above) | 0.05 s | ok |
| idle → maximum, F100-PW-229 | 3.50 s | "less than 4 s" (F-15E, USAF) | below 4 s | ok |
| idle → maximum, F135 | 6.00 s | "about 6 s" (Pratt & Whitney) | 0.05 s | ok |
| standing on the gear, brakes on, idle, 3 s after the drop (all five jets) | at rest, sag 0.045 m (`STRUT_SAG`), nose wheel 13.8–15.3 %, then under 1 mm in 10 s | `STRUT_SAG` and 12 % + the idle thrust's moment (design) | 0.03 m, 1 %, 5 mm | ok |
| take-off roll, TP-1538's F-16A at 29,253 lb, maximum power, rotation at 150 kt[^ni-f16] (2026-11-03; since 2026-11-15 the rotation at 170 kt, §9.13) | 1,759 ft, lift-off at 164 kt then; 2,201 ft since 2026-11-15 | 2,380 ft (USAF SAC F-16A, at that weight with two tanks and two AIM-9J[^sac-migflug]) |±20 % (±10 % since 2026-11-15) | failed −26 % then; passes since 2026-11-15 (§9.13) |
| braking from 100 kt, Barak, idle, full brakes | 487 m, straight | 440 m from the friction and the idle thrust | ±25 % | ok |

**The take-off roll is 26 % short (2026-11-03).** Looked at: the stores' drag the test leaves out (two tanks, two
missiles, ΔCD about 0.025, inferred) is about 2–3 % of the thrust at take-off speeds, too little. The roll follows
the thrust: Table VI's maximum, carried to Mach 0, is 20,140 lbf installed, and at 29,253 lb the mean acceleration
over the roll is about 0.65 g, which gives this distance. Open: the SAC's lift-off speed and its conditions (runway
temperature, the power setting's definition, the take-off technique). The rotation here is a fixed full nose-up
stabilator at 150 kt then. Since 2026-11-15 the rotation is at 170 kt (§9.13) and the source test
`take_off_roll_against_the_sac` runs within ±10 % of both SAC rolls (2,201 / 3,623 ft against 2,380 / 3,725 ft); the
1,759 ft pin is gone.

### 9.11 The control system (stage (c))

`sixdof/fcs.rs` is TP-1538's control system A, read off appendix A's text and its block diagrams (figures 62–65,
printed pp. 210–217), stepped with the rigid body (at most 1/120 s):
* **Pitch** (figure 62): the stick force through a 60/(s + 60) prefilter and figure 62(e)'s gradient gives an
  incremental g command, limited to +8 g and to figure 62(b)'s negative limit (−1 to −4 g by q̄); 8.3/(s + 8.3);
  feedback of washed-out pitch rate (0.334), filtered (an − 1) and the α limiter (0.322 g/deg above 15° with
  pitch-rate lead, 1 g/deg more above 20.4°: appendix A's "0.322 g/deg between 15° and 20.4° and 1.322 g/deg above"),
  shaped by (3s + 12)/(s + 12); the loop gain 1.5 × figure 62(d)'s q̄ schedule into a proportional and an integral
  path (5 and 5/s, ±25° each), plus 0.5 × α for the artificial stability; the actuator 20.2/(s + 20.2), 60 deg/s,
  ±25°. Figure 63's maximum commandable g by α follows from the limiter. It is the production F-16's CAT I limit:
  T.O. 1F-16A-1 figure 1-44 draws 9 g up to 15°, 7.3 g at 20.4° and 1 g at 25.2°[^to-f16a].
* **The g command region** (2026-11-15, finish list F3): below the limiter the integrator takes the g error alone
  (n_cmd − (an − 1)) at 2.5 × the loop gain (inferred). The manual: "Commanded pitch responses are in g increments
  per stick force for AOA below 15 degrees"[^to-f16a]. TP-1538's integrator, 5/s on the whole shaped error with its
  washed-out pitch rate, stopped 0.5 g short while the speed bled (8.4 g at 550 kt) and reached 7.4 g after 1.5 s;
  on the g error alone at 5/s it overshot to 10 g. Now a full pull at 550 kt, 10,000 ft reaches 9 g after 1.9 s
  (Barak, Sufa) and 2.1 s (Adir), peak 9.3 g. Sources: a modern fly-by-wire fighter reaches "a bit over nine Gs in
  about one and a half seconds"[^vanpatten], and on the limiter the F-16 stays under the 9.5 g the manual counts as an
  over-g[^to-f16a]. At 440 KIAS, 10,000 ft (the top of the F-16A's "330 KIAS to 440 KIAS" corner[^plaehn]) the Barak
  pulls 9.3 g. On the limiter, TP-1538's integrator as before.
* **The push and the g limiter** (2026-11-19): the g error alone overshot a full push: the jet's speed grows in the
  dive while the integrator, wound up on the way down, follows slowly, so the Barak held −3.9 g for seconds at 430 kt
  (−3.4 to −4.6 g at 150–350 m/s, 2,000 m) against the −3 g command, and since §9.20 its structure failed. The
  manual counts −3.2 g on the limiter as an over-g (p. 5-3)[^to-f16cj], and the negative g available above about
  250 kt is −3 g (p. 1-121)[^to-f16cj]. Now a push at negative α that commands more than half the negative
  increment the limit allows (below −1 g at −3 g) flies TP-1538's integrator (its pitch-rate term damps the onset; a
  push from high α keeps the g error's until α is negative, so the Adir still leaves its 50° within 6 s), and the
  negative g limiter (the "AOA/g limiter"'s negative g, p. 1-121[^to-f16cj]) drives the integrator back at 120
  deg/s per g past the negative limit (inferred). The pull is unchanged. A full push now settles near −2.9 g at
  speed; at full throttle, 200–550 kt at 10,000 ft, it peaks at −2.3 to −3.32 g on the Barak, the Sufa and the
  Adir (`a_full_push_holds_the_negative_limit`), and below Mach 1 at 100–350 m/s and 500–10,000 m at most
  −3.41 g, so the slow full-throttle pushes pass −3.2 g: an over-g is counted, nothing is damaged. Tested and
  dropped (2026-11-19): TP-1538's integrator on every push (the Adir's push from 50° α stayed above 15° past 6 s);
  a proportional g-limit feedback (1–8 × the excess: it oscillated at 350 m/s); the relief alone at 10–100 (−3.3 to
  −3.7 g left: the onset's windup); the relief starting 0.15 or 0.3 g inside the limit (the push then held only
  −2.7 or −2.5 g, short of the manual's −3 g, and at 0.3 the Adir's push from 50° failed); the α filter's floor at
  −15° instead of TP-1538's −5° (no gain). The Ra'am still passes its −2 g on a slow full-throttle push (−2.3 to
  −2.46 g at 100–150 m/s: its α runs past −15°, where the α signal stays at −5°), and so does the real F-15, which
  "can easily maneuver beyond the load factor limits defined in the flight manuals"[^usaf-ows]: the pilot's to
  avoid. Low down near and above Mach 1 a full push still passed −3.45 g (the Barak −3.6 g at Mach 1.04, 500 m and
  −4.0 g at Mach 1.27, 3,000 m) until the pitch loop's gain was continued past figure 62(d) (next item).
* **The pitch loop at high q̄** (2026-11-19): figure 62(d) schedules the loop gain from 1.0 at 12.3 kN/m² to 0.5 at
  43.4 kN/m², the end of TP-1538's envelope. Held at 0.5 above it, the gain times the stabilator's moment grew with
  q̄ and the loop went unstable low down at high speed: the Barak's g swung −0.1 to 2.1 g with the stick centred at
  400 m/s, 500 m, a full pull reached 11.5 g and a full push −4.7 g at sea level, and the Sufa, the Adir and the
  Ra'am oscillated too from about 330–400 m/s at sea level. The F-16's gains give "relatively constant aircraft
  response for a given stick input, regardless of altitude or airspeed" (p. 1-121)[^to-f16cj]; now the gain
  continues past 43.4 kN/m² as 1/q̄, which keeps the loop's stabilator moment constant (inferred). At 0–6,000 m and
  250–420 m/s, inside each jet's limit speed, the four jets fly steadily with the stick centred, a full pull peaks at
  9.51 g at most (the Barak at
  sea level, 330 m/s: an over-g is counted) and a full push at −3.07 g
  (`the_pitch_loop_is_stable_low_down_at_high_speed`). Tested and dropped (2026-11-19): the table's own slope
  continued (q̄^−0.55): the Barak still oscillated at sea level from 360 m/s.
* **STORES CONFIG, CAT I / CAT III** (F7): the pilot's switch, as in the jet ("The CAT III position shall be
  selected when the aircraft is configured with a category III loading"[^to-f16a]); key Alt + S (the key table's STORES CONFIG switch),
  `IafFlight.set_fcs_switches`; it starts at CAT I. CAT III adds a limiter on figure 1-44's CAT III line for the
  jet's weight (α at 1 g / where it meets CAT I: 25,000 lb 15.5° / 16.25° at 8.6 g, 30,000 lb 15.65° / 17.05° at 8.35
  g, 35,000 lb 15.8° / 18.0° at 8.0 g; "maximum AOA varies from approximately 16-18 degrees as a function of GW and
  g"), 20 g per degree over it with the pitch-rate lead (inferred); the stick's roll command × 0.6 ("reduced by
  approximately 40 percent of CAT I authority", `data_set::F16_CAT3_ROLL`, beside the F-16's other roll figures); pedal rudder
  faded out from 5° to none at 15° ("Zero rudder authority available at 15° AOA"; the 5° start inferred). Open: figure 1-43's CAT III "g command
  system until 7° AOA at 100 knots to 15° AOA at 420 knots" (the model keeps CAT I's 15° for that boundary).
* **MANUAL PITCH override** (F15): held (key Alt + M, the key table's MANUAL PITCH override), it removes figure 62(b)'s negative g limit (the jet's −3 g
  stays, inferred); above α 29° the stick moves the stabilator directly (full stick ±25°, centred stick streamlines it) and the
  pedals the rudder without the α fade[^to-f16a]. `State.stalled` is set in the air outside α −5…29° (the manual's
  recovery is "AOA within −5 to +25 degrees", and above 29° the limiters give way to the yaw-rate limiter);
  `spinning` when stalled and turning about the vertical faster than 35 deg/s (inferred: half the manual's 70–100
  deg/s upright spin).
* **Roll** (figure 64): figure 64(b)'s gradient (up to 308 deg/s), 10/(s + 10), against the filtered roll rate,
  × 0.12 to the ailerons (±21.5°, 80 deg/s, 20.2/(s + 20.2)); above α 29° the spin prevention drives them against the
  yaw rate (8.34). The Barak and the Sufa fly the production F-16's roll instead (2026-11-14, finish list F2; the
  user's decision "Use the real data in both"): the figure reborn's Real F-16 rows read, `data_set::F16_ROLL`
  (sources: docs/real-aircraft.md §8.2). Figure 64(b)'s stick shape scaled to 240 deg/s at full stick, followed as a
  first-order command that starts at 688 deg/s² (time constant 240 / 688 = 0.35 s); the flaperons at 62 deg/s within
  20° down / 23° up, so the aileron's ±21.5° is TP-1538's. The command also goes forward as the aileron that rolls the
  jet steadily at that rate, |Clp|·(p·b/2V) / Cl_δa with TP-1538's Clp −0.40 and 0.0025/° (`aircraft::F16_CLP`, the
  constants reborn's "Asymmetric stores" uses; inferred: figure 64(a)'s proportional loop alone settles at 218 deg/s
  against its 308 deg/s command); the 0.12 loop corrects the rest, so unbalanced stores still roll the jet. The
  autopilot's rate command keeps the 10/(s + 10) path without the feedforward (with it the Sufa's autopilot landing
  crashed, `player_autopilot_flies_the_sims_three_jets`). The Adir flies the same figure (`data_set::F35I.roll`,
  inferred, §9.19). The Ra'am and TP-1538's jet keep control system A's roll (308 deg/s, 80 deg/s).
* **Yaw** (figure 65): figure 65(b)'s pedal gradient (±30°), faded out between α 20° and 30°; the stability-axis yaw
  damper (r − p α, (3s + 15)/(s + 15), 1.5 s/(s + 1), × 0.5) and lateral acceleration (19.32); the aileron-rudder
  interconnect 0.075 α minus figure 65(a)'s q̄/ps term; above α 29° 0.75 × yaw rate; 120 deg/s, ±30°.
* **Leading-edge flap** (appendix A): 1.38 α through (2s + 7.25)/(s + 7.25) − 9.05 q̄/ps + 1.45, a 0.136 s lag, 25
  deg/s, 0–25°.

Left out or inferred: the roll command's rate-limiting branches and the roll-rate notch filter (structural), the
differential tail (the δa = 20° tables are taken as the whole roll control), the trims; the integrator held at zero
with weight on the wheels (the F-16's switch; TP-1538 flies no ground phase); the full stick = the gradients' ends
(180 N pull, 80 N push, 75 N lateral, 480 N pedal); the speed brake opening at 30 deg/s. Signs (§9.2, the
`control_signs` test): a right stick rolls right through −δa, a right pedal yaws right through −δr.

The game's controls map onto it: the stick (pull positive) is the g command, the throttle lever (0.74 military) is
figure 66(b)'s travel (military at 77 %), the rudder is the pedal and, on the ground, the nose-wheel steering; the
gear lever moves the gear in 3 s.

**The SPD BRK switch (2026-11-18; the user: the speedbrakes worked only through the wheel-brake key).** The real
F-16's switch is on the throttle: aft is sprung and opens the speed brakes while it is held, so they stop where it is
let go; forward is a detent and closes them[^to-f16a] (page 1-118). The player's jet has it (`SixDof::sb_switch`,
`IafFlight.set_speed_brake_switch`), on a joystick button bound to Speedbrakes open / close: held it opens them at the
surface's 30 deg/s up to the jet's limit (43° with the F-16's gear down); let go, they stay. Speedbrakes close,
Shift + B, closes them.

The keyboard's B has its own rule (the user, 2026-12-31: "why not B just open or close the fully?";
`SixDof::set_speed_brake_key`, `IafFlight.set_speed_brake_key`):

| where B goes down | what it does |
|---|---|
| in the air | at the press: open or opening speed brakes close, closed ones open fully, to the jet's limit |
| on the ground, held | the wheels brake as with W; the speed brakes stay as they are |
| on the ground, let go within 0.25 s (`SB_TAP_S`, inferred) | the wheels brake for that moment, and the speed brakes open or close as in the air |

B pressed in the air and held through the touchdown brakes the wheels once they are down. A switch
key starts by its own key going down: Shift + B with Shift let go first leaves them closed (`terrain_view.gd`
`_cap_was_down`). They work in the air and on the ground, so a landing roll can brake on the wheels alone or on the
speed brakes alone. With the switch, the brake key (Wheel brakes (hold), W) is the wheel brakes only, on while
the key is held (the user, 2026-11-18; command 17 with p1 1, its release -1). A Modern IAF ground start is held by the
parking brake instead (`SixDof::set_switch`, [cockpit.md](cockpit.md) §5.7), released by its switch or key. MASTER
FUEL at OFF cuts the fuel to the engine as an empty tank does (`SixDof::fuel_feeds`); the fuel is in the F-16's tanks,
which ENG FEED and FUEL QTY SEL work ([cockpit.md](cockpit.md) §5.7, `sixdof/fuel.rs`). Brake damage (flag 5) leaves the speed brakes where they are.
An autopilot loop that asks for the brakes in the air still opens them. A jet flown without the switch (the AI's, and
the 1998 game's 6-DoF option) keeps one control: the wheel brakes on the ground, the speed brakes in the air. The
F-35I's speedbrake function takes the same keys (inferred: its real control is open). The cockpit models have no
SPD BRK switch to click (it sits on the throttle's grip, which takes no mouse). Tests:
`speed_brake_switch_opens_while_held_and_closes`, `the_speed_brake_key_…` (iaf-flight),
`modern-iaf/tests/test_switch_keys.gd`, `test_b_key.gd`.

### 9.12 The flight (stage (c))

`sixdof/flight.rs` (`SixDof`) is one flight: the jet, its control system, engines, gear, fuel and mass. `fm.rs`
(`Fm { Original, SixDof }`) holds either model behind `IafFlight`; `Fm::start` takes the 6-DoF when the type's
`bd.ibx` section has `Model = 6dof` (`iaf-sim fm` writes it into the sim's two sections) and the 6-DoF has
the jet (`jets::by_type`: F-16 → Barak, F-16I → Sufa, F-35I → Adir, F-15I → Ra'am, MiG-29A, G550; a model folder's
name such as `f16` resolves to its type through `data_set::find_type`). The original game's sections have
no `Model` key: `crates/iaf-flight/tests/fm.rs` checks every original type on both data sets flies the original model, bit for bit as
before. The autopilot drives either through the `autopilot::Host` trait (the `Aircraft` calls it made before, unchanged).

* **Frames.** NED inside, the game's ENU outside: (east, north, up) = (y, x, −z). `State` and `ApView` as the original
  gives them (position, velocity, body axes, Euler angles, α, β, g, Mach, RPM 60–100 % with the spool, afterburner
  stages, thrust, fuel, mass); the autopilot's attitude is the flight path's, as the original's.
* **Starts.** In the air: a level trim at the start's speed (α and stabilator from the 1 g balance, the engine's power
  from the drag), the control system settled on it. On the ground: gear down, brakes on, set on its struts at the first
  terrain height the game passes.
* **Fuel.** Fuel flow = thrust × TSFC (military's up to military, blending to maximum's over the afterburner range:
  F100-PW-229 0.76 / 1.94, F110-GE-100 0.64 / 2.05, F135 0.79 / 2.0 lb/lbf/h, the REAL rows' fuel flows over the
  ratings), never below the idle flow (military's TSFC × the static idle thrust × the density ratio, inferred); the
  mass and the inertia fall with the fuel (fuel and stores at the c.g., inferred). The game's stores add their mass,
  and their drag index × 10⁻⁴ as ΔCD on the F-16's 300 ft² wing (§9.18). Drop tanks fill at the start and a jettisoned tank takes its
  own fuel and capacity (`jettison_tanks`). A dead engine gives no thrust.
* **Mach** (inferred: TP-1538 is low-speed data and no public F-16 table covers high Mach): the normal force × the
  lift-curve slope's Mach factor of a wing of the jet's aspect ratio (DATCOM's subsonic 2πA / (2 + √(4 + A²(1 − M²)))
  relative to Mach 0, up to Mach 1.0; Ackeret's 4 / √(M² − 1) from Mach 1.4; linear between); the wave drag rising
  from 0 at Mach 0.9 to w at Mach 1.2, then w × (M / 1.2)^k, fit per jet (§9.15); the gear's ΔCD 0.02 (FM-0's);
  thrust above Mach 1.0 the line through Table VI's Mach 0.8 and 1.0 carried to Mach 2.0, held beyond.
* **The control system's limits**: each jet's g limits (the F-16s and the Adir +9 / −3, the Ra'am +8.1 / −2). The
  autopilot reads the stick as linear in g (its `ApView`: 1 g at the centre, MaxG / MinG at the ends); while an
  autopilot loop flies, the 6-DoF takes the stick as that g command instead of figure 62(e)'s gradient, and the
  lateral stick as a roll-rate command (full stick the flight data's MaxRollRate, as the original's roll channel)
  instead of figure 64's gradient: through the gradient the autopilot's small bank corrections rolled at a few deg/s
  and NAV circled its waypoints 4–5 km out.
* **Wind**: the mission's wind (`set_wind`, the original's vector) moves the air: the aerodynamics see the velocity
  through the air. In the air its light turbulence is added each substep (`near_ground::gust`, the function reborn's
  Better physics `wind` uses, docs/flight-model.md: vertical rms 0.1 × the wind speed below 300 m, 30 % of that from
  1,500 m; inferred); on the wheels the steady wind alone. The AoA probe reads the steady wind's flow (the gusts
  stay off the needle).
* **Ground effect** (2026-11-14): the functions reborn's Better physics `ground_effect` uses (`near_ground`,
  docs/flight-model.md): the lift × Helmbold's factor at A/φ, and the induced drag CL²/(πA) (Oswald factor 1,
  inferred) of the free-air lift replaced by McCormick's φ × that of the new lift. The wing's height is taken as the
  c.g.'s above the terrain (inferred: reborn's takes the wheels' height plus the gear clearance). The Barak at 1.7 m:
  lift ×1.06 (`ground_effect_and_gusts_from_the_shared_functions`).
* **Systems damage** (2026-11-14): the pilot's damage flags (docs/damage.md §5.2) read as the original reads them,
  through its functions (`aircraft::damage_bits`, `aircraft::stick_authority`): the engine (2, 16, 22; a twin's right
  engine 3, 17, 23) stops it, one engine of a twin halves the thrust; both afterburners (8, 9) stop the throttle at
  military; the fuel leak (10) burns a quarter of the type's FuelFlowAtMaxThrust on top, engine running or not;
  hydraulics (18) leave a quarter of the stick (the rudder keeps its authority); with total flight-control damage (24)
  the control system stops moving the surfaces and they stay where they were (inferred: the original forces a spin). Gear
  damage (7) freezes the gear lever in the shared `terrain_view.gd`, so the 6-DoF's gear stays where it is. Test
  `systems_damage_as_the_original_reads_it`.
* **Lesson failures** (2026-11-28, [training.md](training.md) §15, `sixdof/failures.rs`): a fire kept above minimum
  thrust takes hydraulic system A and then the engine (it does not relight); a flameout runs the engine down as an
  empty tank does; hydraulic system A holds the speed brakes where they are; system B leaves the gear to the ALT GEAR
  handle, the nose wheel castering and the brakes to the accumulators' 75 s; both generators failed hold the displays
  only on the emergency power (`start.rs` `gens_failed`); the standby gains give the control system the air data of
  sea level at 600 kt (gear handle up) or 230 kt (down) and fix the leading-edge flaps at 0° or 15°
  (`fcs.rs` `Sensors::standby_gains`, T.O. GR1F-16CJ-1 p. 3-108). Tests `failures::*` in `crates/iaf-flight/tests/sixdof.rs`.
* **The F-15s' fuel difference** (`Tanks::f15_moment`): the internal wing tanks' and the conformal tanks' right less left,
  × 7.5 and 5.6 ft (TO 1F-15E-1 fig. 6-1A), adds to the stores' moment. The tanks burn and fill evenly, so a normal flight has none; the dump
  (390 lb/min right, 260 left), a pump failed on one side and the CFT emergency transfer make one: after 4 minutes of dumping the jet rolls 2° in 5 s
  hands-off, and the attitude hold carries it.
* **Asymmetric stores and roll trim** (2026-11-14): the game's stores moment (`stores.rs` `roll_moment`, kg·m, the
  same call reborn's Better physics "Asymmetric stores" takes; a fuel tank × the external fuel left,
  `aircraft::tank_share`, as reborn's) rolls the jet with its weight × the load factor; the
  roll-rate command meets it as the real control system does, so hands-off the jet rolls slowly toward the heavy
  wing. The roll trim (`aircraft::step_roll_trim`, the same rocker, rate and ±66.8 deg/s authority of TP-1538
  figure 64 as reborn's) adds its roll rate to the roll-rate error, and is left out while an autopilot loop flies.
  Every 6-DoF jet takes the F-16's trim authority (they all fly TP-1538's control law). The stores' left / right drag
  index difference (the input reborn's original model turns into a sideslip bias) yaws the jet toward the draggier
  side at a quarter span out (inferred: the F-16's stations 3 / 7). Tests `one_heavy_wing_rolls_and_the_trim_holds_it`,
  `a_tank_rolls_while_it_holds_fuel_and_its_drag_yaws`.
  In the game a release reaches the 6-DoF through the shared `player_weapons.gd` `_push_stores` (the call reborn's
  model takes): `modern-iaf/tests/test_sim_release.gd` releases one of two MK-84 (SGL) from the Sufa in flight; the
  6-DoF's mass drops 925 kg at once, the left / right drag index differs by the bomb's 11.8 × 10⁻⁴, and hands off
  the jet rolls toward the bomb left (finish list W19).
* **The ground.** The touchdown check is reborn's (`aircraft::landing_limits`, reborn's Better physics "landing
  limits", docs/flight-model.md §10): a gear-down touchdown sinking slower than 4 m/s (≈ 13 ft/s, inferred: the
  F-16 manual gives no figure) with the wings within 10°, the nose above −5° and below 15° counts as a landing. The
  15° is the F-16's: "Nozzle, speedbrakes, and ventral fins may contact runway if 15-degree pitch angle is
  exceeded"[^to-f16a]. Faster is a sink-rate crash, banked or nose-down a landing crash, nose-up a tail strike; Easy
  landing doubles the limits, the gear in transit cuts them (×0.2, sink ×0.25), and the autopilot's landing keeps the
  original's 40 m/s as on reborn's model (test `touchdowns_meet_the_shared_landing_limits`). The c.g. within 0.5 m of
  the runway, or the belly with the gear up, is a crash. As the original's: water under the wheels and rough ground
  above 25.7 m/s are crashes, a touchdown on more than 10° of slope a landing crash, scenery under the jet (a roof, a
  tree top) a crash at any speed; "no crashes" and "invulnerable" pass everything.
* **The tail strike.** At every step, on the take-off roll, at a touchdown and after it, the tail meeting the runway
  is a "tail strike" crash. The tail is one point of the airframe definition's `tail_strike` (`deg`, `aft_m`): `aft_m`
  behind the main wheels on the line that rises `deg` from their bottoms with the jet standing on its struts at its
  weight, the slope under the jet included (`SixDof::tail_on_ground`). The Barak and the Sufa: 15°, the F-16
  manual's[^to-f16a], 4.9 m behind (the tail's end on our model, inferred). The F-35I: 21°, 3.9 m behind, read off
  our model (no public figure, inferred). The Ra'am and the AI-only jets have none: their touchdown's 15° limit
  stands alone. The struts pressed past their standing sag bring the tail lower: a touchdown at 14° that sinks
  3.9 m/s, or at 14.5° from 3 m/s, strikes; at 11–13° no sink inside the landing limits does, and a pull of 0.6 or a
  full pull at 155 kt lifts the jet off at 7–11° of pitch (probe runs, 2026-12-03). Easy landing doubles the angle,
  as it doubles the touchdown's limit. Test `the_tail_meeting_the_runway_is_a_crash`; the autopilot's landings
  of `landing_circuit_on_the_sixdof` (13.2–14.7° of pitch at 1.2–2.6 m/s of sink, the F-16s at 14.5° from 1.55 m/s)
  and the overhead patterns (tests/fm.rs) touch down clear of it. The model is drawn at the 6-DoF's c.g. (the
  definition's `cg_aft_m`, docs/aircraft-models.md §1.1), so its wheels turn where the 6-DoF's do and its tail meets
  the runway as the 6-DoF's does (test_wheels.gd: the tail clear on the wheels up to the rotation's 12°).

### 9.13 Stage (c) results

`cargo test -p iaf-flight --test sixdof -- --nocapture` (2026-11-03):

| test | the model | source | tolerance | verdict |
|---|---|---|---|---|
| neutral stick, Barak, 350 kt, 10,000 ft, 60 s (the control system's 1 g hold) | +16 m, 1.00 g | (design) | 60 m | ok |
| full pull at 550 kt, Barak / Sufa / Adir (2026-11-15) | 9 g after 1.92 / 1.90 / 2.13 s, peak 9.33 / 9.27 / 9.04 g | "about one and a half seconds"[^vanpatten]; under 9.5 g[^to-f16a] | 1.5 s + 50 %; < 9.5 g | ok |
| full pull at 440 KCAS (the source's KIAS taken as KCAS), 10,000 ft, Barak | 9.31 g | the corner's top end, 440 KIAS[^plaehn] | ≥ 9 g | ok |
| CAT III, 30,000 lb, full pull at 300 kt | α peaks 17.3°, settles within 0.32° of figure 1-44's line | 16–18°[^to-f16a] | < 18°, 0.6° | ok |
| full roll stick at 350 kt, CAT III / CAT I | 144 / 243 deg/s (0.59) | 0.6[^to-f16a] | ±0.06 | ok |
| deep stall (put in at α 60°, 20,000 ft), MPO rocking in phase | stays at α 59° hands-off; out after 9.4 s, 1,764 ft lost rocking; flying at 354 kt 20 s on | "one or two" cycles, "1000-1500 feet per pitch rock cycle"[^to-f16a] | < 30 s, < 4,500 ft | ok |
| full pull at 200 kt, Barak | α peaks at 26.6° | figure 63, appendix A: the limiter holds about 25° | ±3° | ok |
| roll from 1 g at α 25°, 30,000 ft, full stick (TP-1538's jet, at 186 kt, α 24.7°) | 90° in 2.32 s, 180° in 3.63 s | TP-1538 Table V, control system A: 2.6 s, 3.8 s | ±30 % | ok (−11 %, −4 %) |
| fuel flow, Sufa, military, sea level | 13,492 lb/h | 13,500 lb/h (the F-16I REAL row) | 3 % | ok |
| take-off roll through the control system (TP-1538's jet, 29,253 lb, maximum power, rotation at 170 kt to 12°, flaps down; 2026-11-15) | 2,201 ft, lift-off at 182 kt | 2,380 ft (SAC) | ±10 % | ok, −7.5 % |
| the same at military power (2026-11-15) | 3,623 ft, lift-off at 176 kt | 3,725 ft (SAC, intermediate) | ±10 % | ok, −2.7 % |

**The take-off roll, found (2026-11-15).** The roll was 23 % short because the test rotated at 150 kt, a clean jet's
afterburner rotation[^ni-f16], with the SAC's 29,253 lb. The model itself lifts off 6–12 kt after the pull starts,
as the manual's technique says (rotate 10–15 kt below the take-off speed to 8–12° of pitch, T.O. 1F-16A-1
p. 2-20[^to-f16a]). Both SAC rolls, at maximum and at intermediate power, fit one lift-off speed of about 180 kt
with the model's thrust; the thrust carried below Mach 0.2 (Table VI), the rolling friction and the stores' drag
move them by a few per cent only. So the take-off now rotates at 170 kt, the rotation speed quoted for an
air-to-air load (Falcon BMS forum, secondary)[^bms]; both rolls are within 10 %. A regression found on the same
forum ("70 kt plus 3 kt per 1,000 lb of gross weight", 158 kt here, its chart unnamed) gives a roll 30 % shorter
than both SAC figures and is not used. The F-16C/D's and F-16I's take-off speeds by weight are open (their
performance supplements are not public); the training course's reference is the model's own lift-off by weight at
military power (each jet's `course.takeoff_kt`, test `takeoff_reference_is_the_model_s_lift_off`).

**The sim's jets' take-off rolls (2026-11-25, test `sim_jets_take_off_rolls_between_the_sacs`).** The finish list's
"the Sufa lifts off after about 465 m at 180 kt" (a probe of 2026-11-03, before the rotation moved to 170 kt) was
checked against public figures. With the same technique (maximum power, the pull at 170 kt to 12°) at full internal
fuel: the Barak 1,415 ft (431 m) to 192 kt, the Sufa 1,672 ft (510 m) to 193 kt, the Adir 1,914 ft (583 m) to 195 kt,
the Ra'am 1,729 ft (527 m) to 195 kt. Their thrust to weight, 0.90–1.15, lies between the two USAF SAC figures quoted
by migflug.com[^sac-migflug]: the F-16A's 2,380 ft at 0.69 (which TP-1538's jet meets within 5 %, above) and the
F-15C's 1,250 ft ground run at 45,713 lb with four AIM-7F (about 1.04 with two F100-PW-220); every roll lies between
them, so the roll is not short: it follows from the thrust, which the SAC rolls validate. No F-16C/D, F-16I or F-35A
roll by weight is public (open).

**Tested and corrected (2026-11-03): two test setups.** The g test was first written as "9 ± 0.5 g at 450 kt"; there a
9 g pull needs α ≈ 21°, the α limiter takes 2 g away and the jet pulls 7.6 g, which is figure 63's design: the test
moved to 550 kt and states the limit. The roll test first trimmed by a pilot loop that settled at α 21–28° (roll times
from 1.9 to 3.5 s as α varied); it now starts from the computed 1 g trim at α 25° with the stick that holds it (figure
62(e) at 7.82 g, 0.78 of the pull).

**The validation rows on the 6-DoF** (`cargo test --release -p iaf-flight --test validation sixdof -- --nocapture`;
the same public figures as §5; "ok" inside, "close" within 10 %, "OFF" further; not tuned):

| test | Barak | Sufa | Adir | Ra'am |
|---|---|---|---|---|
| thrust SL static, military / full AB | 17,110 / 29,000 lbf ok / ok | 17,800 / 29,160 ok / ok | 28,000 / 43,000 ok / ok | 35,600 / 58,320 ok / ok (uninstalled, §9.24) |
| 1 g stall at the α limit, SL (`flight::stall_speed`, 2026-11-16) | 125 kt ok | 136 kt close | 128 kt ok (121–147) | 155 kt ok (155 KCAS; §9.24) |
| neutral stick, 60 s, 10,000 ft, military | +818 ft, to 643 kt **OFF** | +1,066 ft **OFF** | +1,164 ft **OFF** | +1,732 ft, to 554 kt **OFF** |
| max level speed, SL | 785 kt, Mach 1.19 ok (1.2) | Mach 1.19 ok | 750 kt, Mach 1.14 close (700 kt) | 818 kt, Mach 1.24 (-) |
| max level speed, 40,000 ft | Mach 1.99 ok (2.0) | Mach 1.99 ok (1.89–2.05) | Mach 1.60 ok (1.6) | Mach 2.28 **OFF** (2.0, secondary; the TO's figures outrank it, §9.24) |
| max roll rate, roll 0 → 90° at 350 kt (2026-11-16: the command ramped) | 266 deg/s **OFF**, 0.80 s **OFF** (0.55) | 261 close, 0.85 s **OFF** | 258 (-), 0.93 s (-) (the F-16's roll since 2026-11-16) | 177 (-), 1.00 s (-) |
| instantaneous turn, 420 kt, 10,000 ft | 21.4 deg/s at 7.7 g ok | 20.3 at 7.0 g ok | 20.0 at 6.7 g (-) | 15.2 at 5.3 g (-; its own lift, §9.24) |
| climb (Ps), SL, full AB | 57,456 ft/min close | 47,572 (-) | 40,149 (-) | 37,870 (-) |
| fuel flow military / full AB, SL | 10,911 / 63,618 lb/h ok / ok | 13,484 / 59,947 ok / ok | 22,066 / 89,458 ok / ok | 28,019 / 122,112 ok / close |

Why the OFF rows are OFF: the "neutral stick" row holds 1 g (the control system's design), so the height follows
the speed: at military the jets accelerate from 350 kt to 630–640 kt (the wave drag starts at Mach 0.9; no public
figure for the military top speed at 10,000 ft). The Adir's stall: TP-1538's lift curve on the F-35's wing area
(inferred) at 47,550 lb. The roll: see "The F-16's roll" below.

**The F-16's roll** (2026-11-14, finish list F2; `f16s_roll_at_the_shared_figure` in
`crates/iaf-flight/tests/sixdof.rs`: full right stick from wings level at 10,000 ft, military, 2 s; the figure
240 deg/s at 688 deg/s², docs/real-aircraft.md §8.2):

| jet, speed | steady rate (1.5–2 s) | peak | largest roll acceleration, first 0.5 s | 0 → 90° |
|---|---|---|---|---|
| Barak, 350 kt | 249 deg/s | 250 | 472 deg/s² | 0.80 s |
| Barak, 480 kt | 247 | 249 | 801 | 0.65 s |
| Sufa, 350 kt | 247 | 249 | 419 | 0.85 s |
| Sufa, 480 kt | 247 | 247 | 727 | 0.68 s |
| Adir, 350 kt | 246 | 247 | 344 | 0.93 s |
| Adir, 480 kt | 248 | 248 | 599 | 0.72 s |

Since 2026-11-16 (finish list, roll onset) the stick's rate command ramps at 688 deg/s² to the stick's rate, through
reborn's roll channel (`channels::Angle`, the original's `FUN_005adc70`, the rule reborn's Real F-16 rolls by:
240/688/2 + 90/240 = 0.55 s to 90°). Before, a first-order command of time constant 240/688 = 0.35 s started at
688 deg/s² and slowed (Barak 0.87 / 0.78 s, Sufa 0.88 / 0.80 s, Adir 0.92 s at 350 kt). The jet lags the command: the
flaperons move at 62 deg/s (Stepaniak, AFIT 1995) and reach the aileron that rolls 240 deg/s at 350 kt only after
about 0.3 s, so the onset is 420–470 deg/s² at 350 kt and 730–800 at 480 kt: within the measured 8–12 rad/s²
(460–690 deg/s², docs/real-aircraft.md §8.2) at 350 kt, above it at 480 kt. The public measure of the roll is the
time to 90°: MIL-STD-1797's Level 1 for this class of jet is 1.0 s up to about 550 KCAS, as NASA's F-16XL report plots it
(second-hand: the standard itself was not read), and the F-16XL (a modified F-16A with a digital flight control
system, in CAT III) took 0.84–1.0 s at 10,000 ft between 330 and 515 KCAS (read from its figure 10)[^tp-f16xl]. The
Barak and the Sufa meet that level with margin. No public figure for the production F-16's time to 90° was found, so
the validation table's F-16 rows (reborn's and the 6-DoF's) take this Level 1 as their reference: at most 1.0 s.
The 0.55 s of the command is not reachable on TP-1538's roll power (inferred): at 350 kt and 10,000 ft the full 21.5°
aileron rolls the Barak at about 660 deg/s² from rest against a roll damping of about 2.2 /s, so with the flaperons
at 62 deg/s the fastest 90° is about 0.81 s. With the flaperons' rate limit removed (a one-off run of
`f16s_roll_at_the_shared_figure` on 2026-11-26; the committed test keeps 62 deg/s) the Barak reaches 90° in 0.75 s, the
Sufa in 0.80 s and the Adir in 0.87 s. Tested and dropped (2026-11-16): an
aileron for the ramp's roll acceleration (Ix·ṗ / (q̄·S·b·Cl_δa)) added to the feedforward, 0.78 s at 350 kt (−0.02 s):
the loop already drives the flaperons at their rate. The test asserts the steady rate and the peak within 5 % of
240 deg/s and 90° within 0.82 / 0.87 / 0.95 s at 350 kt and 0.67 / 0.70 / 0.75 s at 480 kt (Barak / Sufa / Adir). Before F2 the Barak rolled at 218 deg/s and banked 90° in 0.80 s at 350 kt (the
Sufa 218, 0.83 s). The table above it reads 265–267 deg/s: its "max roll rate" is the largest frame-to-frame change
of the bank angle over 3 s, which the Euler angles inflate once the jet is past inverted. The steady rate is 2–3 %
above the figure: the loop leaves the moments the feedforward does not model (the rudder interconnect's roll, the
sideslip). Tested and dropped (2026-11-14): the feedforward on TP-1538's 10/(s + 10) command (0.80 s at 350 kt,
0.68 s at 450 kt) made the validation's bank-holding pilot oscillate ±50° about 80° (the flaperons hit their rate
limit at each reversal), so its turn row fell from 21.4 to 16.7 deg/s, and with the autopilot's command it crashed
the Sufa's landing; the tables' own Clp and Cl_δa at α instead of the two constants gave 254 deg/s steady, no
closer. Pitch and yaw are unchanged: full pull 8.44 g at 550 kt, α 26.6° at 200 kt, the turn rows 21.5 deg/s at
7.7 g (Barak, before 21.4) and 20.3 at 7.0 g (Sufa, the same), TP-1538's Table V roll 2.32 / 3.63 s, the stores'
roll and trim tests as before.

**The frame cost**: a budget, not parity (the orchestrator's decision of 2026-11-03): at most 20 µs per jet per 1/60 s
frame on this laptop (i7-1185G7), release build, enforced by `frame_cost_within_budget` in
`crates/iaf-flight/tests/fm.rs` (the median of 9 runs of 2,000 frames, so a busy machine's spikes do not count;
`cargo test --release -p iaf-flight --test fm`). Measured 2026-11-03 under the bench lock with other sessions' work
running: the 6-DoF 4.1 µs, FM-0 1.2 µs (two RK4 steps of four force evaluations and one control-system step per frame;
the atmosphere and the airframe built once per substep and frame). `tests/godot/_flight_bench.gd` stops the flight
model (`fm_stopped`) and measures the rendering; it flies the original data, which never reaches the 6-DoF.

### 9.14 A real flight on the 6-DoF

On 2026-11-03 the sim had no flying scene of its own (no terrain or missions: items B1, E2), so the flight ran as FM-0's did
(§7): the original game's scene (`--path iaf-reborn`, headless, `IAF_DEFAULT_SETTINGS=1`) with `IAF_ASSETS_DIR`
pointing at an overlay whose `install/resource/md` is the sim's own data, whose `[F-16]` section says `Model = 6dof`.
Mission 311 at Ramat David with Extras "F-16 version" = Sufa: the 6-DoF Sufa with the mission's stores (45,210 lb).
A scratch script flew it (`tv.scripted_stick` and the throttle, gear and brakes; the stick is the control system's g
command); the numbers are from its prints and the blackbox. 2026-11-03, on the fitted wave drag (§9.15):

| item | flight | public figure / test |
|---|---|---|
| lift-off | 174 kt, 17.0 s, 656 m (2,153 ft) of roll at full AB, rotation at 150 kt to 12° | FM-0's flight 169 kt, 2,150 ft (§7); F-16I open |
| top speed, full AB, 4,000 ft MSL (a second run) | 742 kt, Mach 1.14, at 123 s | ~Mach 1.2 at low level: close (−5 %; the fit is at its reference weight, clean; this jet carries 45,210 lb with stores) |
| level 450 kt at 4,000 ft | throttle 0.40 (below military) | (no public figure) |
| instantaneous turn, from 450 kt, 80° bank, full pull | 17.5 deg/s at 5.3 g, at 386 kt | the F-16I REAL row's ~20.9 deg/s at 7.8 g (22,000 lb, clean; uncertain): this jet carries 45,210 lb |
| climb, 450 kt, full AB, 30 s from 4,000 ft | 11,870 ft/min | (no public figure at this weight) |
| approach and touchdown | gear down at 260 kt, a 3° approach at 200 kt, touchdown at 195 kt sinking 482 ft/min (2.5 m/s) | the touchdown checks (3 m/s, inferred) pass |
| the rollout | a rough-ground crash: the script lands on the start point's line, and mission 311 starts on a taxiway whose approach end is rough ground (the original's rule: rough ground above 25.7 m/s) | open: a scripted landing on Ramat David's runway |

Before the ground-surface checks (commit 417993a6), the same approach ended in a landing: touchdown at 196 kt sinking
481 ft/min, stopped in 1,377 m (4,517 ft) on the brakes in 30 s (1 landing counted).

### 9.15 The wave drag: fit to public performance

**Not a sourced table** (the orchestrator's decision of 2026-11-03, within "real data only, inferred labelled"): no
public F-16 drag-rise table was found, and TP-1538's low-speed data with the 1998 Real rows' wave drag gave the Sufa
Mach 1.86 at 4,000 ft. Each jet's wave drag is two numbers, fit so its level top speed at its reference weight, full
afterburner, meets its published figures: ΔCD rises from 0 at Mach 0.9 to w at Mach 1.2 (the 1998 Real rows' shape),
then w × (M / 1.2)^k (`fit_wave_drag` in `crates/iaf-flight/tests/sixdof.rs`, ignored; the top speed is
`flight::top_speed`, the first speed where full-afterburner thrust no longer meets the level-trim drag). w comes from
the sea-level figure (only w acts below Mach 1.2), k from the 40,000 ft one. The Adir's sea-level 700 kt is the
F-35A's placard (inferred), not a thrust limit: it takes the Barak's k and w from 40,000 ft. The Ra'am has no wave
drag: its drag is a table by Mach and lift fit to the F-15E manual's charts with its engines (§9.24). A sourced table replaces
the fit when one turns up.

| jet | w | k | fit to | top speed, sea level | top speed, 40,000 ft |
|---|---|---|---|---|---|
| F-16D Barak (and TP-1538's F-16) | 0.0509 | 0.195 | Mach 1.2 SL, 2.0 at 40,000 ft (tests/validation.rs REFS) | Mach 1.20 | Mach 2.00 |
| F-16I Sufa | 0.0513 | 0.212 | Mach 1.2 SL, 2.0 at 40,000 ft (the F-16's; Block 50/52 1.89–2.05) | Mach 1.20 | Mach 2.00 |
| F-35I Adir | 0.0682 | 0.195 (the Barak's) | Mach 1.6 at 40,000 ft | Mach 1.14 (700 kt placard: not fitted) | Mach 1.60 |
| F-15I Ra'am | none: a drag table by Mach and lift (§9.24) | | TO 1F-15E-1's appendix A on -220s (§9.24) | Mach 1.24 | Mach 2.28 (the secondary Mach 2.0 is outranked by the TO) |

`top_speeds_meet_the_published_figures` pins these within 5 %. The validation rows fly the same jets to their top
speeds (§9.13): within 1 % of the fit.

### 9.16 The trailing-edge flaps (2026-11-11)

The F-16's flaperons are its trailing-edge flaps (TEFs): with the gear handle down they droop together, and the roll
command rides on top. The 6-DoF flies them on every F-16 (Barak, Sufa, TP-1538's) and the Adir; the Ra'am's flaps follow its flap switch
with the F-15E's speeds (§9.24). On the F-16s the game's flap key is the ALT FLAPS switch;
in Modern IAF it does nothing on the Adir (no flap switch), in the 1998 game's 6-DoF option it is the lever on every jet.

**The schedule** (`jets::tef_schedule`), from the F-16 flight manual[^to-f16cj]:
* gear handle down: 20° down "at all airspeeds below 240 knots"; above 240 kt less, "nearly/fully retracted at 370
  knots" (p. 1-120). Linear between 240 and 370 kt (inferred: the manual gives no shape). The airspeed is the
  equivalent airspeed from q̄ (inferred: calibrated airspeed at the approach heights);
* ALT FLAPS at EXTEND lowers them on the same schedule with the handle up ("Placing the switch to EXTEND lowers the
  TEF's only, depending on airspeed", p. 1-120). Every start has it at NORM, and the autopilot never moves it
  (`Host::flap_lever`);
* gear handle up and ALT FLAPS at NORM: 0°. The manual says the TEFs are also scheduled by Mach with the handle up (p. 1-120), but gives no
  values: streamlined (inferred). "TEF's retract when the LG handle is raised" (p. 2-21);
* the rate: 20° in 3.1 s, the gear's travel time, since the manual says "LG and TEF retraction occurs simultaneously"
  (p. 2-21; the rate itself inferred). A ground start sets them at 20° (the handle is down; the TO/LDG CONFIG light
  "illuminates on the ground if TEF's are not full down", p. 1-106);
* the Adir: the same schedule (inferred: no public F-35 flap schedule was found; its flaperons droop at low speed).

**The leading-edge flap** stays on TP-1538's appendix A schedule with α and q̄/ps (§9.11), the manual's own
description ("a function of mach number, AOA, and altitude", p. 1-118). Left out: the manual's 2° up with weight on
both main wheels (the tables start at 0°).

**The aerodynamics**: TP-1538 has no δtef data, so the increments come from elsewhere, linear in δtef, at 20°
(`aero::TEF_CL`, `TEF_CD`, `TEF_CM`):

| increment at 20° | value | how |
|---|---|---|
| ΔCL (normal to the flow) | +0.122 | the JSBSim / FlightGear F-16 model's CLtef[^fg-f16] (its source unstated); checked against the manual's approach speeds (§9.17) |
| ΔCD | +0.015 | FM-0's FlapsDragIndex 150 (§4), the same as the JSBSim model's CDtef |
| ΔCm (about 0.35 c̄) | −0.018 (nose down) | the added lift acting 0.15 c̄ behind the reference, less the tail's change in downwash (inferred) |

The control system trims the moment out: a g command, it holds 1 g, and the manual calls the "pitch transients
resulting from LG and TEF changes … mild" (p. 7-2).

**Test** (`flaps_with_the_gear_handle` in `crates/iaf-flight/tests/sixdof.rs`; `tef_increments` in `aero.rs`): a
steady 3° approach at 13° α, sea level, gear down, speed brakes at 43° (the manual's landing configuration), the
Barak at 19,600 lb:

| | flaps up | flaps 20° |
|---|---|---|
| calibrated speed | 138.1 kt | 131.2 kt |
| trimmed CL | 0.974 | 1.083 (+0.109: the stabilator's trim takes 0.013 of the 0.122) |
| stabilator | +1.47° | −0.24° (the flaps' nose-down moment) |

In flight the flaps reach 20° 3.1 s after the handle goes down and are up again 3.1 s after it is raised.

**The manual's approach speed** is checked in §9.17.

### 9.17 The approach speed against the manual (2026-11-11)

**The finding: TP-1538's speed-brake force tables give the speed brake lift.** Table III's ΔCZ,sb (printed p. 58) is
−0.39 at α 0°, −0.27 to −0.42 over α 0–15°: with the speed brake fully open the jet gains more lift than its wing
makes at 5° α. Its ΔCX,sb (p. 51) gives the same speed brake a drag of only 0.01 at α 0°. A split speed brake at the
tail adds drag, not lift. The JSBSim / FlightGear F-16 model[^fg-f16], built on the same tables and the cross-check the
plan names, takes both tables out ("TP 1538 is unreliable in this regard, these numbers makes no sense"; "Mistake in
TP 1538") and flies NASA TN D-8176's speed brake: a drag of 0.05 along the flow, × 0.9333 for the reference area (TN
D-8176 itself not read). The 6-DoF does the same (`aero::SB_CD` = 0.0467 at 60°, × δsb/60); TP-1538's ΔCm,sb
stays, as in the JSBSim model. The transcription is right: the JSBSim model's copy of the two tables has the same
values.

The approach test flies the speed brake at 43° (the manual's limit with the gear down), so the false lift was +0.25
in CL at 13° α, of the 1.22 the flaps-up approach flew. That was 12 kt of the 23 kt miss (a one-off run at 19,600 lb with the DATCOM flaps: 114.0 kt with the tables,
125.9 kt with the drag).

**The second part: the flaps' lift.** With the speed brake fixed, the DATCOM estimate of the flaps' lift (+0.24,
§9.16 before this change) still left the approach about 9 kt slow at the manual's weights. The JSBSim model's +0.122 (half
of it) is used instead. The other candidates were checked and are not the cause: the leading-edge flap's increment at
13° α (on its schedule, 19°; against the flap up it changes CL by −0.007 at 13° α, a one-off run), the wing area (300 ft², TP-1538 Table I, on both sides of the
equation), the dynamic pressure (sea level, true = calibrated speed), the c.g. (TP-1538's 0.35 c̄, the data's own
reference) and the α definition (TP-1538's α is the body α, and the 6-DoF reads the manual's AOA as body α: inferred).

**The check** (`approach_speed_against_the_manual`): T.O. GR1F-16CJ-1 figure 2-3 (p. 2-25)[^to-f16cj] gives the
13° α final approach for the GE129 engine as C 136 kt, D 138 kt at the basic operating weight plus full ammunition,
+ 4 kt per 1,000 lb of fuel / stores, + 8 kt at 11° α, ±5 kt by c.g. Its gross weights with pilot, oil, full
ammunition and two tip AIM-120 (p. 1-7) are the test's three weights; the two AIM-120 (157 kg each[^aim120]) add
2.8 kt (inferred: the basic operating weight taken without the tip missiles). The test asserts ±5 kt at 13° and at 11° α:

| weight | manual 13° / 11° α | before (speed brake lift, DATCOM flaps) 13° α | now 13° / 11° α |
|---|---|---|---|
| F-16C, 21,000 lb | 138.8 / 146.8 kt | 118.0 kt | 135.8 / 146.3 kt |
| F-16D PX II, 21,600 lb | 140.8 / 148.8 kt | 119.7 kt | 137.7 / 148.4 kt |
| F-16D PX III, 21,900 lb | 140.8 / 148.8 kt | 120.5 kt | 138.6 / 149.4 kt |

(The "before" column scales the 19,600 lb run's 114.0 kt by √(W / 19,600).) Opening the speed brake adds no lift:
it only slows the jet.

Open: FM-0 (§3) still takes TP-1538's ΔCX,sb at α 5° (0.036) as the speed brake's drag index; the speed brake's 43°
limit with the gear down (§9.6).

### 9.18 Stores drag (2026-11-14)

Every store, rack and tank carries a drag index (`drag` in `modern-iaf/data/db/weapons/*.json`, `rack_drag` in the
units' `allowed` racks). A drag index is 10⁴ × the drag coefficient referenced to the F-16's wing area, and a store's
index is referenced to that area too[^f16net-di]. The game sums them per side (`stores.rs` `init_weight_drag`) and the
6-DoF adds the sum × 10⁻⁴ × 300 ft² / the jet's own wing area × a factor by Mach as ΔCD along the flow
(`Jet::stores_dcd`): a store costs every jet the same drag force at the same speed. Stores inside the F-35I's bays add none (the unit's
`internal` stations, `loadout::sim_load`'s fifth value).

The F-16 manual's published indices were not at hand, so each index is inferred from the store's sourced diameter:
10⁴ × C × its frontal area / 300 ft², C the installed drag of its shape on that area (inferred): 0.15 a streamlined
tank on its pylon, 0.20 a finned low-drag bomb on its pylon, 0.25 a body with a guidance kit, 0.40 a finned missile on
its rail. A rack counts as one of its stores.

A drag index is the store's drag coefficient at Mach 0.8[^f16net-di], and a store costs more drag per index the
faster the jet flies. Each modern jet multiplies its stores' ΔCD by one factor by Mach, 1 at Mach 0.8, linear between
the points and held beyond the ends (`jets::RAAM_STORES`, `Jet::stores_mach`):

| Mach | 0.55 and below | 0.7 | 0.8 | 0.9 | 1.0 and above |
|---|---|---|---|---|---|
| factor on the index's ΔCD | 0.650 | 0.815 | 1 | 1.128 | 1.784 |

The curve is fit to the F-15E manual's figures with the Ra'am's drag and engines (§9.24): above all the high-altitude
cruise table's drag index columns (fig. A5-28, the fuel each index adds at each speed, all four heights together) and
the combat ceilings' spread with the index, its value at Mach 0.8 held at 1. The table's cells run from Mach 0.59 to
0.98, so the factor held below Mach 0.55 and above Mach 1.0 is inferred. The
Barak, the Sufa and the Adir fly the same curve (inferred: no F-16 or F-35 table with a drag index by Mach was found,
2026-12-16).

The MiG-29A, the Yak-130 and the G550 carry no curve (an index holds at every Mach), and the 1998
jets fly the original model, where an index holds at every Mach.

The same `drag` field also feeds the HUD's bomb impact prediction (`bombs.rs`
`predict_impact`, as m/s off the nose, the original's rule), and the falling bomb is solved to meet that point, so
the pipper and the impact stay together.

| store | index | store | index |
|---|---|---|---|
| AIM-9M / AIM-9X | 1.8 | GBU-38 | 5.3 |
| AIM-120 | 3.6 | GBU-39 | 2.5 |
| Python 5 | 2.9 | SPICE 1000 | 8.6 |
| Mk 82 | 4.2 | SPICE 2000 | 14.8 |
| Mk 83 | 6.9 | Delilah | 7.7 |
| Mk 84 | 11.8 | 370 gal tank | 19.1 |
| GBU-31 | 14.9 | 600 gal tank | 29.0 |
| | | 300 gal centreline tank | 23.0 |

Result (`stores_drag_follows_the_drag_index`, tests/sixdof.rs): two 370 gal tanks add the same drag force to all four
jets at 400 kt and 10,000 ft (within 3 %), cut the Sufa's sea-level top speed and raise its cruise fuel flow.

With a strike load (two 370 gal tanks, two Mk 84, two AIM-120, two AIM-9: index 72.6), at each jet's reference weight,
before the curve (an index the same at every Mach) and with it (2026-12-16; clean, nothing changes):

| jet | top speed, sea level / 30,000 ft | fuel flow, 10,000 ft 400 kt / 30,000 ft Mach 0.85 | drag at 160 kt, sea level |
|---|---|---|---|
| F-16D Barak | Mach 1.173 → 1.152 / 1.692 → 1.599 | 2,244 → 2,096 / 1,823 → 1,852 lb/h | 3,960 → 3,896 lbf |
| F-16I Sufa | Mach 1.173 → 1.152 / 1.685 → 1.593 | 2,828 → 2,652 / 2,336 → 2,369 lb/h | 5,254 → 5,191 lbf |
| F-35I Adir | Mach 1.125 → 1.114 / 1.421 → 1.378 | 4,267 → 4,085 / 3,629 → 3,664 lb/h | 8,849 → 8,789 lbf |
| F-15I Ra'am (its new drag and engines too, §9.24) | Mach 1.111 → 1.193 / 2.012 → 1.745 | 8,463 → 7,742 / 7,533 → 7,659 lb/h | 13,747 → 13,658 lbf |

A loaded jet flies about as before at cruise speeds, a little lighter on fuel low and slow, and the loads cost more
near and above Mach 1: the F-16s' top speed with this load falls 2 % at sea level and 5 % at 30,000 ft.

### 9.19 The F-35I's own aerodynamics (finish list F23; plan 2026-11-15, run and tuned 2026-11-16)

The user decided on 2026-11-14: "Infer the f35 (in both games)". No F-35 aerodynamic tables are public, so the Adir
keeps TP-1538's tables on the F-35A's wing (460 ft², 35 ft) and takes what differs from one set,
`iaf_flight::data_set::F35I`, which reborn's F-35I Real row reads too (sources and the full table: docs/f35i.md
§2.1). The source column says sourced (with its footnote), inferred (with the reasoning) or open.

| part | the F-35I set | source | how the 6-DoF uses it |
|---|---|---|---|
| α limit | 50° | sourced: "its 50 degree limit"[^lm-aoa] | `Jet::alpha_max` → `Fcs::with_alpha_max`: the limiter's two branches (15° and 20.4°), the α filter's range (30°), the departure prevention (29°) and the pedals' fade (20–30°) all move up by 50 − 25.2 = 24.8°; the AoA warning (`drag_x`) and the deep-stall flag move with them. The F-16s keep 25.2° (T.O. 1F-16A-1 figure 1-44), so their numbers are unchanged to the bit |
| α feedforward | 0.5 α to the stabilator, α held at 30° | inferred | TP-1538's 0.5 α offsets the F-16's own pitching moment over its α range; carried to 50° it would ask the integrator for 39° of stabilator (its limit is 25°) |
| high-α pitching moment | ΔCm 0 at 30° → −0.20 at 60° and above | inferred | TP-1538's tables lose their nose-down stabilator at 45° (Cm +0.025 at 50° with full nose-down δh +25°: the F-16's deep stall); the F-35A is controllable at its limit. Chosen 2026-11-16 from a sweep (from 20–40°, to 50–70°, −0.10…−0.40, full pulls at 150–400 kt): the first plan, 40° → −0.10 at 50°, overshot to 68° and at 300 kt stayed above 15° for 10 s under full push. This ramp (−0.13 at 50°) holds 50° within the stabilator's nose-up travel and recovers in 3.7–5.5 s. Below 30° the tables are untouched, so the approach keeps TP-1538's lift. Added in `Jet::forces` after `compressibility` |
| α-rate lead | 0.6 s on the limiter's second branch (1 g/deg above 20.4° + shift) | inferred | TP-1538's limiter leads α by the washed-out pitch rate (s/(s + 1)): it fades before the jet has climbed the 35° from 15° to 50°. Without the lead a full pull peaked at 63–68°; with it 50.7–52.2° (sweep of 0–1 s on both branches, 2026-11-16). Only on a jet whose limit is shifted: the F-16s' numbers are unchanged to the bit |
| lift | TP-1538's, no factor | inferred | checked against the approach (next row): within its weight's uncertainty, so no lift factor is fitted. Tried on paper the same day: a c.g. 5 % c̄ forward (the same nose-down margin at 50°) moved the trim at every α and needed the integrator past its limit at 50°: dropped |
| final approach | 152 KCAS at 13° α; 202 KCAS at 5.2° α; at 36,000 lb | sourced: speeds and α[^asf20]; inferred: the weight | `adir_flies_the_f35_figures`: both within 5 % (estimated on paper from the tables: about 147 and 208 kt) |
| 1 g stall | 134 kt at 47,550 lb | inferred: the approach / 1.3, × √(47,550 / 36,000) | `flight::stall_speed` (the slowest trimmed 1 g level flight within the α limit, power off, clean): 128 kt, within the test's 10 % (the lift peaks near 38°, before the 50° limit). The same function measures every 6-DoF jet's stall row in validation since 2026-11-16 (Barak 125, Sufa 136, Ra'am 155 kt, §9.24): the 1 s pull it replaced started at 0 m and, since the ground and gear (F1), met the ground (every jet read 60 kt) |
| g limits | +9 / −3 | sourced: +9 (docs/f35i.md §2.1); inferred: −3 (the F-16's) | `Jet::g_limits` |
| roll | 240 deg/s at 688 deg/s², flaperons 62 deg/s | inferred: the F-16's; open: no public F-35 figure | `Jet::roll`: the F-16's production command with its feedforward (§9.11); `f16s_roll_at_the_shared_figure` flies the Adir too (steady and peak within 5 %, 90° within 1.1 s at 350 kt, 1.0 s at 480 kt: inferred bounds for its inertia) |
| speed brake | the F-16's drag at 60°, no gear-down limit | sourced: the function (docs/f35i.md §2.1); inferred: the drag | finish list F12's `F35_SPEED_BRAKE` (`jets.rs`) |
| top speeds | Mach 1.6 at 40,000 ft | sourced (docs/f35i.md §2.1) | unchanged: the wave-drag fit (§9.15) |
| sustained turn 4.6 g, climb | — | sourced: 4.6 g, the F-35A's specification since 2012 (lowered from 5.3), and its 0.8 → 1.2 Mach acceleration 8 s longer than specified[^dote-2012]; open: the turn's Mach and altitude and the acceleration's time (not public; searched again 2026-11-25), no climb figure | not asserted: without its condition the 4.6 g cannot be flown |

Checks the test makes beyond the figures: full pulls at 150, 200, 300 and 400 kt, 10,000 ft, peak, and after 8 s
hold, within 3° of 50°, with |β| under 5° (no departure: TP-1538's Cnβ,dyn stays positive to 55°, worked out
from the tables); a full push then brings α below 15° within 6 s (a centred stick is a 1 g command, so at ~100 kt it rightly
stays near the limit), and a full pull at 550 kt peaks between 8 and 9.5 g. Reborn's model has
no α: it takes the set's g limits, roll and stall floor (the unit test `f35_set_feeds_both_games`).

### 9.20 The jets' limits (2026-11-19)

Passing a limit has consequences on the 6-DoF (`sixdof/limits.rs`, applied each integrator step by
`SixDof::check_limits`). A limit is the placard; the structure gives way past its design margins, not at it. The
original model never reaches these rules.

| limit | Barak, Sufa | Adir | Ra'am | source |
|---|---|---|---|---|
| g, symmetric | +9 / −3 | +9 / −3 | +8.1 / −2 | `Jet::g_limits` (§9.11) |
| speed | 800 KCAS, Mach 2.05 | 700 KCAS, Mach 1.6 | 800 KCAS, Mach 2.5; by its load less (below) | F-16: the flight manual p. 5-2[^to-f16cj]; Adir: the F-35A placard (inferred, §9.9) and Lockheed Martin's top speed[^lm-f35]; Ra'am: inferred |
| gear down or moving | 300 KCAS, Mach 0.65 | the F-16's | the F-16's | F-16: figure 5-6[^to-f16cj]; Ra'am: the F-16's (inferred, below)[^bms-f15]; the one source is the aircraft definition's `gear_limit` (`airframe.json`), which the 6-DoF and the game's gear damage both read |
| main tyres | 225 kt ground speed | the F-16's | the F-16's | F-16: p. 5-2[^to-f16cj]; others inferred |
| brakes | 23.5 million ft-lb a brake | 33.1 million | 48 million (§9.24) | F-16: p. 5-2[^to-f16cj]; Adir: inferred (below); Ra'am: TO 1F-15E-1 section III[^to-f15e] |
| load categories | CAT I / CAT III | none | none | the F-16's STORES CONFIG switch |

**g and speed.** Each step in the air the load factor and the speed get one of four grades:

| grade | load factor | speed | what happens |
|---|---|---|---|
| over | 9.5 / −3.2 g of the F-16's 9 / −3 (the same fractions on every jet) | past the limit | counted (the manual's over-g report and inspection, p. 5-3[^to-f16cj]); nothing breaks |
| damage | 1.15 × the limit | 1.1 × the limit | the structure is damaged: drag +0.01 ΔCD, it then fails at 1.3 × the limit; the game shows "Structural damage", the master caution and Betty "Caution" |
| failure | 1.5 × the limit (once damaged: 1.3 ×, inferred) | 1.15 × the limit (flutter) | the airframe fails: crash reason `structure` |

The structure carries its limit load "without detrimental permanent deformation"[^cfr25-305] and its ultimate load,
1.5 × the limit, without failure[^cfr25-303]; taking the same 1.5 for the military jets, the 15 % to damage and the
15 % flutter margin on the speed are inferred. The airframe is checked in the air only: a touchdown's loads are the
landing limits' (§9.12). The F-16's control system holds the jet near 9.3 g at most (§9.13; 9.51 g low down at high
speed) and a full push near −3 g (§9.11, the push and the g limiter, the pitch loop at high q̄), so a normal full
pull or push never damages it; the MANUAL PITCH override, a dive past the limit speed or a category III load rolling
do.

**Category III loads.** A category III load (`stores.gd` `loading_category`) has a rolling limit of 0.8 × the
symmetric one while the roll rate passes 20°/s (the manual's definition of a rolling manoeuvre, p. 5-4[^to-f16cj];
the 0.8 is inferred, the real figures are in the stores supplement). Past about the CAT III limiter's α the load
also takes the jet's directional stability away: ΔCn = −0.1 × (α − the CAT III line's α at the jet's load factor) × β (rad), inferred, so
at the CAT I limiter's 25° the jet yaws off within seconds; at CAT III the limiter keeps it near the CAT III line, as the manual's
warning says ("the limiter then gives no protection against a departure", p. 5-4[^to-f16cj]).

**The F-15s' load limits** (`limits.rs` `Carriage`, the definition's `carriage`). The lowest limit of what is aboard holds,
for the player's jet (`SixDof::set_load`, from the stations' weapon types); an AI jet keeps the table's.

| aboard | the Ra'am (TO 1F-15E-1 figs. 5-3, 5-4, 5-7 to 5-9) | the Baz (TO 1F-15A-1 figs. 5-3A to 5-6) |
|---|---|---|
| conformal tanks | 700 KCAS, Mach 1.8 (always on, with the two LANTIRN pods: fig. 5-8, read off the chart; the tanks alone Mach 2.0) | 700 KCAS, Mach 2.0 (`BAZ_CFT`) |
| AIM-7 | 650 KCAS, Mach 1.4 | — |
| a fuel tank (a pod: inferred) | 660 KCAS, Mach 1.5 | 660 KCAS, Mach 1.5 |
| a bomb | 660 KCAS, Mach 1.4 | 700 KCAS, Mach 1.4 (with a tank 660) |
| the gear with a tank, a pod or a bomb | 250 KCAS | 250 KCAS |
| rolling faster than 20°/s, × the symmetric g | 0.91; with bombs 0.82 | 0.8 |

The GBU-10's Mach 1.2 and the AGM-65's 1.1 are taken with the other stores' 1.4; the AIM-120 has no line of its own. The built-in pods count as no store for the gear (inferred). The rolling
limit is counted as an over-g and damages nothing: the control system's full pull in a roll passes it (the Baz at 450 kt: 9.4 g). The OWS
does not take the roll: its pages give no roll term. The autopilot's landing waits for the lower gear speed
(`SixDof::gear_wait`). At full afterburner low down the clean Ra'am passes 1.1 × its 700 KCAS within 4 minutes and
damages itself.

**The F-15s' speed warning.** Past its speed limit the player's F-15 shakes: the high-angle-of-attack buffet's shake of the
cockpit's view (§9.28) at its full strength from the limit, rising to 2.5 times it at 1.1 × the limit, where the
damage begins (`limits.rs` `overspeed_shake`, inferred). The real jet gives the airspeed and the Mach number on the
HUD and the Mach / airspeed indicator only: neither TO's overload warning system (g) nor its voice warnings (TO
1F-15E-1 pp. 1-35, 1-39) hold a speed warning. The F-16s and the F-35I give none here either. Every stored mission and lesson
stays under the limits: the fastest leg is 900 km/h (486 kt) against 650 KCAS, the lowest limit, and the scripted flights
of eight F-15 lessons reached 590 KCAS and Mach 1.02 at most, 240 KCAS with the gear out.

**Gear, tyres and brakes.** The gear down or moving past its speed is damaged (flag 7: it stays where it is,
docs/damage.md §5.2), from the 6-DoF itself; the game's own Real gear limit (`player_damage.gd` `gear_overspeed`)
still checks the gear down and locked. A main tyre on the runway past its ground speed bursts: its wheel runs on the
rim (rolling friction 0.3, side 0.3, no brake; inferred) and the jet pulls to that side. The brakes take up the
braking's power (braking friction × the main struts' loads × the ground speed) and cool over 15 minutes (inferred);
past their energy they fade, to nothing at 1.25 × it. The Preferences' Invulnerable turns every consequence here
off.

**Hot brakes and wheel fires** (`limits.rs` `BrakeHeat`, `Brakes::heat`; the definition's `brake_heat`). Each main
wheel's brake holds its own heat. A long, heavy or fast stop, or an aborted take-off, takes it past these energies, in
million ft-lb on one brake:

| | hot: the fuse plug may let the tyre down | a wheel fire | the brake's limit | the tyre goes down after |
|---|---|---|---|---|
| Barak, Sufa | 10.5 | 17 | 23.5 | 3 to 15 min |
| Adir | 14.8 | 24 | 33.1 | 3 to 15 min |
| Ra'am, Baz | 23 | 35.5 | 48 | 3 to 20 min |

- *Sources.* The F-16's limit is p. 5-2's, its 15 minutes p. 3-28's and its 3 minutes the danger zone's on p.
  5-2[^to-f16cj]. Its 10.5 million is T.O. 1F-16CJ-1-1 p. B3-20's caution zone, second-hand: a search engine's quote of
  an Air Force safety magazine's column[^brake-column]. The F-15E's 23 and 48 million and its 20 minutes are its "Brake
  overheat"[^to-f15e]; the Baz takes them (inferred: TO 1F-15A-1 gives no figure).
- *Inferred.* The fire's energy, half way between the other two; the F-15s' 3 minutes; all of the Adir's (the F-16's ×
  1.41, the energy of a stop from 150 kt at 1.4 × its reference weight against the F-16's).
- *The tyre.* The plug melts by the most the brake took: the longest time at the first energy, the shortest at the
  fire's. The parking (holding) brake melts it three times as fast: the manual has the brakes released "to minimize heat
  transfer between the brake surfaces and the wheel" (p. 3-28[^to-f16cj]; the three inferred).
- *The fire.* It starts 15 s after the brake passes its energy. A jet that stands has it put out by the fire crew after
  90 s; the wind of the flight blows it out after a lift-off (all inferred).
- *What the pilot gets.* None of the jets has a light for it. The ground crew says on the radio that a brake smokes,
  that a wheel burns, and that the fire is out; from outside the wheel smokes or burns; the tyre's bang is heard and the
  jet pulls to that side.
- *What to do* is on the notebook's EMERGENCY tab: clear the runway, stop away from other jets with the nose into the
  wind, no parking brake, and with a fire stop at once and shut down once the crew is there (pp. 3-28, 3-29[^to-f16cj];
  "Brake overheat"[^to-f15e]).

A brake cools for good at a quarter of its first energy (inferred). The autopilot's landings do not heat the brakes, so
the AI's jets have neither.

**Centre of gravity.** The fuselage tanks move the c.g.: the aft system's 2.0 m behind the reference c.g. (0.35 c̄),
the forward system's 2.97 m ahead, so the full tanks balance at the reference (inferred: the tank arms are not
public). ENG FEED left at FWD moves the c.g. aft (the forward system feeds the engine and the aft tanks), at AFT
forward. The wing and external tanks and the stores sit at the reference c.g. (inferred), so they move it only by
their mass. The aerodynamics take the c.g. through TP-1538's c.g. terms (§9.2). The aft limit is taken as 0.38 c̄
(inferred; the real one is in a supplement): with ENG FEED left at FWD the c.g. passes it, and behind it the
jet is less stable in pitch and overshoots the α limiter. The real jet gives no cue but the fuel gauge's pointers.

The tests: unit tests in `limits.rs` (`hot_brakes_melt_the_plugs_and_burn`); `crates/iaf-flight/tests/sixdof.rs` flies
each limit (`over_g_damages_then_breaks_the_airframe`, `overspeed_and_flutter`, `gear_tyres_and_brakes`,
`the_cg_and_a_category_iii_load`).

### 9.21 The MiG-29A, the first AI type of its own (2026-11-22)

The enemy fighter plan's step 1 ([ai-plan.md](ai-plan.md) K2, X2): the MiG-29A (9.12) flies on the 6-DoF by
[research/enemies.md](research/enemies.md) §4.2's route. No MiG-29 aerodynamic tables are public, so it keeps
TP-1538's tables on its own wing, as the F-35I does (§9.19). It is an AI jet: type 1020 (ours), the aircraft definition
`shared/extra/planes/mig29a/airframe.json` (`fm` "MiG-29A", `sixdof`), `data_set.rs`'s MiG-29A row on the `[F-16]`
section (so no setup step writes a new section) and `sixdof::jets::mig29a`. The 1998 MiG-29 (type 180) is another type
and is unchanged.

| part | the MiG-29A | source |
|---|---|---|
| wing | 38 m², span 11.36 m (TP-1538's tables on it; inertia and chord scaled as §9.9) | sourced[^w-mig29]; inferred: the scaling |
| masses | empty 11,000 kg, internal fuel 3,500 kg (reference 14,500 kg), maximum take-off 18,000 kg; with its record's 2 R-27R and 4 R-73 (926 kg, in kg by the stores weight fix) 15,426 kg on the runway, against a published gross 14,900 kg | sourced[^w-mig29]; the missiles' masses their records' |
| engines | two RD-33: 49.4 kN dry, 81.3 kN with afterburner; 75 / 188.1 kg/(kN·h); idle → military 3.0 s | sourced: thrust[^w-mig29], fuel use[^w-rd33]; inferred: the spool (the F100's); open: the lapse with Mach and altitude, TP-1538's F100 shape (§9.7) |
| g limits | +9 / −3 | sourced: +9[^w-mig29]; inferred: −3 (the F-16's) |
| α limit | 26° | second-hand: 24–28° by variant and the limiter's setting, a lift coefficient of 1.5 at 26° (forum posts quoting manuals, [research/enemies.md](research/enemies.md) §4.2); open until a manual gives it |
| final approach α | 10° (`Jet::final_alpha`; the F-16s' and the Adir's 13°) | second-hand: the flare "begins at α 10 and ends at α 12", 280 → 260 km/h (a DCS forum post quoting the manuals)[^dcs-mig29-flare] |
| roll | TP-1538's control system A (as the Ra'am) | open: no public MiG-29 roll rate (searched 2026-11-25: a forum quotes 160 deg/s naming no source, and recalls a manual chart, unseen; not used) |
| gear | wheelbase 4.25 m, track 2.65 m, the wheels 1.61 m below the model's origin | inferred: measured from our model's gear hinges (FlightGear's `MiG-29.xml`); no public figure |
| limits | 810 KCAS (1,500 km/h), Mach 2.3; the F-16's gear, tyres and brakes | inferred: its published top speeds as placards (`limits::MIG29`) |
| wave drag | (w, k) = (0.0434, −0.427): Mach 1.225 at sea level, 2.3 at 40,000 ft | fit (`fit_wave_drag`, §9.15) to its published 1,500 km/h low down and Mach 2.3 at altitude[^w-mig29]; the altitude inferred (40,000 ft, as the other jets') |
| speed brake, nose-wheel steering, start sequence, flaps | the F-16's | inferred |

**Results** (`mig29_flies_its_figures`, `top_speeds_meet_the_published_figures`, validation's
`sixdof_jets_against_public_data` row "MiG-29A"; 2026-11-22):

| figure | the 6-DoF | published |
|---|---|---|
| top speed, sea level | 816 kt (Mach 1.24) | 810 kt (1,500 km/h) |
| top speed, 40,000 ft | Mach 2.30 | Mach 2.3 at altitude |
| climb (Ps at 350–430 kt near sea level) | 279–281 m/s (55,300 ft/min) | 330 m/s |
| full pull at 200–400 kt, 10,000 ft | α 24–25°, no sideslip | the α limit 24–28° |
| full pull at 550 kt | 9.3 g | +9 g |
| service ceiling (0.5 m/s of excess power) | at least 20,000 m (the atmosphere's top, atmosphere.rs) | 18,000 m |
| 1 g stall, sea level | 120 kt | landing 127 kt / 1.1 |
| fuel flow, military / full afterburner | 16,270 / 71,950 lb/h | about 17,100 / 67,400 lb/h |
| touchdown (the AI's landing in `four_ship.rs`'s `mig29_ground_run_at_ramon`, its stores set to 2 t: heavier than its record's 926 kg) | 150 kt at 5° pitch | 235–260 km/h (127–140 kt) clean, second-hand |

Open: the ceiling runs high, as every 6-DoF jet's does by the same measure (the Sufa about 19,000 m against its
15,240 m: the thrust and drag at altitude, TP-1538's thrust held above Mach 2); the neutral-stick hold at 10,000 ft on
military power accelerates to 644 kt and climbs 994 ft in 60 s (its thrust to weight); the real jet's better nose
pointing below 200 kt and worse energy above it ([research/enemies.md](research/enemies.md) §4.2) are a tuning note for its manoeuvring (K4), not
data. At the F-16's 13° final α the flare carried it past the 15° tail strike (tried 2026-11-22, dropped: the
second-hand 10° is used); the Sufa lands at 14.8–14.9° on the same law, close to that limit.

### 9.22 The G550, the Eitam's flight (2026-11-25)

The Eitam ([../../docs/ai.md](../../docs/ai.md) §24.3) flies on the 6-DoF as the MiG-29A does (§9.21; [ai-plan.md](ai-plan.md)
X2): TP-1538's tables on the Gulfstream G550's wing, its weights, its engines and its limits. It is an AI aircraft:
type 1021 (ours), the aircraft definition `shared/extra/planes/eitam/airframe.json` (`fm` "G550", `sixdof`),
`data_set.rs`'s G550 row on the `[F-16]` section and `sixdof::jets::g550`. It is placed in the air and never lands.

| part | the G550 | source |
|---|---|---|
| wing | 1,137 ft² (105.6 m²), span 28.50 m, aspect ratio 7.69 (span² / area; lissys.uk gives 7.36 for its trapezoidal reference wing) (TP-1538's tables on it; inertia and chord scaled as §9.9) | span sourced[^w-g550]; area second-hand (lissys.uk's G550 geometry)[^lissys-g550]; inferred: the scaling |
| induced drag | the tables' (the F-16's aspect ratio 3) re-referenced to 7.69: ΔCD = CL² / (π · 0.8) · (1/7.69 − 1/3) (`aero::aspect_drag`, `Jet::high_aspect`; the fighters keep the tables') | inferred: Oswald's e 0.8 |
| masses | operating 54,500 lb ("gross weight"), fuel 36,500 lb to the maximum take-off 91,000 lb (capacity 41,300 lb); 12,000 kg of fuel on station | sourced[^w-g550]; inferred: the fuel on station; open: the CAEW's mission system, taken inside the operating weight |
| engines | two BR710 C4-11: 15,385 lbf each × 0.65 (`jets::BR710_FIT`); no afterburner; TSFC 0.6414 lb/(lbf·h); idle → military 5 s | sourced: the rating[^w-g550]; second-hand: the TSFC[^lissys-g550]; fit: 0.65 to the ceiling (below); inferred: the spool; open: the lapse, TP-1538's F100 shape (§9.7) |
| g limits | +2.5 / −1 | a transport category aeroplane's limit load factors for its weight[^cfr-25-337] |
| α limit | 14° | inferred: a swept transport wing's stall |
| limits | Mmo 0.885, 340 KCAS (`limits::G550`) | Mmo sourced[^w-g550]; inferred: the 340 KCAS (no public Vmo found) |
| wave drag | (w, k) = (0.05, 0): from Mach 0.9 | inferred: above its Mmo, so its cruise has none |
| gear, roll, speed brake, nose-wheel steering, start | wheelbase 45 ft, track 14 ft, the c.g. 2.4 m up; TP-1538's control system A; the F-16's | inferred: unused in the air |

The BR710 on the F100's lapse at its full rating climbed at 12.5 m/s at 41,000 ft and Mach 0.80 and held 0.5 m/s above
64,000 ft: the F100's lapse keeps a low-bypass engine's thrust high up, a high-bypass fan's falls faster (inferred).
The thrust × 0.65 meets the published 51,000 ft ceiling (49,000 ft with the dry engine of §9.23, within its test's 49,000–53,000); 0.60 gave 48,000 ft, 0.70 55,000 ft (2026-11-25). Its
sea-level thrust is then low, which no flight of it uses.

**Results** (`the_g550_meets_its_published_figures` in `crates/iaf-flight/tests/sixdof.rs`, `crates/iaf-ai/tests/eitam.rs`;
2026-11-25; mission weight, military power):

| figure | the 6-DoF | published |
|---|---|---|
| excess power at 41,000 ft, Mach 0.80 / 0.85 | 3.6 / 5.1 m/s (710 / 1,000 ft/min; 2026-12-10, the dry engine of §9.23) | cruises at both[^w-g550] |
| service ceiling (0.5 m/s of excess power) | 49,000 ft | 51,000 ft[^w-g550] |
| on station for an hour (the steer loop, 25° of bank) | height within 5 m, speed within 1 m/s, bank at most 25.3° | |
| the retreat | from Mach 0.80 to 0.85 (250.5 m/s at most) while it turns away | Mach 0.85 the high-speed cruise[^w-g550] |
| CPU | 0.10 ms a frame with its autopilot (release, this laptop under load) | |

The steer loop's speed law is proportional only (a lever of 0.7 at no error): it held the G550 12–15 m/s fast, so the
Eitam sums its speed error into the asked speed while the lever is inside its travel (`eitam::SPEED_I`; inferred).
Open: the CAEW's own weight and drag (its radomes), the BR710's real lapse.

### 9.23 The Yak-130, Iran's trainer on patrol (2026-12-10)

Iran's Yak-130 ([campaign-plan.md](campaign-plan.md) §3; [../../docs/ai.md](../../docs/ai.md) §18.5) flies on the 6-DoF as
the MiG-29A does (§9.21): TP-1538's tables on its wing, its weights, its engines and its limits. It is an AI jet: type
1030 (ours), the aircraft definition `shared/extra/planes/yak130/airframe.json` (`fm` "Yak-130", `sixdof`),
`data_set.rs`'s Yak-130 row on the `[F-16]` section and `sixdof::jets::yak130`.

| part | the Yak-130 | source |
|---|---|---|
| wing | 23.52 m², span 9.84 m, aspect ratio 4.1 (TP-1538's tables on it; inertia and chord scaled as §9.9) | sourced[^w-yak130]; inferred: the scaling |
| induced drag | the tables' re-referenced to 4.1 (`Jet::high_aspect`, as the G550's, §9.22) | inferred: Oswald's e 0.8 |
| masses | empty 4,600 kg, internal fuel 1,700 kg, maximum take-off 10,290 kg | sourced[^w-yak130] |
| engines | two AI-222-25: 24.52 kN each × 0.7 (`jets::YAK130_THRUST_FIT`); no afterburner, so above military the thrust keeps Table VI's military column (`EngineSpec::afterburner`); TSFC 0.66 kg/(kgf·h); idle → military 3.0 s | sourced: the rating[^w-yak130], TSFC[^w-ai222]; fit: 0.7 to the climb (below); inferred: the spool; open: the lapse, TP-1538's F100 shape (§9.7) |
| g limits | +8 / −3 | sourced[^w-yak130] |
| α limit | 35° | sourced: a prototype in stabilised flight at 35°, its peak 41°[^fi-yak130]; inferred: 35° as the control system's limit |
| limits | 572 KCAS, Mach 0.93 (`limits::YAK130`) | sourced: the top speeds[^w-yak130]; inferred: as placards |
| wave drag | (w, k) = (0.135, 0): from Mach 0.9, 0.013 at Mach 0.93 (`fit_yak130`) | fit: Mach 0.93 at 20,000 ft (572 kt true is Mach 0.93 near that height: inferred) |
| gear, final approach α | the MiG-29's model's gear (wheelbase 4.25 m, track 2.65 m) and α 10° (§9.21) | inferred: it is drawn with the MiG-29's model until its own |
| roll, speed brake, nose-wheel steering, start | TP-1538's control system A; the F-16's | inferred: no public figure |

At its full rating, on the F100's military lapse and the F-16's drag, it climbed at 117 m/s at sea level and 300 kt
against its published 65 m/s, and flew level to Mach 1.45 at 20,000 ft without a wave drag. The thrust × 0.7 meets the
climb (0.6 gave 57 m/s, 0.8 86 m/s; `fit_yak130`, 2026-12-10), as the G550's thrust was fit to its ceiling (§9.22);
its static thrust and fuel flow are then 70 % of the published ones. The wave drag from Mach 0.9 stands in for the
trainer's drag rise (inferred). A dry engine's thrust above military keeps Table VI's military column: its
afterburner column scaled to the rating rises with the ram far more (tried 2026-12-10: the Yak-130 climbed at 152 m/s).

**Results** (`yak130_flies_its_figures` in `crates/iaf-flight/tests/sixdof.rs`, `sixdof_jets_against_public_data` in
`crates/iaf-flight/tests/validation.rs` with `IAF_JET=Yak-130`; 2026-12-10; reference weight, full power):

| figure | the 6-DoF | published |
|---|---|---|
| level top speed, 20,000 ft | Mach 0.93 (568 kt) | Mach 0.93, 1,060 km/h[^w-yak130] |
| level top speed, sea level | 597 kt (Mach 0.90) | no altitude given |
| α held in a full pull, 200–350 kt | 34.0–35.2° | 35° (above) |
| full pull at 450 kt | 8.2 g at its peak | +8 g |
| 1 g stall, sea level | 93 kt | landing 103 kt[^w-yak130] (/ 1.1: 94 kt) |
| climb (excess power), sea level | 71 m/s at 300 kt (13,800 ft/min at 333 kt) | 65 m/s[^w-yak130] |
| service ceiling (0.5 m/s of excess power) | about 16,500 m | 12,500 m[^w-yak130] |
| static thrust; fuel flow, military, sea level | 7,717 lbf; 5,076 lb/h | 11,025 lbf; 7,280 lb/h (TSFC 0.66) |

Open: the ceiling runs high, the engine table's lapse shared by every 6-DoF jet (the MiG-29A's 20,000 m against
18,000, §9.21); the AI-222's lapse; the roll rate; its own gear, once its own model is drawn.

[^dote-2012]: Director, Operational Test and Evaluation, FY2012 Annual Report, "F-35 Joint Strike Fighter" (the F-35A's
    sustained turn specification from 5.3 to 4.6 g, the 0.8 to 1.2 Mach acceleration 8 s longer; no Mach or altitude
    given), read through GlobalSecurity's copy,
    https://www.globalsecurity.org/military/library/budget/fy2012/dot-e/dod/2012f35jsf.pdf
[^lm-aoa]: Lockheed Martin press release, 19 November 2012, quoted by SLDInfo, "The F-35 and High Angle of Attack
    Flight Testing" ("rapidly expanded its high angle of attack (AOA) test envelope to its 50 degree limit in only four
    flights"), https://sldinfo.com/2012/11/the-f-35-and-high-angle-of-attack-flight-testing/
[^w-yak130]: Wikipedia, "Yakovlev Yak-130" (span 9.84 m, wing 23.52 m², empty 4,600 kg, 1,700 kg of fuel, 10,290 kg
    maximum, 2 × AI-222-25 of 24.52 kN, 1,060 km/h and Mach 0.93, 12,500 m, +8 / −3 g, 65 m/s, landing 191 km/h), read
    2026-12-10, https://en.wikipedia.org/wiki/Yakovlev_Yak-130
[^fi-yak130]: Flight International, "Yak-130 trainer completes high alpha test flights", 10 February 1999 ("flown at 41 degrees angle of attack"; the second prototype "flew at 35 degrees alpha in stabilised flight"; the landing configuration "up to 28° alpha"), read 2026-12-10, https://www.flightglobal.com/yak-130-trainer-completes-high-alpha-test-flights/25029.article
[^w-ai222]: Wikipedia, "Ivchenko-Progress AI-222" (0.66 kg/(kgf·h)), read 2026-12-10,
    https://en.wikipedia.org/wiki/Ivchenko-Progress_AI-222
[^aim-gs]: Wikipedia, "Instrument landing system", "ILS concept" (the glide slope "is normally transmitted to produce a
    centerline at an angle of 3 degrees above horizontal") and "Glide slope (G/S)" ("approximately 3° above horizontal");
    read 2026-11-28, <https://en.wikipedia.org/wiki/Instrument_landing_system>
[^asf20]: Air & Space Forces Magazine, "Eglin F-35 Crash Blamed on Landing Speed, but Software, Helmet, Oxygen Also
    Faulted" (2020: "a shallow angle of attack of 5.2 degrees, instead of the desired 13 degrees"; the 202-knot speed
    hold "50 knots too fast"), https://www.airandspaceforces.com/eglin-f-35-crash-blamed-on-landing-speed-but-software-helmet-oxygen-also-faulted/
[^tp1538]: L. T. Nguyen, M. E. Ogburn, W. P. Gilbert, K. S. Kibler, P. W. Brown, P. L. Deal, "Simulator Study of
    Stall/Post-Stall Characteristics of a Fighter Airplane With Relaxed Longitudinal Static Stability", NASA
    TP-1538, December 1979 (public domain, a work of the U.S. Government): https://ntrs.nasa.gov/citations/19800005879
[^wp-f15e]: Wikipedia, "McDonnell Douglas F-15E Strike Eagle", specifications (wing area 608 ft²):
    https://en.wikipedia.org/wiki/McDonnell_Douglas_F-15E_Strike_Eagle
[^usaf-f15e]: USAF, "F-15E Strike Eagle" fact sheet (wingspan 42.8 ft):
    https://www.af.mil/About-Us/Fact-Sheets/Display/Article/104499/f-15e-strike-eagle/
[^aeroweb]: aero-web.org, F-16D empty weight 19,100 lb, as cited in docs/real-aircraft.md §8 (that doc records no
    address, and the site's old F-16D page answers 404 on 2026-11-02): https://aero-web.org
[^f16net-fuel]: f-16.net forum, F-16D fuel capacity: https://www.f-16.net/forum/viewtopic.php?p=10079
[^f16net-b50]: f-16.net, "F-16C/D Block 50/52": https://www.f-16.net/f-16_versions_article9.html
[^usaf-f16]: USAF, "F-16 Fighting Falcon" fact sheet:
    https://www.af.mil/About-Us/Fact-Sheets/Display/Article/104505/f-16-fighting-falcon/
### 9.24 The F-15I's own lift, drag, engines and flaps (phase 1, 2026-12-14, tables 2026-12-16)

Phase 1 of [research/f15i.md](research/f15i.md) §10: the Ra'am flies its own figures on the 6-DoF, not the F-16's
lift and drag on its wing. The F-15's own wind-tunnel tables are not public in a usable form: NASA CR-3478 is
spin-tunnel rotary-balance data from 8° to 90° α, printed as plots only[^cr3478], and NASA CR-186019 is a generic
fighter with 32,000 lbf engines whose tables are not in the report[^cr186019] (both read 2026-12-15, not used). So the
Ra'am keeps TP-1538's tables with corrections fit to the F-15E flight manual[^to-f15e], as the F-35I's set did
(§9.19). The tables' source is one field, `Airframe::aero` (`aero::Aero`): a jet's own tables become a second variant
there, and every caller of `aero::coefficients` (the flight, the trims, the stall and approach solvers) picks them up.
TP-1538's tables carry the F-16's leading-edge flaps; the F-15's wing has none[^tm4604], so their terms stay on the
Ra'am until its own tables replace them (inferred: the lift factor's fit takes them in).

| part | the Ra'am | source |
|---|---|---|
| lift | TP-1538's normal force × 0.765 (`jets::RAAM_LIFT_K`) | fit: the 1 g stall at 59,665 lb, power off, flaps up, 155 KCAS (TO fig. A1-6); TP-1538's tables alone give 136 kt |
| drag | a table by Mach (0.45 to 1.6, 17 rows) and lift coefficient (0 to 0.75, 7 columns), added along the flow (`jets::RAAM_DRAG`, `Jet::drag`): ΔCD 0.0075 at every lift up to Mach 0.45 (the take-off and the landing; from Mach 0.55 the drag rises with the lift, to ΔCD 0.031 at CL 0.75: the drag due to lift starts between Mach 0.45 and 0.55), rising to 0.02–0.06 near Mach 1.0 and held above the table's ends; above Mach 1.6 the 1.6 row × (M / 1.6)^−0.78; the Ra'am always carries its CFTs; no wave drag of its own (`Jet::wave_drag` 0) | fit to appendix A (below); the tail above Mach 1.6 inferred: the earlier fit's supersonic fall |
| engines' thrust | the -229's ratings × 0.913 at military and idle, × 0.893 at maximum (`jets::RAAM_INSTALL`); Table VI's military and maximum cells, Mach 0.2–1.0 by 0–50,000 ft, × their own factors, 0.68–1.23 (`jets::RAAM_THRUST`, `EngineSpec::thrust_k`; above Mach 1.0 Table VI's line from Mach 0.8 carries the factors too); the fuel flow follows the thrust before the installed share | fit to appendix A (below); held: the maximum's sea-level column and the military's sea-level static (the ratings), the installed shares at the earlier fits' values (the figures leave them free: they trade with the fuel consumption by height and the thrust factors); the other jets fly Table VI's shape (§9.7), unchanged |
| fuel consumption | the -229's 0.76 / 1.94 lb/(lbf·h) × (1 + 0.333 M) at military and × (1 + 0.169 M) at maximum, × √θ (`EngineSpec::tsfc_lapse`), × a factor by height, 1 at sea level, 0.88–0.95 at 10,000–40,000 ft (`jets::RAAM_TSFC_ALT`, `EngineSpec::tsfc_alt`) | the shape: Mattingly's TSFC for a low-bypass mixed-flow turbofan[^mattingly]; the factor by height fit to appendix A (below) |
| drag index | one TO index is ΔCD 2.04 × 10⁻⁴ on the F-15's 608 ft² at Mach 0.8, × the store curve by Mach (§9.18); the CFTs are 20.1 (TO fig. A1-1), so a TO index is flown as its excess over 20.1 | fit; the cruise table's index columns and the combat ceilings' spread both ask for it |
| final approach α | 10.83° (`jets::RAAM_FINAL_ALPHA`) | fit: the α that flies TO fig. B8-1's sample, 174.1 kt at 50,000 lb with the flaps 30° down, the TO's on-speed AOA being 20–22 units (open: units to degrees, below) |
| α limit | by hand none, 38 units with full aft stick; an autopilot loop keeps the F-16's 25.2° | §9.28 |
| flaps | 30° down with the flap switch below 250 KCAS; blown up past 250, they stay up until below 240 (`Jet::flap_switch`); the F-16's flap increments carried linearly from 20° to 30° (§9.16); 6 s of travel, the F-16's flap rate | sourced: the speeds (TO, "Flap System"); the 30°, the F-15's "trailing-edge flaps with a maximum downward deflection of 30°" (NASA, an F-15 test jet[^tm4604]; the TO gives no angle, so the F-15E's is taken as the same, inferred); inferred: the deflection's lift, drag and moment, the travel time |
| chord | 191.33 in (15.94 ft) | second-hand: the F-15 A–D's %MAC formula as the FlightGear F-15's JSBSim model quotes it from its USAF sources[^fg-f15] |
| inertia | TP-1538's × weight × (42.8 / 30)² (§9.9) | inferred; within 10 % of the FlightGear F-15's 28,700 / 165,100 / 187,900 slug-ft² at 28,000 lb scaled to the same weight (second-hand[^fg-f15]), so kept |
| tail strike | 15° pitch, the tail 7.3 m behind the main wheels | sourced: "Limit pitch attitude to 15° to avoid dragging the tail" (TO, landing); inferred: the length, off the model's bounds |
| brakes | a stop from 161 kt at 1.4 × 59,665 lb (§9.20's measure): 48 million ft-lb on each of the two | sourced: the TO's warning for "brake energies in excess of 48 million foot pounds" (hot brakes from 23 million, §9.20); inferred: the fade past it (§9.20). Tried first (2026-12-14): the fade from 23 million; the Ra'am at full fuel then ran off the end of Ramat David's 2.9 km runway in `landing_circuit_on_the_sixdof` |
| gear limit | 300 KCAS | sourced: the gear extended, clean or missiles only, with or without CFTs (TO fig. 5-4); 250 KCAS with other stores (§9.20) |
| nose-wheel steering | ±45° | the F-15C row's (open: the TO's normal range is ±15°, its manoeuvring range was cut off in the scan's text) |

**The fit** (`fit_raam`, an ignored test in `crates/iaf-flight/tests/sixdof.rs`; 2026-12-16). The TO's appendix A
holds the performance of the F100-PW-220; its appendix B, for the -229, says its charts "are currently being
developed", and fig. B5-13's cruise sample, the one -229 figure used, does not depend on the engines' thrust (a cruise's
fuel is its drag × the fuel consumption). So the Ra'am is fit on -220s (an `EngineSpec` of 14,370 / 23,450 lbf, the SAC
F-15C's, with the Ra'am's installation and fuel consumption), on a standard day, against 120 of the TO's figures at once:
the samples' answers and points read off the scans of the combat ceilings (fig. A4-7, maximum and military thrust,
40,000 to 65,000 lb, index 0 and 160), all of the cruise table at 55,000 lb (fig. A5-28: each speed's fuel flow at index
0 and at its highest index, and military power's fuel flow and top speed at each index, 20,000 to 40,000 ft; its two
slowest rows at 40,000 ft burn more than military power's flow and stay out), the time to climb (fig. A4-1), the level
acceleration at 58,100 lb with eight missiles (fig. A9-40, 10,000 and 40,000 ft) and the level-flight envelope's sample
(35,000 ft). Each figure has its tolerance, set before the fit: 3 % of a ceiling or a fuel flow, 2 % of a Mach number,
±1 s of a time read off fig. A9-40 (±1.5 s to Mach 1.0), ±0.01 g of an excess, ±0.4 min of the climb.

The fit is a least-squares fit of the tables at once: each figure's error in its tolerance, the figures of the earlier
fits (the samples, the points read, four cruise cells, the five military top speeds and the military fuel flows) × 3
(`RAAM_FIT_PRIMARY`), solved by Levenberg–Marquardt. It moves the drag table (up to Mach 1.6), the store curve (§9.18; its Mach 0.8 value
held at 1, where the index unit takes it), the index unit, the thrust factors and the fuel consumption's factors by
height. Cells no figure reaches follow their neighbours: smoothness terms on the second derivatives (along Mach, the
lift and the height) and a weak pull to the starting values; the drag rises with the lift at every Mach and with Mach
to 1.2. A table, not a formula: one wave-drag ramp could not fit both the 20,000 ft cruise cells near Mach 0.9 and the
acceleration to Mach 1.0 at 10,000 ft, and a drag the same at every lift could not fit the cruise table's slow rows
high up (the drag rises with the lift faster than TP-1538's F-16 wing with its leading-edge flaps gives).

**Results** (`raam_flies_the_f15e_figures`; on -220s, a standard day; quasi-steady on the level trim). "Before": the
2026-12-15 fit (one drag, a wave-drag ramp, a store's drag the same at every Mach).

| figure | TO 1F-15E-1 (-220) | before | now |
|---|---|---|---|
| 1 g stall, 59,665 lb, power off, flaps up | 155 KCAS (fig. A1-6) | 155 kt | 155 kt (fit) |
| approach, 50,000 lb, flaps down | 174.1 kt (fig. B8-1) | 174.3 kt | 174.4 kt at 10.83° α (fit) |
| cruise, 55,000 lb, 30,000 ft, Mach 0.85, index 18.6 | 6,600 lb/h (fig. B5-13's sample) | 6,490 lb/h | 6,505 lb/h (−1.4 %) |
| cruise table, 55,000 lb, 30,000 ft, 440 KTAS, index 0 / 160 | 5,271 / 9,217 lb/h (fig. A5-28) | 5,074 / 9,631 lb/h | 5,315 / 9,150 lb/h (+0.8 / −0.7 %) |
| military top speed, 55,000 lb, index 0, 20,000 / 30,000 / 40,000 ft | Mach 0.999 / 1.026 / 0.972 (fig. A5-28) | Mach 0.968 / 1.004 / 0.962 | Mach 0.999 / 1.028 / 0.981 |
| military top speed, index 160, 20,000 / 30,000 ft | Mach 0.797 / 0.784 | Mach 0.820 / 0.790 | Mach 0.790 / 0.788 |
| combat ceiling, maximum thrust, 55,000 lb, index 18.6 | 49,700 ft (fig. A4-7's sample) | 49,750 ft | 49,110 ft (−1.2 %) |
| combat ceilings, 40,000–65,000 lb, index 0 and 160, maximum / military thrust | read off fig. A4-7 | −3.2 to +2.4 % | −1.0 to +1.6 % |
| 250 KCAS to Mach 0.8 / 0.9 / 1.0, 58,100 lb, 10,000 ft, maximum thrust | 22.3 / 29.0 / 41.8 s (read) | 23.0 / 30.0 / 41.0 s | 22.6 / 29.6 / 40.5 s |
| 0.03 g, 58,100 lb, eight missiles: Mach 1.07 at 10,000 ft, 1.28 at 40,000 ft (maximum), 0.88 at 10,000 ft (military) | fig. A9-40 (read) | 0.035 / 0.033 / 0.026 g | 0.030 / 0.030 / 0.030 g |
| top speed, 52,500 lb, 35,000 ft, eight missiles | Mach 1.52, and 0.03 g at 1.44 (figs. A9-1 to A9-14's sample) | Mach 1.55, 0.023 g | Mach 1.52, 0.030 g |
| climb to 20,000 ft, 60,000 lb, index 120, military | 5.2 min on a standard day (fig. A4-1, read along its temperature guidelines; its sample, 6.0 min, is a day 10 °C above standard) | 4.9 min | 5.2 min |
| the rest of fig. A5-28 (63 figures) | | not checked | 51 within 1 × their tolerance, 12 within 2.7 × |

Every figure of the earlier fits is within 1 × its tolerance, and 108 of the 120 figures. The 12 left are cells of fig.
A5-28 that no drag rising smoothly with Mach and the lift meets together with their neighbours (the test bounds them at
2.75 ×):

| fig. A5-28 cell (index 0 but where named) | TO | now | against |
|---|---|---|---|
| 20,000 ft, 440 / 480 KTAS | 5,679 / 6,178 lb/h | −5.3 / −8.0 % | the acceleration to Mach 1.0 at 10,000 ft (fig. A9-40) and the 20,000 ft military top speed: meeting these cells costs the acceleration's 0.9 → 1.0 segment (weighted 10 ×, the acceleration fits and the 480 KTAS cell ends −14 %) |
| 30,000 ft, 360 / 400 KTAS; 35,000 ft, 400 / 440 KTAS | 5,488 / 5,175; 5,398 / 5,096 lb/h | +6.7 / +6.8; +6.0 / +3.2 % | 35,000 ft, 360 KTAS (its fuel 32 % above 400 KTAS's): at the same Mach a drag that rises with the lift fits one side only |
| 35,000 ft, 360 KTAS, index 100 | 8,430 lb/h | −6.2 % | the same |
| 40,000 ft, 480 / 520 KTAS | 5,303 / 5,515 lb/h | +3.7 / +5.8 % | 30,000 ft's cells at the same Mach and less lift (the 30,000 ft row sits low against 20,000 and 35,000 ft's) |
| 30,000 ft, 480 KTAS | 5,610 lb/h | −3.1 % | the same |
| 20,000 ft, 520 KTAS index 120; 600 KTAS index 20 | 12,815; 14,100 lb/h | +4.9; +3.8 % | the store curve's factor at Mach 0.85–0.97, which the other heights set |

On its own -229s (no TO chart) the Ra'am flies faster and higher than these: the ceiling of the sample 51,800 ft, the
climb 3.2 min, Mach 0.8 → 0.9 in 5.1 s, top speed Mach 1.24 at sea level and 2.28 at 40,000 ft clean (the TO's limit is
Mach 2.5; its 800 KCAS limit is Mach 1.21 at sea level).

The Ra'am's single-engine, glide, take-off climb and go-around figures come from `raam_manual_figures` (`crates/iaf-flight/tests/
sixdof.rs`, ignored, run by hand), flown on the 6-DoF with the game's engine loss (`set_damage`: one engine's flag
halves the thrust, both leave none), on the -229s with the CFTs, a standard day; a point's climb is the energy height's
rate over 3 s at its speed (2026-12-16):

| figure | weight | the 6-DoF's |
|---|---|---|
| single-engine ceiling (100 ft/min), max / military | 50,000 lb | 45,900 / 33,500 ft |
| single-engine level top speed at 1,000 ft, max / military | 50,000 lb | Mach 0.98 / 0.74 |
| the same at 20,000 ft | 50,000 lb | Mach 1.01 / 0.86 |
| glide, both engines gone, clean, 10,000 ft | 45,000 lb | best 240 KCAS, ratio 8.4, 3,400 ft/min |
| take-off climb, one engine max, flaps and gear down, 200 KCAS, 500 ft | 50,000 / 68,000 lb | 8,500 / 5,200 ft/min (gear up 9,300 / 5,700) |
| go-around, one engine max, flaps and gear down, 170 KCAS, 1,000 ft | 45,000 / 50,000 lb | 8,300 / 7,000 ft/min (two engines 21,200 / 18,300) |

The landings of `landing_circuit_on_the_sixdof` (`crates/iaf-flight/tests/fm.rs`) fly the Ra'am at Ramat David from a
landing weight to full fuel with 3 t of stores, in Modern IAF and in the 1998 game: touchdown 148–185 kt, 0.6–2.8 m/s
of sink, pitch 12.1–13.2°, stopped 1.0–1.4 km down the runway. The Ra'am's flare pulls to 13° of pitch at most
(`Jet::flare_pitch`), the F-15E's attitude for aerodynamic braking after the touch ("nose to approximately 13° pitch
attitude"; "Raising the nose too high in the flare will cause ballooning, and possibly a hard landing", TO 1F-15E-1,
landing[^to-f15e]); its use as the flare's ceiling is inferred. From its on-speed final at about 8° of pitch, the
shared 14.5° ceiling ballooned it at full fuel from 3 km out at 300 m: it floated 270–300 m and touched at 2.98 m/s
(Modern IAF) and 3.57 m/s (the 1998 game). Tried and dropped (2026-12-17): the TO's "delay reducing power until well
into the flare" at high gross weights (the power held to 1 m: it ballooned higher and touched at 8.3 m/s), and the
shared flare's gains and lead (each passed the Ra'am only by landing the other jets harder).

Tested and dropped (2026-12-15): a drag-due-to-lift term (ΔCD = c × CL²): the fit came out the same without it
(c −0.008), and with it the heavy landing touched at 3.1 m/s; one installed share for both power settings and no
altitude term (the maximum-thrust ceilings came out 4–8 % high while the acceleration at 10,000 ft was 10 % slow);
the index as ΔCD 1 × 10⁻⁴ on the F-15's wing (the ceilings' spread with the index came out half the TO's).

Tested and dropped (2026-12-16), on the way to the tables:
- One drag and a wave-drag ramp with a power and a rise earlier by the lift (Korn's), refit with a Mach-only store
  curve and a military lapse by height (Nelder–Mead, 14 fits): each fit traded figures (the B5-13 sample −1.1 ×, the
  acceleration to Mach 1.0 −1.2 ×, the 20,000 ft military top speed −1.5 ×).
- A drag by Mach alone (a 1-D table) with the thrust tables: 54 figures over 1 ×, worst 4.6 × (the cruise table's
  rows at the same Mach ask for different drag at different lift); with a drag due to lift by Mach (ΔCD = K(M) × CL²)
  added: 35 over, worst 3.6 ×. The 2-D table replaced both.
- A store's drag × (1 + c × CL): the fit set c to 0.
- The TSFC × (1 + c (f − 1)) below military, f the share of military thrust: it bends the cruise rows but halves the
  TSFC at 40–50 % thrust (the index-0 cells −8 ×); free, c went to 0.
- The military installed share free: the fit took it to 0.98 (it trades with the fuel consumption by height), which
  raised the idle thrust 8 % and the full-fuel landing from 3 km out touched at 3.19 m/s; held at 0.913 it touches at
  2.98.

Open:
- The F-15's own wind-tunnel tables at low α and speed (none public in a usable form, above).
- The drag due to lift below Mach 0.55: no TO figure reaches high lift there, so the table's lowest row is one value
  (held for the take-off and the landing) and the extra drag due to lift starts between Mach 0.45 and 0.55.
- The -229's own performance charts (appendix B: "being developed"); the jet's -229s fly the -220's installation.
- The full-stick roll rate: the TO gives none ("Full lateral stick produces a high roll rate through most of the flight
  envelope"; "Maximum roll rate 120°/sec (½ lateral stick)" as a store limit; cross-control rolls "in excess of
  200°/second"), and no test report with one was found (searched 2026-12-14). The Ra'am rolls by TP-1538's control
  system on its own span and inertia: 90° in 1.4 / 1.0 / 0.8 s, 360° in 3.4 / 2.6 / 2.2 s at 250 / 350 / 450 kt TAS,
  10,000 ft.
- The AOA units in degrees: the TO gives units only (on-speed 20–22, light buffet from 15, the warning tone from 28,
  full aft stick 38 or more), and no primary conversion was found (the TO, the NASA reports and a search, 2026-12-15).
  A forum's fit puts 21 units at 11.4° (second-hand)[^dcs-aoa]; NASA's F-15 flew its flaps-down approaches at 150 kn
  near 10° α[^tm4604]. Searched again 2026-12-21: the TO's AOA indicator paragraph (section I) gives units 0-45 and the
  on-speed index only; a second forum gives an offset of about 10° (units = α + 10) that varies over the envelope
  (second-hand)[^pprune-aoa]. That offset matches the fit at on-speed (21 units) and departs from it above: 3.9 units
  apart at 33, 5.4 at 38. The fit stays (open: no primary source).
- The CFT speed limit of 600 KCAS above Mach 1.8 (TO).
- The drawn flaps follow the flap key (`Fm::tef_deg` gives none on a flap-switch jet): blown up above 250 KCAS, the
  model still shows them down.

### 9.25 The F-15I's two engines and its power and hydraulic systems (2026-12-21)

A jet whose definition has two engines with their thrust lines apart (`jets.rs` `Jet::engines` 2 and `engine_y`: the
6-DoF Ra'am) runs them apart (`sixdof/flight.rs`, `sixdof/twin.rs`); the AI twins (MiG-29A, Yak-130, G550) keep one
engine model, the Sufa and the F-35I have one. What it does, from TO 1F-15E-1[^to-f15e]:

- **Two engines, one formula.** Each engine has its own spool, start sequence (`start.rs`), fuel flow and damage (the
  left engine's flags 4 / 0x80, the right's 8 / 0x100). Fuel starvation stops both; the lessons' flame-out and
  seized engine stop the right engine alone. Each gives half of the jet's thrust at its own lever; with
  both alike the thrust, the fuel flow and the spool are the single engine's exactly (the test
  `a_twin_at_equal_throttles_is_the_single_formula_exactly`), so the validated figures of §9.24 do not move.
- **Asymmetric thrust.** Their thrust lines sit 0.71 m either side of the centreline (the drawn model's nozzles,
  FlightGear's F-15 scaled to the true 19.43 m length: −0.68 / +0.74 m; inferred, the TO gives no figure). The
  difference of the two thrusts × 0.71 m is a yawing moment toward the weaker engine (`Jet::forces_split`).
- **The levers.** Above IDLE the throttle keys and the axis move both levers together. Each lever alone goes between
  OFF and IDLE (its finger lift; IafFlight `set_switch("throttle_l" / "throttle_r")`, keys Ctrl + Shift + 1 / 2), or
  is held apart at mid-range or IDLE (`set_switch("throttle_mid_l" / "throttle_mid_r")`, keys Ctrl + Alt + 3 / 4;
  `switch("throttle_*")` 2 at mid-range): the airstart's mid-range (TO p. 3-14; halfway from IDLE to MIL, inferred)
  and a single-engine approach with the other at idle. A held lever rejoins the throttle control once the control
  crosses it (`SixDof::lever_stop`).
- **The start.** The right engine first ("to permit checking utility hydraulic pressure with only the right pump
  operating", TO p. 2-7): the JFS couples to one engine at a time and only with its ENG MASTER ON. The JFS switch at ON arms it and stays ON, and the
  handle starts it (TO 1F-15A-1 p. 1-9; the JFS key does both). It runs until both engines have started, or until the
  switch goes OFF (`twin.rs` `jfs_run`). The throttle
  step on the JFS lights the right, and the left follows by itself once the right runs (the TO's second start flown
  for the pilot, inferred); so does the Start engine command. With the right running, the JFS's step turns the left
  alone. The start steps "starter_r" / "_l", "engine_r" / "_l", "cutoff_r" / "_l"
  work one engine; "engine" lights the engine the JFS turns.
- **ENG MASTER** ON opens the engine's fuel shut-off valve; OFF cuts its fuel and uncouples the JFS (TO section I,
  "Engine").
- **ENG CONTR** OFF, the secondary mode: no afterburner, about 70 % of primary military thrust (TO section I,
  "Engine"; the Baz's about 80 %, TO 1F-15A-1 p. 3-16; `Jet::sec_thrust`), the nozzle closed. With the gear down its idle
  thrust is higher (TO 1F-15E-1 section III, "Engine control malfunction"; TO 1F-15A-1 section I: "higher idle thrust
  and taxi speeds"): twice the normal one (inferred, the F-16s' factor; `Jet::sec_idle`). In the air below 12 % RPM the engine stays in the secondary mode until a ground
  restart (inferred from section III's airstart).
- **ATDPS.** A large thrust loss on one engine (stopped, or its afterburner lost) with the other in afterburner at a
  high dynamic pressure puts both engines in the secondary mode; below that pressure primary comes back (TO section
  I). The TO gives no figure for the region: 1,000 lb/ft² here (inferred, about Mach 0.8 at sea level).
- **Windmill and relight.** In the air the airflow turns a stopped engine at 12 % RPM per 350 KCAS ("An airspeed of
  350 knots will normally maintain 12% rpm or greater", section III; the line through zero inferred); the throttle
  relights it from 12 %, or the JFS turns it as on the ground, inside figure 3-1 of both TOs (1F-15A-1 p. 3-15, 1F-15E-1
  p. 3-16; `start.rs` `F15_JFS_AIR`): below 10,000 ft under 120 KCAS; from there to 325 KCAS below 20,000 ft, the limit
  falling to 15,000 ft at 450 KCAS, the highest speed. With the centreline pylon it falls from 20,000 ft at 120 KCAS to
  6,000 ft at 450 KCAS.
- **Electrical** (TO pp. 1-18 to 1-20): each generator on line from about 56 % RPM with its GEN switch ON (57 % in
  the start's spec); either powers every bus. The switches give no power by themselves: a cold jet is dark until the
  emergency generator comes on at 18 % RPM (TO 1F-15A-1 p. 2-6), with only the JFS's own generator for its READY light and
  the AMAD fire warning (p. 1-20). External power (the shelter's ground power unit, `ext_connected`, plugged in on a cold jet
  on the ground) goes on the buses with EXT PWR at RESET, which springs back to NORM, until OFF or until the left
  generator comes on line (inferred: it then takes RESET again). A failed generator stays off until its switch is cycled
  30 s or more after the failure (`failures.rs` `GEN_FAULT_S`, inferred: the TO's "may", p. 3-23).
  The GND PWR panel's switches
  (1–4, CC, PACS, MPDP/AIU 1) are kept, and MPDP/AIU 1 at ON lights the displays on external power alone. EMER GEN AUTO / MAN / ISOLATE
  (p. 1-18A): the emergency generator runs on the utility hydraulic pumps (one engine at 18 % or both at 12 %,
  section III); in AUTO with a main generator off line, on the ground until 30 s after the first came on line; MAN
  and ISOLATE whenever the pumps turn it, ISOLATE keeping it on the emergency/essential bus alone and cutting the
  rear cockpit's. The buses after a step (`twin::Power`): main, essential, emergency/essential, ground power 1, rear;
  the cautions L GEN, R GEN, EMER BST ON and BST SYS MAL as the TO's table gives them. The sim's main power
  step is the GEN switches (either ON).
- **Hydraulics** (pp. 1-20, 1-21): PC1 on the left engine's pump, PC2 on the right's (which PC system is whose is the
  flow diagram's, a picture: inferred), the utility system on both pumps, 3,000 psi from the left and 2,775 psi from
  the right; each pump's pressure follows its engine's RPM up to `HYD_FULL_RPM`. The hydraulic damage (flag 18)
  empties PC1. The 3D cockpit's three gauges read their own systems (IafFlight `instruments` "hyd_ab": PC1, PC2,
  UTL). The reservoir level sensing's circuits are kept (`rls_off`); the one leak is the lessons' UTL A failure below.
- **The lessons' failures** ([training.md](training.md) §15; TO section III, pp. 3-23 and 3-32[^to-f15e]): `gen_main`
  takes the left generator (L GEN OUT; which side is inferred), and the emergency generator comes on in AUTO;
  `gen_both` takes both, and the emergency generator holds the essential buses; `gen_epu` takes both and keeps the
  emergency generator off in AUTO, so only MAN or ISOLATE bring it. In the air the running emergency generator keeps
  the displays' power, and the cockpit lights only the front MPCD, in the ADI format (TO p. 3-23; f15i.md §4.2); on the ground it powers only the
  engine monitor. `hyd_a` empties PC1, with no other effect (no crew action, p. 3-32). `hyd_b` shuts UTL A: the gear
  handle no longer moves the gear (the emergency gear handle, pulled, lowers it; its RESET leaves the gear where it is, and with UTL A up gives it back to
  the gear handle, TO 1F-15A-1 pp. 1-23, 3-32; with weight on it the gear never goes up, p. 1-22, and with the gear
  handle UP it goes up as the jet leaves the ground, inferred; `SixDof::gear_kept_down`), and the
  brakes, the holding brake (inferred) and the nose wheel steering are lost until the emergency brake/steering
  handle is pulled; then they run on the JFS accumulator, which UTL B keeps charged (section I, "Emergency brake
  system"). The speed brake is on the utility system (p. 3-32's flow diagram): `hyd_b`, or no generator of any kind on
  line (the electric failure; its bus is not given, inferred), closes it by air pressure (p. 3-26); `hyd_a` leaves it
  working. The lesson's flameout and fire are the right engine's.
- **The engine monitor's values.** IafFlight `instruments` "engines" gives per engine, left then right: RPM, FTIT,
  fuel flow, nozzle position and oil pressure, running, in SEC and the start's phase; `engines()` gives
  each engine's RPM, fuel flow, power, running, SEC and phase, `twin_power()` the buses, generators and cautions,
  `hydraulics()` the pressures and the pump cautions; `instruments` "emd" the engine monitor display's readouts from
  them (`iaf_avionics::emd`, [../../docs/f15i.md](../../docs/f15i.md) §4.1).

Open, with the reason:
- VMAX: the -229 "does not respond to changes in the" VMAX switch (TO section I, "VMAX Switch -229 engines"): no
  effect.
- The start time with the engine control in the secondary mode: the TO gives no figure.
- The ATDP test (an MPD menu item). The caution legends (`SixDof::cautions15`) light MASTER CAUTION; the MPD caution
  page (TO figure 1-11) shows them (docs/f15i.md §4.2); the voice warnings speak with them (docs/f15i.md §6); their own lamps and the ENGINE /
  FLT CONTR / HYD lights are the F-15I's work item C8b.
- The flight effects of the hydraulic damage (flag 18, PC1 empty): the F-15I's hydraulics work item (C6).

[^to-f15e]: USAF, TO 1F-15E-1, *Flight Manual, USAF Series F-15E Aircraft*, 15 August 1990, change 2 (weights §I,
    limits figs. 5-3 and 5-7, CFT fuel p. A9-4, stall speeds figs. A1-4 to A1-7, the flap system, the AOA tones,
    landing and brakes in sections I to III, appendices A and B's sample problems; its text layer read 2026-12-14):
    https://archive.org/details/f-15-e
    The scan (archive.org's PDF) read 2026-12-15 for the fit: the station loading fig. A1-1, the time to climb
    fig. A4-1, the combat ceilings fig. A4-7, the high-altitude cruise at 55,000 lb fig. A5-28 and the level
    acceleration at 58,100 lb fig. A9-40.
[^cr3478]: B. Barnhart, *F-15 Rotary Balance Data for an Angle-of-Attack Range of 8° to 90°*, NASA CR-3478, May
    1982 (a 1/12-scale model in the Langley spin tunnel; the data as plots), read 2026-12-15:
    https://ntrs.nasa.gov/citations/19820016292
[^cr186019]: R. W. Brumbaugh, *An Aircraft Model for the AIAA Controls Design Challenge*, NASA CR-186019, 1991 ("not
    completely representative of any particular aircraft"; two engines "each capable of producing approximately
    32,000 lb of thrust"; its tables are in the software, not the report), read 2026-12-15:
    https://ntrs.nasa.gov/api/citations/19920003846/downloads/19920003846.pdf
[^mattingly]: J. D. Mattingly, W. H. Heiser, D. T. Pratt, *Aircraft Engine Design*, 2nd ed., AIAA, 2002: the installed
    TSFC of a low-bypass mixed-flow turbofan, (0.9 + 0.30 M₀)√θ at military and (1.6 + 0.27 M₀)√θ at maximum, 1/h;
    unverified: cited from memory, the book not read for this change. Only its rise with Mach and θ is taken; the
    TO's cruise table checks it (§9.24).
[^tm4604]: S. Corda, M. T. Stephenson, F. W. Burcham, R. E. Curry, *Dynamic Ground Effects Flight Test of an F-15
    Aircraft*, NASA TM-4604, September 1994 (the wing's trailing-edge flaps, 30° at most, no leading-edge devices; the
    approaches at 150 kn with the flaps down near 10° α), read 2026-12-14:
    https://ntrs.nasa.gov/citations/19950005778
[^pprune-aoa]: PPRuNe forum, "AOA units - Angle of Attack" (users' posts: units about 10° above the true AOA,
    the offset varying over the envelope; seen in a search engine's quote, second-hand), read 2026-12-21,
    <https://www.pprune.org/military-aviation/620878-aoa-units-angle-attack.html>.
[^dcs-aoa]: DCS World forum, "Is it possible to convert AOA units to degrees" (a user's fit for the F-15,
    AoA[units] = 0.7728 · AoA[deg] + 12.22; second-hand), read 2026-12-14:
    https://forum.dcs.world/topic/228921-is-it-possible-to-convert-aoa-units-to-degrees
[^fg-f15]: R. Harrison (Zaretto), FlightGear F-15, `aircraft/F-15/F-15-gen.xml` (its mass balance and its note on the
    F-15 A–D's %MAC formula; GPL-2.0-only, read through GitHub's API, not copied), read 2026-12-14:
    https://github.com/Zaretto/fg-aircraft/tree/master/aircraft/F-15
[^umn]: University of Minnesota, Aerospace Engineering and Mechanics, F-16 nonlinear simulation package
    (R. S. Russell, 2003; `F16Simulation.tar.gz`, its high-fidelity data files typed from TP-1538), used only as the
    candidate transcription checked against the scan: https://dept.aem.umn.edu/~balas/darpa_sec/SEC.Software.html
[^stevens-lewis]: B. L. Stevens, F. L. Lewis, *Aircraft Control and Simulation*, 2nd ed., Wiley, 2003, the F-16
    model's trim at 502 ft/s, sea level, c.g. 0.35 c̄ (α 2.1148°, elevator −0.7588°, throttle 0.1385); the book was
    not read, the values as reproduced by SirPicklee/f16-flight-dynamics (GPL-3.0; no code or data taken):
    https://github.com/SirPicklee/f16-flight-dynamics
[^mason-f35]: W. H. Mason, Virginia Tech, AOE 4065 aircraft data, F-35A (wheel track 14.24 ft, wheelbase 19.75 ft;
    the units unlabelled, feet by the overall length 51.41): https://archive.aoe.vt.edu/mason/Mason_f/F35ASpr11.pdf
[^sac-migflug]: USAF Standard Aircraft Characteristics, F-16A Block 1–15 (March 1984): ground roll 3,725 ft at
    intermediate and 2,380 ft at maximum power, 29,253 lb with two AIM-9J and two 370 US gal tanks; and F-15C
    (February 1992): ground run 1,250 ft at 45,713 lb with four AIM-7F (its power setting unconfirmed there); as
    quoted by migflug.com, "Fighter Jet Takeoff and Landing: The Real Numbers" (the SAC itself not read):
    https://migflug.com/afterburner/fighter-jet-takeoff-landing-distances-speeds-afterburner-drag-chute/
[^ni-f16]: The National Interest, "What It's Like To Hit the Afterburner in an F-16 for the First Time" (a 150-knot
    rotation in an afterburner take-off; secondary): https://nationalinterest.org/node/175815
[^pw-f100]: Wikipedia, "Pratt & Whitney F100", F100-PW-229 specifications (17,800 lbf military, 29,160 lbf with
    afterburner; citing Pratt & Whitney); the F100-PW-100/200's 14,690 / 23,930 lbf (read 2026-12-14): https://en.wikipedia.org/wiki/Pratt_%26_Whitney_F100
[^tm4320]: NASA TM-4320 (1991), F-15 with F100 engines: "The engine response is fast, 3 sec from idle to intermediate
    power": https://ntrs.nasa.gov/api/citations/19910020816/downloads/19910020816.pdf
[^w-f135]: Wikipedia, "Pratt & Whitney F135" (28,000 lbf military, 43,000 lbf with afterburner):
    https://en.wikipedia.org/wiki/Pratt_%26_Whitney_F135
[^pw135]: Pratt & Whitney, "Five facts about the most advanced fighter engine in the world" (2019): "The F135 engine
    can go from flight idle to maximum power in about six seconds":
    https://www.rtx.com/prattwhitney/newsroom/news/2019/07/18/five-facts-about-the-most-advanced-fighter-engine-in-the-world
[^lm-f35]: Lockheed Martin, F-35A fact sheet (span 35 ft):
    https://www.lockheedmartin.com/content/dam/lockheed-martin/aero/documents/F-35/f35A.pdf
[^sac-f15]: USAF Standard Aircraft Characteristics, "F-15C Eagle, two F100-PW-220", February 1992 (AFG 2 Vol-1 Addn
    61), wheelbase 17.78 ft, from the alternatewars.com SAC collection (as docs/real-aircraft.md §3).
[^to-f16cj]: T.O. GR1F-16CJ-1, *Flight Manual, HAF Series F-16C/D Block 52+ Aircraft* (Hellenic Air Force): the
    leading-edge flaps p. 1-118, the trailing-edge flaps and the ALT FLAPS switch p. 1-120, the airframe's dimensions
    p. 1-9, the gear handle and the TO/LDG CONFIG light p. 1-106, the take-off p. 2-21, the landing pattern's approach
    speeds figure 2-3 p. 2-25, flight with the gear down pp. 6-3–6-4, the missed approach p. 7-2. <https://falcon.blu3wolf.com/Docs/HAF-F16.pdf>
[^fg-f16]: N. V. Chr., E. Hofman et al., FlightGear F-16 (JSBSim), `Systems/jsb-aerodynamics-block15-subtle.xml`
    (dCx_sb, dCZ_sb from NASA TN D-8176; CLtef, CDtef), GPL-2.0, commit ef4f192f (read from a local clone; only the
    two figures taken): https://github.com/NikolaiVChr/f16
[^aim120]: designation-systems.net, "Raytheon AIM-120 AMRAAM" (AIM-120A/B 157 kg), as cited in docs/real-weapons.md:
    https://www.designation-systems.net/dusrm/m-120.html
[^f16net-di]: F-16.net forum, "Drag index calculation", posts by johnwill, 8 and 10 January 2011 ("A drag index for a
    clean F-16 is the drag coefficient at 0.8 mach using the reference area of the F-16"; "a store drag index is also
    referenced to wing area"): https://www.f-16.net/forum/viewtopic.php?p=188297
[^to-f16a]: T.O. 1F-16A-1, *Flight Manual, F-16A/B Block 10 and 15*, August 2003, p. 2-20 (take-off), p. 2-25 (landing), p. 1-120 /
  1-125 / 1-127 (flight controls), "FLCS limiters" and figures 1-43 / 1-44 (the AOA/g limiter, CAT I / CAT III),
  "MANUAL PITCH Override", "STORES CONFIG Switch", p. 5-3 (over-g), section III / VI (deep stall recovery),
  "Normal flight characteristics", https://archive.org/details/to-1-f-16-a-1-flight-manual-f-16-a-b-block-10-15-august-2003
[^vanpatten]: R. E. van Patten, "G-Lock and the Fighter Jock", *Air Force Magazine*, 1 October 1991 (a modern
  fighter's g limiter lets the pilot "reach a maneuver limit of a bit over nine Gs in about one and a half seconds"):
  https://www.airandspaceforces.com/article/1091glock/
[^plaehn]: T. Plaehn, "Turning and burning", *Land, Fly or Die*, 19 December 2023 (a fighter pilot's account: "the
  F-16A corner velocity expanded to a range of 330 KIAS to 440 KIAS"): https://landflyordie.substack.com/p/turning-and-burning
[^avweb]: M. Busch, "The Savvy Aviator #31: Know Your Oleo", AVweb ("a widely-used rule-of-thumb is that the
  compression ratio of a main-gear oleo strut should be about 4:1 between the fully-extended and static (taxi)
  position, and about 3:1 between the static and fully-compressed position"):
  https://avweb.com/ownership/the-savvy-aviator-31-know-your-oleo/
[^tp1051]: S. M. Stubbs, J. A. Tanner, E. G. Smith, *Behavior of Aircraft Antiskid Braking Systems on Dry and Wet
  Runway Surfaces*, NASA TP-1051, December 1979 (dry runway: maximum drag-force friction coefficient about 0.55,
  fig. 24; braking-behaviour indexes 0.91–0.93; the side force reduced during antiskid braking):
  https://ntrs.nasa.gov/citations/19800003834
[^bms-xwind]: Falcon BMS forum, "Crosswind landings" thread (25 kt, the limit Joe Bill Dryden's tests reached,
  as recalled there by a forum member; secondary): https://forum.falcon-bms.com/post/21564
[^bms-f15]: Falcon BMS F-15 Training Manual (a simulator manual, second-hand): the gear extended below 300 kt (the
    emergency extension "certainly below 300 knots"), <https://cdn.falcon-bms.com/docs/4.38/BMS-F-15-Training-Manual.pdf>.
    No T.O. 1F-15E-1 figure is public, so the F-16's 300 KCAS stands; the earlier 250 KCAS had no source at all.
[^bms]: Falcon BMS forum, "Rotation speed" (rotate at 170 kt with an air-to-air load, 180 kt heavy; the take-off
  speed 70 kt plus 3 kt per 1,000 lb of gross weight), https://forum.falcon-bms.com/post/314659
[^usaf-ows]: J. T. Johnston, G. W. Venorsky (United States Air Force), "Aircraft load factor overload warning
system", US patent 4,302,745, 1981 (the F-15's overload warning; its background: the jet "can easily maneuver beyond
the load factor limits defined in the flight manuals"), https://patents.google.com/patent/US4302745
[^cfr25-303]: 14 CFR 25.303, "Factor of safety": "a factor of safety of 1.5 must be applied to the prescribed limit
load", https://www.ecfr.gov/current/title-14/section-25.303
[^cfr25-305]: 14 CFR 25.305, "Strength and deformation": "The structure must be able to support limit loads without
detrimental permanent deformation", https://www.ecfr.gov/current/title-14/section-25.305
[^w-mig29]: Wikipedia, "Mikoyan MiG-29" (span 11.36 m, wing 38 m²; empty 11,000 kg, gross 14,900 kg, internal fuel 3,500 kg,
    maximum take-off 18,000 kg; 2 × RD-33, 49.4 kN dry, 81.3 kN with afterburner; Mach 2.3+ at altitude, 1,500 km/h at low
    altitude; ceiling 18,000 m; climb 330 m/s; +9 g): https://en.wikipedia.org/wiki/Mikoyan_MiG-29
[^w-rd33]: Wikipedia, "Klimov RD-33" (specific fuel consumption 75 kg/(kN·h) dry, 188.1 with afterburner):
    https://en.wikipedia.org/wiki/Klimov_RD-33
[^dcs-mig29-flare]: A DCS World forum post quoting the MiG-29's manuals ("по книгам – начало на 280 км/ч, конец на
    260 км/ч, или начало с УА = 10, заканчивается с УА = 12"), as a web search quoted it on 2026-11-22; the forum
    refuses automated access, so the post was not read (second-hand): https://forum.dcs.world
[^lissys-g550]: Lissys Ltd., "Gulfstream G550" (Piano-X sample aircraft: reference wing area 1,137 ft², aspect ratio
    7.36, specific fuel consumption 0.6414 lb/hr/lbf), as a web search quoted it (second-hand, 2026-11-25):
    https://lissys.uk/samp2/g550.html
[^cfr-25-337]: 14 CFR 25.337, "Limit maneuvering load factors": positive n = 2.1 + 24,000 / (W + 10,000) (W in lb),
    "may not be less than 2.5"; negative −1.0 at speeds up to VC (cited from memory, not re-read for this change): https://www.ecfr.gov/current/title-14/chapter-I/subchapter-C/part-25/subpart-C/subject-group-ECFR4fb0d4c8f3a3a03/section-25.337
[^w-g550]: Wikipedia, "Gulfstream G550", specifications (span 28.50 m; empty 48,300 lb, gross 54,500 lb, maximum
    take-off 91,000 lb, fuel 41,300 lb; 2 × BR710 C4-11, 15,385 lbf; long-range cruise Mach 0.80 and high-speed cruise
    0.85 at 41,000 ft, Mmo 0.885; service ceiling 51,000 ft; read 2026-11-25): https://en.wikipedia.org/wiki/Gulfstream_G550
[^tp-f16xl]: S. J. Stachowiak, J. T. Bosworth, *Flight Test Results for the F-16XL With a Digital Flight Control
    System*, NASA/TP-2004-212046, March 2004, p. 11–12, figure 10 "Time to roll to 90° bank angle as a function of
    velocity" (its reference 7: MIL-STD-1797, *Flying Qualities of Piloted Vehicles*, 1987):
    https://ntrs.nasa.gov/citations/20040040334

### 9.26 The F-15I's fuel, flight control, brake and ECS systems (2026-12-21)

A jet with the F-15E's tank set (`Jet::tank_set`, `TankSet::F15e`: the Ra'am) carries the F-15E's own systems
(`sixdof/ecs.rs` `F15Systems`), described with their sources in [docs/f15i.md](../../docs/f15i.md) §4.1 "The systems
behind the consoles":

- `fuel.rs`: the tanks gain a conformal level (`CFT`, empty on the F-16s, whose conformal tanks stay in their wing
  level); `Tanks::f15e` shares the jet's fuel out by TO 1F-15E-1 figure 1-6, `feed_f15` feeds each engine from its feed
  tank and transfers tank 1, the wings, the external tanks and the CFTs in the TO's order, `refuel_f15` fills at NORM
  only. The F-16s' tanks and feed are unchanged. The Ra'am's c.g. stays at its reference (the CFTs' transfer "is
  sequenced to automatically maintain the aircraft center of gravity", TO p. 1-11).
- `fcs.rs`: `Pilot::cas` (`Cas`) changes the control laws only on the F-15s: an axis' CAS off, the ratios at EMERG or
  failed, the mechanical ARI and the rudder travel limiter above Mach 1.5. `CasPanel` holds the switches, T/O TRIM and the BIT.
- `gear.rs`: `F15Brakes` scales the brakes for the anti-skid, PULSER, OFF and the emergency handle, and sets the
  steering's 15° or 45° range; the hook moves.
- `ecs.rs`: the cabin's pressure, the LOX and hypoxia, the cockpit temperature, the anti-g suit; `instruments.rs`
  `Ahrs`: the AHRS heading.
- `failures.rs`: `trim_runaway` runs the roll trim to its stop on any 6-DoF jet; the F-15s' own flight control failures
  (`cas_pitch`, `cas_roll`, `cas_yaw`, `pitch_ratio`, `roll_ratio`: [training.md](training.md) §15).

They run on the twin's buses and hydraulics (`twin.rs`, §9.25): the transfer pumps on the main buses, the CFT
emergency transfer on the emergency generator; the ratios on PC1 or PC2 and the hook on the utility system, each above
a pump's low pressure, 1,000 psi (the supplies inferred).

### 9.27 The F-15C Baz (phase 1, 2026-12-23)

Phase 1 of [research/f15baz.md](research/f15baz.md) §9: the Baz is `sixdof::jets::baz()`, the flight-model type "F-15C".
It is the Ra'am's entry (§9.24) with the F-15C's data. The definition is `shared/extra/planes/f15c/airframe.json` with
`modern-iaf/data/planes/f15c.json`. The figures come from TO 1F-15A-1[^to-f15a], whose facts are in research/f15baz.md
§10.

**Which jet flies it.** The player's Baz: `sim_settings.gd` `set_jet` sets the F-15 switch to `f15c`. An AI-flown Baz
flies the Ra'am's entry (the type "F-15") unless the player flies the Baz. The switch holds for every F-15 of the flight,
so beside a player's Baz an AI-flown Ra'am flies the Baz's entry. The 1998 game's Baz (definition `f15`) is
unchanged.

| part | the Baz | source |
|---|---|---|
| weight, fuel | 42,000 lb with 13,450 lb of internal fuel; tank 1 4,250 lb, feed tanks 1,500 and 1,250 lb, wings 3,225 lb each (`BAZ_LB`, `Tanks::f15c`) | TO fig. A1-1, fig. 1-4; the wings from the total (the figure prints 3,200) |
| conformal tanks | an option of the load, off by default (`Jet::with_cft`, `BAZ_CFT`): 2,349 lb empty with their launchers, 9,631 lb of fuel, their own drag by Mach, their own limits | TO fig. A1-1; the drag fit (below) |
| engines | two F100-PW-220, 14,370 / 23,450 lbf, with the Ra'am's installed shares; its own thrust factors (`BAZ_THRUST`); the Ra'am's fuel consumption, which was fit on -220s | the rating: the SAC F-15C's; the engine: second-hand (research/f15baz.md §4); the factors fit |
| idle thrust | Table VI's + 400 lbf an engine from Mach 0.35, none at rest (`EngineSpec::idle_lbf`) | fit: the idle descent (below); its rise with Mach inferred |
| lift, chord, approach α, flaps | the Ra'am's | the same wing; the stall and the approach speeds below agree |
| drag | a table by Mach (0.45 to 2.5) and lift coefficient (0 to 1.1) (`BAZ_DRAG`); stores by Mach (`BAZ_STORES`); one TO index is ΔCD 2.0 × 10⁻⁴ | fit (below) |
| inertia | TP-1538's × weight × (42.8 / 30)² (§9.9) | inferred |
| limits | 800 KCAS, Mach 2.5; with conformal tanks 700 KCAS, Mach 2.0; gear 300 KCAS | TO figs. 5-3A, 5-4 |
| load factor | the control system holds +9 / −3 g, +8 g with conformal tanks | the turn charts' structural limit (TO figs. A9-31, A9-36). The real jet has no limiter; its limit without the overload warning system is 7.33 g (TO fig. 5-5) |
| starter | the JFS as the Ra'am's; the generators come on line at 44 % rpm | TO section I |
| secondary engine mode | about 80 % of military thrust (the Ra'am's 70 %) | TO p. 3-16 |
| INS alignment | GC 9½ minutes, STOR 3 minutes (`start.rs` `BAZ_JFS`) | TO pp. 2-17, 3-5 |

**What the Baz leaves out.** `Jet::f15e_systems` is false: no thrust departure prevention (ATDPS), no coupled steering
and no radar altitude hold; its own autopilot modes hold attitude and altitude. The game's NAV steering, which every jet
has, is not switched off for it (open: the cockpit's autopilot panel, research/f15baz.md §9, phase 3). It has no terrain following and no overload
warning system (whether the IAF's jets have it is open). The F-15's hydromechanical controls and CAS are the Ra'am's (§9.26).

**The autopilot's overhead** (`Jet::overhead`, inferred). The downwind is 2.8 km out, where the other jets' is 1 NM at
least, and the final dives onto its path at most 1.2° steeper than the path. Off 1 NM the light jet met its 1 NM final
high and dropped onto the runway at 3.6 m/s, past the gear's 3.05. Test `overhead_pattern_on_the_sixdof`, 30 to 90 % of
the internal fuel at ×1 and ×4: 1.7-1.9 m/s, 180-270 m past the lineup point.

**The conformal tanks' switch.** `IafFlight.start` takes the flag `cft` (true: the tanks are on, for the whole flight). No
screen sets it: it is there for the load's option (research/f15baz.md §9, phase 5).

**The fit** (`fit_baz`, an ignored test in `crates/iaf-flight/tests/sixdof.rs`) is §9.24's method on 278 figures read
off TO 1F-15A-1's appendix A, with and without the conformal tanks. The TO's engines are F100-PW-100s trimmed to
97.7 %; their ratings are the -220's to 0.3 %, so the thrust is fit directly. The -100's fuel consumption is
its own, so the fuel-flow figures use a factor by height that lives in the test only (`BAZ_100_TSFC`). The tolerances were
set before the fit: 3 % of a ceiling, a fuel flow or a speed, 2 % of a Mach number, 5 % of a time (1.5 s at least) or a load
factor (0.15 g at least), 0.015 g of an excess, 0.3–0.4 min of a climb. One figure was corrected after it, on a second
reading of the chart: Mach 0.82 to 1.0 at 40,000 ft takes 21.5 s, first read as 26 s.

**Results** (`baz_flies_the_f15c_figures`; a standard day; a clean jet, then one with conformal tanks):

| figure | TO 1F-15A-1 | the model | difference |
|---|---|---|---|
| 1 g stall, 45,000 lb, power off, flaps up (fig. A1-4) | 136 kt | 134.7 kt | −0.9 % |
| approach, flaps down, 35,000 / 45,000 / 55,000 lb (fig. A8-1) | 142.5 / 164 / 183.5 kt | 145.3 / 164.7 / 182.0 kt | +1.9 / +0.4 / −0.8 % |
| combat ceiling, 40,000 lb, maximum / military (fig. A4-7) | 56,200 / 47,500 ft | 56,540 / 47,650 ft | +0.6 / +0.3 % |
| combat ceiling, 60,000 lb, maximum | 49,000 ft | 48,600 ft | −0.8 % |
| climb to 30,000 ft, military, 40,000 / 60,000 lb (fig. A4-1) | 2.9 / 5.7 min | 3.15 / 5.4 min | +9 / −5 % |
| 10,000 ft, 38,000 lb, maximum, Mach 0.45 to 0.8 / 1.0 / 1.2 (fig. A9-17) | 13.6 / 23.0 / 48.0 s | 14.6 / 22.8 / 48.2 s | +1.0 / −0.2 / +0.2 s |
| 40,000 ft, 38,000 lb, maximum, Mach 0.82 to 1.0 / 1.6 / 2.0 | 21.5 / 127 / 236 s | 20.3 / 128.7 / 247.8 s | −1.2 / +1.7 / +11.8 s |
| 10,000 ft, 48,000 lb, conformal tanks, Mach 0.45 to 0.8 / 1.0 / 1.1 (fig. A9-22) | 18.7 / 30.5 / 43.0 s | 19.2 / 30.2 / 43.3 s | +0.5 / −0.3 / +0.3 s |
| 40,000 ft, 48,000 lb, conformal tanks, Mach 0.82 to 1.2 / 1.6 | 83 / 275 s | 82.6 / 267.1 s | −0.4 / −7.9 s |
| sustained turn, 35,000 lb, sea level, Mach 0.4 / 0.7 (fig. A9-31) | 4.35 / 8.7 g | 4.58 / 8.61 g | +5.2 / −1.1 % |
| sustained turn, 35,000 lb, 20,000 ft, Mach 0.6 / 0.93 / 1.4 | 3.7 / 6.3 / 4.3 g | 3.68 / 6.31 / 4.29 g | −0.5 / +0.1 / −0.2 % |
| sustained turn, 42,000 lb, conformal tanks, 10,000 ft, Mach 0.6 / 0.93 (fig. A9-36) | 4.35 / 7.15 g | 4.37 / 6.97 g | +0.6 / −2.5 % |
| top speed, 35,000 lb, sea level / 20,000 / 36,000 ft (fig. A9-1) | Mach 1.155 / 1.47 / 2.23 | Mach 1.160 / 1.470 / 2.229 | +0.4 / 0 / 0 % |
| **top speed, 35,000 lb, 30,000 ft** | Mach 1.87 | Mach 1.943 | **+3.9 %** |
| top speed, 42,000 lb, conformal tanks, sea level / 20,000 / 36,000 ft (fig. A9-1E) | Mach 1.105 / 1.33 / 1.90 | Mach 1.104 / 1.324 / 1.894 | −0.1 / −0.5 / −0.3 % |
| idle descent, 220 KCAS from 30,000 ft, clean (fig. A7-1) | 66 NM, 14.2 min | 65.4 NM, 14.1 min | −1 % |
| idle descent, conformal tanks | 62 NM, 13.5 min | 57.9 NM, 12.5 min | −7 % |
| lift-off, maximum, 45,000 lb; 55,000 lb with conformal tanks (fig. A3-6) | 155; 160 kt | 163; 165 kt | +5; +3 % |
| take-off run, maximum, 45,000 / 55,000 lb with conformal tanks, sea level, 15 °C (fig. A3-4) | 1,350 / 2,140 ft | 1,220 / 1,710 ft | −10 / **−20 %** |

Of the 121 performance figures 117 are within their tolerance. Three are at the edge (1.02, 1.00 and 1.05 ×): the military
ceiling at index 80, Mach 2.0 at 40,000 ft and the turn at Mach 0.4 at sea level. Of the 157 cruise and military fuel-flow
points ("chart …") 127 are within 1 × their tolerance and all within 2.1 ×.

**Known differences**

- **The clean top speed at 30,000 ft** is Mach 0.07 high. The chart gives Mach 1.87 at 1 g and 1.90 in a 2 g turn
  (fig. A9-31); a drag that rises with the lift cannot fly faster in the turn. The neighbouring heights fit.
- **Cruise fuel** runs up to 6 % low at 40,000 lb and up to 6 % high at 50,000 lb around 20,000–35,000 ft.
- **The take-off run** is shorter than the TO's at heavy weights. The other public figure, the USAF's 1,250 ft for an F-15C
  at 45,713 lb with -220s (§9.10), agrees with the model (1,295 ft at 45,000 lb). The model starts the roll at full power;
  the TO's throttle technique for its distances was not found (open).
  With the conformal tanks at 55,000 lb the gap is 20 % (open). The lift-off is not early: the model lifts off 3 to 5 %
  faster than the TO's, with the chart's technique (full aft stick at a low speed, 12° held, figs. A3-4 and A3-6). The mean
  acceleration to lift-off (v² / 2s) is 9.5 and 6.9 m/s² in the model at 45,000 and 55,000 lb against the TO's 7.7 and
  5.2 m/s², about 8,000 to 9,500 lbf of net force. No tyre friction or store drag is that large at these speeds. The
  thrust factors are fit at Mach 0.45 and above, so the roll's thrust comes from Table VI's shape alone; the TO's
  charts are flown on F100-PW-100s, whose rating is within 2 % of the -220's. The thrust at low speed is unsettled:
  lowering it would shorten neither figure's gap evenly and would break the clean run's agreement with the USAF's
  1,250 ft, so it is kept.
- **No glide chart** is in TO 1F-15A-1, so the idle descent stands in for it. The chart gives no weight: it is flown at 40,000 lb
  clean and 45,000 lb with the tanks (inferred).
- **On its -220s** the Baz burns by the Ra'am's fit, so its range is not the TO's PW-100 figure.

**Tested and dropped (2026-12-23):**

- The Ra'am's thrust factors kept: sea-level top speed Mach 1.31 against 1.155, the turn at Mach 1.4 and 20,000 ft 1.7 g
  against 4.3 g, and military fuel flow off by −19 to +4 % with height.
- One drag value at every lift below Mach 0.55, as the Ra'am's table has: the fit met the slow turns with a 25 % dip of the
  afterburner's thrust at Mach 0.4.
- A penalty on a drag that falls with the lift, and a lift axis that ends at 0.75: the slow turns, at a lift coefficient of about 1.06,
  came out up to 11 % high.

### 9.28 The F-15s at high angle of attack (2026-12-25)

Both F-15s have a handling of their own near and past the stall, from section VI of TO 1F-15E-1[^to-f15e] (pp. 6-1 to 6-9) and of
TO 1F-15A-1 (pp. 6-1 to 6-8). The rules are `sixdof/high_alpha.rs`, the figures the definition's `high_alpha`
(`shared/extra/planes/f15/airframe.json`, the Baz's differences in `f15c/airframe.json`), each with its page under `notes`.
The F-16s, the F-35I and the other jets have no such table and fly as in §9.11.

**By hand only.** An autopilot loop (the autopilot, the automatic landing, the instructor's demonstration, an AI pilot)
keeps the F-16's limiter at 25.2° and never gets near the stall (inferred: the real jet's autopilot has no such limit).

| what the pilot meets | the Ra'am | the Baz where it differs |
|---|---|---|
| buffet, light at first, then constant from 23 units; with the gear or the flaps down from 23 | from 15 units | from 18 units |
| external stores: buffet earlier (2 units, inferred) and stronger (1.4 times, inferred) | yes | the same |
| wing rock and a fading lateral stick | above 30 units | the same |
| full aft stick | 38 units | 45 units |
| directional instability: a sideslip from the pedals or a heavy wing grows into a nose slice | 40 to 44 units, Mach 0.45 to 0.76 | Mach 0.50 to 0.76 |
| a heavy wing: the jet yaws and rolls away from it with aft stick | little under 5,000 lb·ft, at once over 7,000; less below 20,000 ft | the same |
| lateral stick against the yaw of a departed jet, not aft | a spin in seconds; sooner with a centreline tank | the same |
| oscillatory spin, 60 to 90 deg/s | controls neutral end it in 1½ turns | the same |
| flat spin, 75 to 135 deg/s at 70 to 90 units | only full lateral stick with the yaw ends it: 2½ turns, 11 s, 4,100 ft | 3,700 ft |
| full ailerons at any fore and aft stick (the spin recovery mode) | 5 s after 41.5 deg/s, to 30 deg/s | above 60 deg/s, to 30 deg/s |
| the rudder at negative g: from −0.5 g, in full from −0.8 (inferred), a full pedal rolls the jet away from it and swings the nose | yes (p. 6-9) | the same (inferred) |
| inverted spin: full forward stick with full lateral stick or pedal | 42 deg/s; controls neutral end it | the same |

With the stick held aft (full effect from 0.6 of its travel, inferred) and no heavy wing the jet does not spin, whatever the
lateral stick and the pedals do (p. 6-6A; TO 1F-15A-1 p. 6-6), and a roll with the lateral stick alone departs at no angle of attack
(TO 1F-15A-1 p. 6-2). A departed jet spins once the stick comes near neutral with the lateral stick held against the yaw. No
departure begins below 30 units (p. 6-6).

**What is inferred.** No public F-15 report gives the moments of a spin as numbers (NASA CR-3478 prints plots, §9.24). The TOs give
angles, rates, turns, times and heights; the moments that produce them are set to match, and only those results are
sourced. The gauge's units are the second-hand fit of §9.20's tones (0.7728 · α + 12.22). The inverted spin's "-55 to -60
units" is read as degrees: in the gauge's units it would be −87°.

**The view shakes** with the buffet: `IafFlight.state()` `buffet_level` (0 to 1, more with stores) moves the cockpit's
camera by 0.12° at most at full strength (`terrain_view.gd` `BUFFET_DEG`, inferred). Past the speed limit it shakes the same way (§9.20).

**Not modelled:** the autoroll (a rudder roll at 20 to 30 units that goes on with the controls neutral), the low-rate spin
mode, the gauge's lag in a manoeuvre.

Tests: `crates/iaf-flight/tests/high_alpha.rs` flies each row on both jets; `every_other_jet_flies_as_before` holds the
other jets, and the F-15s on an autopilot loop, to positions, speeds and angles recorded before the table existed.

### 9.29 The F-15s' emergencies (2026-12-25)

Both F-15s have the emergencies of section III of TO 1F-15E-1[^to-f15e] and of TO 1F-15A-1[^to-f15a] that a lesson, a
check ride or a mission starts ([training.md](training.md) §15 has the ids). Each shows its real sign, has a consequence
when left alone, and ends by the TO's steps. The rules are `sixdof/emergencies.rs`, the figures the definition's
`emergencies` (`shared/extra/planes/f15/airframe.json`; `f15i` and `f15c` hold the differences), each with its page
under `notes`. A jet without the table (every other jet) cannot be given one: `Failure::allowed` refuses it. The smoke
in the cockpit is every jet's.

| emergency | the sign | left alone | the steps that end it | pages (E; A) |
|---|---|---|---|---|
| gearbox (AMAD) fire | AMAD FIRE, its voice call | after 90 s the left generator and the gearbox's hydraulic pumps, after 240 s the left engine | the AMAD FIRE light pressed, FIRE EXT to DISCHARGE; half the fires come back until the L GEN switch is OFF | 3-19; 3-17 |
| afterburner burn-through (the Ra'am) | L or R BURN THRU | in afterburner the engine fails after 60 s | the throttle at IDLE for 30 s, or at MIL or below for 60 s; the afterburner lights it again | 3-19; none |
| oil pressure | the pressure falls 1.5 psi/s, then L or R OIL PRESS | the engine seizes after 150 s above 65 % RPM | at 65 % RPM or less it lasts four times as long, at OFF it is saved; the pressure does not come back | 3-20B; 3-19 |
| overtemperature | FTIT 1,150 °C, the voice call | the engine fails after 90 s | the RPM at or below 80 % (the Baz: 65 %) | 3-12; 3-11 |
| compressor stall (every jet: below) | bangs, no thrust | stagnates after 8 s | the throttle at IDLE for 1.5 s | 3-11, 3-12; 3-11 |
| stagnation | RPM falling to 48 % (the Baz: 40 %), the generator lost, the FTIT rising to 1,150 °C | the engine fails after 90 s | the throttle OFF, then the air start | 3-11, 3-12; 3-11 |
| bleed air leak | L or R BLEED AIR | spreads to the other side after 180 s | AIR SOURCE at the other engine, or the leaking engine OFF; both lights: AIR SOURCE OFF | 3-20A; 3-19 |
| cooling | ECS | the radar fails after 300 s | the cockpit temperature switch or AIR SOURCE at OFF, or the emergency vent, at 250 to 450 kt | 3-20A; 3-19 |
| boost pumps, one or all | L or R BST PUMP with EMER BST ON; all three: BST SYS MAL | no afterburner; all three: a flameout within 8 to 16 s above 15,000 ft in the first 30 s, at low power in the first 180 s, and at any time above 30,000 ft | all three: high power for 180 s, then any power; land | 3-20C; 3-20 |
| tank 1's pump | XFER PUMP | the tank feeds by gravity | none; land | 3-20C; 3-20 |
| one leg up | that leg's light dark, the handle's light on | the jet lands on two legs and what the wing or the nose rests on | the emergency handle below 200 kt for 5 s; or the handle moved DOWN three times and 2 g | 3-32 to 3-36; 3-32 |
| anti-skid | ANTI-SKID with the gear down | the brakes work as at PULSER | none; PULSER, OFF at taxi speed | 3-31, 3-32; 3-29 |
| utility hydraulics | UTL A, UTL B | the brakes run on the accumulator: ten applications, or one long one (JFS LOW with half of it gone) | the emergency brake/steering handle, one steady application | 3-32; 3-30 |
| a leg shows unsafe | a main leg's green light dark, the handle's light and tone on | none: the leg is down and locked | 2 g with the gear down (inferred), or a normal landing with ANTI-SKID at PULSER or OFF | 3-32; 3-32 |
| split flap | a roll as the flaps move | one flap down, one up | the flaps up, or the stick against the roll | 3-31; 3-28 |
| JFS does not start | the handle does nothing | no start | the JFS switch OFF for 30 s, then ON and the handle again | 3-2A; 3-2 |
| JFS READY | its light dark, the JFS running | none | none; the start goes on | 3-2A; 3-2 |
| JFS does not engage | the JFS runs, the engine stands still | no start | the throttle OFF, ENG MASTER OFF and ON, the handle again | 3-2A; 3-2, 3-3 |
| no light-off | the RPM at the JFS's speed, no FTIT | no start | the throttle OFF for 10 s on the JFS, then IDLE | 3-3; 3-4 |
| hung start | the RPM stops at 40 % | no start | the throttle and ENG MASTER OFF | 3-3; 3-4 |
| hot start | the FTIT toward 850 °C | past 680 °C for 30 s the engine is destroyed | the throttle OFF; IDLE after 10 s under 200 °C | 3-3; 3-4 |
| central computer | the HUD and the displays in backup, no AIM-120 | the same | CC RESET (the Baz: the test panel's button) after 30 s | 3-28 to 3-28B; 3-28 |
| attitude (INS) | ATTITUDE, no velocity vector, the ADI's X | the attitude hold lets go; the PP source at A/D | none; the AHRS and the standby indicator | 3-27; 3-26, 3-27 |
| air data computer | the main airspeed, altitude and vertical speed stand still, the gear's light and tone | the HUD's ladder and heading only | none; the standby instruments | 3-26, 3-27; 3-26, 3-27 |
| air inlet | L or R INLET with ENGINE | above Mach 1.0 less thrust and, with the throttle under MIL for 2 s, a compressor stall; above Mach 0.95 past +4 / −1 g the over-g is counted and from 1.15 × it the structure is damaged | the INLET RAMP switch at EMERG (the light goes out), and the speed below Mach 1.0 | 3-17; 3-14 |
| smoke in the cockpit (every jet: below), from oil in the bleed air or electrical | a haze over the view, no light | the view goes in 25 s; the crew without 100 % or EMERGENCY oxygen blacks out in about 3 minutes | the emergency vent (15 s) or the canopy jettisoned (at once); the source off: the cockpit's air for the oil, both main generators for the electrical. The smoke comes back when the vent is closed or the generators are on again while its source lasts | 3-19; 3-18 |
| blocked pitot probes | every airspeed too high in a climb, too low in a descent; LAT STK LMT | the same | none; attitude and power | the sim's own |

**The start faults** (`sixdof/start_faults.rs`) wait for the next start on the ground and show on the engine it turns. The JFS
starts on one of its two accumulators; with both empty it does not start until a running engine or the ground crew's hand
pump (3 minutes for one, inferred) fills one. The brakes share them. Inferred: the hung start's RPM, the hot start's 850 °C and its 30 s, the
CC's 30 s, the Baz's reset button, and the blocked probes, which hold the pressure they had.

**At the start** (`failures.rs` `When::EngineStart`). The engine fire (every jet), the gearbox fire and the cooling
failure can come once an engine runs on the ground. FIRE EXT at DISCHARGE into the gearbox's bay stops the JFS too. With
the cooling failed on the ground and one engine under 73 % RPM the avionics shut down by themselves; 73 % brings them back
(TO 1F-15E-1 p. 3-4; at once in the sim). An engine fire that began below 40 kt burns on at IDLE; the fuel cut for 15 s or the
extinguisher ends it. The cooling is restored by the ground crew 2 minutes after one engine is shut down, or with the only
running engine held at 73 % (ours, inferred: the TO ends with the shutdown).

**Both engines out** (`flight.rs` `powered`). The windmilling pumps lose their flow with the airspeed: from about 240 KCAS the surfaces slow
down and by about 135 KCAS stand still, and the stick kicks once as the first PC system falls to nothing (p. 3-12 of both TOs;
the rates, the kick's size and the last speed inferred).

**The paddle switch** on the ground takes the utility pressure off the nose wheel steering; with the emergency brake/steering
handle pulled it gives the steering all of the accumulators' pressure, and the handle alone without circuit A steers at
half ("sluggish", TO 1F-15E-1 p. 1-22; the half inferred).

**The afterburner's blow-out** (every jet: `failures.rs` `Burner`). The control lights it again every 4 s while the throttle
stays above MIL, three times at most (p. 3-8: up to three recycles in about 12 s).

**The inlet ramps** (`emergencies.rs` `Inlet`). The INLET RAMP switches (`twin.rs` `ramp_emerg`) lock an intake's ramps up
and shut its bypass door, whatever its controller does, so a healthy jet with a switch at EMERG has the same limits as a
failed one. The +4 / −1 g, the Mach 0.95 and 1.0 and the throttle at MIL are the TOs'; the thrust lost (0.3 of it per
Mach above 1.0) and the 2 s to the stall are inferred. The Baz's caution panel has a lamp for each side.

**The smoke in the other jets** (`ecs.rs`). The haze, its two sources and its times are the F-15s'. The steps are the
jet's own:

| | the crew's air | the smoke out of the cockpit | the source off |
|---|---|---|---|
| Barak, Sufa: "Smoke or fumes", pp. 3-131, 3-132[^to-f16cj] | the regulator ON, 100% and EMER | AIR SOURCE at RAM below 25,000 ft and 500 kt (15 s); CANOPY JETTISON (at once) | oil: AIR SOURCE at RAM; electrical: the FCR, RDR ALT and both HDPT switches OFF (which equipment is "nonessential": inferred) |
| Adir (inferred: no F-35 procedure is public) | the oxygen mask is always on pure oxygen | CABIN PRESS at DUMP | oil: DUMP; electrical: it has burnt out once the smoke is vented |

The setting is `air_source`'s `vent` in the definition's `ecs`.

**A compressor stall out of control** (`emergencies.rs` `Stall`, `Departed`; the definition's `engine_stall`). In a
departure or a spin the air no longer meets the intake straight. Past an angle of attack, a sideslip or a yaw rate (faster than
the jet rolls: a roll under control yaws too), for 3 s, an engine above its throttle limit stalls: bangs, no thrust, the FTIT rising. The throttle back for 1.5 s ends it;
left alone it stagnates and needs OFF and an air start, as in the table above. The rule applies to a player's flight in
the air, not to the autopilot's or to an Invulnerable jet.

| | the throttle that stalls it | from | α, sideslip, yaw rate | source |
|---|---|---|---|---|
| Barak (F110) | above IDLE, or pushed forward | 25,000 ft | 35°, 20°, 30°/s | "Retard the throttle to IDLE after a departure. Do not advance the throttle until beginning the dive recovery": section VI[^to-f16cj], the GE-129's; the Barak's GE-100 inferred the same |
| Sufa (F100-PW-229) | afterburner, or pushed forward | 25,000 ft | the same | "If in AB during an out-of-control situation, retard the throttle to MIL. If at MIL or below, do not move the throttle": section VI[^to-f16cj] |
| Adir (F135) | as the Sufa | 25,000 ft | 60°, 25°, 45°/s | inferred: no F135 procedure is public |
| Ra'am, Baz (F100) | afterburner only | any height | 40° (the Baz: 50°, past the 46° its full pull reaches), 20°, 30°/s | "No engine anomaly has occurred during stall, vertical stall or tailslide at MIL or IDLE throttle setting"; at very slow speed and high angle of attack the afterburner blew out and the engine stalled: p. 6-8 of both TOs[^to-f15e][^to-f15a] |

The F-16's height is where its manual puts these stalls, "at high altitude"; the 25,000 ft, a throttle push of 15 % and
more at any height, the angles and the 3 s are inferred. The 30°/s is the F-15s' departure tone and the F-16's spin. A
single engine's stagnation holds at 50 % RPM (inferred), and its loss takes the generators and pumps with it as a
flameout does.

**What is inferred.** The TOs give the signs, the steps, the burn-through's 30 s, the pumps' 3 minutes, 30 s and 15,000 ft (the 30,000 ft is TO 1F-15E-1's; TO 1F-15A-1 says only a lower altitude, so the Baz's is inferred), the
ram air's speeds and the overtemperature's limits. The times to a failed engine, the RPM and FTIT of a stagnated one, the
gearbox's losses, half the fires being fed by the generator, the number of brake applications, what frees a jammed leg and the roll of a split
flap are inferred. A failed generator leaves the boost pumps running (inferred). The Baz has no BURN THRU light and its TO
has no burn-through procedure, so it is refused there.

**A leg up on the ground.** The jet rests on the two legs that are down and on a skid point: a main leg's 4 m out at 8° of bank, the nose's at
5° nose down (inferred), with the friction of a burst tyre. With the wing held up to the last the jet stops without a crash.

Tests: `crates/iaf-flight/tests/emergencies.rs` flies each row on both jets, each side in turn, left alone and by its
steps; `the_other_jets_fly_as_they_did` holds the F-16s and the F-35I to the same flight with and without them;
`every_other_jets_smoke_ends_by_its_own_controls` and `a_departure_stalls_the_engine_by_its_throttle` fly the other
jets' own; `hard_flying_stalls_no_engine`.

### 9.30 Wake turbulence (2026-12-30)

Every aircraft leaves two vortices that turn the air behind it. The player's jet that crosses them gets a bump and a
roll (`sixdof/wake.rs`). Every jet that flies this flight model, friend or enemy, and the tanker leave them
(`ai_flights.gd`, `tanker.gd`).

| what | rule | source |
|---|---|---|
| strength | the circulation Γ = weight × load factor / (air density × speed × the vortices' distance): heavy, slow and turning is stronger | the lift of a wing; the FAA: a heavy weight, a high angle of attack and a clean wing[^ac90-23] |
| distance between them | π/4 of the span | an elliptic lift; Delisi and others[^wake-core] |
| core | 5 % of the span | the numerical models' 5 to 12 %; measured cores are nearer 1 %[^wake-core] |
| sinking | at Γ / (2π × their distance), 200 to 600 ft/min behind the tanker, for five times their distance, 500 to 900 ft | the FAA: "several hundred feet per minute", to 500 to 900 ft below the flight path[^ac90-23]; the five inferred |
| near the ground | they stay half their distance above it | inferred |
| age | full strength for the time they take to sink four times their distance, then fading; forgotten after nine, five minutes at most | inferred |
| rolling up | nothing nearer than 3 spans behind the aircraft, full strength from 12 | inferred |

The effect on the jet is the air's own: over nine strips of the wing its mean moves the jet and its slope along the span
rolls it; the FAA: a short wing is influenced more than a long one, "even in a high-performance aircraft"[^ac90-23].

**The most a jet feels** is a gust of 5 m/s and a roll of 34° a second (`MOST`; ours, for play). The rule's own air is
stronger: 170° a second in the core of a tanker's vortex, and 80 m/s behind a fighter in a 7 g turn, which breaks the
airframe of a jet that crosses it. Held so, measured with a scripted pilot (2026-12-30) in all five jets:

| what the pilot does | bank | g |
|---|---|---|
| flies up to the tanker from straight behind, in its wake, with a third of the stick | up to 38° | 0.5 to 1.5 |
| flies up to it from the side, or from 300 m below | as in still air | as in still air |
| crosses 150 or 300 m behind a fighter in a 7 g turn | up to 5° | 0.1 to 1.8 |
| takes off 6 or 10 s behind a jet of the same type | up to 22° | as in still air, 0.1 less |
| takes off 20 s behind it | as in still air | as in still air |

**Formation and refuelling fly in clean air.** The boom, the pre-contact place, fingertip and route formation lie inside
the first three spans or outside the wake's reach (`the_boom_and_close_formation_fly_in_clean_air`). The diamond's last
place, 120 m straight behind the lead, is in the lead's wake: up to 16° of bank.

**The autopilot's loops ignore it**: the AI's jets and the player's jet on a guided autopilot route or landing feel no
wake, since their loops are tuned in still air. An aircraft moved along a path without a flight model leaves none, but
for the tanker.

[^brake-column]: "F-16 brake energy limits", a United States Air Force safety magazine's column, The Free Library: <https://www.thefreelibrary.com/F-16+brake+energy+limits.-a0150696566>
    (second-hand: read in a search engine's quote; the site refuses automated access)
[^ac90-23]: FAA, Advisory Circular 90-23H, *Aircraft Wake Turbulence*: <https://www.faa.gov/documentLibrary/media/Advisory_Circular/AC_90-23H.pdf>
[^wake-core]: D. P. Delisi and others, "Aircraft Wake Vortex Core Size Measurements":
    <https://ntlrepository.blob.core.windows.net/lib/46000/46000/46044/Delisi_AircraftWakeVortexCore.pdf>
[^to-f15a]: USAF, TO 1F-15A-1, *F-15A/B/C/D Aircraft, Block 7 and up*, 15 January 1984, change 5 of 1 March 1986, Internet
    Archive: https://archive.org/details/f-15-a-b-c-d-block7-flight-manual
