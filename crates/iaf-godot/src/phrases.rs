//! `IafPhrases`: the radio's phrase tables and the tower's rules (`iaf_avionics::phrases`, docs/radio.md §1, §2)
//! for `shared/audio/radio.gd`, which reads the files, the world and the sound table.

use godot::prelude::*;
use iaf_avionics::phrases::{self, Arg, Phrases};

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafPhrases {
    p: Phrases,
}

fn strings(a: &VarArray) -> Vec<String> {
    a.iter_shared().map(|v| v.stringify().to_string()).collect()
}

/// A `%Dn` argument: a runway designator stays text, a number is whole (GDScript `int()`).
fn args(a: &VarArray) -> Vec<Arg> {
    a.iter_shared()
        .map(|v| match v.get_type() {
            VariantType::STRING | VariantType::STRING_NAME => Arg::Text(v.stringify().to_string()),
            VariantType::FLOAT => Arg::Int(v.to::<f64>() as i64),
            VariantType::BOOL => Arg::Int(v.to::<bool>() as i64),
            _ => Arg::Int(v.try_to::<i64>().unwrap_or(0)),
        })
        .collect()
}

fn p3(v: Vector3) -> [f32; 3] {
    [v.x, v.y, v.z]
}

#[godot_api]
impl IafPhrases {
    /// phrasetemplates.trx's text.
    #[func]
    fn load_templates(&mut self, text: GString) {
        self.p.load_templates(&text.to_string());
    }

    /// phraseparticalsdata.trx's text.
    #[func]
    fn load_particles(&mut self, text: GString) {
        self.p.load_particles(&text.to_string());
    }

    /// phraseparticles_he.trx's text (the Hebrew subtitles).
    #[func]
    fn load_hebrew(&mut self, text: GString) {
        self.p.load_hebrew(&text.to_string());
    }

    /// Extras "Real Betty": the sim's templates and particles over the original's.
    #[func]
    fn load_sim(&mut self, templates: GString, particles: GString) {
        self.p.load_sim(&templates.to_string(), &particles.to_string());
    }

    #[func]
    fn has_template(&self, name: GString) -> bool {
        self.p.templates.contains_key(&name.to_string())
    }

    /// Particle `key`'s [clip, text], ["", ""] when none.
    #[func]
    fn particle(&self, key: GString) -> PackedStringArray {
        let p = self.p.particles.get(&key.to_string()).cloned().unwrap_or_default();
        [p.0, p.1].iter().map(|x| GString::from(x.as_str())).collect()
    }

    /// The particles without a Hebrew subtitle (keys, sorted).
    #[func]
    fn missing_hebrew(&self) -> PackedStringArray {
        let mut k: Vec<&String> = self.p.particles.keys().filter(|k| !self.p.particles_he.contains_key(*k)).collect();
        k.sort();
        k.iter().map(|x| GString::from(x.as_str())).collect()
    }

    /// The tables loaded have the Hebrew subtitles.
    #[func]
    fn has_hebrew(&self) -> bool {
        !self.p.particles_he.is_empty()
    }

    /// Template `template` expanded: {template, text, text_he, wavs, shown}; `he` the subtitle in Hebrew;
    /// `has_clip` (clip name) -> bool whether a joined particle's clip exists (an invalid one: every clip does).
    #[func]
    fn expand(&self, template: GString, s: VarArray, d: VarArray, he: bool, has_clip: Callable) -> VarDictionary {
        let mut clip =
            |c: &str| !has_clip.is_valid() || has_clip.call(&[c.to_variant()]).try_to::<bool>().unwrap_or(false);
        let t = template.to_string();
        let r = self.p.expand(&t, &strings(&s), &args(&d), he, &mut clip);
        let wavs: VarArray = r.wavs.iter().map(|w| w.to_variant()).collect();
        vdict! {"template" => t.as_str(), "text" => r.text.as_str(), "text_he" => r.text_he.as_str(),
        "wavs" => &wavs, "shown" => r.shown.as_str()}
    }

    /// Each key's clip, a joined particle's where its clip exists (`has_clip` as in expand).
    #[func]
    fn joined_wavs(&self, keys: PackedStringArray, has_clip: Callable) -> PackedStringArray {
        let mut clip =
            |c: &str| !has_clip.is_valid() || has_clip.call(&[c.to_variant()]).try_to::<bool>().unwrap_or(false);
        let keys: Vec<String> = keys.as_slice().iter().map(|k| k.to_string()).collect();
        self.p.joined_wavs(&keys, &mut clip).iter().map(|w| GString::from(w.as_str())).collect()
    }

    /// Formation `name`'s callsign, "Kidon N".
    #[func]
    fn kidon(name: GString) -> GString {
        phrases::kidon(&name.to_string()).as_str().into()
    }

    /// A callsign in the game's language (`he`: "כידון 1").
    #[func]
    fn callsign_text(cs: GString, he: bool) -> GString {
        phrases::callsign_text(&cs.to_string(), he).as_str().into()
    }

    /// The wind's particles [speed, direction].
    #[func]
    fn wind_words(wind: i64, wind_from: i64) -> PackedStringArray {
        phrases::wind_words(wind, wind_from).iter().map(|w| GString::from(w.as_str())).collect()
    }

    /// The first tower within range of `p` (2-D) of `towers`, −1 none.
    #[func]
    fn base_at(towers: PackedVector3Array, p: Vector3) -> i64 {
        let t: Vec<[f32; 3]> = towers.as_slice().iter().map(|v| p3(*v)).collect();
        phrases::base_at(&t, p3(p))
    }

    /// The runway heading wrapped to (−180, 180].
    #[func]
    fn rwy_heading(hdg: f64) -> f64 {
        phrases::rwy_heading(hdg)
    }

    /// In the runway zone (`runway`) or the lineup zone of the runway `hdg` at `lineup`: `p` of radius `ro`.
    #[func]
    fn in_zone(hdg: f64, lineup: Vector3, runway: bool, p: Vector3, ro: f64) -> bool {
        let zone = if runway { phrases::RUNWAY_ZONE } else { phrases::LINEUP_ZONE };
        phrases::in_zone(hdg, p3(lineup), zone, p3(p), ro)
    }

    /// Lined up within 45° of the runway `hdg` at `heading`.
    #[func]
    fn aligned(hdg: f64, heading: f64) -> bool {
        phrases::aligned(hdg, heading)
    }

    /// The nearest hangar within 1000 m, −1 none.
    #[func]
    fn hangar_near(hangars: PackedVector2Array, p: Vector2) -> i64 {
        let h: Vec<[f32; 2]> = hangars.as_slice().iter().map(|v| [v.x, v.y]).collect();
        phrases::hangar_near(&h, [p.x, p.y])
    }

    /// The ground message off the hangar, −1 none.
    #[func]
    fn ground_code(last: i64, lined_up: bool, d: f64, runway_clear: bool) -> i64 {
        phrases::ground_code(last, lined_up, d, runway_clear)
    }

    /// After "proceed to runway": [message (−1 none), next state (−1 unchanged), last message].
    #[func]
    fn approach_code(
        on_ground: bool,
        speed: f64,
        last: i64,
        in_runway: bool,
        clear: bool,
        gear: bool,
    ) -> PackedInt64Array {
        PackedInt64Array::from(&phrases::approach_code(on_ground, speed, last, in_runway, clear, gear))
    }

    /// A request's message code.
    #[func]
    fn request_code(kind: GString, engine_on: bool, near: f64, d: f64, clear: bool, lined_up: bool) -> i64 {
        phrases::request_code(&kind.to_string(), engine_on, near, d, clear, lined_up)
    }

    /// A tower message's template.
    #[func]
    fn template_of(code: i64) -> GString {
        phrases::template_of(code).into()
    }

    /// A template's tower message code, −1 none.
    #[func]
    fn code_of(template: GString) -> i64 {
        phrases::code_of(&template.to_string())
    }
}
