//! The F-15I Ra'am's radios (TO 1F-15E-1 pp. 1-115 to 1-121: the UHF communications system, guard, the KY-58 secure
//! speech system and Have Quick; docs/f15i.md §4.5): who is on which frequency, what each UHF radio makes of a line
//! (heard in the clear, as the cipher's noise, garbled, or not at all), whether the player's call reaches the one it
//! is meant for, and the volumes of the UFC's and the intercom panel's knobs. The UFC's pages set this state
//! (`ufc/f15.rs`); `radio.gd` asks it for every line (`IafUfc.hear` / `IafUfc.reach`). Both F-15s; every other jet
//! hears every call.
//!
//! What is ours (inferred: the IAF's frequencies and nets are not public): the presets' owners ([`Agency::preset`]),
//! which nets are secure and hop ([`Agency::secure`]), that the Eitam's also works in the clear
//! ([`Agency::takes_clear`]), the nets' key variable ([`NET_FILL`]), that a guard broadcast is also said on the
//! caller's own frequency, and that the towers and the Eitam monitor guard.

use crate::ufc::{Radio, STATIONS, UHF_PRESETS};

/// The guard frequency (TO p. 1-116: G REC, the emergency frequency), kHz.
pub const GUARD_KHZ: u32 = 243_000;
/// The presets of the Eitam, the tanker and the flight's own (intra-flight) frequency; 1–5 are the towers in
/// [`STATIONS`]' order (ours, inferred).
pub const EITAM_PRESET: u8 = 6;
pub const TANKER_PRESET: u8 = 7;
pub const FLIGHT_PRESET: u8 = 8;
/// The fill (key variable) the secure nets use: a KY-58 on another fill hears their lines as the cipher's noise
/// (ours, inferred; TO p. 1-120: fill variables 1 to 6).
pub const NET_FILL: u8 = 1;
/// The voice warning silence pushbutton silences the voice warnings and tones this long (TO p. 1-116: one minute).
pub const SILENCE_S: f64 = 60.0;
/// One click of a volume or brightness knob.
pub const KNOB_STEP: f64 = 0.1;

/// Who says a radio line: the player's own call (heard as the side tone), a base's tower (a [`STATIONS`] index), the
/// Eitam (the AWACS and the radio controller's reports), the tanker, or the flight (the wingmen and an AI lead).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Agency {
    Own,
    Tower(usize),
    Eitam,
    Tanker,
    Flight,
}

impl Agency {
    /// The preset channel its frequency is stored on, None for the player's own.
    pub fn preset(self) -> Option<u8> {
        match self {
            Agency::Own => None,
            Agency::Tower(i) => u8::try_from(i + 1).ok(),
            Agency::Eitam => Some(EITAM_PRESET),
            Agency::Tanker => Some(TANKER_PRESET),
            Agency::Flight => Some(FLIGHT_PRESET),
        }
    }

    /// Its frequency (kHz): its preset's in [`UHF_PRESETS`].
    pub fn khz(self) -> Option<u32> {
        self.preset().and_then(|p| UHF_PRESETS.get(usize::from(p) - 1).copied())
    }

    /// The one on frequency `khz`, if any.
    pub fn by_khz(khz: u32) -> Option<Agency> {
        let all = (0..STATIONS.len()).map(Agency::Tower).chain([Agency::Eitam, Agency::Tanker, Agency::Flight]);
        all.into_iter().find(|a| a.khz() == Some(khz))
    }

    /// A secure net, ciphered by the KY-58, that also runs Have Quick: the Eitam's, the tanker's and the flight's
    /// (ours, inferred: the tactical nets); the towers speak in the clear.
    pub fn secure(self) -> bool {
        matches!(self, Agency::Eitam | Agency::Tanker | Agency::Flight)
    }

    /// A secure net that also works in the clear: the Eitam answers in the mode of the radio that calls it or is tuned
    /// to it, clear on a clear radio, ciphered on a ciphered one (ours, inferred: a control agency's net).
    pub fn takes_clear(self) -> bool {
        self == Agency::Eitam
    }

    /// Monitors guard: hears a call made on guard (ours, inferred: the controllers).
    pub fn on_guard(self) -> bool {
        matches!(self, Agency::Tower(_) | Agency::Eitam)
    }

    /// GDScript's number: -1 the player's own, 0–4 a tower, 10 the Eitam, 11 the tanker, 12 the flight.
    pub fn code(self) -> i64 {
        match self {
            Agency::Own => -1,
            Agency::Tower(i) => i as i64,
            Agency::Eitam => 10,
            Agency::Tanker => 11,
            Agency::Flight => 12,
        }
    }

    pub fn from_code(c: i64) -> Option<Agency> {
        Some(match c {
            -1 => Agency::Own,
            0..=4 => Agency::Tower(c as usize),
            10 => Agency::Eitam,
            11 => Agency::Tanker,
            12 => Agency::Flight,
            _ => return None,
        })
    }
}

/// One UHF radio's own settings beyond its channel (`Radio`, the UFC's).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Uhf {
    /// On (its submenu's PB1: the colon by U1 / U2, the asterisk on rows 5 and 6; TO p. 1-117).
    pub on: bool,
    /// The guard receiver (SHF then GREC: the G after its manual frequency, TO p. 1-117).
    pub grec: bool,
    /// The channel knob at G: the radio on guard, to transmit on it (TO p. 1-117).
    pub guard_ch: bool,
    /// Have Quick: the anti-jam mode (AJ), wide or narrow band (WB / NB), a valid time of day (TOD), a word of the day
    /// loaded (WOD, by its date code 301.000–331.000 for the multiple word of day, MWOD; TO pp. 1-120 to 1-121).
    pub aj: bool,
    pub wide: bool,
    pub tod: bool,
    pub wod: Option<u8>,
    /// Its volume, the UFC's R1 / R2 knob: 0–1, 1 the game's level.
    pub vol: f64,
}

impl Default for Uhf {
    fn default() -> Self {
        // The word of the day is loaded before flight (TO p. 1-120: "normally entered prior to flight"); the time of
        // day comes with the first TOD signal heard after the radio is on.
        Uhf { on: true, grec: false, guard_ch: false, aj: false, wide: true, tod: false, wod: Some(0), vol: 1.0 }
    }
}

/// The KY-58 (TO p. 1-120, fig. 1-42): OPR or RV (the colon: operating), CIPHER or PLAIN, BB or DP, DELAY, the fill
/// variable (1–6), the one radio it serves (0 UHF 1, 1 UHF 2), and the intercom panel's cipher text selector
/// (`only`: ONLY, a ciphered radio hears no clear text; NORM both).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Ky58 {
    /// 0 off, 1 OPR, 2 RV.
    pub mode: u8,
    pub cipher: bool,
    pub baseband: bool,
    pub delay: bool,
    pub fill: u8,
    pub radio: usize,
    pub only: bool,
}

impl Default for Ky58 {
    fn default() -> Self {
        // On UHF 2, ciphered: the jet starts with UHF 2 on the flight's secure net (inferred).
        Ky58 { mode: 1, cipher: true, baseband: false, delay: false, fill: NET_FILL, radio: 1, only: false }
    }
}

/// What a radio makes of a line.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Sound {
    /// The words.
    Clear,
    /// A ciphered line on a radio in the clear (or on another fill): the cipher's noise (TO p. 1-120).
    Cipher,
    /// Not readable: anti-jam without a valid time or word of the day, a net that does not hop, or the enemy's
    /// jamming without anti-jam (TO p. 1-120).
    Garbled,
}

/// A line heard: on radio `radio` (0 UHF 1, 1 UHF 2), as `sound`.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Heard {
    pub radio: usize,
    pub sound: Sound,
}

/// Why the player's call does not reach the one it is meant for, on radio `0` (0 UHF 1, 1 UHF 2).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Refusal {
    /// The radio is off.
    Off(usize),
    /// Not on its frequency: its preset is the second number.
    Tune(usize, u8),
    /// Ciphered, to a net in the clear.
    Plain(usize),
    /// In the clear, to a net that is only ciphered.
    Secure(usize),
    /// Garbled: anti-jam without a valid time or word of the day or on a net that does not hop, or jammed.
    Garbled(usize),
    /// On another fill than the net's.
    Fill(usize),
}

/// The radios' state: both UHF radios, the KY-58, the transmitting radio (the throttle's microphone switch: forward
/// UHF 1, aft UHF 2; TO p. 1-116) and BOTH TX (MENU 2 PB7), the enemy's comms jamming, the volumes and the voice
/// warnings' silence.
#[derive(Clone, Debug, PartialEq)]
pub struct Comms {
    pub uhf: [Uhf; 2],
    pub ky: Ky58,
    pub tx: usize,
    pub both_tx: bool,
    /// The enemy jams the radios: a radio not in anti-jam hears garbled lines (ours, inferred, off unless a mission's
    /// data sets it: it waits on the user's yes).
    pub jam: bool,
    /// The intercom panel's MIC switch: 0 OFF, 1 ON, 2 RAD ORIDE (the F-15I's, TO 1F-15E-1 p. 1-118).
    pub mic: u8,
    /// The UFC's R3 (the JTIDS voice: the TO's provisions only, no sound in the sim) and R4 (a spare, TO p. 1-117),
    /// the UFC's brightness (BRT), and the intercom panel's knobs: ICS (the WSO's and the instructor's voices), WPN
    /// (the missiles' tones), TACAN and ILS (the identifier tones, which the sim's beacons do not send); 0–1.
    pub r3: f64,
    pub r4: f64,
    pub brt: f64,
    pub ics: f64,
    pub wpn: f64,
    pub tacan: f64,
    pub ils: f64,
    /// The voice warnings and tones silenced until this time of day (s; the VW silence pushbutton).
    pub silence_until: f64,
}

/// MIC at RAD ORIDE, and what it leaves of the radio.
const RAD_ORIDE: u8 = 2;
const ORIDE_GAIN: f64 = 0.25;

impl Default for Comms {
    fn default() -> Self {
        let mut uhf = [Uhf::default(); 2];
        uhf[1].grec = true; // the guard receiver with UHF 2, as fig. 1-40's (inferred)
        Comms {
            uhf,
            ky: Ky58::default(),
            tx: 0,
            both_tx: false,
            jam: false,
            mic: 1,
            r3: 1.0,
            r4: 1.0,
            brt: 1.0,
            ics: 1.0,
            wpn: 1.0,
            tacan: 1.0,
            ils: 1.0,
            silence_until: f64::NEG_INFINITY,
        }
    }
}

impl Comms {
    /// How loud radio `k` is heard: its volume, attenuated under RAD ORIDE in favour of the intercom (how far: inferred).
    /// The voice warnings and tones are not the radio's (TO 1F-15E-1 p. 1-118).
    pub fn radio_gain(&self, k: usize) -> f64 {
        self.uhf[k.min(1)].vol * if self.mic == RAD_ORIDE { ORIDE_GAIN } else { 1.0 }
    }

    /// Radio `k`'s frequency: guard with its knob at G, else its channel's (`presets` the jet's own preset table).
    pub fn khz(&self, k: usize, r: Radio, presets: &[u32; 20]) -> u32 {
        if self.uhf[k].guard_ch { GUARD_KHZ } else { r.khz(presets) }
    }

    /// Radio `k` ciphered by the KY-58.
    pub fn ciphered(&self, k: usize) -> bool {
        self.ky.mode > 0 && self.ky.cipher && self.ky.radio == k
    }

    /// Radio `k` reads `a`'s net through Have Quick: in anti-jam, a net that hops, a valid time and a word of the day;
    /// not in anti-jam, unless the enemy jams.
    fn hops(&self, k: usize, a: Agency) -> bool {
        let u = self.uhf[k];
        if u.aj { a.secure() && u.tod && u.wod.is_some() } else { !self.jam }
    }

    /// What radio `k`, on `a`'s frequency, makes of its line.
    fn sound_on(&self, k: usize, a: Agency) -> Option<Sound> {
        if !self.hops(k, a) {
            return Some(Sound::Garbled);
        }
        match (a.secure(), self.ciphered(k)) {
            (true, true) if self.ky.fill == NET_FILL => Some(Sound::Clear),
            (true, false) if a.takes_clear() => Some(Sound::Clear),
            (true, _) => Some(Sound::Cipher),
            // TO p. 1-119: ONLY, a ciphered radio receives no clear text.
            (false, true) if self.ky.only => None,
            (false, _) => Some(Sound::Clear),
        }
    }

    /// What the radios make of `a`'s line (`khz`: each radio's frequency; `guard`: a guard broadcast, also said on
    /// `a`'s own frequency): the radio that hears it best (the words over noise), None when neither hears it. The
    /// player's own call is the side tone, on the transmitting radio.
    pub fn hear(&self, khz: [u32; 2], a: Agency, guard: bool) -> Option<Heard> {
        if a == Agency::Own {
            return Some(Heard { radio: self.tx, sound: Sound::Clear });
        }
        let mut best: Option<Heard> = None;
        for k in 0..2 {
            let u = self.uhf[k];
            if !u.on {
                continue;
            }
            let own = if a.khz() == Some(khz[k]) { self.sound_on(k, a) } else { None };
            // The guard receiver (or the knob at G) hears a guard broadcast in the clear, unless jammed (guard does
            // not hop; ours, inferred).
            let on_guard = (guard && (u.grec || khz[k] == GUARD_KHZ)).then_some(if self.jam && !u.aj {
                Sound::Garbled
            } else {
                Sound::Clear
            });
            let s = match (own, on_guard) {
                (Some(Sound::Clear), _) | (_, Some(Sound::Clear)) => Some(Sound::Clear),
                (a, b) => a.or(b),
            };
            if let Some(sound) = s {
                let better = best.is_none_or(|b| b.sound != Sound::Clear && sound == Sound::Clear);
                if better {
                    best = Some(Heard { radio: k, sound });
                }
            }
        }
        best
    }

    /// The radios the player transmits on: the microphone switch's, or both with BOTH TX.
    pub fn transmitting(&self) -> Vec<usize> {
        if self.both_tx { vec![0, 1] } else { vec![self.tx] }
    }

    /// Whether the player's call reaches `a` (`khz` each radio's frequency): Ok(the radio it goes on), else the
    /// transmitting radio's reason. On guard it reaches those that monitor guard, in the clear.
    pub fn reach(&self, khz: [u32; 2], a: Agency) -> Result<usize, Refusal> {
        let mut why = None;
        for k in self.transmitting() {
            let r = self.reach_on(k, khz[k], a);
            match r {
                Ok(k) => return Ok(k),
                Err(e) => {
                    why.get_or_insert(e);
                }
            }
        }
        Err(why.unwrap_or(Refusal::Off(self.tx)))
    }

    fn reach_on(&self, k: usize, khz: u32, a: Agency) -> Result<usize, Refusal> {
        if a == Agency::Own {
            return Ok(k);
        }
        if !self.uhf[k].on {
            return Err(Refusal::Off(k));
        }
        let guard = khz == GUARD_KHZ && a.on_guard();
        if a.khz() != Some(khz) && !guard {
            return Err(Refusal::Tune(k, a.preset().unwrap_or(0)));
        }
        let secure = a.secure() && !guard;
        if guard {
            if self.jam && !self.uhf[k].aj {
                return Err(Refusal::Garbled(k));
            }
        } else if !self.hops(k, a) {
            return Err(Refusal::Garbled(k));
        }
        match (self.ciphered(k), secure) {
            (true, false) => Err(Refusal::Plain(k)),
            (true, true) if self.ky.fill != NET_FILL => Err(Refusal::Fill(k)),
            (false, true) if !a.takes_clear() => Err(Refusal::Secure(k)),
            _ => Ok(k),
        }
    }

    /// The time of day for radio `k` (its TOD button; TO p. 1-121: the radio takes the first TOD signal it hears, from
    /// the net's control station or another station in the net): received when it is on a net that hops (`khz` its
    /// frequency) and nothing garbles it. True when received.
    pub fn take_tod(&mut self, k: usize, khz: u32) -> bool {
        let net = Agency::by_khz(khz).filter(|a| a.secure());
        let got = self.uhf[k].on && net.is_some() && !self.jam;
        if got {
            self.uhf[k].tod = true;
        }
        got
    }

    /// The voice warnings and tones silenced at `tod` (s of the day).
    pub fn silenced(&self, tod: f64) -> bool {
        tod < self.silence_until
    }

    /// A knob's level by name (the bridge's): uhf1, uhf2, r3, r4, brt, ics, wpn, tacan, ils.
    pub fn level_mut(&mut self, name: &str) -> Option<&mut f64> {
        Some(match name {
            "uhf1" => &mut self.uhf[0].vol,
            "uhf2" => &mut self.uhf[1].vol,
            "r3" => &mut self.r3,
            "r4" => &mut self.r4,
            "brt" => &mut self.brt,
            "ics" => &mut self.ics,
            "wpn" => &mut self.wpn,
            "tacan" => &mut self.tacan,
            "ils" => &mut self.ils,
            _ => return None,
        })
    }

    /// Steps knob `name` one click `d` (±1).
    pub fn turn(&mut self, name: &str, d: f64) {
        if let Some(v) = self.level_mut(name) {
            *v = ((*v + d * KNOB_STEP) * 10.0).round().clamp(0.0, 10.0) / 10.0;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tuned(a: Agency, b: Agency) -> [u32; 2] {
        [a.khz().unwrap(), b.khz().unwrap()]
    }

    #[test]
    fn rad_oride_turns_the_radios_down() {
        let mut c = Comms::default();
        let on = c.radio_gain(0);
        c.mic = 0;
        assert_eq!(c.radio_gain(0), on, "OFF: the crew's own microphone only");
        c.mic = 2;
        assert!(c.radio_gain(0) < 0.5 * on && c.radio_gain(1) > 0.0);
        assert_eq!(c.ics, 1.0, "the intercom stays");
    }

    #[test]
    fn heard_on_the_tuned_radio_only() {
        let c = Comms::default();
        let khz = tuned(Agency::Tower(2), Agency::Eitam);
        assert_eq!(c.hear(khz, Agency::Tower(2), false), Some(Heard { radio: 0, sound: Sound::Clear }));
        assert_eq!(c.hear(khz, Agency::Eitam, false), Some(Heard { radio: 1, sound: Sound::Clear }), "KY-58 on U2");
        assert_eq!(c.hear(khz, Agency::Tower(0), false), None, "another tower");
        assert_eq!(c.hear(khz, Agency::Tanker, false), None);
        assert_eq!(c.hear(khz, Agency::Own, false).unwrap().radio, 0, "the side tone");
        let mut off = c.clone();
        off.uhf[0].on = false;
        assert_eq!(off.hear(khz, Agency::Tower(2), false), None, "the radio off");
    }

    #[test]
    fn the_cipher_and_the_clear() {
        let mut c = Comms::default();
        // The Eitam on UHF 1, in the clear as the briefings set it: it answers in the clear.
        let khz = tuned(Agency::Eitam, Agency::Tower(0));
        assert_eq!(c.reach(khz, Agency::Eitam), Ok(0));
        assert_eq!(c.hear(khz, Agency::Eitam, false), Some(Heard { radio: 0, sound: Sound::Clear }));
        // The tanker and the flight only ciphered: noise on a radio in the clear, and a call there refused.
        for a in [Agency::Tanker, Agency::Flight] {
            let khz = tuned(a, Agency::Tower(0));
            assert_eq!(c.hear(khz, a, false).unwrap().sound, Sound::Cipher, "{a:?}");
            assert_eq!(c.reach(khz, a), Err(Refusal::Secure(0)), "{a:?}");
            // On UHF 2, the KY-58's radio at the start, as the briefings set them: both ways.
            let khz = tuned(Agency::Tower(0), a);
            c.tx = 1;
            assert_eq!(c.reach(khz, a), Ok(1), "{a:?}");
            assert_eq!(c.hear(khz, a, false), Some(Heard { radio: 1, sound: Sound::Clear }), "{a:?}");
            c.tx = 0;
        }
        c.ky.radio = 0;
        assert_eq!(c.hear(khz, Agency::Eitam, false).unwrap().sound, Sound::Clear);
        c.ky.fill = 2;
        assert_eq!(c.hear(khz, Agency::Eitam, false).unwrap().sound, Sound::Cipher, "another fill");
        // A clear tower on the ciphered radio: heard at NORM, not at ONLY.
        let khz = tuned(Agency::Tower(1), Agency::Eitam);
        assert_eq!(c.hear(khz, Agency::Tower(1), false).unwrap().sound, Sound::Clear);
        c.ky.only = true;
        assert_eq!(c.hear(khz, Agency::Tower(1), false), None);
    }

    #[test]
    fn guard_broadcasts() {
        let mut c = Comms::default();
        let khz = tuned(Agency::Tower(0), Agency::Tanker);
        assert_eq!(c.hear(khz, Agency::Eitam, true), Some(Heard { radio: 1, sound: Sound::Clear }), "G REC on U2");
        assert_eq!(c.hear(khz, Agency::Eitam, false), None, "not a guard call");
        c.uhf[1].grec = false;
        assert_eq!(c.hear(khz, Agency::Eitam, true), None);
        c.uhf[0].guard_ch = true;
        let khz = [GUARD_KHZ, khz[1]];
        assert_eq!(c.hear(khz, Agency::Eitam, true).unwrap().radio, 0, "the knob at G");
        assert_eq!(c.reach(khz, Agency::Tower(3)), Ok(0), "a call on guard reaches a tower");
        assert_eq!(c.reach(khz, Agency::Flight), Err(Refusal::Tune(0, FLIGHT_PRESET)));
    }

    #[test]
    fn transmitting_and_refusals() {
        let mut c = Comms::default();
        let khz = tuned(Agency::Tower(2), Agency::Tanker);
        assert_eq!(c.reach(khz, Agency::Tower(2)), Ok(0));
        assert_eq!(c.reach(khz, Agency::Tanker), Err(Refusal::Tune(0, TANKER_PRESET)), "UHF 1 transmits");
        c.tx = 1;
        assert_eq!(c.reach(khz, Agency::Tanker), Ok(1));
        assert_eq!(c.reach(khz, Agency::Tower(2)), Err(Refusal::Tune(1, 3)));
        c.both_tx = true;
        assert_eq!(c.reach(khz, Agency::Tower(2)), Ok(0), "BOTH TX");
        c.both_tx = false;
        let khz = tuned(Agency::Tower(2), Agency::Tower(2));
        assert_eq!(c.reach(khz, Agency::Tower(2)), Err(Refusal::Plain(1)), "ciphered to the tower");
        c.uhf[1].on = false;
        assert_eq!(c.reach(khz, Agency::Tower(2)), Err(Refusal::Off(1)));
    }

    #[test]
    fn have_quick_and_jamming() {
        let mut c = Comms::default();
        let khz = tuned(Agency::Tower(0), Agency::Eitam);
        c.uhf[1].aj = true;
        assert_eq!(c.hear(khz, Agency::Eitam, false).unwrap().sound, Sound::Garbled, "no time of day");
        c.tx = 1;
        assert_eq!(c.reach(khz, Agency::Eitam), Err(Refusal::Garbled(1)));
        assert!(c.take_tod(1, khz[1]));
        assert_eq!(c.hear(khz, Agency::Eitam, false).unwrap().sound, Sound::Clear);
        assert_eq!(c.reach(khz, Agency::Eitam), Ok(1));
        assert!(!c.take_tod(0, khz[0]), "a tower's net does not hop");
        c.jam = true;
        assert_eq!(c.hear(khz, Agency::Tower(0), false).unwrap().sound, Sound::Garbled, "jammed in the clear");
        assert_eq!(c.hear(khz, Agency::Eitam, false).unwrap().sound, Sound::Clear, "anti-jam defeats it");
        c.uhf[1].wod = None;
        assert_eq!(c.hear(khz, Agency::Eitam, false).unwrap().sound, Sound::Garbled, "no word of day");
    }

    #[test]
    fn knobs_step_and_stop() {
        let mut c = Comms::default();
        c.turn("uhf1", -1.0);
        assert!((c.uhf[0].vol - 0.9).abs() < 1e-9);
        for _ in 0..20 {
            c.turn("brt", -1.0);
        }
        assert_eq!(c.brt, 0.0);
        c.turn("brt", 1.0);
        assert!((c.brt - 0.1).abs() < 1e-9);
        assert_eq!(Agency::by_khz(UHF_PRESETS[7]), Some(Agency::Flight));
        for a in [Agency::Own, Agency::Tower(4), Agency::Eitam, Agency::Tanker, Agency::Flight] {
            assert_eq!(Agency::from_code(a.code()), Some(a));
        }
    }
}
