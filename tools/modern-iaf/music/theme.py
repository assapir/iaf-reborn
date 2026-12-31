"""Modern IAF main theme: a seamless menu loop and a short sting.

python3 -I theme.py OUT_DIR [sting] -> OUT_DIR/theme.mp3, theme.ogg, sting.mp3, sting.ogg, theme.mid, sting.mid,
theme.gainstep, sting.gainstep (the limiter's largest one-sample gain step, dB; measure.sh checks it)
(with "sting": the sting only). Needs fluidsynth, ffmpeg (libvorbis, libmp3lame), numpy, scipy and the FluidR3_GM
SoundFont at score.SF2. The game plays theme.ogg and sting.ogg (modern-iaf/data/music/, modern-iaf/docs/sound.md §1.12).

Same pipeline as the promo film's score (score.py beside this file, imported for its MIDI writer and its
booms and risers): our own MIDI, rendered with FluidSynth + FluidR3_GM, plus synthesised layers (sub pulse,
booms, risers), a convolution hall, mastered to -14 LUFS with peaks under -1 dBFS.

Key D minor (Dorian B natural on the IV chord; one Neapolitan Eb / Phrygian-dominant turn in B and the bridge).
135 BPM, 4/4, 126 bars = 224.0 s. Form (bars): intro 0-7, A 8-23, B 24-39, A' 40-55, bridge 56-63, calm 64-79,
A variation 80-95, build 96-111, climax 112-119, outro 120-125.
Loop: the score is rendered three times back to back and the middle copy is cut out, so the reverb tails and the
notes that cross the seam (bar 126 -> bar 0) are already in the file's head; an 80 ms blend at the head (main) hides the FluidSynth LFO drift.
"""

import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import numpy as np
from scipy.ndimage import maximum_filter1d
from scipy.signal import fftconvolve, lfilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import score  # noqa: E402  (the film's MIDI writer, booms and risers)

BPM = 135  # 126 bars = 224 s = 10 752 000 samples: a whole number of samples and of FluidSynth's 64-sample blocks
score.BPM, score.SEC = BPM, score.TPB * BPM / 60
SR, SF2, Track = score.SR, score.SF2, score.Track
BEAT = 60 / BPM
BAR = 4 * BEAT
BARS = 126
LOOP = BARS * BAR
RNG = np.random.default_rng(1948)

# GM programs (0-based)
P = dict(contrabass=43, cello=42, strings=48, slow_strings=49, horn=60, trombone=57, timp=47, taiko=116,
         choir=52, oboe=68, pad=89, harp=46)

# Chords: (bass note, voicing). D2 = 38.
CH = {
    "Dm": (38, [50, 53, 57]), "Bb": (34, [50, 53, 58]), "F": (41, [48, 53, 57]), "G": (43, [50, 55, 59]),
    "Gm": (43, [50, 55, 58]), "A": (45, [49, 52, 57]), "C": (36, [48, 52, 55]), "Eb": (39, [51, 55, 58]),
    "D": (38, [50, 54, 57]), "Eb/D": (38, [51, 55, 58]), "Gm/D": (38, [50, 55, 58]),
    "C/Bb": (34, [48, 52, 55]), "F/A": (45, [48, 53, 57]),  # C over Bb: Bb Lydian, the calm section's colour
}
INTRO = ["Dm", "Bb", "Dm", "Bb", "Dm", "Bb", "Gm", "A"]
A = ["Dm", "Bb", "F", "G", "Dm", "Bb", "Gm", "A"] * 2
B = ["Bb", "F", "C", "Dm", "Bb", "F", "Eb", "A", "Bb", "F", "C", "Dm", "Gm", "Eb", "A", "A"]
BRIDGE = ["D", "Eb/D", "D", "Gm/D", "D", "Gm/D", "Gm", "A"]
CALM = ["Bb", "C/Bb", "F/A", "Dm", "Gm", "C/Bb", "F", "A", "Bb", "C/Bb", "Dm", "Bb", "Gm", "C/Bb", "A", "A"]
BUILD = ["Dm", "Bb", "Dm", "Bb", "Gm", "Eb", "Gm", "Eb", "Bb", "C", "Bb", "C", "Gm", "Gm", "A", "A"]
OUTRO = ["Bb", "F", "Gm", "Dm", "Gm", "A"]  # moves, so the seam is no long Dm-Bb vamp
# (name, first bar): intro, A, B, A', bridge, calm, A variation, build, climax, outro.
FORM = [("intro", 0), ("A", 8), ("B", 24), ("A2", 40), ("bridge", 56), ("C", 64), ("A3", 80), ("build", 96),
        ("A4", 112), ("outro", 120)]
CHORDS = INTRO + A + B + A + BRIDGE + CALM + A + BUILD + A[:8] + OUTRO
assert len(CHORDS) == BARS

# Melodies: (midi pitch or None for a rest, beats). D4 = 62.
D4, E4, F4, G4, A4, Bb4, B4, C5, Cs5, D5, Eb5, E5 = 62, 64, 65, 67, 69, 70, 71, 72, 73, 74, 75, 76
Eb4, Fs4, Cs4 = 63, 66, 61
MOTIF = [(D4, 1.5), (A4, .5), (G4, 1), (F4, .5), (G4, .5),  # the head: up a fifth, step back down, turn
         (A4, 3), (D4, .5), (E4, .5),
         (F4, 1.5), (G4, .5), (A4, 1), (C5, 1),
         (B4, 2), (G4, 2),  # Dorian B natural over G major: the lift
         (D4, 1.5), (A4, .5), (G4, 1), (F4, .5), (G4, .5),
         (A4, 3), (A4, .5), (C5, .5),
         (D5, 1.5), (C5, .5), (A4, 1), (F4, 1),
         (E4, 1), (F4, .5), (E4, .5), (Cs4, 2)]  # leading tone, back to the head
B_MEL = [(F4, 3), (G4, 1), (A4, 2), (C5, 2), (G4, 3), (E4, 1), (F4, 2), (D4, 2),
         (D5, 3), (C5, 1), (C5, 2), (A4, 2), (Bb4, 2), (G4, 1), (Eb4, 1), (E4, 4),
         (F4, 3), (G4, 1), (A4, 2), (C5, 2), (E5, 3), (D5, 1), (D5, 2), (A4, 2),
         (Bb4, 1.5), (A4, .5), (G4, 1), (D5, 1), (Eb5, 3), (D5, 1), (Cs5, 2), (A4, 1), (E4, 1), (A4, 4)]
# One augmented second only (F# -> Eb, bars 56-57): the mode as a colour, not a snake-charmer line.
HIJAZ = [(A4, 2), (G4, 1), (Fs4, 1), (Eb4, 3), (D4, 1), (G4, 2), (Fs4, 1), (A4, 1), (D4, 4),
         (A4, 1.5), (Bb4, .5), (A4, 1), (G4, 1), (Bb4, 2), (A4, 1), (G4, 1), (G4, 2), (D5, 1), (Bb4, 1), (A4, 4)]
# The calm section: a sparse oboe line over Bb Lydian, then the solo cello's answer (played an octave down).
CALM_OBOE = [(None, 2), (D5, 2), (E5, 3), (D5, 1), (C5, 4), (A4, 2), (None, 2),
             (Bb4, 2), (D5, 2), (E5, 2), (C5, 2), (A4, 4), (Cs5, 2), (E5, 2)]
CALM_CELLO = [(F4, 3), (G4, 1), (A4, 2), (E4, 2), (F4, 2), (A4, 2), (D4, 4),
              (G4, 2), (Bb4, 2), (C5, 2), (E4, 2), (E4, 3), (Cs4, 1), (57, 4)]
# The A variation's violin counter-line, over the motif's second eight bars.
COUNTER = [(77, 4), (77, 2), (D5, 2), (C5, 4), (D5, 2), (B4, 2), (A4, 4), (D5, 2), (77, 2), (79, 2), (D5, 2),
           (Cs5, 2), (E5, 2)]
for m, bars in ((MOTIF, 8), (B_MEL, 16), (HIJAZ, 8), (CALM_OBOE, 8), (CALM_CELLO, 8), (COUNTER, 8)):
    assert sum(d for _, d in m) == 4 * bars, (bars, sum(d for _, d in m))


class Score:
    """The tracks, with a time offset (the loop copy) and light humanising."""

    def __init__(self):
        names = ["contrabass", "cello", "strings", "spicc", "hornA", "hornB", "trombone", "timp", "taiko", "drums",
                 "choir", "oboe", "pad", "harp", "hi_strings"]
        progs = [P["contrabass"], P["cello"], P["strings"], P["strings"], P["horn"], P["horn"], P["trombone"],
                 P["timp"], P["taiko"], 48, P["choir"], P["oboe"], P["pad"], P["harp"], P["strings"]]
        self.t = {n: Track(ch, p) for ch, (n, p) in enumerate(zip(names, progs))}
        self.t["hi_strings"] = Track(15, P["strings"])  # slow strings cannot speak eighths
        # Pan (64 centre), reverb send, chorus send; the two horns detuned +-7 cents for a section sound.
        mix = dict(contrabass=(60, 50), cello=(50, 55), strings=(64, 70), spicc=(78, 45), hornA=(46, 80),
                   hornB=(84, 80), trombone=(70, 60), timp=(58, 65), taiko=(64, 50), drums=(64, 40), choir=(64, 95),
                   oboe=(74, 90), pad=(64, 80), harp=(40, 70), hi_strings=(88, 85))
        for n, (pan, rev) in mix.items():
            tr = self.t[n]
            tr.cc(0, 10, pan), tr.cc(0, 91, rev), tr.cc(0, 93, 20 if n in ("strings", "pad", "choir") else 0)
            tr.cc(0, 7, 100), tr.cc(0, 11, 100)
        for n, cents in (("hornA", -7), ("hornB", 7)):
            v = 8192 + int(cents / 200 * 8192)
            self.t[n].ev.append((0, bytes([0xE0 | self.t[n].ch, v & 0x7F, v >> 7])))
        self.off = 0.0

    def note(self, name, t, dur, pitch, vel, jitter=0.006):
        j = RNG.uniform(-jitter, jitter) if jitter else 0.0
        v = vel + RNG.uniform(-4, 4)
        self.t[name].note(max(0.0, self.off + t + j), dur, pitch, v)

    def chord(self, name, t, dur, pitches, vel):
        for i, p in enumerate(pitches):  # top voice a touch louder
            self.note(name, t + i * 0.004, dur, p, vel * (1.0 if i == len(pitches) - 1 else 0.88))

    def swell(self, name, t0, t1, v0, v1, steps=16):
        """CC11 expression ramp: a pad that breathes instead of a static GM tone."""
        for i in range(steps + 1):
            self.t[name].cc(self.off + t0 + (t1 - t0) * i / steps, 11, v0 + (v1 - v0) * i / steps)

    def melody(self, names, t, mel, vel, shift=0, legato=0.96):
        """A line with a phrase arch: louder to the middle of each 4-bar phrase, long notes a little louder."""
        b = 0.0
        for p, d in mel:
            if p is not None:
                arch = np.sin(np.pi * ((b % 16) / 16))
                v = vel + 12 * arch + (6 if d >= 2 else 0)
                for n in names:
                    self.note(n, t + b * BEAT, d * BEAT * legato, p + shift, v, jitter=0.004)
            b += d

    def tracks(self):
        return list(self.t.values())


def voice(root, tri):
    """String / pad voicing: root an octave up, no doubled tones, the third lifted above C4 out of the mud."""
    third = next((p for p in tri if (p - root) % 12 in (3, 4)), None)
    if third is None:  # a slash chord over the pedal: keep its voicing
        return sorted({p if p >= 55 else p + 12 for p in tri})  # the pedal itself stays in the bass
    return sorted({root + 12} | {p for p in tri if p != third and (p - root) % 12} | {third + 12 if third < 60 else third})


def calm_bar(s, t, root, tri, i):
    """The calm section: pad, soft strings, harp in slow quarters, a high violin harmonic; no pulse, no drums."""
    s.note("contrabass", t, BAR * 0.98, root, 48)
    s.chord("pad", t, BAR, voice(root, tri), 66)
    s.chord("strings", t, BAR * 0.99, voice(root, tri), 56)
    if i % 2 == 0:
        s.swell("strings", t, t + 2 * BAR, 80, 105, 8)
    for k, p in enumerate([tri[0] + 12, tri[2] + 12, tri[1] + 24, tri[2] + 12]):
        s.note("harp", t + k * BEAT, BEAT * 2, p, 46 if k else 54)
    if i % 2 == 0:  # a high violin note held over each two-bar pair (consonant with both chords)
        s.note("hi_strings", t, 2 * BAR * 0.98, tri[2] + 24, 40)
    if i >= 76:
        s.chord("choir", t, BAR * 0.98, [tri[1] + 12, tri[2] + 12], 40 + 3 * (i - 76))
    if i == 79:  # a soft timpani swell back into the pulse
        for k in range(12):
            s.note("timp", t + 2 * BEAT + k * BEAT / 6, BEAT / 7, 50, 40 + 3 * k, jitter=0)


def a3_bar(s, t, root, tri, i):
    """A, lighter: harp eighths for the pulse, pizzicato-short basses, sustained horns, taiko half-time, no shaker."""
    s.note("contrabass", t, BEAT * 0.5, root, 80)
    s.note("contrabass", t + 2 * BEAT, BEAT * 0.5, root, 66)
    s.note("contrabass", t + 3.5 * BEAT, BEAT * 0.4, root + 12, 60)
    s.chord("strings", t, BAR * 0.99, voice(root, tri), 76)
    if i % 2 == 0:
        s.swell("strings", t, t + 2 * BAR, 80, 110, 8)
    arp = [tri[0] + 12, tri[2] + 12, root + 24, tri[2] + 12, tri[1] + 12, tri[2] + 12, root + 24, tri[1] + 24]
    for k, p in enumerate(arp):
        s.note("harp", t + k * BEAT / 2, BEAT * 0.9, p, 74 if k % 2 == 0 else 60)
    if i < 88:  # horns hold the chord's third and fifth under the violins' tune
        s.chord("hornB", t, BAR * 0.95, [tri[1], tri[2]], 52)
    for b, v in ((0, 1.0), (2.5, .75)):
        s.note("taiko", t + b * BEAT, BEAT, 60, 92 * v)
    if i % 4 == 0:
        s.note("timp", t, BEAT, root if root >= 41 else root + 12, 72)


def bar_t(i):
    return i * BAR


def compose(s: Score):
    def sec(i):
        return [n for n, b in FORM if b <= i][-1]

    for i, name in enumerate(CHORDS):
        t, part = bar_t(i), sec(i)
        root, tri = CH[name]
        nxt = CH[CHORDS[(i + 1) % BARS]][0]
        # Energy 0..1 over the form: intro rises, A full, B lifts, A' peaks, bridge drops, outro fades to intro.
        e = {"intro": 0.15 + 0.06 * i, "A": 0.75, "B": 0.7 + 0.015 * (i - 24), "A2": 1.0, "bridge": 0.55,
             "C": 0.3, "A3": 0.6, "build": 0.4 + 0.04 * (i - 96), "A4": 1.0, "outro": 0.5 - 0.06 * (i - 120)}[part]
        full = part in ("A2", "A4")
        if part == "C":
            calm_bar(s, t, root, tri, i)
            continue
        if part == "A3":
            a3_bar(s, t, root, tri, i)
            continue

        # Low strings: contrabass on the root, held, plus the cello's octave in A/B/A'.
        s.note("contrabass", t, BAR * 0.98, root, 55 + 40 * e)
        # Sustained string pad: the voicing an octave up, breathing over each two bars.
        s.chord("strings", t, BAR * 0.99, voice(root, tri), 50 + 40 * e)
        if i % 2 == 0:
            s.swell("strings", t, t + BAR, 70 + 30 * e, 100 + 27 * e, 8)
            s.swell("strings", t + BAR, t + 2 * BAR, 100 + 27 * e, 70 + 30 * e, 8)

        # The pulse: spiccato strings in eighths, accents 1, 2&, 4; a sixteenth push in the busy sections.
        if part != "outro" or i < 124:
            acc = [1, .6, .75, .95, .6, .7, 1, .65]
            pat = [root + 12, root + 12, tri[2], root + 12, root + 24, tri[2], tri[1], tri[2]]
            for k in range(8):
                s.note("spicc", t + k * BEAT / 2, BEAT * 0.22, pat[k], (45 + 60 * e) * acc[k])
            if (part in ("B", "A2", "A4") or part == "build" and i >= 104) and i % 2 == 1:
                for k in (13, 15):
                    s.note("spicc", t + k * BEAT / 4, BEAT * 0.12, root + 24, (40 + 50 * e) * 0.7)

        # Pads: synth pad in the quiet parts, choir in A' and the bridge.
        if part in ("intro", "outro", "bridge"):
            s.chord("pad", t, BAR, voice(root, tri), 55 + 20 * e)
        if full or (part == "B" and i >= 32) or (part == "build" and i >= 108):
            s.chord("choir", t, BAR * 0.98, [tri[0] + 12, tri[1] + 12, tri[2] + 12], 45 + 30 * e)
        if part == "bridge":
            s.chord("choir", t, BAR * 0.98, [tri[1], tri[2]], 50)

        # Low brass: trombones on root and fifth (no bare brass lead) where the music is full.
        if full or (part == "B" and i >= 32) or (part == "build" and i >= 104):
            r = root + 12 if root < 40 else root  # inside the tenor trombone's range
            s.chord("trombone", t, BAR * 0.9, [r, r + 7], 55 + 20 * e)
            s.note("cello", t, BAR * 0.95, root + 12, 60)

        # Harp arpeggio up the chord in the quiet sections: air without a synth.
        if part in ("intro", "bridge", "outro") or part == "B" and i < 32:
            arp = [root + 24, tri[0] + 12, tri[1] + 12, tri[2] + 12, tri[0] + 24, tri[2] + 12, tri[1] + 12, tri[0] + 12]
            for k, p in enumerate(arp):
                s.note("harp", t + k * BEAT / 2, BEAT * 1.5, p, 50 + 20 * e * (1 if k == 0 else 0.7))

        # Percussion.
        if part in ("A", "A2", "A4") or (part == "B" and i >= 32) or (part == "build" and i >= 104):
            for b, v in ((0, 1.0), (1.5, .7), (2.5, .85), (3, .75)):
                s.note("taiko", t + b * BEAT, BEAT, 60, (80 + 40 * e) * v)
        elif part == "B" or (part == "intro" and i >= 6) or part == "bridge" or (part == "build" and i >= 100):
            for b, v in ((0, 1.0), (2.5, .8)):
                s.note("taiko", t + b * BEAT, BEAT, 60, (70 + 40 * e) * v)
        if part in ("A", "B", "A2", "A4") or (part == "build" and i >= 104):
            for k in range(16):  # shaker sixteenths, accents on the 3-3-2
                s.note("drums", t + k * BEAT / 4, BEAT / 8, 82, (38 + 30 * e) * (1 if k in (0, 3, 6, 8, 11, 14) else .55))
        if full:
            for b in (1, 3):
                s.note("drums", t + b * BEAT, BEAT / 2, 38, 55 + 12 * (i % 2))  # concert snare backbeat
        if (part in ("A", "B", "A2") or part == "build" and i == 103) and i % 8 == 7:
            for j in range(6):  # taiko fill into each 8-bar phrase (last six sixteenths)
                s.note("taiko", t + 2.5 * BEAT + j * BEAT / 4, BEAT / 4, 60, 75 + 8 * j)
        if part in ("A", "A2", "A4") and i % 2 == 0 or part == "B" and i >= 32 or part == "build" and i % 2 == 0:
            s.note("timp", t, BEAT, root if root >= 41 else root + 12, 70 + 40 * e)
        if i in (8, 24, 40, 56, 112):
            # No crash cymbal: FluidR3's rings on for seconds as a broadband hiss (the "white noise" after a drop).
            s.note("drums", t, BEAT, 35, 115)
        if part == "build" and i >= 104:  # string tremolo on the chord's top, rising into the climax
            for k in range(16):
                s.note("hi_strings", t + k * BEAT / 4, BEAT / 4.2, tri[2] + 24, 45 + 3 * (i - 104) + k)
        if part == "build" and i >= 110:  # snare roll, the last two bars
            for k in range(32):
                s.note("drums", t + k * BEAT / 8, BEAT / 9, 38, 40 + 25 * (i - 110) + k, jitter=0)
        if i in (23, 39, 111):  # timpani roll into B, A' and the climax
            k = 0
            while k * BEAT / 6 < 2 * BEAT:
                s.note("timp", t + 2 * BEAT + k * BEAT / 6, BEAT / 7, nxt + 12 if nxt + 12 >= 41 else nxt + 24,
                       60 + 30 * k / 12, jitter=0)
                k += 1

    # Melodies.
    s.melody(["hornA", "hornB"], bar_t(4), MOTIF[:9], 52, shift=-12)  # intro: the head, low and quiet (2.5 bars)
    s.melody(["hornA", "hornB", "cello"], bar_t(8), MOTIF, 78)
    s.melody(["hornA", "hornB"], bar_t(16), MOTIF, 86)
    s.melody(["hi_strings"], bar_t(16), MOTIF, 58, shift=12)  # second time: violins an octave over
    s.melody(["hornA", "hornB", "cello"], bar_t(24), B_MEL, 76)
    s.melody(["hi_strings"], bar_t(32), B_MEL, 62, shift=12)
    s.melody(["hornA", "hornB", "hi_strings"], bar_t(40), MOTIF, 84)
    s.melody(["hornA", "hornB", "hi_strings"], bar_t(48), MOTIF, 88)
    s.melody(["cello"], bar_t(48), MOTIF, 64, shift=-12)
    s.melody(["cello"], bar_t(56), HIJAZ, 72, shift=-12, legato=0.99)  # the bridge: solo cello, D Phrygian dominant
    s.melody(["oboe"], bar_t(56), HIJAZ, 45, legato=0.99)  # the oboe doubles it softly, an octave up
    s.melody(["oboe"], bar_t(64), CALM_OBOE, 66, legato=0.99)  # calm: the oboe alone over Bb Lydian
    s.melody(["cello"], bar_t(72), CALM_CELLO, 66, shift=-12, legato=0.99)  # and the solo cello's answer
    s.melody(["oboe"], bar_t(80), MOTIF, 74)  # A variation: oboe and violins (an octave over) carry the motif
    s.melody(["hi_strings"], bar_t(80), MOTIF, 56, shift=12)
    s.melody(["cello", "hornA"], bar_t(88), MOTIF, 66)  # then cello and one horn, with the violins' counter-line
    s.melody(["hi_strings"], bar_t(88), COUNTER, 66)
    for b, shift in ((96, -12), (98, -12), (100, -7), (102, -7), (104, -4), (106, -4), (108, 5), (109, 5)):
        s.melody(["hornA", "hornB"], bar_t(b), MOTIF[:5], 60 + 2 * (b - 96), shift=shift)  # the head, climbing
    for b, p in ((96, D5), (98, 77), (100, 79), (102, 82)):  # violins: a long climbing line
        s.note("hi_strings", bar_t(b), 2 * BAR * 0.98, p, 55 + 2 * (b - 96))
    s.swell("hi_strings", bar_t(96), bar_t(104), 80, 110, 16)
    s.melody(["hornA", "hornB", "hi_strings"], bar_t(112), MOTIF, 88)  # climax: tutti, choir on the tune
    s.melody(["choir"], bar_t(112), MOTIF, 62)
    s.melody(["cello"], bar_t(112), MOTIF, 64, shift=-12)
    s.swell("hi_strings", bar_t(112), bar_t(113), 100, 127, 8)
    s.swell("hi_strings", bar_t(120), bar_t(120) + BEAT, 127, 100, 2)
    s.melody(["oboe"], bar_t(122), MOTIF[:5], 50, legato=0.99)  # outro: a last echo of the head, alone
    s.swell("hi_strings", bar_t(40), bar_t(41), 90, 127, 8)
    s.swell("hi_strings", bar_t(56), bar_t(56) + BEAT, 127, 100, 2)  # back to the level bar 16 starts with


def sting(s: Score):
    """12 s: a hit, the head in horns and violins, a lift to D major with a Dorian B on top, and the tail."""
    t0 = 1.0
    s.note("drums", t0, BEAT, 35, 125)
    s.note("timp", t0, BEAT, 38 + 12, 120)
    s.chord("trombone", t0, 2 * BAR, [38, 45], 95)
    s.note("contrabass", t0, 2 * BAR, 38, 100)
    s.chord("strings", t0, 2 * BAR, [50, 53, 57, 62], 95)
    for b, v in ((0, 1), (1.5, .7), (2.5, .85), (3, .75), (4, 1), (5.5, .7), (6.5, .9), (7, 1)):
        s.note("taiko", t0 + b * BEAT, BEAT, 60, 120 * v)
    s.melody(["hornA", "hornB", "cello"], t0, MOTIF[:6], 95)  # D A G F G | A (6 beats)
    s.melody(["hi_strings"], t0, MOTIF[:6], 70, shift=12)
    # Bar 3: Bb -> the final D chord (Picardy major, B natural on top: Dorian colour) and a long tail.
    t2 = t0 + 2 * BAR
    s.chord("strings", t2 - 2 * BEAT, 2 * BEAT, [46, 53, 58, 62], 100)
    s.chord("hornA", t2 - 2 * BEAT, 2 * BEAT, [58, 65], 95)
    s.note("timp", t2 - BEAT, BEAT / 4, 50, 90)
    s.note("timp", t2 - BEAT / 2, BEAT / 4, 50, 105)
    hold = 5.0
    s.note("drums", t2, BEAT, 35, 127)
    s.note("timp", t2, 2 * BEAT, 38 + 12, 127)
    s.note("contrabass", t2, hold, 38, 110)
    s.chord("trombone", t2, hold, [38, 45, 50], 100)
    s.chord("hornA", t2, hold, [62, 66, 69], 100)
    s.chord("hornB", t2, hold, [62, 66, 69], 100)
    s.chord("strings", t2, hold, [50, 57, 62, 66, 69, 74], 105)
    s.chord("hi_strings", t2, hold, [78, 83], 70)  # F#5 B5: the Dorian sixth on top
    s.chord("choir", t2, hold, [62, 66, 69], 85)
    s.swell("strings", t2, t2 + hold, 127, 60, 20)
    s.swell("choir", t2, t2 + hold, 127, 50, 20)
    return t2 + hold + 2.5  # length with the tail


# ---------- audio ----------

def render(tracks, path, seconds):
    with tempfile.TemporaryDirectory() as d:
        mid = str(path.with_suffix(".mid"))
        score.write_midi(tracks, mid)
        subprocess.run(["fluidsynth", "-ni", "-q", "-g", "0.5", "-r", str(SR), "-F", f"{d}/o.wav",
                        "-o", "synth.reverb.active=0",  # one reverb only: the convolution hall below
                        "-o", "synth.chorus.level=1.2", SF2, mid], check=True, capture_output=True)
        x = read_wav(f"{d}/o.wav")
    n = int(seconds * SR)
    return np.pad(x, ((0, max(0, n - len(x))), (0, 0)))[:n]


def read_wav(p):
    with wave.open(str(p)) as w:
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, w.getnchannels())
    return x.astype(np.float64) / 32768


def write_wav(p, x):
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(p), "wb") as w:
        w.setnchannels(2), w.setsampwidth(2), w.setframerate(SR), w.writeframes(pcm.tobytes())


def hall_ir(seconds=2.6):
    """A synthetic hall: decorrelated noise per side, highs dying faster than lows, a 20 ms pre-delay."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    rng = np.random.default_rng(5)
    out = []
    for _ in range(2):
        w = rng.standard_normal(n)
        low = lfilter([0.04], [1, -0.96], w) * np.exp(-t * 6.9 / 2.4)  # RT60 ~2.4 s below ~300 Hz
        high = w * np.exp(-t * 6.9 / 1.1)
        ir = np.concatenate([np.zeros(int(0.02 * SR)), (low * 1.5 + high * 0.35)[: n - int(0.02 * SR)]])
        out.append(ir / np.sqrt(np.sum(ir ** 2)))
    return np.stack(out, 1)


def hall(x, wet=0.3):
    ir = hall_ir()
    y = np.stack([fftconvolve(x[:, c], ir[:, c])[: len(x)] for c in range(2)], 1)
    return x + wet * y


def riser(n_s):
    """The film score's noise sweep, quieter and with its last 30 ms faded out."""
    x = 0.35 * score.riser(n_s)
    k = int(0.03 * SR)
    x[-k:] *= np.linspace(1, 0, k)
    return x


def boom(*a):
    return 0.6 * score.boom(*a)


def sub_pulse(starts_roots, n):
    """A clean sine sub on the chord root in eighths, short decay, each note faded to silence."""
    out = np.zeros(n)
    m = int(BEAT / 2 * SR)
    tt = np.arange(m) / SR
    env = (1 - np.exp(-tt / 0.004)) * np.exp(-tt / 0.16)
    k = int(0.04 * SR)
    env[-k:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, k))
    for t, root, v in starts_roots:
        f = 440 * 2 ** ((root - 69) / 12)
        while f > 60:
            f /= 2
        tone = 0.8 * np.sin(2 * np.pi * f * tt) * env * v
        i = int(t * SR)
        out[i:i + m] += tone[: max(0, n - i)]
    return out


def fx_loop(n_copies):
    n = int(n_copies * LOOP * SR)
    mix = np.zeros(n)

    def put(t, sig, gain):
        i = int(t * SR)
        if i < n:
            mix[i:i + sig.size] += gain * sig[: n - i]

    pulses = []
    for k in range(n_copies):
        o = k * LOOP
        put(o + bar_t(6), riser(2 * BAR), 0.15)  # into A
        put(o + bar_t(38), riser(2 * BAR), 0.15)  # into A'
        put(o + bar_t(108), riser(4 * BAR), 0.18)  # the long build into the climax
        for b, g in ((8, .5), (24, .35), (40, .55), (56, .3), (80, .2), (112, .6)):
            put(o + bar_t(b), boom(3.0, 60, 26, 2.0), g)
        for i, name in enumerate(CHORDS):
            if 7 <= i < 56 or 80 <= i < 96 or 104 <= i < 120:
                e = 1.0 if 40 <= i < 56 or i >= 112 else 0.5 if i < 96 and i >= 80 else 0.75
                for j in range(8):
                    pulses.append((o + bar_t(i) + j * BEAT / 2, CH[name][0], e * (1 if j % 2 == 0 else 0.6)))
    return np.repeat((mix + 0.10 * sub_pulse(pulses, n))[:, None], 2, 1)


def ffmpeg_measure(p):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", str(p), "-af", "ebur128=peak=true", "-f", "null",
                        "-"], capture_output=True, text=True).stderr
    summ = r[r.rfind("Summary:"):]
    i = float(summ.split("I:")[1].split("LUFS")[0])
    tp = float(summ.split("Peak:")[1].split("dBFS")[0])
    return i, tp


def master(x, d, n0=0, n1=None, target=-14.0):
    """Static gain to the target loudness (measured on x[n0:n1]), then the limiter; twice, since limiting lowers it.
    Also returns the limiter's largest change of gain from one sample to the next in x[n0:n1], in dB."""
    gain_db = 0.0
    for _ in range(2):
        write_wav(Path(d) / "m.wav", x[n0:n1] / max(1.0, np.abs(x[n0:n1]).max()))
        i, _ = ffmpeg_measure(Path(d) / "m.wav")
        x, g = limit(x * 10 ** ((target - i) / 20) / max(1.0, np.abs(x[n0:n1]).max()))
        gain_db = gain_db + 20 * np.log10(g)
    return x, np.abs(np.diff(gain_db[n0:n1])).max()


def limit(x, ceil_db=-2.3, look=0.02):
    la = int(look * SR)
    need = np.maximum(1.0, np.abs(x).max(1) / 10 ** (ceil_db / 20))  # required gain reduction factor
    # Look-ahead and hold: the lowest gain needed within la samples either side, then smoothed by a window of the
    # same width, so the gain moves without jumps and never rises above what a sample needs.
    g = 1 / maximum_filter1d(need, size=2 * la + 1)
    w = np.hanning(2 * la + 1)
    g = fftconvolve(np.pad(g, la, mode="edge"), w / w.sum(), "valid")
    return x * g[:, None], g


def encode(wav, out):
    args = ["-c:a", "libmp3lame", "-b:a", "256k"] if out.suffix == ".mp3" else ["-c:a", "libvorbis", "-q:a", "7"]
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(wav), *args, str(out)], check=True)


def main():
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out) as d:
        s = compose_loop()  # also with "sting": the sting's notes draw from RNG after the theme's
        if sys.argv[2:] != ["sting"]:
            make_theme(out, d, s)
        make_sting(out, d)
    print(f"loop {LOOP:.2f} s, seam at 0:00 = {LOOP:.2f} s (bar 126 -> bar 0)")


def compose_loop():
    """The loop's score three times: render keeps the middle copy (its head carries the first copy's tails)."""
    s = Score()
    for k in range(3):
        s.off = k * LOOP
        RNG.bit_generator.state = np.random.default_rng(1948).bit_generator.state  # copies identical
        compose(s)
    return s


def make_theme(out, d, s):
    x = render(s.tracks(), out / "theme", 3 * LOOP)
    x = hall(x + fx_loop(3))
    n = int(round(LOOP * SR))
    y, step = master(x, d, n, 2 * n)  # the whole render, so the limiter runs on through the seam
    # FluidSynth's chorus and reverb LFOs do not repeat with the loop, so copy 2's head differs slightly from
    # copy 1's: blend copy 1's head into copy 2's over 80 ms, so the file's end flows on into its own start.
    k = int(0.08 * SR)
    loop = y[n:2 * n].copy()
    w = np.linspace(0, 1, k)[:, None]
    loop[:k] = y[2 * n:2 * n + k] * (1 - w) + loop[:k] * w
    write_wav(Path(d) / "loop.wav", loop)
    encode(Path(d) / "loop.wav", out / "theme.mp3")
    encode(Path(d) / "loop.wav", out / "theme.ogg")
    (out / "theme.gainstep").write_text(f"{step:.4f}\n")


def make_sting(out, d):
    s = Score()
    length = sting(s)
    x = render(s.tracks(), out / "sting", length)
    fx = np.zeros(len(x))
    r = riser(1.0)
    fx[: r.size] += 0.35 * r
    b = boom(5.0, 60, 22, 3.5)
    for t, g in ((1.0, .55), (1.0 + 2 * BAR, .6)):
        i0 = int(t * SR)
        fx[i0:i0 + b.size] += g * b[: len(fx) - i0]
    x = hall(x + np.repeat(fx[:, None], 2, 1))
    fade = np.ones(len(x))
    fade[-int(1.5 * SR):] = np.linspace(1, 0, int(1.5 * SR))
    x *= fade[:, None]
    y, step = master(x, d, target=-14.3)  # -14.3 LUFS: the sting's level under the theme
    write_wav(Path(d) / "sting.wav", y)
    encode(Path(d) / "sting.wav", out / "sting.mp3")
    encode(Path(d) / "sting.wav", out / "sting.ogg")
    (out / "sting.gainstep").write_text(f"{step:.4f}\n")


if __name__ == "__main__":
    main()
