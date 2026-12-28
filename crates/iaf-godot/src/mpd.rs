//! `IafMpd`: the F-15I's front display frame (`iaf_avionics::mpd`, docs/f15i.md §4.2) for `shared/cockpit/f15_mpd.gd`.
//! Displays: 0 the left MPD, 1 the right MPD, 2 the MPCD; push buttons the TO's PB1–PB20 (counter-clockwise from the
//! upper left).

use godot::prelude::*;
use iaf_avionics::f15_formats as fm;
use iaf_avionics::jettison::{self, Page, Susp};
use iaf_avionics::mpd::{self, Mpd};
use iaf_flight::ows;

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

    /// Another jet's displays on this frame (its definition's `displays`, `Mpd::fit`): {fixed [three format ids, "" the
    /// menus'], formats [the menus' ids], program [[id, [master modes]]] (the colour display's rotation), cautions,
    /// without [the BIT format's systems it does not have]}.
    #[func]
    fn fit(&mut self, d: VarDictionary) {
        let list = |k: &str| d.get(k).and_then(|v| v.try_to::<VarArray>().ok()).unwrap_or_default();
        let text = |a: &VarArray| a.iter_shared().map(|v| v.to_string()).collect::<Vec<_>>();
        let (fixed, formats) = (text(&list("fixed")), text(&list("formats")));
        self.mpd.bit.without = text(&list("without"));
        let program: Vec<(String, Vec<u8>)> = list("program")
            .iter_shared()
            .filter_map(|v| v.try_to::<VarArray>().ok())
            .map(|p| {
                let modes = p.get(1).and_then(|m| m.try_to::<VarArray>().ok()).unwrap_or_default();
                let bits = modes.iter_shared().filter_map(|m| m.try_to::<f64>().ok()).map(|m| m as u8).collect();
                (p.get(0).map_or_else(String::new, |id| id.to_string()), bits)
            })
            .collect();
        let refs: Vec<(&str, &[u8])> = program.iter().map(|p| (p.0.as_str(), p.1.as_slice())).collect();
        self.mpd.fit(
            [0, 1, 2].map(|u| fixed.get(u).map_or("", String::as_str)),
            &formats.iter().map(String::as_str).collect::<Vec<_>>(),
            &refs,
            d.get("cautions").and_then(|v| v.try_to::<bool>().ok()).unwrap_or(true),
        );
    }

    /// Display `u`: {shown (a format id, "MENU" on a menu), format (the format under a menu), menu (0, 1, 2), prog,
    /// mm (-1 none), program [[id, master-mode bits]], legends [20, PB1 first], boxed [20], commanded (the take
    /// command bars), master, hud_cmd (the HUD commanded: "IN CMD"), cautions [[column, row, legend]] (fig. 1-11)}.
    #[func]
    fn state(&self, u: i64) -> VarDictionary {
        let u = unit(u);
        let m = &self.mpd;
        let d = &m.units[u];
        let (t, b) = m.legends(u);
        let program: VarArray =
            d.program.iter().map(|p| varray![mpd::FORMATS[p.0].id, i64::from(p.1)].to_variant()).collect();
        let cautions: VarArray =
            m.caution_lines(u).iter().map(|c| varray![i64::from(c.0), i64::from(c.1), c.2].to_variant()).collect();
        vdict! {
            "shown" => m.shown(u), "format" => mpd::FORMATS[d.shown].id, "menu" => i64::from(d.menu),
            "prog" => d.prog, "mm" => d.mm.map_or(-1, i64::from), "program" => &program,
            "legends" => &t.iter().map(GString::from).collect::<PackedStringArray>(),
            "boxed" => &b.iter().map(|x| x.to_variant()).collect::<VarArray>(),
            "commanded" => m.commanded(u), "master" => i64::from(m.master), "hud_cmd" => m.command.0.is_none(),
            "backup" => m.backup(),
            "cautions" => &cautions, "fixed" => m.fit.fixed[u].is_some(),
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

    /// The central computer failed: the backup formats (`Mpd::set_backup`).
    #[func]
    fn set_backup(&mut self, on: bool) {
        self.mpd.set_backup(on);
    }

    #[func]
    fn tick(&mut self, dt: f64) {
        self.mpd.tick(dt);
    }

    /// The jet's cautions on now (`IafFlight.f15_cautions`); `emer_only` both generators off line with the emergency
    /// generator running (the cautions then only on the MPCD).
    #[func]
    fn set_cautions(&mut self, names: PackedStringArray, emer_only: bool) {
        self.mpd.set_cautions(&names.as_slice().iter().map(|n| n.to_string()).collect::<Vec<_>>(), emer_only);
    }

    /// MASTER CAUTION held: the castle switch moves the cautions toward a display.
    #[func]
    fn set_mc_held(&mut self, held: bool) {
        self.mpd.mc_held = held;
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

    // --- the formats' own logic (iaf_avionics::f15_formats) ---

    /// The formats' time (`Mpd::tick_formats`): `flags` the damage flags (BIT), `consent` the pickle held in A/G and
    /// `gun_close` the gun selected with a radar target within 10 NM (the VTRS).
    #[func]
    fn tick_formats(&mut self, dt: f64, flags: VarArray, consent: bool, gun_close: bool) {
        let failed = fm::failed_systems(&bools(&flags));
        self.mpd.tick_formats(dt, &failed, consent, gun_close);
    }

    /// ENG (fig. 1-4): the rows [{name, l, lb, r, rb}] (each engine's text and boxed) from the instruments
    /// (`fm::eng_values`: `better` engines_better, `temp_c` engine_temp_c, `noz_oil` nozzle_oil, `ff_pph` engine_ff_pph).
    #[func]
    fn eng(
        better: PackedFloat32Array,
        temp_c: PackedFloat32Array,
        noz_oil: PackedFloat32Array,
        ff_pph: PackedFloat32Array,
    ) -> VarArray {
        let v = fm::eng_values(better.as_slice(), temp_c.as_slice(), noz_oil.as_slice(), ff_pph.as_slice());
        (0..fm::ENG_ROWS.len())
            .map(|r| {
                let (l, lb) = fm::eng_cell(r, v[r][0]);
                let (rt, rb) = fm::eng_cell(r, v[r][1]);
                vdict! { "name" => fm::ENG_ROWS[r].0, "l" => l, "lb" => lb, "r" => rt, "rb" => rb }.to_variant()
            })
            .collect()
    }

    /// ATDP TEST (ENG PB20) on or off; offered on the ground below `fm::ATDP_MAX_KT` only, off once airborne.
    #[func]
    fn atdp_press(&mut self, on_ground: bool, gs_kt: f64) {
        self.mpd.atdp = on_ground && gs_kt < fm::ATDP_MAX_KT && !self.mpd.atdp;
    }

    /// ATDP TEST selected, and whether it is offered now.
    #[func]
    fn atdp(&mut self, on_ground: bool, gs_kt: f64) -> VarDictionary {
        let offered = on_ground && gs_kt < fm::ATDP_MAX_KT;
        self.mpd.atdp &= offered;
        vdict! { "on" => self.mpd.atdp, "offered" => offered }
    }

    /// The OWS's frame: its allowable g by gross weight, Mach and the stores (`types`: the nine pylons' weapon types,
    /// as IafFlightSounds.allowable_g_stores) returned; load factor `g` into the stored matrix (fig. 1-10).
    #[func]
    fn ows_step(&mut self, weight_lb: f64, mach: f64, types: PackedInt32Array, g: f64) -> f64 {
        let c = ows::Config::of(&ows::station_kinds(types.as_slice()));
        let lim = ows::allowable_g_with(weight_lb, mach, c);
        self.mpd.ows.step(g, lim, fm::ows_parts(ows::interface_limits(weight_lb, mach, c), c.wing));
        lim
    }

    /// The OWS matrix: {rows [[acc, ovl, [7 codes, -1 none]]] (the worst, the latest, then the stored ones, latest
    /// first), parts, min_g, max_g}.
    #[func]
    fn ows(&self) -> VarDictionary {
        let o = &self.mpd.ows;
        let row = |e: &fm::OwsEntry| {
            let codes: PackedInt32Array = e.codes.iter().map(|c| c.map_or(-1, i32::from)).collect();
            varray![e.acc, e.ovl, &codes].to_variant()
        };
        let worst: VarArray = o.worst.iter().map(row).collect();
        let latest: VarArray = o.latest.iter().map(row).collect();
        let list: VarArray = o.list.iter().rev().map(row).collect();
        vdict! {
            "worst" => &worst, "latest" => &latest, "list" => &list,
            "parts" => &fm::OWS_PARTS.iter().map(|s| GString::from(*s)).collect::<PackedStringArray>(),
            "min_g" => o.min_g, "max_g" => o.max_g,
        }
    }

    /// CLR on the OWS format: the matrix cleared with weight on wheels.
    #[func]
    fn ows_clear(&mut self, on_ground: bool) -> bool {
        self.mpd.ows.clear(on_ground)
    }

    /// A BIT format push button (`fm::Bit::press`).
    #[func]
    fn bit_press(&mut self, pb: i64, on_ground: bool, tf_armed: bool, radar_on: bool) {
        self.mpd.bit.press(pb.clamp(1, 20) as u8, on_ground, tf_armed, radar_on);
    }

    /// The BIT format: {options [[pb, text]], in_test [names], failures [names] (`flags` the damage flags), auto,
    /// testing, page (0 BIT, 1 MAINT, 2 DETAIL), latched [names], detail [[name, go]]}.
    #[func]
    fn bit(&self, flags: VarArray, on_ground: bool, tf_armed: bool) -> VarDictionary {
        let fl = bools(&flags);
        let b = &self.mpd.bit;
        let names = |v: Vec<String>| v.iter().map(GString::from).collect::<PackedStringArray>();
        let options: VarArray =
            b.options(on_ground, tf_armed).into_iter().map(|(pb, t)| varray![i64::from(pb), t].to_variant()).collect();
        let detail: VarArray = b.detail(&fl).into_iter().map(|(n, go)| varray![n, go].to_variant()).collect();
        vdict! {
            "options" => &options, "in_test" => &names(b.in_test.iter().map(|t| t.0.clone()).collect()),
            "failures" => &names(b.failures(&fm::failed_systems(&fl))), "auto" => b.auto, "testing" => b.testing(),
            "page" => i64::from(b.page), "latched" => &names(b.latched.clone()), "detail" => &detail,
        }
    }

    /// A VTRS format push button (`fm::Vtrs::press`).
    #[func]
    fn vtrs_press(&mut self, pb: i64) {
        self.mpd.vtrs.press(pb.clamp(1, 20) as u8);
    }

    /// The HUD control panel's switches: 0 the SYM switch (NORM / REJ), 1 VID CONT and 2 VID BRT to their next step,
    /// 3 the test button held, 4 let go.
    #[func]
    fn hud_press(&mut self, what: i64) {
        let h = &mut self.mpd.hud;
        match what {
            0 => h.rej = !h.rej,
            1 => h.step_cont(),
            2 => h.step_brt(),
            _ => h.test = what == 3,
        }
    }

    /// VID CONT (`what` 1) or VID BRT (2) turned to step `at` (the 3D cockpit's knobs).
    #[func]
    fn hud_knob(&mut self, what: i64, at: i64) {
        let h = &mut self.mpd.hud;
        match what {
            1 => h.cont = at.clamp(0, fm::VID_CONT.len() as i64 - 1) as usize,
            _ => h.brt = at.clamp(0, fm::VID_BRT.len() as i64 - 1) as usize,
        }
    }

    /// {rej, test, brt, cont, brt_at, cont_at}: brt and cont the knobs' factors (cont 0 the raster off), brt_at and
    /// cont_at their steps.
    #[func]
    fn hud_ctl(&self) -> VarDictionary {
        let h = self.mpd.hud;
        vdict! {
            "rej" => h.rej, "test" => h.test, "brt" => fm::VID_BRT[h.brt], "cont" => fm::VID_CONT[h.cont],
            "brt_at" => h.brt as i64, "cont_at" => h.cont as i64,
        }
    }

    /// The ARMT format's push button on its jettison pages (`jettison.rs`; `facts`: per pylon 0..8, STORE 1, AAM 2,
    /// POD 4, RACK 8). False: the format's own button (a station select).
    #[func]
    fn jett_press(&mut self, pb: i64, facts: PackedInt32Array) -> bool {
        self.mpd.jett.press(pb.clamp(1, 20) as u8, facts.as_slice())
    }

    /// {knob (0 OFF, 1 COMBAT, 2 A/A, 3 A/G), page (0 the ARMT format, 1 CBT JETT, 2 A/A, 3 A/G JETTISON), trng,
    /// edit (the program being entered, -1 none), groups (the picks: bit per top button, PB20 first), susp (0 STORE,
    /// 1 RACK, 2 PYLON, -1 none), store (a store aboard), programs [2 lines], aa_sel (-1), aa [6 loaded]: PB1, PB5,
    /// PB15, PB12, LEFT PYLON PB2, RIGHT PYLON PB14}.
    #[func]
    fn jett_state(&self, facts: PackedInt32Array) -> VarDictionary {
        let (j, f) = (&self.mpd.jett, facts.as_slice());
        let page = j.page();
        let (groups, susp) = match (page, j.editing) {
            (Page::Cbt, Some((_, p))) => (p.groups, Some(p.susp)),
            (Page::Cbt, None) => (0, Some(Susp::Store)), // fig. 1-55: STORE boxed as it opens
            (Page::Ag, _) => (j.ag_groups, Some(j.ag_effective(f))),
            _ => (0, None),
        };
        let programs: PackedStringArray =
            (0..2).map(|n| GString::from(&jettison::program_line(n, j.programs[n]))).collect();
        let aa: VarArray = (0..6).map(|k| jettison::aa_item_loaded(f, k).to_variant()).collect();
        vdict! {
            "knob" => i64::from(j.knob), "trng" => j.trng, "page" => match page {
                Page::Main => 0,
                Page::Cbt => 1,
                Page::Aa => 2,
                Page::Ag => 3,
            },
            "edit" => j.editing.map_or(-1, |e| e.0 as i64), "groups" => i64::from(groups),
            "susp" => susp.map_or(-1, |s| s as i64), "store" => jettison::store_aboard(f), "programs" => &programs,
            "aa_sel" => j.aa_sel.map_or(-1, |k| k as i64), "aa" => &aa,
        }
    }

    /// The SELECT JETT knob to position `v`.
    #[func]
    fn jett_knob(&mut self, v: i64) {
        self.mpd.jett.knob = v.clamp(0, 3) as u8;
    }

    #[func]
    fn jett_position(&self) -> i64 {
        i64::from(self.mpd.jett.knob)
    }

    #[func]
    fn jett_turn(&mut self, d: i64) {
        self.mpd.jett.turn(d);
    }

    /// The UFC's ENTR: the combat jettison program being entered is stored.
    #[func]
    fn jett_enter(&mut self) {
        self.mpd.jett.enter();
    }

    /// The PACS is in its training mode: the releases are simulated (HUD window 21 TRNG).
    #[func]
    fn trng(&self) -> bool {
        self.mpd.jett.trng
    }

    /// The JETT button: the pylons that leave, [[station, level (0 STORE, 1 RACK, 2 PYLON), late]].
    #[func]
    fn jett(&mut self, facts: PackedInt32Array, gear_down: bool, oride: bool) -> VarArray {
        self.mpd
            .jett
            .jett(facts.as_slice(), gear_down, oride)
            .iter()
            .map(|d| {
                let level = match d.susp {
                    Susp::Store => 0,
                    Susp::Rack => 1,
                    Susp::Pylon => 2,
                };
                varray![d.station as i64, level, d.late].to_variant()
            })
            .collect()
    }

    /// Display `u`'s RCD push button: its non-programmed recording on or off (two displays at most).
    #[func]
    fn rcd_press(&mut self, u: i64) {
        self.mpd.vtrs.rcd_press(unit(u));
    }

    /// A weapon released (the pickle): `aa` an air-to-air missile, `tof_s` its time of flight (`fm::Vtrs::release`).
    #[func]
    fn vtrs_release(&mut self, aa: bool, tof_s: f64) {
        self.mpd.vtrs.release(aa, tof_s);
    }

    /// The stick trigger's first detent held (the HUD's recording).
    #[func]
    fn vtrs_trigger(&mut self, on: bool) {
        self.mpd.vtrs.trigger = on;
    }

    /// The VTRS panel's reset knob.
    #[func]
    fn vtrs_reset(&mut self) {
        self.mpd.vtrs.reset_counter();
    }

    #[func]
    fn vtrs_enabled(&self) -> bool {
        self.mpd.vtrs.enabled
    }

    /// The record switch at ENABLE (the VTRS panel).
    #[func]
    fn vtrs_enable(&mut self, on: bool) {
        self.mpd.vtrs.enabled = on;
    }

    /// The VTRS: {picks [option indexes, priority order], options [[pb, name]], mode (0 OFF, 1 STBY, 2 RUN), auto, cue,
    /// rcd [3] (non-programmed, by display), recording: {options [8], hud, rcd [3], any}, programmed [3] (each front
    /// display recording programmed), tape_min, eot}.
    #[func]
    fn vtrs(&self) -> VarDictionary {
        let v = &self.mpd.vtrs;
        let r = &self.mpd.rec;
        let b = |x: &[bool]| x.iter().map(|y| y.to_variant()).collect::<VarArray>();
        let options: VarArray =
            fm::REC_OPTIONS.iter().map(|(pb, n)| varray![i64::from(*pb), *n].to_variant()).collect();
        let programmed = fm::FRONT_OPTION.map(|o| r.options[o as usize]);
        vdict! {
            "picks" => &v.picks.iter().map(|p| i64::from(*p)).collect::<PackedInt64Array>(), "options" => &options,
            "mode" => i64::from(v.mode), "auto" => v.auto, "cue" => v.cue, "rcd" => &b(&v.rcd),
            "recording" => &vdict! { "options" => &b(&r.options), "hud" => r.hud, "rcd" => &b(&r.rcd), "any" => r.any() },
            "programmed" => &b(&programmed), "tape_min" => v.tape_min, "eot" => v.tape_min <= 0.0,
        }
    }
}

fn bools(a: &VarArray) -> Vec<bool> {
    a.iter_shared().map(|v| v.booleanize()).collect()
}
