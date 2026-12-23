//! Setup with the ready-made ground's server away: a finished ground is left alone, a redo of it without its sheets keeps
//! it, and a missing one is built here from the sources (one test in its own binary: it sets the environment).

use std::path::Path;
use std::sync::Mutex;
use std::sync::atomic::AtomicBool;

use iaf_setup::{Events, SimCtx, SimInputs, State, Step, sim_plan, sim_run};
use iaf_tools::{ground::SHEETS, sim_terrain};

/// The lines the player sees beside a step.
#[derive(Default)]
struct Told(Mutex<Vec<String>>);
impl Events for Told {
    fn state(&self, _: &Step, _: &State) {}
    fn log(&self, _: &Step, _: &str) {}
    fn notice(&self, step: &Step, line: &str) {
        self.0.lock().unwrap().push(format!("{}: {line}", step.id));
    }
}

#[test]
fn the_ground_without_its_server() {
    let dir = std::env::temp_dir().join(format!("iaf-ground-redo-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
    let out = dir.join(iaf_setup::THEATRE);
    std::fs::create_dir_all(&out).unwrap();
    let zips: Vec<String> = (10..10 + SHEETS).map(|n| format!("a{n}.zip 1")).collect();
    let rules = sim_terrain::rules(&repo.join("modern-iaf/data/airbases"), &zips);
    let meta = serde_json::json!({ "built_from": rules["built_from"] }).to_string();
    std::fs::write(out.join("meta.json"), &meta).unwrap();
    std::fs::write(out.join("grade.txt"), rules["grade"].as_str().unwrap()).unwrap();
    let inputs = SimInputs::default().with_survey("mapi2015");
    let steps: Vec<Step> = sim_plan(&inputs).into_iter().take(2).collect();
    let ctx = SimCtx { assets: dir.clone(), repo, inputs };
    // SAFETY (here and below): this test binary holds this one test, so no other thread reads the environment.
    let away = format!("file://{}/none", dir.display());
    unsafe { std::env::set_var("IAF_GROUND_URL", &away) };
    let no = AtomicBool::new(false);

    // Finished, its sheets deleted since: nothing runs, nobody is asked.
    let told = Told::default();
    let states = sim_run(&steps, &ctx, &|_| false, &told, &no);
    assert!(states.iter().all(|s| s.1 == State::UpToDate), "{states:?}");
    assert!(told.0.lock().unwrap().is_empty());
    assert!(iaf_setup::sim_preview(&steps, &ctx).iter().all(|s| s.1), "the wizard: up to date");

    // Run again on it: it cannot be built without the sheets, so it stays.
    for url in [away.as_str(), "off"] {
        unsafe { std::env::set_var("IAF_GROUND_URL", url) };
        // Its own flag: a failed required step stops the run.
        let stop = AtomicBool::new(false);
        let states = sim_run(&steps, &ctx, &|id| id == "sim-terrain", &Told::default(), &stop);
        assert_eq!(states[0].1, State::UpToDate, "{url}: no sheet is fetched");
        assert!(matches!(states[1].1, State::Failed(_)), "{url}: {:?}", states[1].1);
        assert_eq!(std::fs::read_to_string(out.join("meta.json")).unwrap(), meta, "{url}: the ground stays");
    }

    // No ground: the package first, then the sheets (all there: nothing is downloaded), and the terrain is to be built.
    unsafe { std::env::set_var("IAF_GROUND_URL", &away) };
    std::fs::remove_dir_all(&out).unwrap();
    let sheets = dir.join("source/imagery/mapi2015");
    std::fs::create_dir_all(&sheets).unwrap();
    let list = std::fs::read_to_string(ctx.repo.join("tools/imagery/mapi2015_sheets.tsv")).unwrap();
    for l in list.lines().filter(|l| l.contains('\t')) {
        std::fs::write(sheets.join(l.trim().rsplit('/').next().unwrap()), "z").unwrap();
    }
    let told = Told::default();
    let states = sim_run(&steps[..1], &ctx, &|_| false, &told, &no);
    let packed = iaf_tools::ground::Pin::of(iaf_tools::ground::Kind::Israel)
        .is_some_and(|p| p.current(&ctx.repo.join("modern-iaf/data/airbases")));
    if packed {
        assert_eq!(states[0].1, State::Done, "the step went on to the sheets");
        assert_eq!(*told.0.lock().unwrap(), ["mapi2015-fetch: ready-made data unavailable"]);
    }
    assert!(!iaf_setup::sim_preview(&steps, &ctx)[1].1, "the terrain is built here");
    let _ = std::fs::remove_dir_all(&dir);
}
