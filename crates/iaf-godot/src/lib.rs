//! Godot extension entry point for both games: iaf-reborn and Modern IAF load the same library through their
//! `iaf.gdextension`.

use godot::prelude::*;

mod ai;
mod airframe;
mod autorun;
mod awacs;
mod bases;
mod bc1;
mod bombs;
mod briefing;
mod campaign;
mod card;
mod city_lights;
mod cockpit3d;
mod cockpit_sound;
mod combat;
mod damage;
mod delivery;
mod devices;
mod emf;
mod entities;
mod ews;
#[cfg(target_os = "linux")]
mod exit_wake;
mod f16_mfd;
mod fctrl;
mod flight;
mod fx;
mod gun;
mod heights;
mod hid;
mod imode;
mod lod;
mod map_clip;
mod mcr;
mod missile;
mod mission_edit;
mod mission_intel;
mod mission_rules;
mod model_pose;
mod monitors;
mod mpd;
mod nav_pod;
mod notebook;
mod nvg;
mod pcd;
mod phrases;
mod pilot_log;
mod radar;
mod raid;
mod real_hud;
mod release;
mod roads;
mod rwr;
mod scenery;
mod sensors;
mod setup;
mod sight;
mod sky;
mod smoke;
mod stores;
mod strokes;
mod surface;
mod tanker;
mod telemetry;
mod training;
mod ufc;
#[cfg(windows)]
mod window;
mod workers;
mod world;
mod wreck;

struct IafExtension;

#[gdextension]
unsafe impl ExtensionLibrary for IafExtension {
    fn on_stage_init(stage: InitStage) {
        if stage == InitStage::Scene {
            // In the game the library stays loaded to the end: a job still running at the quit (workers.rs).
            if !godot::classes::Engine::singleton().is_editor_hint() {
                workers::pin();
            }
            // After godot-rust's own hook (the message and its file:line): the stack into the game log too, so a
            // player's log shows where a Rust panic came from (the release build keeps the function names).
            let prev = std::panic::take_hook();
            std::panic::set_hook(Box::new(move |info| {
                prev(info);
                // Godot's own frames have no symbols here ("<unknown>"): left out.
                let bt = std::backtrace::Backtrace::force_capture().to_string();
                let frames: Vec<&str> = bt.lines().filter(|l| !l.ends_with("<unknown>")).collect();
                godot_error!("[panic backtrace]\n{}", frames.join("\n"));
                telemetry::on_panic(info, &bt);
            }));
        }
    }

    fn on_stage_deinit(stage: InitStage) {
        // The extension's last stage: its threads' jobs done before Godot unloads it (workers.rs); Godot deletes its
        // display server after it (exit_wake.rs).
        if stage == InitStage::Scene {
            #[cfg(windows)]
            window::hide();
            workers::drain();
            telemetry::close();
            #[cfg(target_os = "linux")]
            exit_wake::start();
        }
    }
}

/// Small smoke-test class: `IafInfo.new().version()` from GDScript.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct IafInfo {}

#[godot_api]
impl IafInfo {
    #[func]
    fn version(&self) -> GString {
        GString::from(env!("CARGO_PKG_VERSION"))
    }

    /// The git commit the extension was built from ("" unknown; build.rs).
    #[func]
    fn commit(&self) -> GString {
        GString::from(env!("IAF_GIT_COMMIT"))
    }
}

/// The exe's C runtime where Godot's own formatting differs by platform (`iaf_formats::crt`).
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct IafCrt {}

#[godot_api]
impl IafCrt {
    /// `v` rounded as the exe's `%.Nf` prints it (a tie away from zero); format the result with the same `%.Nf`.
    #[func]
    fn round(v: f64, decimals: i64) -> f64 {
        iaf_formats::crt::round_half_away(v, decimals.max(0) as usize)
    }
}
