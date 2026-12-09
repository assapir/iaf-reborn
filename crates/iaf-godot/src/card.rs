//! `IafCard`: the jet's checklist card in the flight (`iaf_tools::card`, modern-iaf/docs/training.md §12) for
//! `modern-iaf/flight/card.gd`, which reads the cockpit's controls, lamps, gear handle and refuelling door through
//! the callback it passes.

use godot::prelude::*;
use iaf_tools::card::{self, Card, Facts};
use serde_json::Value;

use crate::airframe::variant;
use crate::world::{get, num};

/// A flight-state value (bool, int, float or text) as JSON.
fn json(v: &Variant) -> Option<Value> {
    match v.get_type() {
        VariantType::BOOL => Some(Value::Bool(v.to())),
        VariantType::INT => Some(v.to::<i64>().into()),
        VariantType::FLOAT => serde_json::Number::from_f64(v.to::<f64>()).map(Value::Number),
        VariantType::STRING => Some(Value::String(v.to::<GString>().to_string())),
        _ => None,
    }
}

/// A Dictionary of plain values as JSON (the card's checks, telemetry's events).
pub(crate) fn object(d: &VarDictionary) -> serde_json::Map<String, Value> {
    serde_json::from_str(&godot::classes::Json::stringify(&d.to_variant()).to_string()).unwrap_or_default()
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafCard {
    card: Card,
}

/// The facts card.gd gathers each frame: {state (IafFlight.state), steps (sim_flight.gd done), throttle,
/// throttle_off, speed_brake_deg, pos (the rig's), y, ground (null: none), start ("air", "hot", "")}.
fn with_facts<R>(d: &VarDictionary, f: impl FnOnce(&Facts) -> R) -> R {
    let st: VarDictionary = get(d, "state").unwrap_or_default();
    let state = |k: &str| st.get(k).as_ref().and_then(json);
    let steps: Vec<String> =
        get::<VarArray>(d, "steps").map(|a| a.iter_shared().map(|v| v.to_string()).collect()).unwrap_or_default();
    let pos: Vector3 = get(d, "pos").unwrap_or_default();
    let start = get::<GString>(d, "start").map(|s| s.to_string()).unwrap_or_default();
    f(&Facts {
        state: &state,
        steps: &steps,
        throttle: num(d, "throttle").unwrap_or(0.0),
        throttle_off: num(d, "throttle_off").unwrap_or(0.0),
        speed_brake_deg: num(d, "speed_brake_deg").unwrap_or(0.0),
        pos: [pos.x, pos.y, pos.z],
        y: num(d, "y").unwrap_or(0.0),
        ground: num(d, "ground"),
        start: &start,
    })
}

/// The cockpit's checks through `cockpit` (key, value) -> bool.
fn cockpit(c: &Callable) -> impl FnMut(&str, &Value) -> bool + '_ {
    move |k, v| c.call(&[k.to_variant(), variant(v)]).try_to::<bool>().unwrap_or(false)
}

#[godot_api]
impl IafCard {
    /// The card of `plane` in `dir` (data/checklists on disk): its `key` sections ("sections" or "refuel");
    /// `asked`: a course lesson's items (empty outside a lesson); `taxis`: a lesson with a runway. Returns the
    /// sections as JSON text, each item with its section's index.
    #[func]
    fn open(&mut self, dir: GString, plane: GString, key: GString, asked: PackedStringArray, taxis: bool) -> GString {
        let file = card::card_file(std::path::Path::new(&dir.to_string()), &plane.to_string());
        let asked: Vec<String> = asked.as_slice().iter().map(|s| s.to_string()).collect();
        let (secs, ground) = card::sections(&file, &key.to_string(), &asked);
        let out = GString::from(Value::Array(secs.clone()).to_string().as_str());
        let spot_m = iaf_tools::training::PARKED_M;
        self.card = Card::new(secs, ground, ground && taxis, spot_m);
        out
    }

    /// The card from this frame's `facts` (see with_facts); `cockpit` checks the cockpit's keys. True when an item
    /// or the section changed.
    #[func]
    fn update(&mut self, facts: VarDictionary, cockpit_check: Callable) -> bool {
        let card = &mut self.card;
        with_facts(&facts, |f| card.update(f, &mut cockpit(&cockpit_check)))
    }

    /// Check `c` holds with `facts`.
    #[func]
    fn holds(&self, c: VarDictionary, facts: VarDictionary, cockpit_check: Callable) -> bool {
        let c = object(&c);
        with_facts(&facts, |f| self.card.holds(&c, f, &mut cockpit(&cockpit_check)))
    }

    /// The current section's phase is on (true when every section is done).
    #[func]
    fn phase_ok(&self, facts: VarDictionary) -> bool {
        with_facts(&facts, |f| self.card.phase_ok(f))
    }

    /// The current section (its count when all are done; −1 before the first update).
    #[func]
    fn section(&self) -> i64 {
        self.card.section
    }

    /// The items ticked, in the order ticked.
    #[func]
    fn done(&self) -> PackedStringArray {
        self.card.done.iter().map(|s| GString::from(s.as_str())).collect()
    }

    /// The last update's ticks: [[item id, on], ...].
    #[func]
    fn ticks(&self) -> VarArray {
        self.card.ticks.iter().map(|(id, on)| varray![id.as_str(), *on].to_variant()).collect()
    }

    /// The item to do now: [section, item] in the sections, [] when none.
    #[func]
    fn current(&self) -> PackedInt64Array {
        self.card.current().map(|(s, i)| PackedInt64Array::from(&[s as i64, i as i64])).unwrap_or_default()
    }
}
