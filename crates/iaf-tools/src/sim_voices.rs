//! `iaf-sim voices`: Modern IAF's speech clips (modern-iaf/docs/sound.md §5). Kokoro text to speech says each line of
//! `modern-iaf/data/sounds/voices.json` as a whole phrase (`tools/modern-iaf/kokoro_tts.py`, the one Python step); this
//! module trims it, runs Betty's chain or the radio chain on it and writes the clip as Ogg Vorbis (ffmpeg) into
//! `<data>/sounds`, the clips the repository ships; then `sim::own_sounds` compiles them into the assets.
//! Every click and noise is computed here and seeded, so a run is repeatable up to Kokoro's own output.

use std::collections::BTreeMap;
use std::io::Write as _;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::AtomicBool;

use anyhow::{Context, Result, bail, ensure};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};

use crate::log;
use crate::progress::{Progress, check};

/// Kokoro's sample rate; ffmpeg resamples to `sim::SOUND_RATE` as it encodes.
pub const SR: f32 = 24000.0;
/// The Kokoro step, run by `IAF_KOKORO_PYTHON` (default `python3`).
pub const KOKORO: &str = "tools/modern-iaf/kokoro_tts.py";
/// The BlueTTS step for the Hebrew lines, run by `IAF_BLUE_PYTHON` (default `python3`).
pub const BLUE: &str = "tools/modern-iaf/blue_tts.py";
/// libvorbis quality: about 45 kbit/s for 22050 Hz mono speech.
const OGG_Q: &str = "4";

/// Betty's chain (sound.md §5.1): high-pass, a presence peak, a hard compressor, a loud level, the call said twice.
#[derive(Debug)]
pub struct Betty {
    /// The pitch raise over Kokoro's voice.
    pub semitones: f32,
    pub highpass_hz: f32,
    pub lowpass_hz: f32,
    pub presence_hz: f32,
    pub presence_db: f32,
    pub threshold_db: f32,
    pub ratio: f32,
    pub vrms_db: f32,
    /// Seconds of silence between the repeats.
    pub gap: f32,
    /// Seconds kept after the last sample over 2 % of the peak, the last of them a fade: the word's own decay, so its
    /// end is never cut (the user on A217, 22 December 2026: "make sure the end isn't cut").
    pub release: f32,
}

pub const BETTY: Betty = Betty {
    semitones: 3.0,
    highpass_hz: 250.0,
    lowpass_hz: 4000.0,
    presence_hz: 2500.0,
    presence_db: 5.0,
    threshold_db: -26.0,
    ratio: 8.0,
    vrms_db: -13.0,
    gap: 0.2,
    release: 0.08,
};

/// The radio chain (sound.md §5.2): band-pass, compressor, a little drive, the level, hiss, and for a whole
/// transmission the key-on and key-off clicks.
#[derive(Debug)]
pub struct Radio {
    pub band: (f32, f32),
    pub threshold_db: f32,
    pub ratio: f32,
    pub drive: f32,
    pub mix: f32,
    pub vrms_db: f32,
    pub hiss_db: f32,
    /// The microphone's pre-emphasis, x[n] - k x[n-1].
    pub emphasis: f32,
    /// A low-mid peak at 500 Hz (Q 0.9), dB: the in-helmet mic's chest.
    pub low_mid_db: f32,
}

pub const RADIO: Radio = Radio {
    band: (300.0, 3000.0),
    threshold_db: -24.0,
    ratio: 4.0,
    drive: 2.5,
    mix: 0.3,
    vrms_db: -17.9, // 0.127: the level of shared/extra/tower_numbers, which match the original speech
    hiss_db: -42.0,
    emphasis: 0.9,
    low_mid_db: 0.0,
};

/// The player's own calls (`Mode::Helmet`, approved 2026-11-12, item A21): the radio chain heard from an oxygen-mask
/// microphone inside the helmet: more low-mid, less air (a lower band top, a softer pre-emphasis). Inferred values.
pub const HELMET: Radio = Radio { band: (300.0, 2600.0), emphasis: 0.75, low_mid_db: 4.0, ..RADIO };

/// A pilot just hit (`Mode::Hit`, sound.md §3.3): the radio chain overdriven and 2 dB louder, the microphone and the
/// modulator past their limits. Inferred values.
pub const HIT: Radio = Radio { drive: 5.0, mix: 0.6, vrms_db: -15.9, ..RADIO };

/// How a pilot just hit is made to sound clipped and cold (sound.md §3.3), before the [`HIT`] chain.
#[derive(Debug)]
pub struct Clipped {
    /// The longest closure of a consonant and pause inside a take, seconds: a breath in a pause goes with it.
    pub stop: f32,
    /// The pause between two takes, seconds.
    pub gap: f32,
    /// The most a quiet syllable is raised towards the loud ones, dB.
    pub even_db: f32,
    /// The most a consonant's attack is raised, dB.
    pub attack_db: f32,
}

pub const CLIPPED: Clipped = Clipped { stop: 0.05, gap: 0.075, even_db: 5.0, attack_db: 4.0 };

/// Seconds from the player's call's key-off to the tower's key-on (`radio_gap.ogg`; inferred: a controller's reply,
/// approved with item A21).
pub const RADIO_GAP: f32 = 0.6;

/// Seconds of quiet after each call of the F-15I's WSO before anything else on the phrase channel (`wso_gap.ogg`,
/// modern-iaf/flight/wso.gd; the user, 21 December 2026: "should have 0.5 sec of silence when finished speaking").
pub const WSO_GAP: f32 = 0.5;

const PEAK: f32 = 0.79; // the soft limit, -2 dBFS
const SEED: u64 = 2026;

/// One second-order section (the RBJ cookbook's filters), run in direct form I.
#[derive(Clone, Copy)]
struct Biquad {
    b: [f32; 3],
    a: [f32; 2],
}

impl Biquad {
    fn new(b: [f32; 3], a: [f32; 3]) -> Self {
        Biquad { b: b.map(|v| v / a[0]), a: [a[1] / a[0], a[2] / a[0]] }
    }
    fn w(f: f32, q: f32) -> (f32, f32) {
        let w = std::f32::consts::TAU * f / SR;
        (w.cos(), w.sin() / (2.0 * q))
    }
    fn lowpass(f: f32, q: f32) -> Self {
        let (c, al) = Self::w(f, q);
        Self::new([(1.0 - c) / 2.0, 1.0 - c, (1.0 - c) / 2.0], [1.0 + al, -2.0 * c, 1.0 - al])
    }
    fn highpass(f: f32, q: f32) -> Self {
        let (c, al) = Self::w(f, q);
        Self::new([(1.0 + c) / 2.0, -(1.0 + c), (1.0 + c) / 2.0], [1.0 + al, -2.0 * c, 1.0 - al])
    }
    fn peak(f: f32, q: f32, db: f32) -> Self {
        let (c, al) = Self::w(f, q);
        let a = 10f32.powf(db / 40.0);
        Self::new([1.0 + al * a, -2.0 * c, 1.0 - al * a], [1.0 + al / a, -2.0 * c, 1.0 - al / a])
    }
    fn run(&self, x: &mut [f32]) {
        let (mut x1, mut x2, mut y1, mut y2) = (0.0, 0.0, 0.0, 0.0);
        for v in x {
            let y = self.b[0] * *v + self.b[1] * x1 + self.b[2] * x2 - self.a[0] * y1 - self.a[1] * y2;
            (x2, x1, y2, y1) = (x1, *v, y1, y);
            *v = y;
        }
    }
}

/// The two sections' Q of a 4th-order Butterworth filter.
const BUTTER4: [f32; 2] = [0.541_196_1, 1.306_563];

/// 4th-order Butterworth high-pass at `lo` and low-pass at `hi`.
fn band(x: &mut [f32], lo: f32, hi: f32) {
    for q in BUTTER4 {
        Biquad::highpass(lo, q).run(x);
        Biquad::lowpass(hi, q).run(x);
    }
}

/// A feed-forward compressor on the peak envelope: above `threshold_db` the level rises by 1/`ratio`.
fn compress(x: &mut [f32], threshold_db: f32, ratio: f32, attack_s: f32, release_s: f32) {
    let (ga, gr) = ((-1.0 / (attack_s * SR)).exp(), (-1.0 / (release_s * SR)).exp());
    let mut env = 0f32;
    for v in x {
        let g = if v.abs() > env { ga } else { gr };
        env = g * env + (1.0 - g) * v.abs();
        let over = 20.0 * env.max(1e-6).log10() - threshold_db;
        if over > 0.0 {
            *v *= 10f32.powf(-over * (1.0 - 1.0 / ratio) / 20.0);
        }
    }
}

fn peak(x: &[f32]) -> f32 {
    x.iter().fold(0f32, |m, v| m.max(v.abs()))
}

/// The RMS of the samples above 2 % of the peak (the pauses left out): sound.md's vrms.
pub fn vrms(x: &[f32]) -> f32 {
    let p = 0.02 * peak(x);
    let v: Vec<f32> = x.iter().copied().filter(|v| v.abs() > p).collect();
    (v.iter().map(|v| v * v).sum::<f32>() / v.len().max(1) as f32).sqrt()
}

/// The voiced RMS to `vrms_db` with a soft limit at PEAK, repeated until both hold.
fn level(x: &mut [f32], vrms_db: f32) {
    let target = 10f32.powf(vrms_db / 20.0);
    for _ in 0..4 {
        let k = target / vrms(x).max(1e-9);
        x.iter_mut().for_each(|v| *v = PEAK * (*v * k / PEAK).tanh());
    }
}

/// The voiced RMS to `vrms_db` by a plain gain.
fn gain_to(x: &mut [f32], vrms_db: f32) {
    let k = 10f32.powf(vrms_db / 20.0) / vrms(x).max(1e-9);
    x.iter_mut().for_each(|v| *v *= k);
}

/// A slight distortion: the peak to 1, `mix` of it through tanh(`drive` x).
fn drive(x: &mut [f32], drive: f32, mix: f32) {
    let p = peak(x).max(1e-9);
    x.iter_mut().for_each(|v| *v = (1.0 - mix) * *v / p + mix * (drive * *v / p).tanh() / drive.tanh());
}

/// The clip between the first and last sample above `rel` of the peak, 10 ms margin before and `after` seconds after.
fn trim(x: &[f32], rel: f32, after: f32) -> Vec<f32> {
    let p = rel * peak(x);
    let (Some(a), Some(b)) = (x.iter().position(|v| v.abs() > p), x.iter().rposition(|v| v.abs() > p)) else {
        return x.to_vec();
    };
    let m = (SR / 100.0) as usize;
    x[a.saturating_sub(m)..(b + (after * SR) as usize).min(x.len())].to_vec()
}

/// Linear fades of `a` and `b` seconds at the ends.
fn fade(x: &mut [f32], a: f32, b: f32) {
    let n = x.len();
    let (na, nb) = (((a * SR) as usize).min(n), ((b * SR) as usize).min(n));
    (0..na).for_each(|i| x[i] *= i as f32 / na as f32);
    (0..nb).for_each(|i| x[n - 1 - i] *= i as f32 / nb as f32);
}

fn silence(s: f32) -> Vec<f32> {
    vec![0.0; (s * SR) as usize]
}

/// Seeded noise (xorshift64*, four uniforms summed: near Gaussian).
pub struct Noise(pub u64);

impl Noise {
    fn next(&mut self) -> f32 {
        let mut s = 0.0;
        for _ in 0..4 {
            self.0 ^= self.0 >> 12;
            self.0 ^= self.0 << 25;
            self.0 ^= self.0 >> 27;
            s += (self.0.wrapping_mul(0x2545_f491_4f6c_dd1d) >> 40) as f32 / (1u64 << 24) as f32;
        }
        (s - 2.0) * 1.732
    }
    /// `s` seconds of radio-band hiss at an RMS of `db`.
    fn hiss(&mut self, s: f32, db: f32) -> Vec<f32> {
        let mut w: Vec<f32> = (0..(s * SR) as usize).map(|_| self.next()).collect();
        band(&mut w, RADIO.band.0, RADIO.band.1);
        let rms = (w.iter().map(|v| v * v).sum::<f32>() / w.len().max(1) as f32).sqrt().max(1e-9);
        let k = 10f32.powf(db / 20.0) / rms;
        w.iter_mut().for_each(|v| *v *= k);
        w
    }
    /// The press-to-talk switch: a 2 ms broadband tick under a Hann window.
    fn click(&mut self) -> Vec<f32> {
        let n = (0.002 * SR) as usize;
        (0..n).map(|i| self.next() * 0.25 * (std::f32::consts::PI * i as f32 / n as f32).sin().powi(2)).collect()
    }
    /// Key-on, the receiver's squelch opening: a beat of quiet, the click, then a beat of carrier hiss before the
    /// voice (KEY times, sound.md §5.2).
    pub fn key_on(&mut self) -> Vec<f32> {
        [silence(KEY.quiet_before), self.click(), self.hiss(KEY.lead, RADIO.hiss_db)].concat()
    }
    /// Key-off, the squelch closing: a beat of carrier hiss after the voice, the squelch's noise burst falling
    /// away, the click, then a beat of quiet.
    pub fn key_off(&mut self) -> Vec<f32> {
        let mut burst = self.hiss(KEY.burst, -24.0);
        let n = burst.len() as f32;
        burst.iter_mut().enumerate().for_each(|(i, v)| *v *= 1.0 - 0.7 * i as f32 / n);
        [self.hiss(KEY.tail, RADIO.hiss_db), burst, self.click(), silence(KEY.quiet_after)].concat()
    }
}

impl Noise {
    /// A KY-58 line heard on a radio in the clear (ours, inferred: the TO names no sound): 1.6 s of loud radio-band
    /// noise chopped at the cipher's 50 Hz frame.
    pub fn cipher(&mut self) -> Vec<f32> {
        let mut x = self.hiss(1.6, -20.0);
        for (i, v) in x.iter_mut().enumerate() {
            *v *= if ((i as f32 / SR * 50.0) as u32).is_multiple_of(2) { 1.0 } else { 0.4 };
        }
        fade(&mut x, 0.01, 0.05);
        x
    }
    /// A line that cannot be read (anti-jam out of step, or jammed; ours, inferred): 1.6 s of hiss under tones that hop
    /// every 30 ms between 300 and 2800 Hz.
    pub fn garbled(&mut self) -> Vec<f32> {
        let mut x = self.hiss(1.6, -26.0);
        let hop = (0.03 * SR) as usize;
        let mut f = 1000.0;
        for (i, v) in x.iter_mut().enumerate() {
            if i % hop == 0 {
                f = 300.0 + (self.next().abs() * 1000.0) % 2500.0;
            }
            *v += 0.05 * (std::f32::consts::TAU * f * i as f32 / SR).sin();
        }
        fade(&mut x, 0.01, 0.05);
        x
    }
}

/// The Have Quick time of day received: "a short burst of varying tones followed by a steady tone" (TO 1F-15E-1 p.
/// 1-121): 0.6 s of 40 ms tones stepping through 800–2000 Hz, then 1.2 s at 1000 Hz (the pitches inferred).
fn tod_tones() -> Vec<f32> {
    let steps = [1200.0, 2000.0, 800.0, 1600.0, 1000.0, 1800.0, 900.0, 1400.0];
    let n = (0.04 * SR) as usize;
    let mut x: Vec<f32> = (0..15 * n)
        .map(|i| 0.1 * (std::f32::consts::TAU * steps[(i / n) % steps.len()] * i as f32 / SR).sin())
        .collect();
    x.extend((0..(1.2 * SR) as usize).map(|i| 0.1 * (std::f32::consts::TAU * 1000.0 * i as f32 / SR).sin()));
    fade(&mut x, 0.005, 0.02);
    x
}

/// The timing of a keyed transmission, in seconds. `lead` and `tail` are the carrier hiss between the squelch and
/// the voice, from a tower frequency recorded on a scanner (sound.md §5.2: the voice starts a median 60 ms, upper
/// quartile 120 ms, after the squelch opens and ends a median 150 ms, quartiles 95-230 ms, before it closes).
#[derive(Debug)]
pub struct Key {
    pub quiet_before: f32,
    pub lead: f32,
    pub tail: f32,
    pub burst: f32,
    pub quiet_after: f32,
}

/// `quiet_after`: a second of silence after every call, so a call never sounds cut off (the user, 25 Nov 2026).
pub const KEY: Key = Key { quiet_before: 0.1, lead: 0.15, tail: 0.15, burst: 0.08, quiet_after: 1.0 };

/// How a clip is made (voices.json `mode`).
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Mode {
    /// The cockpit's warning voice: Betty's chain, said `repeat` times.
    Betty,
    /// A whole transmission in one clip: the radio chain with key-on and key-off.
    Radio,
    /// A part of a tower call (or the whole call), which radio.gd plays back to back with others and frames with the
    /// key clicks: the radio chain and hiss, no clicks.
    Phrase,
    /// A part of the player's own call: the [`HELMET`] chain and hiss, no clicks (radio.gd frames the call).
    Helmet,
    /// A pilot just hit: the clip's `takes` made clipped ([`clipped`]), the [`HIT`] chain and hiss, no clicks.
    Hit,
}

impl Mode {
    fn of(s: &str) -> Result<Self> {
        Ok(match s {
            "betty" => Mode::Betty,
            "radio" => Mode::Radio,
            "helmet" => Mode::Helmet,
            "hit" => Mode::Hit,
            "phrase" | "particle" => Mode::Phrase,
            m => bail!("voices: mode \"{m}\" is not betty / radio / helmet / hit / phrase / particle"),
        })
    }
}

/// Betty's chain on Kokoro's speech `x`.
pub fn betty(x: &[f32], c: &Betty, repeat: usize) -> Vec<f32> {
    let mut x = trim(x, 0.02, c.release);
    for q in BUTTER4 {
        Biquad::highpass(c.highpass_hz, q).run(&mut x);
        Biquad::lowpass(c.lowpass_hz, q).run(&mut x);
    }
    Biquad::peak(c.presence_hz, 0.7, c.presence_db).run(&mut x);
    let p = peak(&x).max(1e-9);
    x.iter_mut().for_each(|v| *v *= 0.5 / p);
    compress(&mut x, c.threshold_db, c.ratio, 0.002, 0.06);
    level(&mut x, c.vrms_db);
    // The limiter's harmonics filtered off again, the level kept.
    for q in BUTTER4 {
        Biquad::lowpass(c.lowpass_hz, q).run(&mut x);
    }
    gain_to(&mut x, c.vrms_db);
    fade(&mut x, 0.003, c.release / 2.0);
    let pad = silence(0.01);
    let one = [pad.clone(), x, pad].concat();
    let mut out = one.clone();
    for _ in 1..repeat {
        out.extend(silence(c.gap - 0.02));
        out.extend(&one);
    }
    out
}

/// The radio chain on Kokoro's speech `x`.
pub fn radio(x: &[f32], mode: Mode, noise: &mut Noise) -> Vec<f32> {
    let c = match mode {
        Mode::Helmet => &HELMET,
        Mode::Hit => &HIT,
        _ => &RADIO,
    };
    let mut x = trim(x, 0.01, 0.01);
    x = [vec![x[0]], x.windows(2).map(|w| w[1] - c.emphasis * w[0]).collect()].concat(); // a headset mic's presence lift
    drive(&mut x, c.drive, c.mix);
    band(&mut x, c.band.0, c.band.1);
    if c.low_mid_db != 0.0 {
        Biquad::peak(500.0, 0.9, c.low_mid_db).run(&mut x);
    }
    let p = peak(&x).max(1e-9);
    x.iter_mut().for_each(|v| *v *= 0.5 / p);
    compress(&mut x, c.threshold_db, c.ratio, 0.005, 0.08);
    level(&mut x, c.vrms_db);
    band(&mut x, c.band.0, c.band.1); // the limiter's harmonics filtered off again: 8th order in all
    gain_to(&mut x, c.vrms_db);
    fade(&mut x, 0.005, 0.02);
    let pad = silence(0.01);
    let mut x = [pad.clone(), x, pad].concat();
    let hiss = noise.hiss(x.len() as f32 / SR, c.hiss_db);
    x.iter_mut().zip(hiss).for_each(|(v, h)| *v += h);
    if mode == Mode::Radio {
        x = [noise.key_on(), x, noise.key_off()].concat();
    }
    x
}

/// The head (up to the word before the ";") or the tail (from the word after it) of a sentence, at Kokoro's word
/// timing `split` = [end of the word before, start of the word after] in seconds, with 30 ms to spare.
fn cut(x: &[f32], part: &str, split: [f32; 2]) -> Result<Vec<f32>> {
    let at = |s: f32| ((s * SR) as usize).min(x.len());
    Ok(match part {
        "head" => x[..at(split[0] + 0.03)].to_vec(),
        "tail" => x[at((split[1] - 0.03).max(0.0))..].to_vec(),
        p => bail!("voices: cut \"{p}\" is not head / tail"),
    })
}

/// A mono 32-bit float WAV's samples (kokoro_tts.py's).
fn read_wav(bytes: &[u8]) -> Result<Vec<f32>> {
    ensure!(bytes.len() > 12 && &bytes[..4] == b"RIFF" && &bytes[8..12] == b"WAVE", "not a WAV");
    let (mut i, mut fmt) = (12, None);
    while i + 8 <= bytes.len() {
        let len = u32::from_le_bytes(bytes[i + 4..i + 8].try_into()?) as usize;
        let body = bytes.get(i + 8..i + 8 + len).context("a short WAV chunk")?;
        match &bytes[i..i + 4] {
            b"fmt " => fmt = Some((u16::from_le_bytes([body[0], body[1]]), u16::from_le_bytes([body[2], body[3]]))),
            b"data" => {
                ensure!(fmt == Some((3, 1)), "WAV format {fmt:?}, not mono 32-bit float");
                return Ok(body.as_chunks::<4>().0.iter().map(|c| f32::from_le_bytes(*c)).collect());
            }
            _ => {}
        }
        i += 8 + len + (len & 1);
    }
    bail!("WAV without data")
}

/// The `p`th percentile of `x`, between its neighbours.
fn percentile(x: &[f32], p: f32) -> f32 {
    let mut s = x.to_vec();
    s.sort_by(f32::total_cmp);
    let at = p / 100.0 * s.len().saturating_sub(1) as f32;
    let (a, b) = (at.floor() as usize, at.ceil() as usize);
    s.get(a).map_or(0.0, |v| v + (s[b] - v) * at.fract())
}

/// The stretches of `x` 30 dB under its loud syllables for 20 ms or more, inside it: a consonant's closure, a pause.
fn quiet(x: &[f32]) -> Vec<(usize, usize)> {
    const STEP: usize = 120;
    let e: Vec<f32> = (0..x.len().saturating_sub(2 * STEP))
        .step_by(STEP)
        .map(|i| (x[i..i + 2 * STEP].iter().map(|v| v * v).sum::<f32>() / (2 * STEP) as f32).sqrt())
        .collect();
    let low = percentile(&e, 98.0) * 10f32.powf(-30.0 / 20.0);
    let (mut out, mut from) = (vec![], None);
    for i in 0..=e.len() {
        match (e.get(i).is_some_and(|v| *v < low), from) {
            (true, None) => from = Some(i),
            (false, Some(s)) => {
                if i - s >= 4 && s > 2 && i + 2 < e.len() {
                    out.push((s * STEP, (i + 1) * STEP));
                }
                from = None;
            }
            _ => {}
        }
    }
    out
}

/// `x` with every closure at most `stop` seconds long and every pause (over 0.13 s) at most `pause`, silent.
fn tighten(x: &[f32], stop: f32, pause: f32) -> Vec<f32> {
    let k = (0.004 * SR) as usize; // the fades into and out of a cut
    let (mut x, mut out, mut from) = (x.to_vec(), vec![], 0);
    for (a, b) in quiet(&x) {
        let s = (b - a) as f32 / SR;
        out.extend(&x[from..a + k]);
        let n = out.len();
        (0..k).for_each(|i| out[n - k + i] *= 1.0 - i as f32 / (k - 1) as f32);
        out.extend(silence(s.min(if s > 0.13 { pause } else { stop }) - 2.0 * k as f32 / SR));
        from = b - k;
        (0..k).for_each(|i| x[from + i] *= i as f32 / (k - 1) as f32);
    }
    out.extend(&x[from..]);
    out
}

/// Every syllable of `x` near one loudness and the consonants' attacks raised ([`CLIPPED`]).
fn harden(x: &[f32], c: &Clipped) -> Vec<f32> {
    let w = (0.12 * SR) as usize;
    let hann: Vec<f32> =
        (0..w).map(|i| 0.5 - 0.5 * (std::f32::consts::TAU * i as f32 / (w - 1) as f32).cos()).collect();
    let sum: f32 = hann.iter().sum();
    let loud: Vec<f32> = (0..x.len())
        .map(|i| {
            let from = (i + w / 2).saturating_sub(x.len() - 1);
            let to = w.min(i + w / 2 + 1);
            ((from..to).map(|j| hann[j] * x[i + w / 2 - j].powi(2)).sum::<f32>() / sum).sqrt()
        })
        .collect();
    let (top, most) = (percentile(&loud, 90.0), peak(&loud));
    let db = |v: f32| 20.0 * v.log10();
    let up: Vec<f32> = loud
        .iter()
        .map(|r| if db(*r) > db(most) - 34.0 { db(top / r.max(1e-5)).clamp(0.0, c.even_db) } else { 0.0 })
        .collect();
    // The raise smoothed over 20 ms.
    let n = (0.02 * SR) as usize;
    let mut run = 0.0;
    let mut y: Vec<f32> = (0..x.len() + n / 2)
        .map(|i| {
            run += up.get(i).copied().unwrap_or(0.0) - if i >= n { up[i - n] } else { 0.0 };
            run / n as f32
        })
        .skip(n / 2)
        .zip(x)
        .map(|(g, v)| v * 10f32.powf(g / 20.0))
        .collect();
    let env = |x: &[f32], attack: f32, release: f32| -> Vec<f32> {
        let (ga, gr) = ((-1.0 / (attack * SR)).exp(), (-1.0 / (release * SR)).exp());
        let mut e = 0f32;
        x.iter()
            .map(|v| {
                let g = if v.abs() > e { ga } else { gr };
                e = g * e + (1.0 - g) * v.abs();
                e
            })
            .collect()
    };
    let (fast, slow) = (env(&y, 0.001, 0.03), env(&y, 0.02, 0.06));
    for (v, (f, s)) in y.iter_mut().zip(fast.iter().zip(slow)) {
        *v *= 10f32.powf(db((f + 1e-4) / (s + 1e-4)).clamp(0.0, c.attack_db) / 20.0);
    }
    y
}

/// `x` `ratio` times as long and `semitones` higher, its formants kept, by rubberband's finer engine (its command).
fn stretch(x: &[f32], ratio: f64, semitones: f64, tmp: &Path) -> Result<Vec<f32>> {
    let (from, to) = (tmp.join("take.wav"), tmp.join("taken.wav"));
    let k = 0.7 / peak(x).max(1e-9);
    ffmpeg(&x.iter().map(|v| v * k).collect::<Vec<_>>(), &["-c:a", "pcm_f32le"], &from, tmp)?;
    let st = Command::new("rubberband")
        .args(["-3", "-F", "-q", "-t", &format!("{ratio:.4}"), "-p", &format!("{semitones:.3}")])
        .args([&from, &to])
        .status()
        .context("the rubberband command (rubberband 3 or later) is needed for a clip with \"takes\"")?;
    ensure!(st.success(), "rubberband failed");
    let out = Command::new("ffmpeg").args(["-v", "error", "-i"]).arg(&to).args(["-f", "f32le", "-"]).output()?;
    ensure!(out.status.success(), "ffmpeg failed on rubberband's answer");
    let y: Vec<f32> = out.stdout.as_chunks::<4>().0.iter().map(|c| f32::from_le_bytes(*c)).collect();
    let p = peak(&y).max(1e-9);
    Ok(y.iter().map(|v| v / p).collect())
}

/// A clip's `takes` as one clipped call (sound.md §3.3): each one trimmed, its closures and pauses cut short, cut at its
/// `end`, `stretch` times as long and `semitones` higher; joined [`Clipped::gap`] apart; then [`harden`].
fn clipped(takes: &[Value], said: &[Said], tmp: &Path) -> Result<Vec<f32>> {
    let c = &CLIPPED;
    let mut out = vec![];
    for (t, (x, _)) in takes.iter().zip(said) {
        let num = |k: &str| t[k].as_f64().with_context(|| format!("voices.json: a take without \"{k}\""));
        let pause = t["pause"].as_f64().map_or(c.stop, |p| p as f32);
        let mut x = tighten(&trim(x, 0.015, 0.015), c.stop, pause);
        x.truncate((num("end")? * f64::from(SR)) as usize);
        fade(&mut x, 0.0, 0.02);
        let mut y = stretch(&x, num("stretch")?, num("semitones")?, tmp)?;
        fade(&mut y, 0.003, 0.003);
        if !out.is_empty() {
            out.extend(silence(c.gap));
        }
        out.extend(y);
    }
    Ok(harden(&out, c))
}

/// `x` (at SR) through ffmpeg with the output options `opts` into `out` (raw 32-bit float in).
fn ffmpeg(x: &[f32], opts: &[&str], out: &Path, tmp: &Path) -> Result<()> {
    let raw = tmp.join("in.f32");
    std::fs::write(&raw, x.iter().flat_map(|v| v.to_le_bytes()).collect::<Vec<u8>>())?;
    let st = Command::new("ffmpeg")
        .args(["-v", "error", "-y", "-f", "f32le", "-ar", &(SR as u32).to_string(), "-ac", "1", "-i"])
        .arg(&raw)
        .args(opts)
        .arg(out)
        .status()
        .context("ffmpeg (with libvorbis and rubberband) is needed to make the clips")?;
    ensure!(st.success(), "ffmpeg failed on {}", out.display());
    Ok(())
}

/// `x` (at SR) as 22050 Hz mono Ogg Vorbis at `out`. Bit-exact (ffmpeg's Ogg stream serial is random otherwise) and
/// written only when its bytes differ from the file there, so a clip whose input did not change stays untouched.
pub fn write_ogg(x: &[f32], out: &Path, tmp: &Path) -> Result<()> {
    let rate = crate::sim::SOUND_RATE.to_string();
    let x: Vec<f32> = x.iter().map(|v| v.clamp(-1.0, 1.0)).collect();
    let enc = tmp.join("out.ogg");
    let opts = ["-ar", &rate, "-ac", "1", "-c:a", "libvorbis", "-q:a", OGG_Q];
    let exact = ["-fflags", "+bitexact", "-flags:a", "+bitexact"];
    ffmpeg(&x, &[&opts[..], &exact].concat(), &enc, tmp).with_context(|| out.display().to_string())?;
    replace_if_changed(out, &std::fs::read(&enc)?)
}

/// `bytes` into `out` unless `out` already holds exactly them.
fn replace_if_changed(out: &Path, bytes: &[u8]) -> Result<()> {
    if std::fs::read(out).is_ok_and(|b| b == bytes) {
        return Ok(());
    }
    Ok(std::fs::write(out, bytes)?)
}

/// A computed clip's key in the lock: its recipe (the chain's code, the radio and key settings, the seed, the encode),
/// so it is remade only when one of them changes.
fn computed_key(file: &str) -> String {
    let gap = if file == "wso_gap.ogg" { format!(" {WSO_GAP}") } else { String::new() };
    let recipe = format!("{file} {CHAIN} {RADIO:?} {KEY:?} {SEED} {RADIO_GAP} {OGG_Q} {}{gap}", crate::sim::SOUND_RATE);
    Sha256::digest(recipe).iter().take(8).map(|b| format!("{b:02x}")).collect()
}

/// A computed clip (`kch2.ogg` …) is made when `--only` names it, it is missing or its recipe differs from the lock's.
fn computed_due(sounds: &Path, lock: &BTreeMap<String, String>, only: Option<&str>, file: &str) -> bool {
    only.is_some_and(|o| picked(Some(o), file))
        || !sounds.join(file).exists()
        || lock.get(file) != Some(&computed_key(file))
}

/// `x` `semitones` higher with its formants kept (ffmpeg's rubberband): a higher voice, not a chipmunk.
fn pitch(x: &[f32], semitones: f32, tmp: &Path) -> Result<Vec<f32>> {
    let out = tmp.join("pitch.f32");
    let af = format!("rubberband=pitch={:.4}:formant=preserved", 2f32.powf(semitones / 12.0));
    ffmpeg(x, &["-af", &af, "-f", "f32le", "-ac", "1"], &out, tmp)?;
    Ok(std::fs::read(&out)?.as_chunks::<4>().0.iter().map(|c| f32::from_le_bytes(*c)).collect())
}

/// Kokoro's speech of a line and its ";" split times ([`kokoro`]).
pub type Said = (Vec<f32>, Option<[f32; 2]>);

/// One line for a speech step (Kokoro or BlueTTS).
#[derive(Clone)]
pub struct Line {
    pub text: String,
    pub voice: String,
    pub speed: f64,
    /// BlueTTS: the line's words read as this IPA (voices.json `he.ipa`); null for Kokoro.
    pub ipa: Value,
    /// The speech engine's seed; none: BlueTTS's own, Kokoro unseeded.
    pub seed: Option<u64>,
}

/// Kokoro's speech of each line, with the ";" split times where the line has one (kokoro_tts.py).
pub fn kokoro(repo: &Path, lines: &[Line], tmp: &Path) -> Result<Vec<Said>> {
    speak(repo, KOKORO, "IAF_KOKORO_PYTHON", lines, tmp)
}

/// The speech of each line by the Python step `script` (kokoro_tts.py or blue_tts.py) run by `$python_var`.
fn speak(repo: &Path, script: &str, python_var: &str, lines: &[Line], tmp: &Path) -> Result<Vec<Said>> {
    let python = std::env::var(python_var).unwrap_or_else(|_| "python3".into());
    let req: Vec<Value> = lines
        .iter()
        .enumerate()
        .map(|(i, l)| {
            let out = tmp.join(format!("raw{i}.wav"));
            json!({"text": l.text, "voice": l.voice, "speed": l.speed, "ipa": l.ipa, "seed": l.seed, "out": out})
        })
        .collect();
    let mut child = Command::new(&python)
        .arg("-I")
        .arg(repo.join(script))
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::inherit())
        .spawn()
        .with_context(|| format!("{python} {script} (see its header for the setup)"))?;
    child.stdin.take().context("stdin")?.write_all(serde_json::to_string(&req)?.as_bytes())?;
    let out = child.wait_with_output()?;
    ensure!(out.status.success(), "{script} failed");
    let done: Vec<Value> = serde_json::from_slice(&out.stdout).with_context(|| format!("{script}'s answer"))?;
    ensure!(done.len() == lines.len(), "{script} answered {} of {} lines", done.len(), lines.len());
    done.iter()
        .map(|d| {
            let path = PathBuf::from(d["out"].as_str().context("out")?);
            let x = read_wav(&std::fs::read(&path)?).with_context(|| path.display().to_string())?;
            let split = d["split"]
                .as_array()
                .map(|a| [a[0].as_f64().unwrap_or(0.0) as f32, a[1].as_f64().unwrap_or(0.0) as f32]);
            Ok((x, split))
        })
        .collect()
}

/// A scratch folder removed on drop.
struct Tmp(PathBuf);

impl Drop for Tmp {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.0);
    }
}

fn tmp_dir() -> Result<Tmp> {
    let d = std::env::temp_dir().join(format!("iaf-sim-voices-{}", std::process::id()));
    std::fs::create_dir_all(&d)?;
    Ok(Tmp(d))
}

fn role<'a>(v: &'a Value, name: &str) -> Result<(&'a str, f64)> {
    let r = &v["voices"][name];
    let voice = r["model"].as_str().with_context(|| format!("voices.json: no voice \"{name}\""))?;
    Ok((voice, r["speed"].as_f64().unwrap_or(1.0)))
}

/// `c` with its voice's `semitones` (voices.json: a voice said higher, the F-15I WSO's urgency, sound.md §3.2).
fn pitched(c: &Value, voice: &Value) -> Value {
    let mut c = c.clone();
    if !voice["semitones"].is_null() {
        c["semitones"] = voice["semitones"].clone();
    }
    c
}

/// `clip` with `voice`'s own takes of the voices.json entry `c` (`takes`: a list for each voice), none where it has none.
fn with_takes(clip: &mut Value, c: &Value, voice: &str) {
    if c["takes"].is_object() {
        clip["takes"] = c["takes"][voice].clone();
    }
}

/// One clip of the voice set: its speech (one line, or one a take) made into the clip of `mode`.
fn make(said: &[Said], c: &Value, mode: Mode, noise: &mut Noise, tmp: &Path) -> Result<Vec<f32>> {
    let (x, split) = said.first().context("nothing said")?;
    match mode {
        Mode::Hit => {
            let takes = c["takes"].as_array().context("voices.json: a \"hit\" clip without \"takes\"")?;
            Ok(radio(&clipped(takes, said, tmp)?, mode, noise))
        }
        Mode::Betty => Ok(betty(&pitch(x, BETTY.semitones, tmp)?, &BETTY, c["repeat"].as_u64().unwrap_or(1) as usize)),
        _ => {
            let x = match c["cut"].as_str() {
                Some(part) => cut(x, part, split.with_context(|| format!("{}: no \";\" to cut at", c["say"]))?)?,
                None => x.to_vec(),
            };
            let x = match c["semitones"].as_f64() {
                Some(s) if s != 0.0 => pitch(&x, s as f32, tmp)?,
                _ => x,
            };
            Ok(radio(&x, mode, noise))
        }
    }
}

/// The record of the clips made (sound.md §5.5), `<data>/voices.lock.json`: each clip's file under `<data>/sounds` and
/// the [`Job`] key it was made from. It sits beside the sound folder, not in it: `iaf-sim own`'s stamp describes that
/// folder, and a run that makes no clip changes nothing there.
pub const LOCK: &str = "voices.lock.json";
/// The speech engines and their models, in each clip's key: a new model or engine version is a new name here.
const KOKORO_MODEL: &str = "kokoro 0.9 hexgrad/Kokoro-82M v1.0";
const BLUE_MODEL: &str = "bluetts BlueV3 int8 git 91b1789, renikudplus int8";
/// The chains' code, in each clip's key: raise it when a change to the chain code (not to its settings, which the key
/// holds) should remake every clip.
const CHAIN: u32 = 1;

/// One clip to make: its file under `<data>/sounds`, the line to say (a clip with `takes`: one a take), its voices.json entry (`cut`, `repeat`), its
/// chain, the seconds of silence after it, and `key`, a hash of all of them with the model and the chain's settings.
struct Job {
    out: String,
    lines: Vec<Line>,
    clip: Value,
    mode: Mode,
    tail: f32,
    key: String,
}

impl Job {
    fn new(out: String, line: Line, clip: Value, mode: Mode, tail: f32, model: &str) -> Self {
        let chain = match mode {
            Mode::Betty => format!("{BETTY:?}"),
            Mode::Radio => format!("{RADIO:?} {KEY:?}"),
            Mode::Phrase => format!("{RADIO:?}"),
            Mode::Helmet => format!("{HELMET:?} {RADIO:?}"), // the hiss is in RADIO's band
            Mode::Hit => format!("{CLIPPED:?} {HIT:?}"),
        };
        let mut all = json!({
            "model": model, "text": line.text, "voice": line.voice, "speed": line.speed, "ipa": line.ipa,
            "cut": clip["cut"], "repeat": clip["repeat"], "mode": format!("{mode:?}"), "tail": tail,
            "chain": format!("{CHAIN} {chain} {PEAK} {OGG_Q} {}", crate::sim::SOUND_RATE),
        });
        if !clip["semitones"].is_null() {
            all["semitones"] = clip["semitones"].clone(); // only where set: the other clips' keys stay
        }
        // A clip said in takes (`mode` "hit"): each take's line, seed and numbers; the other clips' keys stay.
        let lines = match clip["takes"].as_array() {
            Some(takes) => {
                all["takes"] = clip["takes"].clone();
                let of = |t: &Value| Line {
                    text: t["say"].as_str().unwrap_or("").into(),
                    speed: t["speed"].as_f64().unwrap_or(1.0),
                    seed: t["seed"].as_u64(),
                    ..line.clone()
                };
                takes.iter().map(of).collect()
            }
            None => vec![line],
        };
        let key = Sha256::digest(all.to_string()).iter().take(8).map(|b| format!("{b:02x}")).collect();
        Job { out, lines, clip, mode, tail, key }
    }
}

fn read_lock(data: &Path) -> Result<BTreeMap<String, String>> {
    match std::fs::read_to_string(data.join(LOCK)) {
        Ok(s) => serde_json::from_str(&s).context(LOCK),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(BTreeMap::new()),
        Err(e) => Err(e.into()),
    }
}

fn write_lock(data: &Path, lock: &BTreeMap<String, String>) -> Result<()> {
    replace_if_changed(&data.join(LOCK), format!("{}\n", serde_json::to_string_pretty(lock)?).as_bytes())
}

/// Makes the `jobs` that are due: a clip that is missing or whose key differs from the lock's (every one with
/// `force`); the others stay untouched. `say` speaks the due lines in one go (not called when none is due), `write`
/// makes one clip from its speech. The lock records each clip once it is written and is saved even when one fails.
/// Returns the clips made and the clips left as they were.
fn run(
    data: &Path,
    jobs: &[Job],
    force: bool,
    say: impl FnOnce(&[Line]) -> Result<Vec<Said>>,
    mut write: impl FnMut(&Job, &[Said]) -> Result<()>,
    pr: &dyn Progress,
    cancel: &AtomicBool,
) -> Result<(usize, usize)> {
    let sounds = data.join("sounds");
    let mut lock = read_lock(data)?;
    let due: Vec<&Job> =
        jobs.iter().filter(|j| force || lock.get(&j.out) != Some(&j.key) || !sounds.join(&j.out).exists()).collect();
    let kept = jobs.len() - due.len();
    if due.is_empty() {
        return Ok((0, kept));
    }
    check(cancel)?;
    let said = say(&due.iter().flat_map(|j| j.lines.clone()).collect::<Vec<_>>())?;
    let mut said = said.as_slice();
    let mut made = 0;
    let res: Result<()> = (|| {
        for j in &due {
            check(cancel)?;
            let (s, rest) = said.split_at_checked(j.lines.len()).context("fewer lines said than asked")?;
            said = rest;
            write(j, s)?;
            lock.insert(j.out.clone(), j.key.clone());
            made += 1;
            pr.fraction(made as f32 / due.len() as f32);
        }
        Ok(())
    })();
    write_lock(data, &lock)?;
    res.map(|()| (made, kept))
}

/// A job's clip from its speech into `<sounds>/<out>`, its hiss seeded by its key (the same input, the same clip).
fn write_clip(sounds: &Path, j: &Job, said: &[Said], tmp: &Path) -> Result<()> {
    let mut noise = Noise(SEED ^ u64::from_str_radix(&j.key, 16)?);
    let mut y = make(said, &j.clip, j.mode, &mut noise, tmp)?;
    y.extend(silence(j.tail));
    let path = sounds.join(&j.out);
    std::fs::create_dir_all(path.parent().context("a clip's folder")?)?;
    write_ogg(&y, &path, tmp)
}

/// The English clips of voices.json and the instructor's calls (those `only` picks).
fn en_jobs(data: &Path, v: &Value, only: Option<&str>) -> Result<Vec<Job>> {
    let job = |out: String, text: &str, voice: &str, speed: f64, c: &Value| -> Result<Job> {
        let line = Line { text: text.into(), voice: voice.into(), speed, ipa: Value::Null, seed: None };
        let mut clip = c.clone();
        with_takes(&mut clip, c, voice);
        Ok(Job::new(out, line, clip, Mode::of(c["mode"].as_str().unwrap_or(""))?, 0.0, KOKORO_MODEL))
    };
    let mut jobs = vec![];
    // A clip without `say` is Hebrew only (voices --he). Each clip in its role's voice into `<file>`, and again in the
    // role's English voice of the other gender (the AWACS's) into `en/<model>/<file>`.
    for c in v["clips"].as_array().context("voices.json: no \"clips\"")? {
        let Some(text) = c["say"].as_str() else { continue };
        let file = c["file"].as_str().context("voices.json: a clip without \"file\"")?;
        if !picked(only, file) {
            continue;
        }
        let name = c["voice"].as_str().context("voices.json: a clip without \"voice\"")?;
        let (voice, speed) = role(v, name)?;
        jobs.push(job(file.into(), text, voice, speed, &pitched(c, &v["voices"][name]))?);
        if let Some(o) = crate::sim::en_other(v, name) {
            let model = o["model"].as_str().context("voices.json: an \"other\" voice without \"model\"")?;
            let speed = o["speed"].as_f64().unwrap_or(1.0);
            jobs.push(job(format!("en/{model}/{file}"), text, model, speed, &pitched(c, o))?);
        }
    }
    // The instructor's calls (the lesson files, training.md §16, §17): each line in the instructor's voice, through the
    // helmet chain (the F-16s' intercom) or the radio chain (the F-35I's second jet). A panel's label is read as the
    // role's `terms` give it ("MAIN PWR": "main power"); the subtitle keeps the label.
    let (voice, speed) = role(v, "instructor")?;
    let terms = v["voices"]["instructor"]["terms"].as_object().context("voices.json: the instructor's \"terms\"")?;
    for c in crate::calls::clips(&crate::sim_bases::load(&data.join("airbases"))?)? {
        if picked(only, &c.file) {
            let say = crate::sim::read_terms(&c.say, terms);
            let clip = json!({"say": say, "mode": if c.radio { "radio" } else { "helmet" }});
            jobs.push(job(c.file, &say, voice, speed, &clip)?);
        }
    }
    Ok(jobs)
}

/// Every radio clip's Hebrew line (`say_he`) in each voice its role takes in `he.casts`, and the instructor's calls,
/// into `he/<voice>/[f/]<file>` (those `only` picks).
fn he_jobs(data: &Path, v: &Value, only: Option<&str>) -> Result<Vec<Job>> {
    let said = crate::sim::instructor_he(data, v)?;
    let he = crate::sim::compile_voices_he(v, &crate::sim::instructor_files_he(&said))?;
    let words = v["he"]["ipa"].as_object().context("voices.json: no \"he.ipa\"")?;
    // A line to a woman reads its words as `he.ipa_f` gives them first ("איתך" ʔitˈaχ, a man's ʔitχˈa in `he.ipa`).
    let her = v["he"]["ipa_f"].as_object().cloned().unwrap_or_default();
    let fixes = |text: &str, sub: &str| -> Value {
        let mut m: serde_json::Map<String, Value> =
            words.iter().filter(|(w, _)| text.contains(w.as_str())).map(|(w, i)| (w.clone(), i.clone())).collect();
        if sub == "f" {
            m.extend(her.iter().filter(|(w, _)| text.contains(w.as_str())).map(|(w, i)| (w.clone(), i.clone())));
        }
        Value::Object(m)
    };
    let speed = |voice: &str| v["he"]["voices"][voice]["speed"].as_f64().unwrap_or(1.0);
    // The head and tail cuts are whole lines: BlueTTS gives no word times.
    let job = |voice: &str, sub: &str, file: &str, text: &str, c: &Value, mode: Mode, tail: f32| {
        let line =
            Line { text: text.into(), voice: voice.into(), speed: speed(voice), ipa: fixes(text, sub), seed: None };
        let out = if sub.is_empty() { format!("he/{voice}/{file}") } else { format!("he/{voice}/{sub}/{file}") };
        let mut clip = json!({"say": text, "semitones": c["semitones"]});
        with_takes(&mut clip, c, voice);
        Job::new(out, line, pitched(&clip, &v["he"]["voices"][voice]), mode, tail, BLUE_MODEL)
    };
    let mut jobs = vec![];
    for c in v["clips"].as_array().context("voices.json: no \"clips\"")? {
        let (Some(file), Some(text)) = (c["file"].as_str(), c["say_he"].as_str()) else { continue };
        if !picked(only, file) {
            continue;
        }
        let mode = Mode::of(c["mode"].as_str().unwrap_or(""))?;
        for voice in he.voices_of(crate::sim::role_he(c)) {
            jobs.push(job(voice, "", file, text, c, mode, 0.0));
        }
    }
    // The instructor's calls (training.md §17.3): each line as said (sim.rs `instructor_he`), in the instructor's voice,
    // and again under f/ where a woman is told it otherwise. One on the intercom ends in a second of silence, as a radio
    // call does (KEY.quiet_after; the user, 3 December 2026: "in the end, it missing a second of silence").
    let voice = v["he"]["instructor"].as_str().context("voices.json: no \"he.instructor\"")?;
    for c in said.into_iter().filter(|c| picked(only, &c.file)) {
        let (mode, tail) = if c.radio { (Mode::Radio, 0.0) } else { (Mode::Helmet, KEY.quiet_after) };
        jobs.push(job(voice, "", &c.file, &c.say_he, &Value::Null, mode, tail));
        if let Some(f) = &c.say_he_f {
            jobs.push(job(voice, "f", &c.file, f, &Value::Null, mode, tail));
        }
    }
    Ok(jobs)
}

/// The clips computed here, not said: the radio's key clicks, hiss and gap; the F-15I's radios' noises (docs/f15i.md
/// §4.5): a ciphered line on a radio in the clear, a garbled one, and the Have Quick time of day's tones.
const COMPUTED: [&str; 9] = [
    "kch2.ogg",
    "twr_pause.ogg",
    "key_on.ogg",
    "key_off.ogg",
    "radio_gap.ogg",
    "wso_gap.ogg",
    "cipher.ogg",
    "garbled.ogg",
    "tod.ogg",
];

/// `iaf-sim voices`: the computed `kch2.ogg`, `twr_pause.ogg`, `key_on.ogg`, `key_off.ogg`, `radio_gap.ogg` and
/// `wso_gap.ogg` (those [`computed_due`]: named by `only`, missing or with another recipe than the lock's), then every
/// English clip ([`en_jobs`]; `only`: the clips whose file name contains one of its comma-separated parts) that is due
/// ([`run`]; every one with `force`) into `<data>/sounds`, then [`deploy`].
pub fn voices(
    data: &Path,
    repo: &Path,
    assets: &Path,
    only: Option<&str>,
    force: bool,
    pr: &dyn Progress,
    cancel: &AtomicBool,
) -> Result<()> {
    let sounds = data.join("sounds");
    let v: Value = serde_json::from_str(&std::fs::read_to_string(sounds.join("voices.json"))?)?;
    let tmp = tmp_dir()?;
    let mut noise = Noise(SEED);
    // In `COMPUTED`'s order.
    let computed = [
        [silence(0.01), noise.key_off()].concat(),
        noise.hiss(0.2, RADIO.hiss_db),
        noise.key_on(),
        noise.key_off(),
        silence(RADIO_GAP),
        silence(WSO_GAP),
        noise.cipher(),
        noise.garbled(),
        tod_tones(),
    ];
    let mut lock = read_lock(data)?;
    for (f, x) in COMPUTED.into_iter().zip(computed) {
        if computed_due(&sounds, &lock, only, f) {
            write_ogg(&x, &sounds.join(f), &tmp.0)?;
            lock.insert(f.to_string(), computed_key(f));
        }
    }
    write_lock(data, &lock)?;
    let jobs = en_jobs(data, &v, only)?;
    let say = |l: &[Line]| kokoro(repo, l, &tmp.0);
    let (made, kept) = run(data, &jobs, force, say, |j, s| write_clip(&sounds, j, s, &tmp.0), pr, cancel)?;
    log!(pr, "voices: {made} clips made, {kept} unchanged -> {}", sounds.display());
    deploy(data, assets, pr, cancel)
}

/// `iaf-sim voices --he`: every Hebrew clip ([`he_jobs`]) by BlueTTS (blue_tts.py) through the English clip's chain
/// that is due ([`run`]; `only` and `force` as `voices`'s), then [`deploy`].
pub fn voices_he(
    data: &Path,
    repo: &Path,
    assets: &Path,
    only: Option<&str>,
    force: bool,
    pr: &dyn Progress,
    cancel: &AtomicBool,
) -> Result<()> {
    let sounds = data.join("sounds");
    let v: Value = serde_json::from_str(&std::fs::read_to_string(sounds.join("voices.json"))?)?;
    let jobs = he_jobs(data, &v, only)?;
    let tmp = tmp_dir()?;
    let say = |l: &[Line]| speak(repo, BLUE, "IAF_BLUE_PYTHON", l, &tmp.0);
    let (made, kept) = run(data, &jobs, force, say, |j, s| write_clip(&sounds, j, s, &tmp.0), pr, cancel)?;
    log!(pr, "voices: {made} Hebrew clips made, {kept} unchanged -> {}", sounds.join("he").display());
    deploy(data, assets, pr, cancel)
}

/// Records every clip of both languages that is on disk as made from today's input, without saying any (the clips
/// made before the lock; a clip replaced by hand). Returns how many.
pub fn adopt(data: &Path) -> Result<usize> {
    let v: Value = serde_json::from_str(&std::fs::read_to_string(data.join("sounds/voices.json"))?)?;
    let mut lock = read_lock(data)?;
    let mut n = 0;
    for j in [en_jobs(data, &v, None)?, he_jobs(data, &v, None)?].into_iter().flatten() {
        if data.join("sounds").join(&j.out).exists() {
            lock.insert(j.out, j.key);
            n += 1;
        }
    }
    for f in COMPUTED.into_iter().filter(|f| data.join("sounds").join(f).exists()) {
        lock.insert(f.to_string(), computed_key(f));
        n += 1;
    }
    write_lock(data, &lock)?;
    Ok(n)
}

/// `only`'s pick: every file without it, else a file whose name contains one of its comma-separated parts.
fn picked(only: Option<&str>, file: &str) -> bool {
    only.is_none_or(|o| o.split(',').any(|p| !p.is_empty() && file.contains(p)))
}

/// The clips voices.json names that are not made yet: `<file>` of a line with `say`, the Hebrew and the English
/// other-gender clips (`compile_voices_he`'s files).
fn unmade(sounds: &Path, v: &Value, instructor: &[String]) -> Result<Vec<String>> {
    let he = crate::sim::compile_voices_he(v, instructor)?;
    let mut out = vec![];
    for c in v["clips"].as_array().context("voices.json: no \"clips\"")? {
        let Some(file) = c["file"].as_str() else { continue };
        if c["say"].is_string() {
            out.push(file.to_string());
        }
    }
    out.extend(he.files);
    out.retain(|f| !sounds.join(f).exists());
    Ok(out)
}

/// `sim::own_sounds` into `assets` once every clip of both languages is made; a line new in both languages is said by
/// two runs (`voices`, `voices --he`) in either order, and the first leaves the deploy to the second.
fn deploy(data: &Path, assets: &Path, pr: &dyn Progress, cancel: &AtomicBool) -> Result<()> {
    let sounds = data.join("sounds");
    let v: Value = serde_json::from_str(&std::fs::read_to_string(sounds.join("voices.json"))?)?;
    let clips = crate::calls::clips(&crate::sim_bases::load(&data.join("airbases"))?)?;
    let mut left = unmade(&sounds, &v, &crate::sim::instructor_files_he(&clips))?;
    left.extend(clips.into_iter().map(|c| c.file).filter(|f| !sounds.join(f).exists()));
    if let Some(first) = left.first() {
        log!(pr, "voices: {} clips still to make ({first}…): the run for the other language deploys", left.len());
        return Ok(());
    }
    let (rows, files) = crate::sim::own_sounds(data, assets, cancel)?;
    log!(pr, "voices: {rows} sound rows, {files} clips -> {}", assets.join(crate::sim::SOUNDS_DIR).display());
    Ok(())
}

/// `iaf-sim voices --say ROLE MODE TEXT OUT`: one line by a role of voices.json, made as `mode`, into `out` (the
/// approval samples).
pub fn say(data: &Path, repo: &Path, role_name: &str, mode: &str, text: &str, out: &Path) -> Result<()> {
    let v: Value = serde_json::from_str(&std::fs::read_to_string(data.join("sounds/voices.json"))?)?;
    let (voice, speed) = role(&v, role_name)?;
    let tmp = tmp_dir()?;
    let said =
        kokoro(repo, &[Line { text: text.into(), voice: voice.into(), speed, ipa: Value::Null, seed: None }], &tmp.0)?;
    let c = pitched(&json!({"say": text, "repeat": if mode == "betty" { 2 } else { 1 }}), &v["voices"][role_name]);
    let y = make(&said, &c, Mode::of(mode)?, &mut Noise(SEED), &tmp.0)?;
    write_ogg(&y, out, &tmp.0)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tone(f: f32, s: f32) -> Vec<f32> {
        (0..(s * SR) as usize).map(|i| 0.5 * (std::f32::consts::TAU * f * i as f32 / SR).sin()).collect()
    }

    fn rms(x: &[f32]) -> f32 {
        (x.iter().map(|v| v * v).sum::<f32>() / x.len() as f32).sqrt()
    }

    /// The radio band passes 1 kHz and cuts 100 Hz and 6 kHz by over 20 dB.
    #[test]
    fn band_pass() {
        let gain = |f| {
            let mut x = tone(f, 0.5);
            band(&mut x, 300.0, 3000.0);
            20.0 * (rms(&x[2400..]) / rms(&tone(f, 0.5))).log10()
        };
        assert!(gain(1000.0).abs() < 1.0, "{}", gain(1000.0));
        assert!(gain(100.0) < -20.0 && gain(6000.0) < -20.0, "{} {}", gain(100.0), gain(6000.0));
    }

    /// The compressor brings a 20 dB step down to about 20 / ratio dB above the threshold.
    #[test]
    fn compressor() {
        let mut x: Vec<f32> = tone(1000.0, 0.5).iter().map(|v| v * 0.1).collect(); // -26 dB peak... then +20 dB
        x.extend(tone(1000.0, 0.5));
        compress(&mut x, -26.0, 4.0, 0.002, 0.06);
        let step = 20.0 * (rms(&x[18000..]) / rms(&x[6000..12000])).log10();
        assert!((step - 5.0).abs() < 1.5, "{step}");
    }

    /// Betty: the level, no clipping, the repeat after the gap; the radio clip carries both clicks.
    #[test]
    fn chains() {
        let word = [silence(0.2), tone(220.0, 0.4), silence(0.2)].concat();
        let b = betty(&word, &BETTY, 2);
        assert!((20.0 * vrms(&b).log10() - BETTY.vrms_db).abs() < 1.0, "{}", 20.0 * vrms(&b).log10());
        assert!(peak(&b) < 0.95, "{}", peak(&b));
        let one = betty(&word, &BETTY, 1).len();
        assert_eq!(b.len(), 2 * one + (SR * (BETTY.gap - 0.02)) as usize);
        let mut n = Noise(SEED);
        let r = radio(&word, Mode::Radio, &mut n);
        let p = radio(&word, Mode::Phrase, &mut Noise(SEED));
        assert_eq!(r.len(), p.len() + n.key_on().len() + n.key_off().len());
    }

    /// A keyed call: quiet, the click, the carrier's lead before the voice; after it the tail, the burst, the click
    /// and quiet again.
    #[test]
    fn key_timing() {
        let mut n = Noise(SEED);
        let (on, off, click) = (n.key_on(), n.key_off(), (0.002 * SR) as usize);
        let s = |t: f32| (t * SR) as usize;
        assert_eq!(on.len(), s(KEY.quiet_before) + click + s(KEY.lead));
        assert_eq!(off.len(), s(KEY.tail) + s(KEY.burst) + click + s(KEY.quiet_after));
        assert!(
            on[..s(KEY.quiet_before)].iter().all(|v| *v == 0.0)
                && off[off.len() - s(KEY.quiet_after)..].iter().all(|v| *v == 0.0)
        );
        let lead = &on[on.len() - s(KEY.lead)..];
        let db = 10.0 * (lead.iter().map(|v| v * v).sum::<f32>() / lead.len() as f32).log10();
        assert!((db - RADIO.hiss_db).abs() < 1.0, "{db}");
    }

    #[test]
    fn wav_round_trip() {
        let mut b = b"RIFF\0\0\0\0WAVEfmt \x10\0\0\0\x03\0\x01\0".to_vec();
        b.extend([0u8; 12]);
        b.extend(b"data\x08\0\0\0");
        b.extend(0.5f32.to_le_bytes());
        b.extend((-0.25f32).to_le_bytes());
        assert_eq!(read_wav(&b).unwrap(), vec![0.5, -0.25]);
    }

    /// A computed clip only when `--only` names it, it is missing or its recipe is not the lock's; a file is
    /// rewritten only when its bytes change.
    #[test]
    fn computed_clips_untouched() {
        let dir = Tmp(std::env::temp_dir().join(format!("iaf-sim-computed-{}", std::process::id())));
        std::fs::create_dir_all(&dir.0).unwrap();
        let f = dir.0.join("key_on.ogg");
        let mut lock = BTreeMap::new();
        assert!(computed_due(&dir.0, &lock, Some("ins"), "key_on.ogg"), "missing");
        replace_if_changed(&f, b"abc").unwrap();
        assert!(computed_due(&dir.0, &lock, None, "key_on.ogg"), "not in the lock");
        lock.insert("key_on.ogg".to_string(), "0".to_string());
        assert!(computed_due(&dir.0, &lock, None, "key_on.ogg"), "another recipe");
        lock.insert("key_on.ogg".to_string(), computed_key("key_on.ogg"));
        assert!(
            !computed_due(&dir.0, &lock, None, "key_on.ogg")
                && !computed_due(&dir.0, &lock, Some("ins"), "key_on.ogg")
                && !computed_due(&dir.0, &lock, Some("radio_check,read_five"), "key_on.ogg")
        );
        assert!(computed_due(&dir.0, &lock, Some("key_on"), "key_on.ogg"), "named");
        assert_ne!(computed_key("key_on.ogg"), computed_key("key_off.ogg"));
        let t = std::fs::metadata(&f).unwrap().modified().unwrap();
        std::thread::sleep(std::time::Duration::from_millis(20));
        replace_if_changed(&f, b"abc").unwrap();
        assert_eq!(std::fs::metadata(&f).unwrap().modified().unwrap(), t, "same bytes: not rewritten");
        replace_if_changed(&f, b"abd").unwrap();
        assert_eq!(std::fs::read(&f).unwrap(), b"abd");
    }

    /// The instructor's English lines say a panel's label as the role's `terms` read it; a word that is no label stays.
    #[test]
    fn the_instructors_labels_are_read() {
        let data = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data");
        let v: Value =
            serde_json::from_str(&std::fs::read_to_string(data.join("sounds/voices.json")).unwrap()).unwrap();
        let jobs = en_jobs(&data, &v, Some("ins_ground_cockpit_batt")).unwrap();
        assert!(jobs[0].lines[0].text.contains("F L C S power test, on the TEST panel"), "{}", jobs[0].lines[0].text);
    }

    /// A pause and a closure cut to their lengths, the syllables kept; the quiet one of two raised by at most 5 dB.
    #[test]
    fn a_clipped_call_has_short_pauses() {
        let part = |s: f32, k: f32| tone(200.0, s).iter().map(|v| v * k).collect::<Vec<_>>();
        let x = [part(0.2, 1.0), silence(0.3), part(0.2, 0.25), silence(0.1), part(0.2, 1.0)].concat();
        let y = tighten(&x, 0.05, 0.07);
        let s = y.len() as f32 / SR;
        assert!((s - 0.72).abs() < 0.03, "{s}");
        assert!(quiet(&y).iter().all(|(a, b)| ((b - a) as f32) < 0.09 * SR));
        let at = |x: &[f32]| 20.0 * (rms(&x[(0.32 * SR) as usize..(0.42 * SR) as usize]) / rms(&x[2400..4000])).log10();
        let up = at(&harden(&y, &CLIPPED)) - at(&y);
        assert!(up > 3.0 && up < CLIPPED.even_db + CLIPPED.attack_db, "{up}");
    }

    /// The call of a jet lost (sound.md §3.3): said in takes in each of its voices, one line a take; the voice is the
    /// wingman's own where it has takes, else david's, or jonathan's where david is a wingman of the same flight.
    #[test]
    fn a_lost_jets_call_has_its_takes_and_voices() {
        let data = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data");
        let v: Value =
            serde_json::from_str(&std::fs::read_to_string(data.join("sounds/voices.json")).unwrap()).unwrap();
        let only = Some("flt_wng_down_");
        let jobs: Vec<Job> =
            [en_jobs(&data, &v, only).unwrap(), he_jobs(&data, &v, only).unwrap()].into_iter().flatten().collect();
        assert_eq!(jobs.len(), 3 * 3, "am_eric, david and jonathan");
        for j in &jobs {
            assert_eq!(j.mode, Mode::Hit);
            assert_eq!(j.lines.len(), if j.out.starts_with("he/") { 2 } else { 1 }, "{}", j.out);
            assert!(j.lines.iter().all(|l| l.seed.is_some() && !l.text.is_empty()), "{}", j.out);
        }
        for cast in v["he"]["casts"].as_array().unwrap() {
            let of = |k: &str| cast[k].as_array().unwrap().iter().map(|n| n.as_str().unwrap()).collect::<Vec<_>>();
            let wing = of("wingman");
            let other = if wing.contains(&"david") { "jonathan" } else { "david" };
            let want: Vec<&str> =
                wing.iter().map(|n| if ["david", "jonathan"].contains(n) { *n } else { other }).collect();
            assert_eq!(of("lost"), want);
        }
    }

    /// `--only`'s comma-separated parts; the clips still to make in either language, whichever run came first.
    #[test]
    fn only_parts_and_unmade_clips() {
        assert!(picked(None, "a.ogg") && picked(Some("x,kidon5"), "twr_kidon5.ogg") && !picked(Some("x,"), "a.ogg"));
        let dir = Tmp(std::env::temp_dir().join(format!("iaf-sim-unmade-{}", std::process::id())));
        let v = json!({
            "he": {"voices": {"a": {"gender": "m"}, "b": {"gender": "f"}, "i": {"gender": "f"}}, "instructor": "i",
                "casts": [{"tower": "a", "pilot": "b"}]},
            "clips": [
                {"file": "x.ogg", "voice": "tower", "say": "x", "say_he": "x"},
                {"file": "y.ogg", "voice": "pilot", "say": "y"}
            ]
        });
        assert_eq!(unmade(&dir.0, &v, &[]).unwrap(), ["x.ogg", "y.ogg", "he/a/x.ogg"]);
        std::fs::create_dir_all(dir.0.join("he/a")).unwrap();
        std::fs::write(dir.0.join("he/a/x.ogg"), b"").unwrap();
        assert_eq!(unmade(&dir.0, &v, &[]).unwrap(), ["x.ogg", "y.ogg"], "the Hebrew run first");
        std::fs::write(dir.0.join("x.ogg"), b"").unwrap();
        std::fs::write(dir.0.join("y.ogg"), b"").unwrap();
        assert!(unmade(&dir.0, &v, &[]).unwrap().is_empty());
        assert_eq!(unmade(&dir.0, &v, &["ins_a.ogg".into()]).unwrap(), ["he/i/ins_a.ogg"], "the instructor's Hebrew");
        // A role's English voice of the other gender: its clips under en/<model>/ are owed too.
        let mut w = v.clone();
        w["voices"] = json!({"pilot": {"model": "m", "other": {"model": "f1", "speed": 1.0, "gender": "f"}}});
        assert_eq!(unmade(&dir.0, &w, &[]).unwrap(), ["en/f1/y.ogg"]);
    }

    /// A run makes only the clips that are missing or whose input changed; `force` makes all; a failed clip keeps
    /// the ones written before it in the lock. A fake speech step and writer stand in for Kokoro and ffmpeg.
    #[test]
    fn a_run_makes_only_changed_clips() {
        let dir = Tmp(std::env::temp_dir().join(format!("iaf-sim-lock-{}", std::process::id())));
        std::fs::create_dir_all(dir.0.join("sounds")).unwrap();
        let data = dir.0.as_path();
        let job = |out: &str, text: &str, speed: f64| {
            let line = Line { text: text.into(), voice: "v".into(), speed, ipa: Value::Null, seed: None };
            Job::new(out.into(), line, json!({"say": text}), Mode::Phrase, 0.0, KOKORO_MODEL)
        };
        let said = std::cell::RefCell::new(vec![]);
        let go = |jobs: &[Job], force: bool, fail: Option<&str>| {
            said.borrow_mut().clear();
            let say = |l: &[Line]| {
                said.borrow_mut().extend(l.iter().map(|l| l.text.clone()));
                Ok(l.iter().map(|_| (vec![0.0], None)).collect())
            };
            let write = |j: &Job, _: &[Said]| {
                ensure!(fail != Some(j.out.as_str()), "fails");
                let p = data.join("sounds").join(&j.out);
                std::fs::create_dir_all(p.parent().unwrap())?;
                Ok(std::fs::write(p, &j.key)?)
            };
            run(data, jobs, force, say, write, &crate::progress::Stdout, &AtomicBool::new(false))
        };
        let jobs = [job("a.ogg", "alpha", 1.0), job("en/f1/a.ogg", "alpha", 1.1), job("b.ogg", "bravo", 1.0)];
        assert_eq!(go(&jobs, false, None).unwrap(), (3, 0), "none made yet");
        assert_eq!(go(&jobs, false, None).unwrap(), (0, 3));
        assert!(said.borrow().is_empty(), "nothing due: the speech step is not run");
        let changed = [job("a.ogg", "alpha", 1.0), job("en/f1/a.ogg", "alpha", 1.2), job("b.ogg", "bravo two", 1.0)];
        assert_eq!(go(&changed, false, None).unwrap(), (2, 1), "a new speed, a new text");
        assert_eq!(*said.borrow(), ["alpha", "bravo two"]);
        std::fs::remove_file(data.join("sounds/a.ogg")).unwrap();
        assert_eq!(go(&changed, false, None).unwrap(), (1, 2), "a missing clip");
        assert_eq!(go(&changed, true, None).unwrap(), (3, 0), "force");
        let again = [job("a.ogg", "x", 1.0), job("en/f1/a.ogg", "y", 1.0), job("b.ogg", "z", 1.0)];
        assert!(go(&again, false, Some("en/f1/a.ogg")).is_err());
        assert_eq!(go(&again, false, None).unwrap(), (2, 1), "the clip written before the failure is recorded");
        let lock = read_lock(data).unwrap();
        assert_eq!(lock.len(), 3);
        assert!(again.iter().all(|j| lock[&j.out] == j.key));
        // The key: the same input, the same key; any part of it changes it.
        assert_eq!(job("a.ogg", "x", 1.0).key, again[0].key);
        let other_mode =
            Job::new("a.ogg".into(), again[0].lines[0].clone(), json!({"say": "x"}), Mode::Helmet, 0.0, "");
        let tail =
            Job::new("a.ogg".into(), again[0].lines[0].clone(), json!({"say": "x"}), Mode::Phrase, 1.0, KOKORO_MODEL);
        assert!(other_mode.key != again[0].key && tail.key != again[0].key);
        // A voice's semitones: in the key only where set, so the other clips keep theirs.
        let clip = json!({"say": "x"});
        let plain = pitched(&clip, &json!({"model": "m"}));
        let higher = pitched(&clip, &json!({"model": "m", "semitones": 2.0}));
        assert_eq!(plain, clip);
        let key = |c: &Value| Job::new("a.ogg".into(), again[0].lines[0].clone(), c.clone(), Mode::Helmet, 0.0, "").key;
        assert_eq!(key(&plain), other_mode.key);
        assert_ne!(key(&higher), other_mode.key);
    }

    /// Marks the clips on disk as made from today's input (the clips made before the lock). Run once, by hand:
    /// `cargo test -p iaf-tools adopt_committed_clips -- --ignored`; then no committed clip is due.
    #[test]
    #[ignore]
    fn adopt_committed_clips() {
        let data = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data");
        let n = adopt(&data).unwrap();
        let v: Value =
            serde_json::from_str(&std::fs::read_to_string(data.join("sounds/voices.json")).unwrap()).unwrap();
        let lock = read_lock(&data).unwrap();
        let jobs: Vec<Job> =
            [en_jobs(&data, &v, None).unwrap(), he_jobs(&data, &v, None).unwrap()].into_iter().flatten().collect();
        let due: Vec<&str> = jobs
            .iter()
            .filter(|j| data.join("sounds").join(&j.out).exists() && lock.get(&j.out) != Some(&j.key))
            .map(|j| j.out.as_str())
            .collect();
        assert!(due.is_empty(), "{due:?}");
        assert!(lock.keys().all(|f| data.join("sounds").join(f).exists()));
        eprintln!("adopted {n} of {} clips, {} entries", jobs.len(), lock.len());
    }
}
