//! The radio's phrase engine and the tower's rules (docs/radio.md §1, §2) for `shared/audio/radio.gd`: the
//! phrasetemplates.trx / phraseparticalsdata.trx tables (FUN_004c66a0), a template expanded into its text and clips,
//! Modern IAF's Hebrew subtitles and joined clips, the kidon callsigns, and the tower's zones, hangar and message
//! codes (TowersManager, FUN_00550ed0). GDScript reads the files and the world; this holds the tables and the rules.
//! The math mirrors GDScript's: its `float` is f64, its Vector2 / Vector3 f32.

use std::collections::HashMap;

use crate::comms::Agency;
use crate::ufc::STATIONS;

/// FUN_005bd3c0's formation names (radio.gd KIND_NAMES' values).
pub const KIND_NAMES: [&str; 10] =
    ["Alpha", "Bravo", "Charlie", "Delta", "Echo", "Foxtrot", "Enemy", "Other", "Hotel", "India"];
/// The friendly formation names in callsign order: Kidon 1 to Kidon 8.
pub const KIDONS: [&str; 8] = ["Alpha", "Bravo", "Charlie", "Delta", "Echo", "Foxtrot", "Hotel", "India"];
/// A parallel runway's letter as a particle, its clip and English text, its Hebrew subtitle.
const LETTERS: [(char, &str, &str, &str, &str); 3] = [
    ('L', "RWY_L", "RwyL", "left", "שמאל"),
    ('R', "RWY_R", "RwyR", "right", "ימין"),
    ('C', "RWY_C", "RwyC", "center", "מרכז"),
];

/// Godot's `String.strip_edges()`: every character up to the blank off both ends.
fn strip(s: &str) -> &str {
    s.trim_matches(|c: char| c <= ' ')
}

/// Godot's `String.to_int()` (and `int(String)`): the digits before the first '.', every other character skipped, a
/// '-' before the first digit flipping the sign.
pub fn godot_int(s: &str) -> i64 {
    let to = s.find('.').unwrap_or(s.len());
    let (mut n, mut sign) = (0i64, 1i64);
    for c in s[..to].chars() {
        if let Some(d) = c.to_digit(10) {
            n = n.saturating_mul(10).saturating_add(d as i64);
        } else if c == '-' && n == 0 {
            sign = -sign;
        }
    }
    n * sign
}

/// The first character upper-cased (GDScript `t[0].to_upper() + t.substr(1)`).
fn upper_first(t: &str) -> String {
    let mut c = t.chars();
    match c.next() {
        Some(f) => f.to_uppercase().chain(c).collect(),
        None => String::new(),
    }
}

/// A `%Dn` argument: a whole number, or a runway designator ("25L").
#[derive(Clone, Debug, PartialEq)]
pub enum Arg {
    Int(i64),
    Text(String),
}

/// A phrase: its template, English text, Hebrew text ("" without the Hebrew table), the clips in order, and the
/// subtitle shown in the game's language.
#[derive(Clone, Debug, PartialEq, Default)]
pub struct Phrase {
    pub text: String,
    pub text_he: String,
    pub wavs: Vec<String>,
    pub shown: String,
}

/// The phrase tables.
#[derive(Default)]
pub struct Phrases {
    /// NAME -> its tokens.
    pub templates: HashMap<String, Vec<String>>,
    /// KEY -> [clip, text].
    pub particles: HashMap<String, (String, String)>,
    /// KEY -> its Hebrew subtitle (empty in the original).
    pub particles_he: HashMap<String, String>,
}

/// A callsign particle key: a formation's name and _T / _P / _R ("ALPHA_T"). The keys are upper case.
pub fn is_callsign(key: &str) -> bool {
    match key.rfind('_') {
        Some(cut) if cut > 0 && ["_T", "_P", "_R"].contains(&&key[cut..]) => {
            let name = &key[..cut];
            KIND_NAMES.iter().any(|n| n.to_ascii_uppercase() == name)
        }
        _ => false,
    }
}

impl Phrases {
    /// phrasetemplates.trx: `NAME token…` per line (blanks or tabs between), `;` comments.
    pub fn load_templates(&mut self, text: &str) {
        for line in text.split('\n') {
            let t = strip(line);
            if t.is_empty() || t.starts_with(';') {
                continue;
            }
            let toks: Vec<String> =
                t.split(' ').flat_map(|s| s.split('\t')).filter(|s| !s.is_empty()).map(String::from).collect();
            if let Some((name, rest)) = toks.split_first() {
                self.templates.insert(name.clone(), rest.to_vec());
            }
        }
    }

    /// phraseparticalsdata.trx: `KEY clip text…` per line; then the runway letters where the file has none.
    pub fn load_particles(&mut self, text: &str) {
        for line in text.split('\n') {
            let t = strip(line);
            if t.is_empty() || t.starts_with(';') {
                continue;
            }
            let r = t.replace('\t', " ");
            let cols: Vec<&str> = r.split(' ').filter(|s| !s.is_empty()).collect();
            if cols.len() < 2 {
                continue;
            }
            let text = if cols.len() > 2 { cols[2..].join(" ") } else { String::new() };
            self.particles.insert(cols[0].to_uppercase(), (cols[1].to_string(), text));
        }
        for (_, key, clip, text, _) in LETTERS {
            self.particles.entry(key.to_string()).or_insert_with(|| (clip.to_string(), text.to_string()));
        }
    }

    /// phraseparticles_he.trx: `KEY<tab>text` per line; then the runway letters' Hebrew where the file has none.
    pub fn load_hebrew(&mut self, text: &str) {
        for line in text.split('\n') {
            let cols: Vec<&str> = line.split('\t').collect();
            if cols.len() == 2 && !line.starts_with(';') {
                self.particles_he.insert(cols[0].to_uppercase(), strip(cols[1]).to_string());
            }
        }
        if !self.particles_he.is_empty() {
            for (_, key, _, _, he) in LETTERS {
                self.particles_he.entry(key.to_string()).or_insert_with(|| he.to_string());
            }
        }
    }

    /// Extras "Real Betty": Modern IAF's tower phrases over the original's (its templates and particles win). The
    /// original keeps its own callsign particles, and none of the sim's clips that say one.
    pub fn load_sim(&mut self, templates: &str, particles: &str) {
        self.load_templates(templates);
        let own = self.particles.clone();
        self.load_particles(particles);
        let keys: Vec<String> = self.particles.keys().cloned().collect();
        for k in keys {
            if k.split('+').any(is_callsign) {
                match own.get(&k) {
                    Some(p) => {
                        self.particles.insert(k, p.clone());
                    }
                    None => {
                        self.particles.remove(&k);
                    }
                }
            }
        }
    }

    /// FUN_004c66a0: the template's tokens with %Sn / %Dn from the arguments, each key's clip and text; the text
    /// joins the parts with a blank, except before "," and at the start, where the part's first letter is
    /// upper-cased. A key with no particle is left out. `he`: the subtitle shown in Hebrew (when the Hebrew table
    /// has it); `has_clip`: whether a joined particle's clip exists in the language spoken (joined_wavs).
    pub fn expand(
        &self,
        template: &str,
        strings: &[String],
        ints: &[Arg],
        he: bool,
        has_clip: &mut dyn FnMut(&str) -> bool,
    ) -> Phrase {
        let mut toks: Vec<(String, String)> = vec![];
        for tok in self.templates.get(template).map(|v| v.as_slice()).unwrap_or(&[]) {
            let mut key = tok.clone();
            let mut letter = None;
            if tok.starts_with('%') && tok.chars().count() >= 3 {
                let i = godot_int(&tok.chars().skip(2).collect::<String>()) - 1;
                let kind = tok.chars().nth(1);
                if kind == Some('S') {
                    key = if i >= 0 && (i as usize) < strings.len() {
                        strings[i as usize].clone()
                    } else {
                        String::new()
                    };
                } else if kind == Some('D') {
                    match ints.get(i.max(0) as usize).filter(|_| i >= 0) {
                        Some(Arg::Int(n)) => key = n.to_string(),
                        Some(Arg::Text(s)) => {
                            key = godot_int(s).to_string();
                            letter = s.chars().last().and_then(|c| LETTERS.iter().find(|l| l.0 == c)).map(|l| l.1);
                        }
                        None => key = String::new(),
                    }
                }
            }
            toks.push((tok.clone(), key));
            if let Some(l) = letter {
                toks.push((l.to_string(), l.to_string()));
            }
        }
        let (mut text, mut text_he, mut keys) = (String::new(), String::new(), vec![]);
        for (tok, key) in toks {
            let up = key.to_uppercase();
            let Some(part) = self.particles.get(&up) else { continue };
            let mut t = part.1.clone();
            if !keys.is_empty() && tok != "," {
                text.push(' ');
            } else if !t.is_empty() {
                t = upper_first(&t);
            }
            text += &t;
            if !self.particles_he.is_empty() {
                if !keys.is_empty() && tok != "," {
                    text_he.push(' ');
                }
                text_he += self.particles_he.get(&up).unwrap_or(&part.1);
            }
            keys.push(up);
        }
        let shown = if he && !text_he.is_empty() { text_he.clone() } else { text.clone() };
        Phrase { wavs: self.joined_wavs(&keys, has_clip), text, text_he, shown }
    }

    /// Each key's clip, where the longest run of keys that has a joined particle ("ALPHA_T+,+HOLD_POS") whose clip
    /// exists plays that one clip instead.
    pub fn joined_wavs(&self, keys: &[String], has_clip: &mut dyn FnMut(&str) -> bool) -> Vec<String> {
        let mut wavs = vec![];
        let mut i = 0;
        while i < keys.len() {
            let mut j = keys.len();
            while j > i + 1 {
                if let Some(p) = self.particles.get(&keys[i..j].join("+"))
                    && has_clip(&p.0)
                {
                    break;
                }
                j -= 1;
            }
            wavs.push(self.particles.get(&keys[i..j].join("+")).map(|p| p.0.clone()).unwrap_or_default());
            i = j;
        }
        wavs
    }
}

/// Formation `name`'s callsign "Kidon N" (its place among the friendly names), else the name.
pub fn kidon(name: &str) -> String {
    match KIDONS.iter().position(|k| *k == name) {
        Some(k) => format!("Kidon {}", k + 1),
        None => name.to_string(),
    }
}

/// A callsign on a screen in the game's language: "כידון 1" in Hebrew.
pub fn callsign_text(cs: &str, he: bool) -> String {
    if he { cs.replace("Kidon", "כידון") } else { cs.to_string() }
}

/// The wind's particles: [its speed, its direction in ICAO's 10° steps (360 for north)], or the calm's.
pub fn wind_words(wind: i64, wind_from: i64) -> [String; 2] {
    if wind == 0 {
        return ["WIND_CALM".into(), String::new()];
    }
    let dir = ((wind_from as f64 / 10.0).round() as i64 * 10 - 1).rem_euclid(360) + 1;
    [format!("WI_KNOTS{wind:02}"), format!("WDIR{dir:03}")]
}

// --- the tower (§2) ------------------------------------------------------------------------------------------------

/// The zones of 5bea90: [sphere radius, count] (runway 1500 × 30, lineup 100 × 4).
pub const RUNWAY_ZONE: (f64, i64) = (1500.0, 30);
pub const LINEUP_ZONE: (f64, i64) = (100.0, 4);
const ZONE_FACTOR: f64 = 3.0; // 0x6006b8
const TOWER_RANGE: f64 = 18540.0; // 0x60cb28
const HANGAR_SEARCH: f64 = 1000.0; // 5521c0
const ALIGN_DEG: i64 = 45; // 0x60cb40
const LINEUP_NEAR: f64 = 400.0; // 0x60cb38
const LINEUP_FAR: f64 = 200.0; // 0x60cb3c
const TAXI_SPEED: f64 = 20.0; // 0x60cb30

/// Godot's `wrapf`.
pub fn wrapf(v: f64, min: f64, max: f64) -> f64 {
    let range = max - min;
    if range.abs() < 1e-5 {
        return min;
    }
    let r = v - range * ((v - min) / range).floor();
    if r == max || (r - max).abs() < (1e-5 * r.abs()).max(1e-5) {
        return min;
    }
    r
}

/// A 2-D distance as GDScript's `Vector2(a.x - b.x, a.y - b.y).length()`: the differences in f64, the vector f32.
fn dist2(ax: f32, ay: f32, bx: f32, by: f32) -> f32 {
    let (x, y) = ((ax as f64 - bx as f64) as f32, (ay as f64 - by as f64) as f32);
    (x * x + y * y).sqrt()
}

/// `Vector2(p.x, p.y).distance_to(q)` in f32.
fn dist_to(p: [f32; 2], q: [f32; 2]) -> f32 {
    let (x, y) = (p[0] - q[0], p[1] - q[1]);
    (x * x + y * y).sqrt()
}

/// The first base whose tower is within TOWER_RANGE (2-D) of `p`, −1 none.
pub fn base_at(towers: &[[f32; 3]], p: [f32; 3]) -> i64 {
    towers.iter().position(|t| (dist2(p[0], p[1], t[0], t[1]) as f64) < TOWER_RANGE).map_or(-1, |i| i as i64)
}

/// The runway heading (`hdg`, World scale Real's, else `rwy`) wrapped to (−180, 180] (550850).
pub fn rwy_heading(h: f64) -> f64 {
    let r = h % 360.0;
    if r > 180.0 { r - 360.0 } else { r }
}

/// A zone of 5bea90: `n` spheres of radius `r` 2r apart along the runway (heading `hdg`), centred on `lineup`. An
/// object of radius `ro` at `p` is in it when |p − c|² < (r + ro)² · 3 for a sphere (FUN_0043d020).
pub fn in_zone(hdg: f64, lineup: [f32; 3], zone: (f64, i64), p: [f32; 3], ro: f64) -> bool {
    let (r, n) = zone;
    let h = rwy_heading(hdg).to_radians();
    let fwd = [h.sin() as f32, h.cos() as f32, 0.0f32];
    for j in 0..n {
        let s = ((2 * j + 1) as f64 * r - n as f64 * r) as f32;
        let c = [lineup[0] + fwd[0] * s, lineup[1] + fwd[1] * s, lineup[2] + fwd[2] * s];
        let d = [p[0] - c[0], p[1] - c[1], p[2] - c[2]];
        let d2 = d[0] * d[0] + d[1] * d[1] + d[2] * d[2];
        if (d2 as f64) < (r + ro) * (r + ro) * ZONE_FACTOR {
            return true;
        }
    }
    false
}

/// Lined up within 45° of the runway: the two headings' difference in (−180, 180], not wrapped (FUN_005504e0).
pub fn aligned(hdg: f64, heading: f64) -> bool {
    ((rwy_heading(hdg) - wrapf(heading, -180.0, 180.0)) as i64).abs() <= ALIGN_DEG
}

/// FUN_005521c0: the nearest hangar within 1000 m of `p`, −1 none.
pub fn hangar_near(hangars: &[[f32; 2]], p: [f32; 2]) -> i64 {
    let (mut best, mut dmin) = (-1i64, HANGAR_SEARCH);
    for (i, h) in hangars.iter().enumerate() {
        let d = dist_to(p, *h) as f64;
        if d < dmin {
            best = i as i64;
            dmin = d;
        }
    }
    best
}

/// FUN_0054fef0's message off the hangar (radio.gd _ground): `lined_up` in the lineup zone, `d` the 2-D distance to
/// the lineup point; −1 none.
pub fn ground_code(last: i64, lined_up: bool, d: f64, runway_clear: bool) -> i64 {
    let busy = [10, 6, 8].contains(&last);
    if !lined_up || busy {
        if d < LINEUP_NEAR && d > LINEUP_FAR && !busy {
            if runway_clear {
                return if [1, 4].contains(&last) { -1 } else { 1 };
            }
            if ![3, 4].contains(&last) {
                return 3;
            }
        }
        return -1;
    }
    if last != 4 { 4 } else { -1 }
}

/// FUN_0054fd00 after "proceed to runway" (radio.gd _approach): [the message said (−1 none), the tower's next
/// state (−1 unchanged; 1 GROUND, 2 AIRBORNE), the last message after it].
pub fn approach_code(
    on_ground: bool,
    speed: f64,
    last: i64,
    in_runway: bool,
    runway_clear: bool,
    gear_down: bool,
) -> [i64; 3] {
    if on_ground && speed < TAXI_SPEED && last == 6 {
        return [9, 1, 9];
    }
    if !in_runway {
        return [-1, if last == 6 && !on_ground { 2 } else { -1 }, last];
    }
    let mut code = 8;
    if runway_clear {
        if gear_down {
            return if last != 6 { [6, -1, 6] } else { [-1, -1, last] };
        }
        code = 10;
    }
    [if last != code { code } else { -1 }, -1, code]
}

/// Modern IAF's request `kind` to the tower (radio.gd request): the message code. `engine_on`; `near`: the least
/// distance to the lineup point or the runway's entry; `d`: the distance to the lineup point; `runway_clear`, and
/// `lined_up` in the lineup zone.
pub fn request_code(kind: &str, engine_on: bool, near: f64, d: f64, runway_clear: bool, lined_up: bool) -> i64 {
    match kind {
        "startup" => 12,
        "taxi" if engine_on => 0,
        "lineup" if near < LINEUP_NEAR && runway_clear => 1,
        "takeoff" if lined_up => 4,
        "takeoff" if d < LINEUP_NEAR && d > LINEUP_FAR && runway_clear => 1,
        _ => 3,
    }
}

/// The tower messages (551c20): code -> template; ours 12–18 (Modern IAF).
pub const MSG_TEMPLATES: [(i64, &str); 17] = [
    (0, "ACFT_TAXI_TO_RUNWAY"),
    (1, "ACFT_CLEAR_TO_LINEUP"),
    (3, "ACFT_HOLD_POS"),
    (4, "ACFT_CLEAR_TO_TAKEOFF"),
    (5, "ACFT_PROCEED_TO_RUNWAY"),
    (6, "ACFT_CLEAR_TO_LAND"),
    (8, "ACFT_GO_AROUND_RUNWAY"),
    (9, "ACFT_TAXI_TO_PARK"),
    (10, "ACFT_GEARS_NOT_OPEN"),
    (12, "ACFT_CLEAR_TO_START"),
    (13, "ACFT_INITIAL"),
    (14, "ACFT_REPORT_GEAR"),
    (15, "ACFT_REPORT_FINAL"),
    (16, "ACFT_CLEAR_TOUCH_GO"),
    (17, "ACFT_CLEAR_LOW_APPROACH"),
    (18, "ACFT_TOWER_ROGER"),
    (-1, ""),
];

/// A tower message's template ("" none).
pub fn template_of(code: i64) -> &'static str {
    MSG_TEMPLATES.iter().find(|m| m.0 == code && code >= 0).map_or("", |m| m.1)
}

/// A template's tower message code, −1 none.
pub fn code_of(template: &str) -> i64 {
    MSG_TEMPLATES.iter().find(|m| m.1 == template && !template.is_empty()).map_or(-1, |m| m.0)
}

/// The Ra'am's radios (crate::comms, docs/f15i.md §4.5): who says the line `template` with `args`, and whether it is
/// a guard broadcast. `tower`: the base whose tower speaks (radio.gd's base name, "Ramon" … "Nevatim"), `exchange`
/// true inside a tower's exchange (its message and the answer to it: a wingman's "WNG_ACK" to the tower is on the
/// tower's frequency, to the lead on the flight's). The player's own calls (the pilot's callsign particle `_P` first,
/// PILOT_CALL, the readbacks, the flight's orders) are the side tone; the original game's controller reports
/// (AIRBORNE_PHRASE, LANDED_PHRASE) and the Eitam's are the Eitam's. A line nobody is known for is heard as the
/// player's own (every radio hears it). Guard broadcasts (ours, inferred: guard is the emergency frequency, TO p.
/// 1-116): the Eitam's ballistic missile warning and its all clear, and a tower's go-around order.
pub fn agency(template: &str, args: &[String], tower: &str, exchange: bool) -> (Agency, bool) {
    let t = template;
    let guard = matches!(t, "RAID_BALLISTIC" | "RAID_BALLISTIC_OVER" | "ACFT_GO_AROUND_RUNWAY");
    let own = matches!(t, "PILOT_CALL" | "FLT_CMD" | "ACFT_ROGER" | "WINGMAN_COMMAND" | "KCH2")
        || t.starts_with("RB_")
        || t.starts_with("WSO_")
        || args.first().is_some_and(|a| a.to_ascii_uppercase().ends_with("_P"));
    let towered = || tower_station(tower).map_or(Agency::Own, Agency::Tower);
    let a = if own {
        Agency::Own
    } else if exchange {
        towered()
    } else if t.starts_with("AWX_")
        || t.starts_with("RAID_")
        || t.starts_with("ACFT_FCTRL_")
        || matches!(t, "AIRBORNE_PHRASE" | "LANDED_PHRASE")
    {
        Agency::Eitam
    } else if t.starts_with("TNK_") {
        Agency::Tanker
    } else if t.starts_with("WNG_") || t.starts_with("WINGMAN_") || t == "LEAD_CALL" {
        Agency::Flight
    } else if t.starts_with("ACFT_") {
        towered()
    } else {
        Agency::Own
    };
    (a, guard && a != Agency::Own)
}

/// The TACAN station (crate::ufc::STATIONS index) of a radio.gd base name: "David" is Ramat David's, "TelNof" Tel
/// Nof's (the names without blanks, upper case, the station's ending with the base's).
pub fn tower_station(base: &str) -> Option<usize> {
    let key: String = base.chars().filter(|c| !c.is_whitespace()).collect::<String>().to_ascii_uppercase();
    if key.is_empty() {
        return None;
    }
    STATIONS.iter().position(|s| s.name.replace(' ', "").ends_with(&key))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tables() -> Phrases {
        let mut p = Phrases::default();
        p.load_templates("; c\nACFT_TAXI_TO_RUNWAY %S1 , %S2 taxi to runway %D1\nPASS %S1 passing\tG\n");
        p.load_particles("ALPHA_T alpha.wav alpha\n,\tcomma.wav ,\nMORNING m.wav good morning\nTAXI t.wav taxi\nTO to.wav to\nRUNWAY r.wav runway\n25 25.wav 25\nPASSING p.wav is passing\nG g.wav waypoint\nALPHA_T+,+MORNING j.wav x\n");
        p
    }

    #[test]
    fn expands_a_template() {
        let p = tables();
        let s = |v: &[&str]| v.iter().map(|x| x.to_string()).collect::<Vec<_>>();
        let r = p.expand(
            "ACFT_TAXI_TO_RUNWAY",
            &s(&["Alpha_t", "MORNING"]),
            &[Arg::Text("25L".into())],
            false,
            &mut |_| false,
        );
        assert_eq!(r.text, "Alpha, good morning taxi to runway 25 left");
        assert_eq!(r.wavs[..2], ["alpha.wav", "comma.wav"]);
        assert_eq!(r.wavs.last().unwrap(), "RwyL");
        let r = p.expand("ACFT_TAXI_TO_RUNWAY", &s(&["Alpha_t", "MORNING"]), &[Arg::Int(25)], false, &mut |_| true);
        assert_eq!(r.wavs[0], "j.wav");
        assert_eq!(p.expand("PASS", &s(&["ALPHA_T"]), &[], false, &mut |_| true).text, "Alpha is passing waypoint");
        assert_eq!(p.expand("NONE", &[], &[], false, &mut |_| true), Phrase::default());
    }

    #[test]
    fn hebrew_and_callsigns() {
        let mut p = tables();
        p.load_hebrew("ALPHA_T\tאלפא \r\n;x\ty\n");
        assert_eq!(p.particles_he["ALPHA_T"], "אלפא");
        assert_eq!(p.particles_he["RWY_R"], "ימין");
        let r = p.expand("PASS", &["ALPHA_T".into()], &[], true, &mut |_| true);
        assert_eq!(r.shown, "אלפא is passing waypoint");
        assert!(is_callsign("ALPHA_T") && is_callsign("HOTEL_P") && !is_callsign("KIDON1_T") && !is_callsign("_T"));
        assert_eq!(kidon("India"), "Kidon 8");
        assert_eq!(kidon("Enemy"), "Enemy");
        assert_eq!(callsign_text("Kidon 1-2", true), "כידון 1-2");
        p.load_sim("", "ALPHA_T kidon.wav kidon one\nNEW n.wav new\nBRAVO_T+X b.wav b\n");
        assert_eq!(p.particles["ALPHA_T"].0, "alpha.wav");
        assert!(p.particles.contains_key("NEW") && !p.particles.contains_key("BRAVO_T+X"));
    }

    #[test]
    fn godot_numbers() {
        assert_eq!(godot_int("25L"), 25);
        assert_eq!(godot_int("09R"), 9);
        assert_eq!(godot_int("1.5"), 1);
        assert_eq!(godot_int("-3"), -3);
        assert_eq!(wind_words(10, 270), ["WI_KNOTS10", "WDIR270"]);
        assert_eq!(wind_words(5, 3), ["WI_KNOTS05", "WDIR360"]);
        assert_eq!(wind_words(0, 90)[0], "WIND_CALM");
        assert_eq!(wrapf(180.0, -180.0, 180.0), -180.0);
        assert_eq!(wrapf(190.0, -180.0, 180.0), -170.0);
    }

    #[test]
    fn tower_rules() {
        assert_eq!(base_at(&[[0.0, 30000.0, 0.0], [100.0, 0.0, 0.0]], [0.0, 0.0, 0.0]), 1);
        assert_eq!(hangar_near(&[[0.0, 900.0], [0.0, 50.0]], [0.0, 0.0]), 1);
        assert_eq!(hangar_near(&[[0.0, 1200.0]], [0.0, 0.0]), -1);
        assert!(in_zone(0.0, [0.0, 0.0, 0.0], LINEUP_ZONE, [0.0, 150.0, 0.0], 5.0));
        assert!(!in_zone(0.0, [0.0, 0.0, 0.0], LINEUP_ZONE, [500.0, 0.0, 0.0], 5.0));
        assert_eq!(rwy_heading(270.0), -90.0);
        assert!(aligned(270.0, 300.0) && !aligned(90.0, 300.0));
        assert_eq!(ground_code(11, false, 300.0, true), 1);
        assert_eq!(ground_code(1, false, 300.0, false), 3);
        assert_eq!(ground_code(11, true, 0.0, true), 4);
        assert_eq!(ground_code(6, true, 300.0, true), -1);
        assert_eq!(approach_code(true, 5.0, 6, false, true, true), [9, 1, 9]);
        assert_eq!(approach_code(false, 90.0, 6, false, true, true), [-1, 2, 6]);
        assert_eq!(approach_code(false, 90.0, 5, true, true, true), [6, -1, 6]);
        assert_eq!(approach_code(false, 90.0, 5, true, true, false), [10, -1, 10]);
        assert_eq!(approach_code(false, 90.0, 8, true, false, true), [-1, -1, 8]);
        assert_eq!(request_code("taxi", false, 0.0, 0.0, true, true), 3);
        assert_eq!(request_code("takeoff", true, 0.0, 300.0, true, false), 1);
        assert_eq!(template_of(6), "ACFT_CLEAR_TO_LAND");
        assert_eq!(code_of("ACFT_TOWER_ROGER"), 18);
        assert_eq!(code_of("X"), -1);
    }

    #[test]
    fn every_sim_line_has_its_speaker() {
        // Modern IAF's templates (voices.json): each one the player's own by name, or someone's on a frequency.
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../../modern-iaf/data/sounds/voices.json");
        let v: serde_json::Value = serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
        let cs = vec!["ALPHA_T".to_string()];
        for t in v["templates"].as_object().unwrap().keys() {
            let own_by_name = ["PILOT_CALL", "FLT_CMD", "ACFT_ROGER"].contains(&t.as_str())
                || t.starts_with("RB_")
                || t.starts_with("WSO_");
            let (a, _) = agency(t, &cs, "Hatzerim", false);
            assert_eq!(a == Agency::Own, own_by_name, "{t}: {a:?}");
        }
    }

    /// The pilot's "Kidon 1, airborne": the callsign, a breath, the word, never one clip that runs them together.
    #[test]
    fn airborne_is_said_after_a_pause() {
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../../modern-iaf/data/sounds/voices.json");
        let v: serde_json::Value = serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
        let mut p = Phrases::default();
        p.load_templates(&format!("RAID_AIRBORNE {}", v["templates"]["RAID_AIRBORNE"].as_str().unwrap()));
        for (k, x) in v["particles"].as_object().unwrap() {
            p.load_particles(&format!("{k} {} {}", x["file"].as_str().unwrap(), x["text"].as_str().unwrap()));
        }
        let r = p.expand("RAID_AIRBORNE", &["Alpha_P".into()], &[], false, &mut |_| true);
        assert_eq!(r.text, "Kidon 1, airborne");
        assert_eq!(r.wavs, ["plt_kidon1.ogg", "twr_pause.ogg", "plt_raid_airborne.ogg"]);
    }

    #[test]
    fn speakers_and_guard() {
        let s = |v: &[&str]| v.iter().map(|x| x.to_string()).collect::<Vec<_>>();
        assert_eq!(agency("ACFT_CLEAR_TO_START", &s(&["Alpha_t"]), "Hatzerim", false), (Agency::Tower(2), false));
        assert_eq!(agency("ACFT_GO_AROUND_RUNWAY", &s(&["Alpha_t"]), "David", false), (Agency::Tower(3), true));
        assert_eq!(agency("WNG_ACK", &s(&["WNG_2"]), "TelNof", true), (Agency::Tower(4), false), "to the tower");
        assert_eq!(agency("WNG_ACK", &s(&["WNG_2"]), "TelNof", false).0, Agency::Flight, "to the lead");
        assert_eq!(agency("WNG_CALL", &s(&["Alpha_P", "FOX2"]), "", false).0, Agency::Own, "the player's call");
        assert_eq!(agency("WNG_CALL", &s(&["AGR_RED1", "FOX2"]), "", false).0, Agency::Flight);
        assert_eq!(agency("RAID_AIRBORNE", &s(&["Alpha_P"]), "", false).0, Agency::Own);
        assert_eq!(agency("RAID_BALLISTIC", &[], "", false), (Agency::Eitam, true));
        assert_eq!(agency("TNK_CALL", &s(&["TNK_KIDON1", "TNK_CONTACT"]), "", false).0, Agency::Tanker);
        assert_eq!(agency("ACFT_FCTRL_SHORT", &s(&["ALPHALEADER"]), "Ramon", false).0, Agency::Eitam);
        assert_eq!(agency("ACFT_HOLD_POS", &s(&["Alpha_t"]), "Nowhere", false).0, Agency::Own, "no station");
        assert_eq!(tower_station("Nevatim"), Some(1));
        assert_eq!(tower_station("Ramon"), Some(0));
    }
}
