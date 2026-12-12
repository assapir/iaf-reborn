//! `IafRaid`: a raid on Israel flown as a mission (`iaf_ai::raid`, the flow; `iaf_tools::raid`, its data and debrief;
//! docs/ai.md §28) for `modern-iaf/flight/raid.gd`. World points are the weapons' world frame (X east, Y north, Z up).

use crate::world::{get, num, text, vec3, vector3};
use godot::prelude::*;
use iaf_ai::raid::{Action, Facts, Raid, Seen};
use iaf_tools::{combat_log, raid, training};
use serde_json::{Value, json};

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafRaid {
    raid: Raid,
}

#[godot_api]
impl IafRaid {
    /// The flow of a compiled mission's `sim.raid` (JSON text) for the player's callsign particle (radio.gd
    /// formation_name + "_r"); null when the text is not JSON.
    #[func]
    fn create(raid_json: GString, callsign: GString) -> Option<Gd<IafRaid>> {
        let v: Value = serde_json::from_str(&raid_json.to_string()).ok()?;
        Some(Gd::from_object(IafRaid { raid: Raid::new(raid::plan(&v), &callsign.to_string()) }))
    }

    /// One step. `facts`: {now (s), player (world), on_ground, stopped, lost, element (world; absent: none),
    /// interceptors, threats [{id, pos (world) while it flies, by (who brought it down) once down, gone once it
    /// reached its end}]}. The actions in order, each {do: salvo {wave} | ballistic {wave, i} | say {template, args}
    /// | down {id, by} | element {at (world)} | end}.
    #[func]
    fn step(&mut self, facts: VarDictionary) -> VarArray {
        let mut threats = vec![];
        let list: VarArray = get(&facts, "threats").unwrap_or_default();
        for t in list.iter_shared() {
            let Ok(d) = t.try_to::<VarDictionary>() else { continue };
            let id = num(&d, "id").unwrap_or(-1.0);
            if id < 0.0 {
                continue;
            }
            let seen = if let Some(by) = get::<GString>(&d, "by") {
                Seen::Down(by.to_string())
            } else if get::<bool>(&d, "gone").unwrap_or(false) {
                Seen::Gone
            } else if let Some(p) = get::<Vector3>(&d, "pos") {
                Seen::Flying(vec3(p))
            } else {
                continue;
            };
            threats.push((id as u32, seen));
        }
        let f = Facts {
            now: num(&facts, "now").unwrap_or(0.0),
            player: get::<Vector3>(&facts, "player").map(vec3).unwrap_or_default(),
            on_ground: get(&facts, "on_ground").unwrap_or(false),
            stopped: get(&facts, "stopped").unwrap_or(false),
            lost: get(&facts, "lost").unwrap_or(false),
            element: get::<Vector3>(&facts, "element").map(vec3),
            threats,
            interceptors: num(&facts, "interceptors").unwrap_or(0.0) as u32,
        };
        self.raid
            .step(&f)
            .into_iter()
            .map(|a| {
                match a {
                    Action::Salvo { wave } => vdict! {"do" => "salvo", "wave" => wave as i64},
                    Action::Ballistic { wave, i } => {
                        vdict! {"do" => "ballistic", "wave" => wave as i64, "i" => i as i64}
                    }
                    Action::Say { template, args } => {
                        let args: PackedStringArray = args.iter().map(|s| GString::from(s.as_str())).collect();
                        vdict! {"do" => "say", "template" => template, "args" => &args}
                    }
                    Action::Down { id, by } => vdict! {"do" => "down", "id" => i64::from(id), "by" => by.as_str()},
                    Action::Element { at } => vdict! {"do" => "element", "at" => vector3(at)},
                    Action::End => vdict! {"do" => "end"},
                }
                .to_variant()
            })
            .collect()
    }

    /// The drones and cruise missiles that have passed the sector so far.
    #[func]
    fn passed(&self) -> i64 {
        self.raid.tally.passed() as i64
    }

    /// The interception zone the jet is in as of the last step, for the moving map and the DED: {system, pos
    /// (Vector2, world), r (m), ded (the DED's name)}; {} outside.
    #[func]
    fn zone(&self) -> VarDictionary {
        self.raid.zone().map_or_else(VarDictionary::new, |z| {
            vdict! {
                "system" => z.system.as_str(), "pos" => Vector2::new(z.centre.x as f32, z.centre.y as f32),
                "r" => z.radius, "ded" => z.ded(),
            }
        })
    }

    /// Whether the flow has ended (its `end`, or end_now).
    #[func]
    fn ended(&self) -> bool {
        self.raid.ended
    }

    /// Ends the flow now (a test; the host's own end): what is open resolved by numbers.
    #[func]
    fn end_now(&mut self) {
        self.raid.end_now();
    }

    /// The debrief record (JSON text; iaf_tools::raid::record) with the combat record of the flight's recording
    /// `flight` (an absolute path; none: no combat) and the flight's `jets` at the end (JSON text, raid::landed).
    #[func]
    fn debrief(&self, flight: GString, jets: GString) -> GString {
        let jets: Vec<Value> = serde_json::from_str(&jets.to_string()).unwrap_or_default();
        let combat = std::fs::read_to_string(flight.to_string())
            .ok()
            .and_then(|t| training::parse_flight(&t).ok())
            .map_or(json!({}), |f| combat_log::count(&f.events));
        text(&raid::record(&self.raid.tally, combat, raid::landed(&jets), jets.len() as u32))
    }
}
