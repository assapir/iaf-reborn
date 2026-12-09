//! The schema check (plan §5.8): every event is checked against `backend/telemetry/schema/events.schema.json`, the
//! same file the server checks with, built into the library. An event the server would refuse (a field, a type, a
//! value or a pattern the schema does not allow) is never spooled, so it neither leaves the computer nor makes the
//! server refuse the batch with it.

use crate::{FORMAT, GAME};
use serde_json::{Value, json};
use std::sync::OnceLock;

const SCHEMA: &str = include_str!("../../../backend/telemetry/schema/events.schema.json");

/// Ok when `event` (stamped with its `ts` and `channel`) passes the schema; else the reason.
pub fn check(event: &Value) -> Result<(), String> {
    static V: OnceLock<jsonschema::Validator> = OnceLock::new();
    let v = V.get_or_init(|| {
        jsonschema::validator_for(&serde_json::from_str(SCHEMA).expect("the schema is JSON")).expect("the schema")
    });
    // The event alone, in an envelope with a well-formed id.
    let batch = json!({"v": FORMAT, "id": "00000000-0000-4000-8000-000000000000", "game": GAME, "events": [event]});
    v.validate(&batch).map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    fn schema_dir() -> PathBuf {
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../backend/telemetry/schema")
    }

    fn read(p: &std::path::Path) -> Value {
        serde_json::from_str(&std::fs::read_to_string(p).unwrap()).unwrap()
    }

    fn samples(kind: &str) -> Vec<(String, Value)> {
        let mut out: Vec<(String, Value)> = std::fs::read_dir(schema_dir().join("samples").join(kind))
            .unwrap()
            .map(|e| e.unwrap().path())
            .filter(|p| p.extension().is_some_and(|x| x == "json"))
            .map(|p| (p.file_name().unwrap().to_string_lossy().into_owned(), read(&p)))
            .collect();
        out.sort_by(|a, b| a.0.cmp(&b.0));
        assert!(!out.is_empty(), "no {kind} samples");
        out
    }

    /// The schema's samples: the valid pass, the invalid are refused, and every valid event passes `check`.
    #[test]
    fn schema_samples() {
        let schema = jsonschema::validator_for(&read(&schema_dir().join("events.schema.json"))).unwrap();
        for (name, batch) in samples("valid") {
            assert!(schema.is_valid(&batch), "{name}: refused");
            for e in batch["events"].as_array().unwrap() {
                check(e).unwrap_or_else(|err| panic!("{name}: {err}: {e}"));
            }
        }
        for (name, batch) in samples("invalid") {
            assert!(!schema.is_valid(&batch), "{name}: passed");
        }
    }

    /// What the module sends passes the schema: a batch and a deletion request made by the module itself.
    #[test]
    fn module_output_passes() {
        let schema = jsonschema::validator_for(&read(&schema_dir().join("events.schema.json"))).unwrap();
        let delete = jsonschema::validator_for(&read(&schema_dir().join("delete.schema.json"))).unwrap();
        let d = std::env::temp_dir().join(format!("iaf-telemetry-schema-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&d);
        let t = crate::Telemetry::new(&d, "cfd7ec58", "dev");
        t.set_consent(crate::Group::Crash, true, 1_796_653_979);
        t.record(serde_json::json!({"t": "crash", "kind": "unclean", "minutes_in": 0}), 1_796_653_979);
        t.record(serde_json::json!({"t": "crash", "kind": "unclean", "bogus": 1}), 1_796_653_979);
        t.record(serde_json::json!({"t": "crash", "kind": "unclean", "where": "/home/x/a.rs:1"}), 1_796_653_979);
        t.delete_remote(1_796_653_979);
        t.record(
            serde_json::json!({"t": "crash", "kind": "hang", "where": "watchdog", "minutes_in": 3}),
            1_796_653_979,
        );
        let mut sent = Vec::new();
        t.send_with(1_796_653_979, &mut |p, b| {
            sent.push((p.to_owned(), serde_json::from_str::<Value>(b).unwrap()));
            200
        });
        assert_eq!(sent.len(), 2);
        assert_eq!(sent[0].0, "/v1/delete");
        assert!(delete.is_valid(&sent[0].1), "{}", sent[0].1);
        assert_eq!(sent[1].1["events"].as_array().unwrap().len(), 1, "the unknown field and the path were refused");
        assert!(schema.is_valid(&sent[1].1), "{}", sent[1].1);
        let _ = std::fs::remove_dir_all(d);
    }
}
