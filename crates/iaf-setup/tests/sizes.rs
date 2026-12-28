//! The sizes the docs and the game manual state for Modern IAF's setup are the ones the wizard computes from the
//! packages' pins and the sources' sizes: a new package or source fails here until the texts follow.

use std::path::Path;

use iaf_setup::{DEFAULT_OFF, SimCtx, SimInputs, sim_sizes};

#[test]
fn the_stated_sizes_are_the_pins() {
    let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
    let assets = std::env::temp_dir().join(format!("iaf-sizes-{}", std::process::id()));
    let new_player = |out: &[&str]| {
        let inputs = SimInputs::default().with_survey("mapi2015").without(out);
        sim_sizes(&SimCtx { assets: assets.clone(), repo: repo.clone(), inputs })
    };
    let z = new_player(DEFAULT_OFF);
    let gb = |b: u64| format!("{:.1} GB", b as f64 / 1e9);
    let map = new_player(&[]).download - z.download;
    let manual = ["en", "he"].map(|l| format!("modern-iaf/manuals/text/{l}/game/start/requirements.typ"));
    for file in &manual {
        let text = std::fs::read_to_string(repo.join(file)).unwrap();
        for size in [gb(z.download), gb(z.disk), gb(z.need), format!("{:.2} GB", map as f64 / 1e9)] {
            assert!(text.contains(&size), "{file}: {size}");
        }
    }
    for l in ["en", "he"] {
        let file = format!("tools/release/readme/modern-iaf.{l}.txt");
        let text = std::fs::read_to_string(repo.join(&file)).unwrap();
        for size in [gb(z.download), gb(z.disk), gb(z.need)] {
            assert!(text.contains(&size), "{file}: {size}");
        }
    }
    for file in ["README.md", "docs/release.md", "modern-iaf/docs/setup.md", "modern-iaf/README.md"] {
        let text = std::fs::read_to_string(repo.join(file)).unwrap();
        assert!(text.contains(&gb(z.download)), "{file}: {}", gb(z.download));
    }
}
