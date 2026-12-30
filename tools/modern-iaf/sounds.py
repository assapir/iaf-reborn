#!/usr/bin/env python3
"""Modern IAF's sound set (modern-iaf/docs/sound.md): the clips of modern-iaf/data/sounds/, made from openly licensed
recordings and our own synthesised tones, and that folder's SOURCES.md.

Every clip: 22050 Hz mono Ogg Vorbis, quality 4 (what the sim ships; its sound table opens ogg, docs/sound.md §1),
named by its sound code. A recording: cut [start, end] s out of the freesound HQ preview (the original files need a login; the preview
is a 44.1 / 48 kHz Ogg Vorbis), a one-shot's lead-in cut to LEAD s before its onset (`onset`), the tail below -50 dB
of the peak cut, fades 5 ms in / FADE_OUT s out, or for a loop the last XFADE s cross-faded into the
start (equal power) so it repeats with no seam; then the voiced RMS (vrms, the samples above 2 % of the peak) set to
the row's level and a soft limit at -1 dBFS. A tone: computed here (`TONES`), ours (CC0).

Run (downloads each preview into its own new folder under DL, never inside the repo):
    VENV/bin/python -I tools/modern-iaf/sounds.py DL [CLIP…]      # VENV: numpy + scipy; ffmpeg on the PATH
With CLIP names only those are written: another machine's ffmpeg encodes the same samples into other bytes.
"""

import json
import os
import re
import subprocess
import sys
import tempfile
import urllib.request

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, find_peaks, sosfiltfilt

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "modern-iaf/data/sounds")
SR = 22050
UA = {"User-Agent": "sounds.py/1.0"}
CC0 = "CC0 1.0"
FADE_OUT = 0.05
XFADE = 0.25
LIMIT = 0.89  # -1 dBFS
ONSET_DB = -12  # a one-shot's onset (`onset`)
LEAD = 0.010  # a one-shot recording keeps this much before its onset (the 5 ms fade in, then the attack's rise)
ONSET_MAX = 0.020  # tests/test_sound_onsets.py: a one-shot clip's onset at most this far into the file

# name: (freesound id, author, title, licence, start s, end s, level dB vrms, loop, note)
CLIPS = {
    "sfx_start_engine": (322178, "ikbenraar", "F16 fighter jet start up", CC0, 30.0, 33.0, -14, True,
                         "the F-16's steady idle, 30-33 s"),
    "sfx_afterburner_thrust": (343746, "Rudmer_Rotteveel", "2 Royal Dutch Airforce F-16 Fighting Falcons flyby", CC0,
                               16.5, 19.5, -8, True, "the take-off roar's closest pass, the highs lifted, its level flattened"),
    "sfx_start_engine_f15": (221667, "daveincamas", "PracticeScramble.WAV", "CC BY 4.0", 290.0, 296.0, -14, True,
                             "two F-15s idling on the ramp, 290-296 s, its level flattened"),
    "sfx_afterburner_thrust_f15": (221666, "daveincamas", "AnotherPairOfF-15s-SecondWithAfterburner.WAV", "CC BY 4.0",
                                   27.6, 30.6, -9, True, "an F-15's burner take-off closing, its level flattened"),
    "sfx_button": (423957, "pillwave", "Toggle Switch", CC0, 0.0, 0.4, -20, False, "whole"),
    "sfx_landing_gear": (425273, "77Pacer", "Landing Gear", CC0, 0.0, 4.0, -10, False, "whole"),
    "sfx_flaps": (425274, "77Pacer", "Airplane flaps,", CC0, 0.0, 2.5, -14, False, "first 2.5 s"),
    "sfx_speed_breakes": (212941, "nuckan", "hydraulics.wav", CC0, 0.25, 1.6, -18, False,
                          "the first hydraulic stroke"),
    "sfx_jfs_f15": (221664, "daveincamas", "F15StartupPart1.WAV", "CC BY 4.0", 2.0, 5.0, -20, True,
                    "an F-15's JFS running free on the ramp, 1648 Hz"),
    "sfx_speed_breakes_loop": (162417, "qubodup", "Jet Plane Wind Noise Loop of a KC-135 Stratotanker 1", CC0,
                               0.0, 6.2, -20, True, "whole (US Government video, public domain)"),
    "sfx_aircraft_fired_weapon_ost_gunbullet": (611449, "Seidhepriest", "M61A2 Minigun", CC0, 0.75, 3.25, -12, True,
                                                "the steady burst, its shots re-spaced to 100 a second"),
    "sfx_entity_fired_weapon_ost_gunbullet": (163119, "qubodup",
                                              "Navy MK 15 Phalanx CIWS Anti-Air Fast Burst", CC0, 0.25, 1.5, -14,
                                              True, "the steady burst (US Government video, public domain)"),
    "sfx_aircraft_fired_weapon_ost_heatmissile": (184274, "qubodup", "Launching Anti-Tank Missiles", CC0, 10.0,
                                                  13.0, -13, False,
                                                  "the second launch (US Government video, public domain)"),
    "sfx_aircraft_fired_weapon_ost_bomb": (362506, "Jetrod", "clonk1.aiff", CC0, 0.0, 0.4, -14, False, "whole"),
    "sfx_aircraft_fired_weapon_ost_flare": (675636, "craigsmith", "S31-28 Flares gun fires; shells fall to floor",
                                            CC0, 3.2, 4.2, -14, False, "one shot"),
    "sfx_object_specific_ost_heatmissile": (515122, "LilMati", "Rocket Thrust 02", CC0, 10.0, 13.0, -20, True,
                                            "a steady 3 s"),
    "sfx_object_specific_ost_bomb": (479924, "craigsmith", "R12-27-Falling Bombs Whistle", CC0, 2.5, 5.5, -24, True,
                                     "a steady 3 s of the whistle"),
    "sfx_weapon_exploded_ost_bomb": (182429, "qubodup", "Explosion", CC0, 0.0, 3.0, -10, False,
                                     "whole (US Government video, public domain)"),
    "sfx_weapon_exploded_ost_rocket": (336011, "Rudmer_Rotteveel", "Sharp Explosion 4 (of 5)", CC0, 0.0, 1.0, -10,
                                       False, "whole"),
    "sfx_weapon_exploded_ost_gunbullet": (144444, "pushkin", "bullet impacts", CC0, 0.0, 0.45, -12, False,
                                          "the first impact"),
    "sfx_weapon_hit_target": (703248, "xkeril", "Fall debris (crash)", CC0, 0.0, 3.9, -14, False, "whole"),
    "sfx_splash": (442773, "qubodup", "Big Water Splash", CC0, 0.0, 2.2, -12, False, "whole"),
    "sfx_aircraft_exploded": (182432, "qubodup", "Explosive 1 v1 [DOD 130303]", CC0, 0.25, 4.0, -8, False,
                              "from the blast (US Government video, public domain)"),
    "sfx_aircraft_damaged_damaged_electricity": (189630, "elliott.klein", "Spark", CC0, 0.0, 0.2, -16, False,
                                                 "whole"),
    "sfx_aircraft_damaged_damaged_gun_bullets": (675951, "craigsmith", "S31-15 Shooting gallery; hitting metal targets",
                                                 CC0, 1.5, 2.5, -14, False, "the first hits"),
    "sfx_aircraft_damaged_damaged_missile_hit": (703247, "xkeril", "Big falling debris (crash)", CC0, 0.0, 2.0, -9,
                                                 False, "the first 2 s"),
    "cock_g_02": (680135, "DeqstersLab", "Grunting effort pushing something.wav", CC0, 0.0, 3.7, -22, False,
                     "whole"),
    "sfx_touchdown": (479498, "craigsmith", "R02-24-Airplane Tire Skid.wav", CC0, 0.15, 0.6, -13, False,
                      "the skid, with a 60 Hz strut thump under it"),
    "sfx_screech": (646698, "SoundDesignForYou", "Scraping Metal Sheet in an Underpass", CC0, 0.25, 3.0, -16, False,
                    "the scrape"),
    "sfx_fire_extinguisher": (642961, "tranzfusion", "Fire Extinguisher", CC0, 0.0, 1.2, -17, False,
                              "the first burst"),
    "sfx_door_open": (479492, "craigsmith", "R02-48-Jet Fighter Canopy Closing", CC0, 21.25, 25.0, -18, False,
                      "the canopy motor's second run, 21.25-25 s (0-6.5 s is the library's spoken slate)"),
    "sfx_door_close": (479492, "craigsmith", "R02-48-Jet Fighter Canopy Closing", CC0, 12.75, 17.0, -18, False,
                       "the run to the lock, 12.75-17 s"),
    "sfx_door_close_f15": (212941, "nuckan", "hydraulics.wav", CC0, 0.0, 9.2, -20, False,
                           "the F-15's hydraulic canopy: the steady run 0.3-2.65 s laid over the 10 s travel, then the "
                           "7.37 s stroke's end as the latch over a 60 Hz sill thump"),
    "sfx_door_open_f15": (212941, "nuckan", "hydraulics.wav", CC0, 0.0, 9.2, -20, False,
                          "the F-15's hydraulic canopy: the 7.37 s stroke's end as the unlock, then the steady run "
                          "0.3-2.65 s laid over the 10 s travel"),
}


def tone(f, t, phase=0.0):
    return np.sin(2 * np.pi * f * t + phase)


def beeps(freq, on, off, n, total, loop=False):
    """n beeps of `on` s every on + off s, each under a 4 ms Hann ramp centred on the gate's edges. For a loop the ramp
    wraps (the first beep's rise starts at the end of the clip), so the beep at the loop point has its whole rise
    and the seam does not click."""
    t = np.arange(int(total * SR)) / SR
    gate = (((t % (on + off)) < on) & (t < n * (on + off))).astype(float)
    w = np.hanning(int(0.004 * SR))
    ramp = np.convolve(np.tile(gate, 3), w, "same")[len(t): 2 * len(t)] if loop else np.convolve(gate, w, "same")
    return tone(freq, t) * ramp / ramp.max()


def ir_growl(f0, depth):
    """The seeker tone: a square-ish tone at f0 Hz, its level wobbling with low-passed noise (the growl)."""
    t = np.arange(SR) / SR  # 1 s: f0 whole cycles, a seamless loop
    rng = np.random.default_rng(9)
    w = sosfiltfilt(butter(2, 30, fs=SR, output="sos"), rng.standard_normal(SR))
    w = w - np.linspace(w[0], w[-1], SR)  # the wobble ends where it starts
    w = w / np.abs(w).max()
    return np.tanh(3 * tone(f0, t)) * (1 - depth + depth * (0.5 + 0.5 * w))


def warble(f1, f2, rate):
    """Two tones alternating `rate` times a second, each half period starting at phase 0. With whole cycles per half
    period (f / (2 rate) whole) every switch and the loop's wrap fall on a zero crossing."""
    assert (f1 / (2 * rate)).is_integer() and (f2 / (2 * rate)).is_integer()
    t = np.arange(SR) / SR
    half = 1 / (2 * rate)
    return np.sin(2 * np.pi * np.where((t * rate) % 1 < 0.5, f1, f2) * (t % half))


def jfs():
    """The JFS whine (modern-iaf/docs/sound.md §1.4): the partials an F-16's JFS shows at its governed speed, 2126 Hz and
    3252, 4247, 5259, 6401 Hz, each at its level over the broadband, wandering 0.3 % in speed, on circular noise
    shaped 1/f above 300 Hz at the partials' level (the turbine's air rush; inferred). Whole cycles in 1 s and a
    wander that ends where it starts: a seamless loop."""
    t = np.arange(SR) / SR
    rng = np.random.default_rng(7)
    # a wander of about 0.3 % in speed: slow whole-Hz sines, so the loop stays seamless
    wander = sum(np.sin(2 * np.pi * k * t + rng.random() * 6.3) / k for k in range(1, 8))
    wander = 0.003 * wander / np.abs(wander).max()
    x = sum(10 ** (db / 20) * tone(f, t, i + f * np.cumsum(wander) / SR * 2 * np.pi) for i, (f, db) in
            enumerate(((2126, 0), (3252, -5), (4247, -12), (5259, -13), (6401, -14), (1063, -18))))
    f = np.fft.rfftfreq(SR, 1 / SR)
    mag = np.where(f > 300, 1 / np.maximum(f, 1), 0) ** 0.5
    noise = np.fft.irfft(mag * np.exp(2j * np.pi * rng.random(len(f))), SR)
    return x / vrms(x) + noise / vrms(noise)


# name: (what it is, function, level dB vrms, loop)
TONES = {
    "sfx_jfs": ("the JFS whine: 2126 Hz and its partials, a 0.3 % wander, on 1/f air noise", jfs, -20, True),
    "sfx_landing": ("engine off: 0.1 s of silence", lambda: np.zeros(int(0.1 * SR)), None, True),
    "sfx_ir_seek": ("IR seeker search growl: 400 Hz, level wobble below 30 Hz", lambda: ir_growl(400, 0.6), -18, True),
    "sfx_ir_lock": ("IR seeker lock tone: 1000 Hz, light wobble", lambda: ir_growl(1000, 0.2), -16, True),
    "sfx_warning_wrn_aoa": ("AoA warning: 1600 Hz, 4 beeps a second",
                            lambda: beeps(1600, 0.125, 0.125, 4, 1.0, loop=True), -24, True),
    "sfx_warning_wrn_new_guy": ("RWR new emitter: three 60 ms beeps at 1200 Hz",
                                lambda: beeps(1200, 0.06, 0.06, 3, 0.4), -24, False),
    "sfx_warning_wrn_missile_launch": ("RWR launch warning: 1024 / 1536 Hz alternating 8 times a second",
                                       lambda: warble(1024, 1536, 8), -20, True),
    "sfx_warning_wrn_master": ("master warning: two 150 ms beeps at 800 Hz", lambda: beeps(800, 0.15, 0.1, 2, 0.5),
                               -20, False),
}


def flatten(x, w=0.5):
    """The level evened out: x over its RMS envelope smoothed over w s, so a loop cut from a pass does not pulse."""
    n = int(w * SR)
    env = np.sqrt(np.convolve(x * x, np.ones(n) / n, "same"))
    return x / np.maximum(env, 1e-4 * env.max())


def ab_roar(x, low_db=-12, high_db=16):
    """The burner loop: the band below 150 Hz down low_db and above 1.5 kHz up high_db, so its spectrum sits between
    the F-16 references' (modern-iaf/docs/sound.md §1.2; the recording was made far down the runway, where the air takes
    the highs and the ground adds rumble: inferred), then flattened."""
    lo = sosfiltfilt(butter(2, 150, fs=SR, output="sos"), x)
    hi = sosfiltfilt(butter(2, 1500, "highpass", fs=SR, output="sos"), x)
    return flatten(x + (10 ** (low_db / 20) - 1) * lo + (10 ** (high_db / 20) - 1) * hi)


def ab_light(x):
    """The light-off thump (modern-iaf/docs/sound.md §1.2): the roar below 150 Hz under a swell that peaks at 0.3 s and
    dies by 1.2 s, the low-band overshoot the F-16's light-off shows over its steady burner."""
    t = np.arange(int(1.2 * SR)) / SR
    low = sosfiltfilt(butter(4, 150, fs=SR, output="sos"), x[: len(t)])
    return low * (t / 0.3) * np.exp(1 - t / 0.3) * np.minimum(1, (1.2 - t) / 0.2)


def at(n, *parts):
    """`n` s of silence with each (start s, gain, samples) added to it."""
    y = np.zeros(int(n * SR))
    for t, g, x in parts:
        i = int(t * SR)
        y[i:i + len(x)] += g * x[: len(y) - i]
    return y


def env(n, *points):
    """An envelope of `n` s through (s, dB) points."""
    t, db = zip(*points)
    return 10 ** (np.interp(np.arange(int(n * SR)) / SR, t, db) / 20)


def band(x, lo, hi):
    return sosfiltfilt(butter(2, (lo, hi), "bandpass", fs=SR, output="sos"), x)


def pitched(x, k):
    """x played k times as fast (lower and longer for k < 1)."""
    return np.interp(np.arange(0, len(x) - 1, k), np.arange(len(x)), x)


def air(n, lo, hi, seed):
    """`n` s of noise between lo and hi Hz at 1 vrms: a hot jet's hiss, a gas generator's burst, foil strips."""
    x = band(np.random.default_rng(seed).standard_normal(int(n * SR)), lo, hi)
    return x / vrms(x)


def thump(f, tau, n=0.6):
    """A low blow: f Hz falling a third as it dies over tau s."""
    t = np.arange(int(n * SR)) / SR
    return np.sin(2 * np.pi * f * (t - 0.33 * t * t / (2 * n))) * np.exp(-t / tau)


def unit(x):
    return x / vrms(x)


def tame(x):
    """The mix with its crest held at 7.6 dB over its vrms, so a blow does not leave the encoder over full scale."""
    return 2.4 * np.tanh(unit(x) / 2.4)


def motor(rocket, n, k=1.0):
    """`n` s of a solid rocket motor's roar from the steady thrust recording, played k times as fast."""
    return unit(hyd_run(pitched(unit(rocket), k), int(n * SR)))


# The launches and bursts of modern-iaf/docs/sound.md §1.15; the timings are game choices unless it names a source.
def rail(shot, rocket):
    """A rail launch beside the cockpit: the motor's crack, then its roar and hiss tearing away ahead."""
    n = 1.8
    roar = unit(shot[: int(n * SR)]) + 0.6 * motor(rocket, n, 1.3) + 0.7 * air(n, 1500, 7000, 1)
    return tame(roar) * env(n, (0, 0), (0.25, -2), (0.9, -16), (n, -45))


def ejector(clonk, shot, rocket):
    """The ejector's two cartridges push the missile down, a short fall, then its motor lights below and goes ahead."""
    n, lit = 2.6, 0.45
    fire = rail(shot, rocket)
    return tame(at(n, (0, 1.0, unit(clonk)), (0, 4.0, thump(70, 0.07)), (0.02, 0.05, air(lit, 200, 2500, 2)),
                   (lit, 0.9, band(fire, 60, 5000))))


def cold(blast, rocket):
    """A cold launch: the catapult's gas throws the missile up out of its canister, it coasts, then the motor lights."""
    n, lit = 6.0, 1.0
    gas = air(0.9, 80, 1800, 3) * env(0.9, (0, 0), (0.15, -4), (0.9, -40))
    roar = (motor(rocket, n - lit, 0.75) + 0.5 * air(n - lit, 300, 5000, 4)) * env(
        n - lit, (0, -14), (0.12, 0), (1.5, -1), (n - lit, -30))
    rise = air(lit, 200, 1500, 8) * env(lit, (0, -20), (lit, -30))
    return tame(at(n, (0, 2.5, thump(48, 0.16, 0.9)), (0, 1.3, gas), (0, 0.6, unit(blast[: int(0.5 * SR)])),
                   (0, 1.0, rise), (lit, 1.1, roar)))


def shoulder(pop, rocket):
    """A shoulder missile: the launch motor's pop inside the tube, then the main motor a few metres out, thin."""
    n, lit = 2.2, 0.35
    fizz = (0.6 * motor(rocket, n - lit, 1.9) + air(n - lit, 900, 7000, 5)) * env(
        n - lit, (0, -8), (0.05, 0), (0.5, -8), (n - lit, -42))
    return tame(at(n, (0, 2.0, unit(pop[: int(0.3 * SR)])), (0, 2.0, thump(130, 0.04)), (lit, 0.8, fizz)))


def large(blast, dod):
    """A 1,000 or 2,000 lb bomb: the blast played lower and longer, a second one under it, and the ground's rumble."""
    n = 5.0
    low = air(n, 25, 140, 6) * env(n, (0, -3), (0.4, -5), (2.0, -16), (n, -45))
    under = unit(pitched(lead_cut(dod), 0.7))
    return tame(at(n, (0, 1.0, unit(pitched(blast, 0.6))), (0.03, 0.6, under), (0, 0.8, low)))


def small(sharp, blast):
    """A missile's or a 250 or 500 lb bomb's burst: a hard crack on a short blast."""
    n = 1.6
    y = tame(at(n, (0, 2.0, unit(sharp)), (0, 0.7, unit(pitched(blast, 1.25)))))
    return y * env(n, (0, 0), (0.5, -4), (n, -40))


def shell(sharp, metal):
    """A cannon round's hit: a small charge's snap with the metal it strikes."""
    n = 0.35
    return tame(at(n, (0, 1.5, unit(pitched(sharp, 1.8))), (0, 0.7, unit(lead_cut(metal)[: int(n * SR)])))) * env(
        n, (0, 0), (0.1, -8), (n, -40))


def chaff(clonk):
    """A chaff cartridge: a dull knock in the dispenser and the strips' rush of air, with no flame."""
    n = 0.4
    rush = air(n, 2500, 9000, 7) * env(n, (0, -4), (0.06, -8), (n, -40))
    return at(n, (0, 1.2, thump(150, 0.025, 0.3)), (0, 0.5, band(unit(clonk), 100, 1200)), (0, 0.45, rush))


_SHOT, _ROCKET = "sfx_aircraft_fired_weapon_ost_heatmissile", "sfx_object_specific_ost_heatmissile"
_CLONK, _BLAST = "sfx_aircraft_fired_weapon_ost_bomb", "sfx_weapon_exploded_ost_bomb"
_SHARP, _METAL = "sfx_weapon_exploded_ost_rocket", "sfx_aircraft_damaged_damaged_gun_bullets"
# name: (the CLIPS recordings it is made from, what it is, function of their cuts, level dB vrms)
DERIVED = {
    "sfx_ab_light": (("sfx_afterburner_thrust",), "the light-off thump: the roar below 150 Hz under a 1.2 s swell",
                     ab_light, -19),
    "sfx_launch_rail": ((_SHOT, _ROCKET), "a missile leaving a rail: the crack and the roar tearing away", rail, -14.5),
    "sfx_launch_eject": ((_CLONK, _SHOT, _ROCKET), "a missile pushed off by its ejector, its motor lit 0.45 s later",
                         ejector, -15),
    "sfx_launch_cold": ((_BLAST, _ROCKET), "a cold launch: the catapult's thump, the motor lit 1 s later", cold, -13),
    "sfx_launch_shoulder": ((_SHARP, _ROCKET), "a shoulder missile: the tube's pop, the motor lit 0.35 s later",
                            shoulder, -15.5),
    "sfx_burst_large": ((_BLAST, "sfx_aircraft_exploded"), "a large bomb: both blasts lower and longer, with a rumble",
                        large, -10),
    "sfx_burst_small": ((_SHARP, _BLAST), "a missile's or small bomb's burst: a crack on a short blast", small, -12.5),
    "sfx_burst_shell": ((_SHARP, _METAL), "a cannon round's hit: a snap on metal", shell, -14),
    "sfx_chaff": ((_CLONK,), "a chaff cartridge: a dull knock and a rush of air", chaff, -18),
}


def gun_rate(x, period=220):
    """The M61's buzz at 100 rounds a second (modern-iaf/docs/sound.md §1.5): each shot of the recording (about 48 a
    second) found on its envelope and laid down every `period` samples (220 at 22050 Hz: 100.2 a second) under a Hann
    window two periods long (pitch-synchronous overlap-add), so the shot keeps its sound and only the rate changes."""
    e = np.abs(sosfiltfilt(butter(2, 300, "highpass", fs=SR, output="sos"), x))
    e = np.convolve(e, np.hanning(int(0.002 * SR)), "same")
    peaks = find_peaks(e, distance=int(0.7 * SR / 48.4))[0]
    w = np.hanning(2 * period)
    y = np.zeros(len(peaks) * period + 2 * period)
    for i, p in enumerate(peaks):
        g = x[max(p - period, 0): p + period]
        if len(g) == 2 * period:
            y[i * period: i * period + 2 * period] += g * w
    y = y[period: -period]
    return y[: len(y) - (len(y) - int(XFADE * SR)) % period]  # the loop's cross-fade starts on a shot


def touchdown(x):
    """The tyre skid with the struts' thump under it: 60 Hz falling over 0.12 s (inferred)."""
    t = np.arange(len(x)) / SR
    thump = tone(60, t) * np.exp(-t / 0.04) * (t < 0.12)
    return x / vrms(x) + 1.5 * thump


def hyd_run(x, n):
    """The steady hydraulic run (0.3-2.65 s of nuckan's recording) laid end to end, every other copy reversed, with
    XFADE s equal-power seams, to n samples: the F-15's canopy actuator over its whole travel (inferred)."""
    run = x[int(0.3 * SR): int(2.65 * SR)]
    k = int(XFADE * SR)
    w = np.sin(np.linspace(0, np.pi / 2, k))
    y = run.copy()
    while len(y) < n:
        r = run[::-1] if len(y) // len(run) % 2 else run
        y = np.concatenate([y[:-k], y[-k:] * w[::-1] + r[:k] * w, r[k:]])
    return y[:n]


def latch(x):
    """The stroke's end at 7.37 s (0.25 s) with a 60 Hz thump under it, 50 ms decay (inferred): the canopy on its sill
    and the latches."""
    c = x[int(7.37 * SR): int(7.62 * SR)]
    t = np.arange(len(c)) / SR
    return c + 0.3 * tone(60, t) * np.exp(-t / 0.05)


CANOPY_RUN = 9.6  # s: the clip's run, the canopy's 10 s travel (iaf-flight sixdof/start.rs CANOPY_S) less the latch


def canopy_close(x):
    y = hyd_run(x, int(CANOPY_RUN * SR))
    y[-int(0.4 * SR):] *= np.linspace(1, 0.3, int(0.4 * SR))
    return np.concatenate([y, latch(x)])


def canopy_open(x):
    y = hyd_run(x, int(CANOPY_RUN * SR))
    y[-SR:] *= np.linspace(1, 0, SR)
    return np.concatenate([0.6 * latch(x), y])


# CLIPS processed before the fades and the level
def ramp_idle(x, mid_db=12):
    """The F-15s' idle: without the 118 Hz hum of the ramp (a ground machine's, inferred), its band from 150 Hz to 1 kHz
    up mid_db, so that it is as loud as the F-16's idle through the cockpit's low-pass (modern-iaf/docs/sound.md
    §1.16), then flattened."""
    x = sosfiltfilt(butter(3, 150, "highpass", fs=SR, output="sos"), x)
    return tame(flatten(x + (10 ** (mid_db / 20) - 1) * band(x, 150, 1000)))


PROCESS = {"sfx_afterburner_thrust": ab_roar, "sfx_start_engine_f15": ramp_idle,
           "sfx_afterburner_thrust_f15": lambda x: tame(flatten(x)),
           "sfx_aircraft_fired_weapon_ost_gunbullet": gun_rate,
           "sfx_touchdown": touchdown, "sfx_door_close_f15": canopy_close, "sfx_door_open_f15": canopy_open}


def preview(dl, sid, user):
    """The HQ preview of freesound sound `sid`, downloaded once into its own folder dl/<sid>/."""
    d = os.path.join(dl, str(sid))
    done = [f for f in os.listdir(d) if f.endswith(".ogg")] if os.path.isdir(d) else []
    if done:
        return os.path.join(d, done[0])
    page = urllib.request.urlopen(
        urllib.request.Request(f"https://freesound.org/people/{user}/sounds/{sid}/", headers=UA), timeout=30
    ).read().decode()
    url = re.search(rf"https://cdn\.freesound\.org/previews/\d+/{sid}_\d+-lq\.ogg", page)[0].replace("-lq", "-hq")
    os.makedirs(d, exist_ok=True)
    path = os.path.join(d, os.path.basename(url))
    with open(path + ".part", "wb") as f:  # renamed once whole: an interrupted download is never reused
        f.write(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60).read())
    os.replace(path + ".part", path)
    return path


def decode(path):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "s16le", "-"],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, np.int16).astype(float) / 32768


def onset(x):
    """The sample where the clip is first heard: its 5 ms RMS envelope reaching -12 dB of the envelope's peak (the
    blast's crack, the flare's pop; a recording's quieter lead-in before it is not yet the event)."""
    n = int(0.005 * SR)
    env = np.sqrt(np.convolve(x * x, np.ones(n) / n, "same"))
    return int(np.argmax(env >= env.max() * 10 ** (ONSET_DB / 20)))


def lead_cut(x):
    """A one-shot recording from LEAD s before its onset: the game plays a clip from its start, so the sound is heard
    with the picture it belongs to (the explosion with its fireball, the flare's pop with the flare)."""
    return x[max(onset(x) - int(LEAD * SR), 0):]


def vrms(x):
    a = np.abs(x)
    return np.sqrt(np.mean(x[a > 0.02 * a.max()] ** 2))


def finish(x, level, mode):
    """mode "loop": cross-fade the last XFADE s into the start; "once": fades; "as-is": a computed seamless loop."""
    if mode == "loop":
        n = int(XFADE * SR)
        x, tail = x[:-n].copy(), x[-n:]
        k = np.linspace(0, np.pi / 2, n)
        x[:n] = x[:n] * np.sin(k) + tail * np.cos(k)
    elif mode == "once":
        loud = np.nonzero(np.abs(x) > 0.003 * np.abs(x).max())[0]  # the tail below -50 dB of the peak goes
        x = x[: max(loud[-1] + int(FADE_OUT * SR), int(0.1 * SR))].copy() if len(loud) else x.copy()
        x[: int(0.005 * SR)] *= np.linspace(0, 1, int(0.005 * SR))
        x[-int(FADE_OUT * SR):] *= np.linspace(1, 0, int(FADE_OUT * SR))
    if level is not None:
        x = x * 10 ** (level / 20) / vrms(x)
        x = np.where(np.abs(x) > 0.7, np.sign(x) * (0.7 + (LIMIT - 0.7) * np.tanh((np.abs(x) - 0.7) / (LIMIT - 0.7))),
                     x)
    return np.round(x * 32767).astype(np.int16)


def ogg(path, y):
    """The clip `y` (16-bit, from finish) as Ogg Vorbis, quality 4 (the format the sim ships, modern-iaf/docs/sound.md
    §1)."""
    with tempfile.TemporaryDirectory() as d:
        wavfile.write(os.path.join(d, "a.wav"), SR, y.astype(np.int16))
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", os.path.join(d, "a.wav"), "-c:a", "libvorbis", "-q:a", "4",
                        path], check=True)


def main():
    dl, only = sys.argv[1], sys.argv[2:]
    want = [n for n in [*CLIPS, *DERIVED, *TONES] if n in only or not only]
    assert len(want) == len(only) or not only, f"no clip of that name in {only}"
    needed = {src for n in want if n in DERIVED for src in DERIVED[n][0]} | set(want)
    cuts = {}
    for name, (sid, user, title, lic, a, b, level, loop, note) in CLIPS.items():
        if name not in needed:
            continue
        x = decode(preview(dl, sid, user))
        x = x[int(a * SR): int((b + (XFADE if loop else 0)) * SR)]
        x = PROCESS.get(name, lambda y: y)(x)
        x = x if loop else lead_cut(x)
        cuts[name] = x
        if name in want:
            ogg(os.path.join(OUT, name + ".ogg"), finish(x, level, "loop" if loop else "once"))
    for name, (srcs, what, fn, level) in DERIVED.items():
        if name in want:
            ogg(os.path.join(OUT, name + ".ogg"), finish(fn(*(cuts[c] for c in srcs)), level, "once"))
    for name, (what, fn, level, loop) in TONES.items():
        if name in want:
            ogg(os.path.join(OUT, name + ".ogg"), finish(fn(), level, "as-is" if loop else "once"))
    with open(os.path.join(OUT, "SOURCES.md"), "w", encoding="utf-8") as f:
        f.write(sources_md())
    print(f"{len(want)} clips -> {OUT}")


def sources_md():
    """SOURCES.md as a whole, from the tables above and voices.json alone: a re-run writes the same file."""
    rows = []
    for name, (sid, user, title, lic, a, b, level, loop, note) in CLIPS.items():
        url = f"https://freesound.org/people/{user}/sounds/{sid}/"
        how = f"{a:g}-{b:g} s ({note}), {'loop, ' if loop else ''}{level} dB vrms"
        rows.append(f"| `{name}.ogg` | [{title}]({url}) | {user} | {lic} | {how} |")
    for name, (srcs, what, fn, level) in DERIVED.items():
        cs = [CLIPS[c][:4] for c in srcs]
        links = ", ".join(f"[{t}](https://freesound.org/people/{u}/sounds/{i}/)" for i, u, t, _ in cs)
        who, lic = (", ".join(dict.fromkeys(c[k] for c in cs)) for k in (1, 3))
        made = ", ".join(f"`{c}`" for c in srcs)
        rows.append(f"| `{name}.ogg` | {links} | {who} | {lic} | {what} (from {made}), {level} dB vrms |")
    for name, (what, fn, level, loop) in TONES.items():
        rows.append(f"| `{name}.ogg` | {what} | Modern IAF (computed by this script) | {CC0} | "
                    f"{'loop, ' if loop else ''}{'' if level is None else f'{level} dB vrms'} |")
    with open(os.path.join(OUT, "voices.json"), encoding="utf-8") as f:
        v = json.load(f)
    vrows = [f"| {k} | [{d['model']}]({d['url']}) | {d['licence']} | {d['use']} |" for k, d in v["voices"].items()]
    return SOURCES_HEAD + "\n".join(rows) + "\n" + VOICES_HEAD + "\n".join(vrows) + "\n"


VOICES_HEAD = """
## Voices

The speech clips (`voc_*`, `twr_*`, `num*`, `rwy*`, `acft_roger`, `endworld`) are Kokoro text to speech through
Betty's chain or the radio chain, made by `iaf-sim voices` (`crates/iaf-tools/src/sim_voices.rs`, Kokoro through
`tools/modern-iaf/kokoro_tts.py`; modern-iaf/docs/sound.md §5); their texts and voices are in [voices.json](voices.json).
Kokoro-82M v1.0 and its voice packs are Apache-2.0; its training data is public-domain, permissively licensed and
synthetic speech plus two CC BY sets, Koniwa `tnc` (CC BY 3.0) and SIWIS (CC BY 4.0). `kch2` (the radio click),
`key_on` / `key_off` (the press-to-talk click and the squelch tail around a call), `twr_pause` (0.2 s of radio
hiss), `radio_gap` (0.6 s of silence) and `wso_gap` (0.5 s of silence) are computed.

The Hebrew radio clips (`he/<voice>/<file>`) are machine-generated speech by [BlueTTS BlueV3](https://github.com/maxmelichov/BlueTTS) through the same radio
chain, made once by `iaf-sim voices --he` (`tools/modern-iaf/blue_tts.py`; modern-iaf/docs/sound.md §3.1) from each
clip's `say_he` in [voices.json](voices.json): the code and weights MIT (© 2025 Blue), the RenikudPlus Hebrew reader
Apache-2.0, the voices CC BY 4.0 (speakers of LibriTTS-R, Y. Koizumi et al., 2023), the vocoder BigScience OpenRAIL-M
(fine-tuned from Supertone's Supertonic-3). The cast's other English voices (`en/<voice>/<file>`: `af_bella`, `af_kore`,
`af_sarah`) are Kokoro-82M voice packs, Apache-2.0, made by `iaf-sim voices` as the rest (modern-iaf/docs/sound.md §3.2).

| voice | Kokoro voice | licence | speaks |
|---|---|---|---|
"""

SOURCES_HEAD = """# Modern IAF sound clips: sources

Every clip in this folder, where it comes from, its author and licence, and how it was made. The table is written
by `tools/modern-iaf/sounds.py`, which also makes the clips (see its header for the processing: the cut, a one-shot's
lead-in cut to 10 ms before its onset, fades or loop cross-fade, the level as dB of the voiced RMS, a soft limit at
-1 dBFS; 22050 Hz mono Ogg Vorbis, quality 4).
The recordings are freesound's HQ previews (Ogg Vorbis, 44.1 / 48 kHz) of each sound; CC0 needs no credit, and we
name every author anyway. "US Government video, public domain" is the uploader's statement of the recording's origin.
The rows that use each clip: [soundprop.json](soundprop.json).

| clip | source | author | licence | processing |
|---|---|---|---|---|
"""

if __name__ == "__main__":
    main()
