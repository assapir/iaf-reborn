//! `IafMpd`: the F-15I's front display frame (`iaf_avionics::mpd`, docs/f15i.md §4.2) for `shared/cockpit/f15_mpd.gd`.
//! Displays: 0 the left MPD, 1 the right MPD, 2 the MPCD; push buttons the TO's PB1–PB20 (counter-clockwise from the
//! upper left).

use godot::prelude::*;
use iaf_avionics::mpd::{self, Mpd};

fn unit(u: i64) -> usize {
    u.clamp(0, 2) as usize
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafMpd {
    mpd: Mpd,
}

#[godot_api]
impl IafMpd {
    /// The menus' formats: [{id, legend, menu, pb, soi ("" none), mono, video, action}].
    #[func]
    fn formats() -> VarArray {
        mpd::FORMATS
            .iter()
            .map(|f| {
                vdict! {
                    "id" => f.id, "legend" => f.legend, "menu" => i64::from(f.menu), "pb" => i64::from(f.pb),
                    "soi" => f.soi.unwrap_or(""), "mono" => f.mono, "video" => f.video, "action" => f.action,
                }
                .to_variant()
            })
            .collect()
    }

    /// Display `u`: {shown (a format id, "MENU" on a menu), format (the format under a menu), menu (0, 1, 2), prog,
    /// mm (-1 none), program [[id, master-mode bits]], legends [20, PB1 first], boxed [20], commanded (the take
    /// command bars), master, hud_cmd (the HUD commanded: "IN CMD")}.
    #[func]
    fn state(&self, u: i64) -> VarDictionary {
        let u = unit(u);
        let m = &self.mpd;
        let d = &m.units[u];
        let (t, b) = m.legends(u);
        let program: VarArray =
            d.program.iter().map(|p| varray![mpd::FORMATS[p.0].id, i64::from(p.1)].to_variant()).collect();
        vdict! {
            "shown" => m.shown(u), "format" => mpd::FORMATS[d.shown].id, "menu" => i64::from(d.menu),
            "prog" => d.prog, "mm" => d.mm.map_or(-1, i64::from), "program" => &program,
            "legends" => &t.iter().map(GString::from).collect::<PackedStringArray>(),
            "boxed" => &b.iter().map(|x| x.to_variant()).collect::<VarArray>(),
            "commanded" => m.commanded(u), "master" => i64::from(m.master), "hud_cmd" => m.command.0.is_none(),
        }
    }

    /// A push button (PB1–PB20) on display `u`: the PB when it is the format's own (its drawing acts on it), 0 when the
    /// frame took it, -1 for EVENT (the caller marks the flight recorder).
    #[func]
    fn press(&mut self, u: i64, pb: i64) -> i64 {
        let marks = self.mpd.marks;
        let r = self.mpd.press(unit(u), pb.clamp(1, 20) as u8).map_or(0, i64::from);
        if self.mpd.marks != marks { -1 } else { r }
    }

    /// The A/G radar's take command refused (`Mpd::set_ag_refusal`): the radar in an A/A mode, or the time to release
    /// (s; negative: none) under 15 s.
    #[func]
    fn set_ag_refusal(&mut self, radar_aa: bool, to_release_s: f64) {
        self.mpd.set_ag_refusal(radar_aa, (to_release_s >= 0.0).then_some(to_release_s));
    }

    /// Display `u` shows format `id` (when offered there: no A/G radar on the MPCD, WPN 1 / 2 with a video weapon).
    #[func]
    fn show(&mut self, u: i64, id: GString) {
        if let Some(i) = mpd::index(&id.to_string()) {
            self.mpd.show(unit(u), i);
        }
    }

    /// The master mode (0 NAV, 1 A/A, 2 A/G, 3 INST).
    #[func]
    fn set_master(&mut self, m: i64) {
        self.mpd.set_master(m.clamp(0, 3) as u8);
    }

    /// The F-15's master mode for the selected store's (the weapons' `master`, IafModes).
    #[func]
    fn master_of(game: i64) -> i64 {
        i64::from(mpd::master_of(game.clamp(0, 255) as u8))
    }

    /// A video weapon loaded (WPN 1 / 2 offered).
    #[func]
    fn set_video(&mut self, on: bool) {
        if on != self.mpd.video {
            self.mpd.set_video(on);
        }
    }

    #[func]
    fn tick(&mut self, dt: f64) {
        self.mpd.tick(dt);
    }

    /// The castle switch pressed: the next move within two seconds takes command.
    #[func]
    fn castle_press(&mut self) {
        self.mpd.castle_press();
    }

    /// The castle switch moved: 0 forward (HUD), 1 aft (MPCD), 2 left (left MPD), 3 right (right MPD). True when a
    /// display changed or command was taken.
    #[func]
    fn castle(&mut self, dir: i64) -> bool {
        self.mpd.castle(dir.clamp(0, 3) as u8)
    }

    /// The commanded format's sensor while it is in view (FCR, TSD, TGP, WPN), "" the HUD.
    #[func]
    fn soi(&self) -> GString {
        GString::from(self.mpd.soi())
    }
}
