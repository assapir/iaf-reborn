"""Trailer score for the Modern IAF short: MIDI (FluidSynth + FluidR3_GM) plus synthesised booms and risers.

python3 -I score.py cues.json out.wav
cues.json: {"total": s, "silence": [start, end], "title": s, "hits": [s, ...]}
   or the film's events.json: {"total", "cuts": [{"t", ...}], "events": [{"t", "kind"}], "calls": [[a, b], ...]},
   scored to picture: each event kind gets its own answer (EVENT below), the music ducks under the radio calls.
Structure follows the trailer research (research.md §2): drone cold open, build with a tightening ostinato,
crescendo with hits on the cuts, silence, title hit, quiet button.
"""

import json
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np

SF2 = "/usr/share/soundfonts/FluidR3_GM.sf2"
SR = 48000
BPM = 140
TPB = 480  # ticks per beat
SEC = TPB * BPM / 60  # ticks per second

# GM programs (0-based)
CONTRABASS, STRINGS, PIZZ, BRASS, HORN, TIMP, HIT, PAD, CHOIR, TAIKO = 43, 48, 45, 61, 60, 47, 55, 89, 52, 116


def vlq(n):
    out = [n & 0x7F]
    n >>= 7
    while n:
        out.append((n & 0x7F) | 0x80)
        n >>= 7
    return bytes(reversed(out))


class Track:
    def __init__(self, ch, program):
        self.ch, self.ev = ch, []
        if ch != 9:
            self.ev.append((0, bytes([0xC0 | ch, program])))

    def note(self, t, dur, pitch, vel):
        a, b = int(t * SEC), int((t + dur) * SEC)
        self.ev.append((a, bytes([0x90 | self.ch, pitch, max(1, min(127, int(vel)))])))
        self.ev.append((b, bytes([0x80 | self.ch, pitch, 0])))

    def chord(self, t, dur, pitches, vel):
        for p in pitches:
            self.note(t, dur, p, vel)

    def cc(self, t, num, val):
        self.ev.append((int(t * SEC), bytes([0xB0 | self.ch, num, int(val)])))

    def bytes(self):
        self.ev.sort(key=lambda e: (e[0], e[1][0] & 0xF0 == 0x90))  # note-offs before note-ons at a tick
        out, last = b"", 0
        for t, msg in self.ev:
            out += vlq(t - last) + msg
            last = t
        out += b"\x00\xff\x2f\x00"
        return b"MTrk" + struct.pack(">I", len(out)) + out


def write_midi(tracks, path):
    tempo = Track(0, 0)
    tempo.ev = [(0, b"\xff\x51\x03" + (60_000_000 // BPM).to_bytes(3, "big"))]
    data = b"MThd" + struct.pack(">IHHH", 6, 1, len(tracks) + 1, TPB) + tempo.bytes()
    data += b"".join(t.bytes() for t in tracks)
    Path(path).write_bytes(data)


def compose(c):
    total, (s0, s1), title, hits = c["total"], c["silence"], c["title"], c["hits"]
    build_end = min(hits) if hits else s0 - 10
    bass, strings, pizz, brass, horn = (Track(i, p) for i, p in enumerate((CONTRABASS, STRINGS, STRINGS, BRASS, HORN)))
    timp, taiko, pad, drums = Track(5, TIMP), Track(6, TAIKO), Track(7, PAD), Track(9, 0)
    # C minor: C2=36, G2=43, Ab=44, Bb=46, Eb=51
    prog = [(36, [48, 51, 55]), (44, [48, 51, 56]), (39, [46, 51, 55]), (43, [47, 50, 55])]  # Cm Ab Eb G
    beat = 60 / BPM
    bar = 4 * beat
    six = beat / 4  # a sixteenth
    accent = {0, 3, 6, 8, 11, 14}  # 3-3-2 + 3-3-2 over sixteen sixteenths
    # Cold open and build: drone, then the ostinato, denser as it nears the crescendo.
    bass.note(0, s0, 24, 70)
    t = 0.0
    while t < s0 - 0.01:
        i = int(t / bar) % 4
        root, triad = prog[i]
        frac = t / s0
        if t >= 3:
            for k in range(16):
                tk = t + k * six
                if tk >= s0:
                    break
                # Build: only the 3-3-2 accents; crescendo: every sixteenth, accents louder.
                if t < build_end and k not in accent:
                    continue
                p = triad[k % 3] + (12 if k in (6, 14) else 0)
                pizz.note(tk, six * 0.7, p - 12, (55 + 45 * frac) * (1.0 if k in accent else 0.7))
            strings.chord(t, bar, [root + 12, root + 19], 40 + 50 * frac)
        if t >= 11:
            horn.chord(t, bar, [p + 12 for p in triad[:2]], 45 + 40 * frac)
        if t >= 18:
            brass.chord(t, bar, triad, 50 + 50 * frac)
        if t >= 7:
            timp.note(t, beat, root - 12 if root > 40 else root, 60 + 50 * frac)
            # Taiko on the 3-3-2, then every accent; a tom fill at the end of every other bar.
            for k in sorted(accent):
                if t >= 14 or k in (0, 6, 11):
                    taiko.note(t + k * six, six * 2, 60, (70 + 50 * frac) * (1.0 if k == 0 else 0.8))
            if int(t / bar) % 2 == 1 or t >= build_end:
                for j, tom in enumerate((50, 48, 47, 45)):
                    drums.note(t + 3 * beat + j * six, six, tom, 70 + 50 * frac)
            if t >= build_end:
                for b in range(4):
                    drums.note(t + b * beat, beat / 2, 36, 110)  # kick on every beat
                    drums.note(t + b * beat + beat / 2, six, 42, 70)  # off-beat hat
        t += bar
    # Crescendo hits on the cuts.
    for h in hits:
        brass.chord(h, 0.6, [36, 43, 48], 120)
        timp.note(h, 0.8, 36, 127)
        drums.note(h, 1.5, 49, 110)  # crash
        drums.note(h, 0.5, 35, 127)  # bass drum
    # Scored to picture: each event in the film gets its own musical answer.
    for e in c.get("events", []):
        k, et = e["kind"], e["t"]
        if k == "ab":  # afterburner: horns swell into it, low hit on light-up
            horn.chord(et - 1.5, 3.0, [48, 55], 90)
            timp.note(et, 0.8, 36, 120)
        elif k == "wheels_up":  # lift: brass opens up a fifth
            brass.chord(et, 2.5, [43, 50, 55, 62], 100)
        elif k == "lock":  # tension: high string tremolo into the lock tone
            for j in range(16):
                strings.note(et - 1.0 + j / 16, 1 / 20, 84 + (j % 2), 60 + j * 3)
        elif k == "launch":  # off the rail: low brass stab and a crash
            brass.chord(et, 0.5, [36, 43, 48], 127)
            drums.note(et, 1.5, 49, 115)
            drums.note(et, 0.4, 35, 127)
        elif k == "flares":  # break: three quick taiko hits
            for j in range(3):
                taiko.note(et + j * six, six, 60, 120)
        elif k == "kill":  # the hit: everything on the downbeat
            brass.chord(et, 1.0, [36, 43, 48, 55], 127)
            timp.note(et, 1.0, 36, 127)
            drums.note(et, 2.0, 57, 120)
            drums.note(et, 0.4, 35, 127)
        elif k == "gun":  # gun burst: a fast snare rattle under it
            for j in range(8):
                drums.note(et + j * six / 2, six / 2, 38, 100 + j * 3)
        elif k == "contact":  # refuelling contact: calm horn chord
            horn.chord(et, 3.0, [51, 55, 58], 80)
        elif k == "pass":  # low pass overhead: brass hit as it passes
            brass.chord(et, 1.2, [44, 51, 56], 120)
            drums.note(et, 2.0, 49, 120)
    # Timpani roll into the silence.
    t = s0 - 2.0
    while t < s0 - 0.05:
        timp.note(t, 0.07, 43, 70 + 50 * (1 - (s0 - t) / 2))
        t += 0.0625
    # Title: the big chord, Ab major lift, then the quiet button.
    timp.note(title, 1.5, 32, 127)
    drums.note(title, 3, 49, 120)
    drums.note(title, 0.5, 35, 127)
    brass.chord(title, total - title - 1.5, [44, 51, 56, 60], 110)
    horn.chord(title, total - title - 1.5, [56, 60, 63], 95)
    strings.chord(title, total - title, [32, 44, 51], 100)
    pad.chord(title + 3, total - title - 3, [48, 55, 63], 60)
    timp.note(total - 1.0, 1.0, 36, 110)
    return [bass, strings, pizz, brass, horn, timp, taiko, pad, drums]


def from_events(c):
    """An events.json from the film becomes cues: the black gap ends at the title card, the crescendo starts at
    the first lock or launch, and every cut from there to the black is a hit."""
    if "events" not in c:
        return c
    ev = {e["kind"]: e["t"] for e in reversed(c["events"])}  # first time of each kind
    title = ev["title"]
    # The black cut is the silence; the title hits on the next cut (the title text may fade in later).
    cuts = c.get("cuts", [])
    black = next((i for i, x in enumerate(cuts) if x.get("shot") == "black"), None)
    if black is not None and black + 1 < len(cuts):
        title = cuts[black + 1]["t"]
    s0 = c.get("silence", [cuts[black]["t"] if black is not None else title - 2.0, title])[0]
    start = min(t for k, t in ev.items() if k in ("lock", "launch")) if {"lock", "launch"} & ev.keys() else s0 - 12
    hits = [x["t"] for x in c["cuts"] if start <= x["t"] < s0]
    return {**c, "silence": [s0, title], "title": title, "hits": hits}


def boom(n_s, f0=55, f1=28, decay=1.6):
    t = np.arange(int(n_s * SR)) / SR
    f = f1 + (f0 - f1) * np.exp(-t * 4)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / decay * 3)


def riser(n_s):
    t = np.arange(int(n_s * SR)) / SR
    noise = np.random.default_rng(7).standard_normal(t.size)
    # One-pole low-pass whose cut-off rises: a whoosh that brightens.
    out, y = np.empty_like(noise), 0.0
    a = 0.005 + 0.25 * (t / n_s) ** 2
    for i in range(t.size):
        y += a[i] * (noise[i] - y)
        out[i] = y
    tone = np.sin(2 * np.pi * np.cumsum(80 + 600 * (t / n_s) ** 3) / SR) * 0.3
    return (out * 2.5 + tone) * (t / n_s) ** 2


def fx_layer(c):
    total, (s0, s1), title, hits = c["total"], c["silence"], c["title"], c["hits"]
    mix = np.zeros(int((total + 4) * SR))

    def put(t, sig, gain):
        i = int(t * SR)
        mix[i:i + sig.size] += gain * sig[: mix.size - i]

    put(0.0, boom(4, 45, 25, 3), 0.3)  # cold open
    for h in hits:
        put(h, boom(2.0), 0.35)
    for e in c.get("events", []):
        k, et = e["kind"], e["t"]
        if k in ("ab", "pass"):
            put(max(0, et - 2), riser(2), 0.4)
            put(et, boom(2.5), 0.45)
        elif k in ("launch", "kill"):
            put(et, boom(2.0, 70, 30, 1.2), 0.5)
    put(s0 - 4, riser(4), 0.5)
    put(title, boom(5, 60, 22, 4), 0.45)
    return mix


def main():
    cues = from_events(json.loads(Path(sys.argv[1]).read_text()))
    out = sys.argv[2]
    with tempfile.TemporaryDirectory() as d:
        mid, orch_wav, fx_wav = f"{d}/s.mid", f"{d}/o.wav", f"{d}/fx.wav"
        write_midi(compose(cues), mid)
        subprocess.run(["fluidsynth", "-a", "file", "-ni", "-q", "-g", "1.4", "-r", str(SR), "-F", orch_wav, SF2, mid], check=True)
        fx = fx_layer(cues)
        pcm = (np.clip(fx, -1, 1) * 32767).astype("<i2")
        with open(fx_wav, "wb") as f:
            f.write(b"RIFF" + struct.pack("<I", 36 + pcm.nbytes) + b"WAVEfmt ")
            f.write(struct.pack("<IHHIIHH", 16, 1, 1, SR, SR * 2, 2, 16) + b"data" + struct.pack("<I", pcm.nbytes))
            f.write(pcm.tobytes())
        total = cues["total"]
        s0, s1 = cues["silence"]
        # Mix, add a hall reverb tail, hard silence in the black gap, loudness to -14 LUFS.
        filt = (
            f"[0:a][1:a]amix=inputs=2:normalize=0,aecho=0.8:0.7:60|120:0.25|0.15,"
            f"volume=enable='between(t,{s0},{s1})':volume=0,"
            + "".join(f"volume=enable='between(t,{a},{b})':volume=0.45," for a, b in cues.get("calls", []))
            + f"atrim=0:{total},afade=t=out:st={total - 1.5}:d=1.5"
        )
        subprocess.run(
            ["ffmpeg", "-v", "error", "-y", "-i", orch_wav, "-i", fx_wav, "-filter_complex", filt, "-ar", str(SR), out],
            check=True,
        )
    # Peak-normalise to -1 dBFS (linear: keeps the build quieter than the crescendo).
    r = subprocess.run(["ffmpeg", "-i", out, "-af", "volumedetect", "-f", "null", "-"], capture_output=True, text=True)
    peak = float(r.stderr.split("max_volume:")[1].split("dB")[0])
    tmp = out + ".tmp.wav"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", out, "-af", f"volume={-1 - peak}dB", tmp], check=True)
    Path(tmp).replace(out)
    print(out)


if __name__ == "__main__":
    main()
