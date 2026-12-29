//! `IafUfc`: the F-16's ICP and DED (`iaf_avionics::ufc`, modern-iaf/docs/ufc.md) for `cockpit.gd` and
//! `cockpit3d_display.gd`. Positions are UTM 36N metres (Modern IAF's mission world: x east, y north).
//!
//! The jet each call, `nav`: {e, n, alt_ft, heading, ground_kt, fuel_lbs, fuel_pph, tod, wind_from, wind_kt, bingo_lbs,
//! ins: [knob, seconds run, length, done], route: [[number, e, n, elev_ft, tos (s of the day, or < 0)], ...], stpt
//! (the route index), master (-1 NAV, 1 A-A, 0 A-G), fcr_at / tgp_at / hud_at: Vector3(e, n, elev_ft) or null}.

use crate::world::{get, num};
use godot::prelude::*;
use iaf_avionics::cmds::{Dispense, Program};
use iaf_avionics::comms::{Agency, Refusal, SILENCE_S, Sound};
use iaf_avionics::ins::Align;
use iaf_avionics::phrases;
use iaf_avionics::ufc::{
    Air, Btn, CmdsEdit, Effect, EwsView, F15Key, Ins, Nav, Stpt, UHF_PRESETS, Ufc, VHF_PRESETS, ufcd,
};

/// `nav.ews` (IafEws.cmds_state's programs / bingo / opts, with chaff, flares, mode (name), aiff, intg (-1 none, 0
/// SCAN, 1 LOS), friends, unknowns, dl, team, tracks), None when absent.
fn ews_of(d: &VarDictionary) -> Option<EwsView> {
    let e = get::<VarDictionary>(d, "ews").filter(|e| !e.is_empty())?;
    let f = |k: &str| num(&e, k).unwrap_or_default();
    let mut programs = [Program::default(); 4];
    for (i, p) in get::<VarArray>(&e, "programs").unwrap_or_default().iter_shared().take(4).enumerate() {
        let a = p.try_to::<PackedFloat64Array>().unwrap_or_default();
        let v = |j: usize| a.get(j).unwrap_or_default();
        let part = |o: usize| Dispense { bq: v(o) as u32, bi: v(o + 1), sq: v(o + 2) as u32, si: v(o + 3) };
        programs[i] = Program { chaff: part(0), flare: part(4) };
    }
    let bingo = get::<PackedInt64Array>(&e, "bingo").unwrap_or_default();
    let opts = get::<PackedByteArray>(&e, "opts").unwrap_or_default();
    let intg = f("intg") as i64;
    Some(EwsView {
        programs,
        bingo: [0, 1].map(|i| bingo.get(i).unwrap_or_default().max(0) as u32),
        opts: [0, 1, 2, 3].map(|i| opts.get(i).is_some_and(|v| v != 0)),
        chaff: f("chaff") as u32,
        flares: f("flares") as u32,
        mode: get::<GString>(&e, "mode").map(|s| s.to_string()).unwrap_or_default(),
        aiff: get(&e, "aiff").unwrap_or(false),
        intg: (intg >= 0).then_some(intg == 1),
        friends: f("friends") as u32,
        unknowns: f("unknowns") as u32,
        dl: get(&e, "dl").unwrap_or(false),
        team: f("team") as u32,
        tracks: f("tracks") as u32,
    })
}

/// The INS's state from the dictionary's `ins` (read alone: `air_of` needs no route).
fn ins_of(d: &VarDictionary) -> Ins {
    let ins = get::<VarArray>(d, "ins").unwrap_or_default();
    let x = |i: usize| ins.get(i).and_then(|v| v.try_to::<f64>().ok()).unwrap_or_default();
    Ins {
        knob: x(0) as u8,
        elapsed_s: x(1),
        need_s: x(2),
        aligned: ins.get(3).and_then(|v| v.try_to::<bool>().ok()).unwrap_or(true),
    }
}

fn nav_of(d: &VarDictionary) -> Nav {
    let f = |k: &str| num(d, k).unwrap_or_default();
    let x = |a: &VarArray, i: usize| a.get(i).and_then(|v| v.try_to::<f64>().ok()).unwrap_or_default();
    let route = get::<VarArray>(d, "route")
        .unwrap_or_default()
        .iter_shared()
        .filter_map(|v| v.try_to::<VarArray>().ok())
        .map(|a| Stpt {
            number: x(&a, 0) as u8,
            e: x(&a, 1),
            n: x(&a, 2),
            elev_ft: x(&a, 3),
            tos_s: Some(x(&a, 4)).filter(|t| *t >= 0.0),
        })
        .collect();
    let at = |k: &str| get::<Vector3>(d, k).map(|v| [v.x.into(), v.y.into(), v.z.into()]);
    let master = f("master") as i64;
    Nav {
        e: f("e"),
        n: f("n"),
        alt_ft: f("alt_ft"),
        heading_deg: f("heading"),
        ground_kt: f("ground_kt"),
        fuel_lbs: f("fuel_lbs"),
        fuel_pph: f("fuel_pph"),
        tod_s: f("tod"),
        wind_from_deg: f("wind_from"),
        wind_kt: f("wind_kt"),
        bingo_lbs: f("bingo_lbs"),
        ins: ins_of(d),
        route,
        stpt: usize::try_from(f("stpt") as i64).unwrap_or(0),
        master_aa: (master >= 0).then_some(master == 1),
        fcr_at: at("fcr_at"),
        tgp_at: at("tgp_at"),
        hud_at: at("hud_at"),
        ews: ews_of(d),
        zone: get::<GString>(d, "zone").map(|z| z.to_string()).filter(|z| !z.is_empty()),
        awacs_at: at("awacs_at"),
        tanker_at: at("tanker_at"),
        mate_at: at("mate_at"),
    }
}

/// The F-15I's `nav` beyond the F-16's: kcas, ktas, agl_ft (the radar altimeter's height, absent when it is off), ap
/// (the autopilot's mode), the navigation pod's tf_rdr (absent without a TFR), tf_operating, tf_mode, flir (absent
/// without a NAV FLIR), black_hot, and for the INS (with `ins`) ins_mode [held, gc, degraded] (IafFlight.ins_mode) and
/// airborne.
fn air_of(d: &VarDictionary) -> Air {
    let small = |k: &str| num(d, k).map(|v| v.clamp(0.0, 255.0) as u8);
    let ins = ins_of(d);
    let mode = get::<VarArray>(d, "ins_mode").unwrap_or_default();
    let flag = |i: usize| mode.get(i).and_then(|v| v.try_to::<bool>().ok()).unwrap_or(false);
    Air {
        align: Align {
            knob: ins.knob,
            ran_s: ins.elapsed_s,
            need_s: ins.need_s,
            aligned: ins.aligned,
            held: flag(0),
            gc: flag(1),
            degraded: flag(2),
            airborne: get(d, "airborne").unwrap_or(false),
        },
        ins_out: get(d, "ins_out").unwrap_or(false),
        attitude: [num(d, "pitch").unwrap_or_default(), num(d, "roll").unwrap_or_default()],
        kcas: num(d, "kcas").unwrap_or_default(),
        steer: small("steer_mode").unwrap_or_default(),
        ktas: num(d, "ktas").unwrap_or_default(),
        mach: num(d, "mach").unwrap_or_default(),
        agl_ft: num(d, "agl_ft"),
        ap: small("ap").unwrap_or(0),
        ap_ralt: get(d, "ap_ralt").unwrap_or(false),
        tf_rdr: small("tf_rdr"),
        tf_operating: get(d, "tf_operating").unwrap_or(false),
        tf_mode: get::<GString>(d, "tf_mode").map(|s| s.to_string()).unwrap_or_default(),
        flir: small("flir"),
        black_hot: get(d, "black_hot").unwrap_or(false),
        dlvry: iaf_avionics::delivery::Submode::from_name(
            &get::<GString>(d, "dlvry").map(|s| s.to_string()).unwrap_or_default(),
        ),
        ret_mr: num(d, "ret_mr").unwrap_or_default(),
    }
}

fn stpt_dict(i: i64, p: Stpt) -> VarDictionary {
    vdict! {
        "index" => i, "number" => i64::from(p.number), "e" => p.e, "n" => p.n, "elev_ft" => p.elev_ft,
        "tos" => &p.tos_s.map_or(Variant::nil(), |t| t.to_variant()),
    }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafUfc {
    ufc: Ufc,
}

#[godot_api]
impl IafUfc {
    /// ICP key `btn` (`ufc::Btn::from_id`: 0–9, 10 ENTR, 11 RCL, 12 LIST, 13 COM1, 14 COM2, 15 IFF, 16 / 17 DCS up /
    /// down, 18 RTN, 19 SEQ, 20 INC, 21 DEC). Returns what the host applies: {kind: "steer" {index}, "edit" {index,
    /// number, e, n, elev_ft, tos}, "mark" {number, e, n, elev_ft (NaN: the ground under it)}, "bingo" {value},
    /// "master" {aa}, "cmds_program" {index, flare, d [bq, bi, sq, si]}, "cmds_bingo" {chaff, flares}, "cmds_opts"
    /// {opts}}, for the F-15I's UFC "autopilot" {mode}, "nav_flir" {action}, "tf_scp" {ft}, "ins_pp"; or {}.
    #[func]
    fn press(&mut self, btn: i64, nav: VarDictionary) -> VarDictionary {
        let Some(b) = Btn::from_id(btn) else { return VarDictionary::new() };
        effect(self.ufc.press(b, &nav_of(&nav)))
    }

    /// The F-15I's UFC key `key` (`ufc::F15Key::from_id`: command 250's numbers, docs/f15i.md §4.5; the F-15C
    /// Baz's display's own, `ufc::ufcd::Key::from_id`). Returns as press.
    #[func]
    fn f15_press(&mut self, key: i64, nav: VarDictionary) -> VarDictionary {
        if let Some(k) = ufcd::Key::from_id(key).filter(|_| self.ufc.f15.ufcd) {
            return effect(self.ufc.ufcd_press(k, &nav_of(&nav), &air_of(&nav)));
        }
        let Some(k) = F15Key::from_id(key) else { return VarDictionary::new() };
        effect(self.ufc.f15_press(k, &nav_of(&nav), &air_of(&nav)))
    }

    /// The F-15I's UFC: six rows of 20 characters. `nav` also carries the F-15's view (`air_of`).
    #[func]
    fn f15_lines(&self, nav: VarDictionary) -> PackedStringArray {
        self.ufc.f15_lines(&nav_of(&nav), &air_of(&nav)).iter().map(GString::from).collect()
    }

    /// The unit is the F-15C Baz's up-front control display (its definition's `ufcd`; `ufc::ufcd`).
    #[func]
    fn set_ufcd(&mut self) {
        self.ufc.f15.ufcd = true;
    }

    /// The UFCD's page (`Ufc::ufcd`; `nav` as f15_lines): {tabs, left, right [[text, boxed] each], title, radios [2],
    /// jet [4], point [4], status [4] (texts), scratch, cursor (-1 none; 0-4 the left options, 5-9 the right)}.
    #[func]
    fn ufcd(&self, nav: VarDictionary) -> VarDictionary {
        let s = self.ufc.ufcd(&nav_of(&nav), &air_of(&nav));
        let cells =
            |c: &[ufcd::Cell]| c.iter().map(|x| varray![x.text.as_str(), x.boxed].to_variant()).collect::<VarArray>();
        let texts = |t: &[String]| t.iter().map(GString::from).collect::<PackedStringArray>();
        vdict! {
            "tabs" => &cells(&s.tabs), "left" => &cells(&s.left), "right" => &cells(&s.right), "title" => s.title.as_str(),
            "radios" => &texts(&s.radios), "jet" => &texts(&s.jet), "point" => &texts(&s.point),
            "status" => &texts(&s.status), "scratch" => s.scratch.as_str(), "cursor" => s.cursor.map_or(-1, i64::from),
        }
    }

    /// The F-15C's consoles' radio, TACAN and ILS controls (`Ufc::panel`, `Ufc::set_panel`): `name`'s position (-1:
    /// another name), and `name` turned to `v`.
    #[func]
    fn panel(&self, name: GString) -> i64 {
        self.ufc.panel(&name.to_string()).unwrap_or(-1)
    }

    #[func]
    fn set_panel(&mut self, name: GString, v: i64) -> bool {
        self.ufc.set_panel(&name.to_string(), v)
    }

    /// The F-15I's INS model fitted with its drift rate (NM an hour: the aircraft definition's `ins.drift_nm_h`; 0, the
    /// default, none: the steering stays exact).
    #[func]
    fn f15_ins_fit(&mut self, drift_nm_h: f64) {
        self.ufc.f15_ins_fit(drift_nm_h);
    }

    /// The F-15I's frame (`Ufc::f15_step`, `dt` s; `nav` as f15_lines): the INS, the TACAN fix, the IFF's phasing.
    /// Returns {offset: Vector2(e, n) m (where the steering and displays put the jet less the truth), title (the
    /// alignment's HUD titling), source (PP keeping: INS, MN, TCN, A/D), mode4_caution, m4_light
    /// and m4_audio (the REPLY light and tone), mode3 (the code replied),
    /// emergency, bst: Vector2(az, el) the NAV FLIR boresight (mr), navigating (the INS navigates: `ins::Align`)}.
    #[func]
    fn f15_step(&mut self, dt: f64, nav: VarDictionary) -> VarDictionary {
        let (n, a) = (nav_of(&nav), air_of(&nav));
        self.ufc.f15_step(dt, &n, &a);
        let o = self.ufc.f15_ins_offset(&a.align);
        let f = &self.ufc.f15.nav;
        vdict! {
            "offset" => Vector2::new(o[0] as f32, o[1] as f32), "title" => self.ufc.f15_ins_title(&a.align),
            "source" => f.ins.source.name(), "mode4_caution" => f.iff.mode4_caution(),
            "m4_light" => f.iff.reply_light(), "m4_audio" => f.iff.reply_audio(),
            "mode3" => i64::from(self.ufc.f15_mode3()), "emergency" => f.iff.emergency,
            "bst" => Vector2::new(f.bst[0] as f32, f.bst[1] as f32), "navigating" => a.align.navigating(),
        }
    }

    /// An IFF switch on the remote intercom panel or the seat (`Ufc::f15_iff_switch`: "m4", "crypto", "master",
    /// "reply", "antenna", "eject"; the F-15C's "m4_code", "m1", "m2", "m3", "mc"); false: no such switch.
    #[func]
    fn f15_iff_switch(&mut self, name: GString, v: i64) -> bool {
        self.ufc.f15_iff_switch(&name.to_string(), v.clamp(0, 2) as u8)
    }

    /// The remote intercom panel's IFF switch `name` ([`Self::f15_iff_switch`]'s names and values), -1 for another.
    #[func]
    fn f15_iff_state(&self, name: GString) -> i64 {
        let i = &self.ufc.f15.nav.iff;
        match name.to_string().as_str() {
            "m4" => i.m4.into(),
            "crypto" => i.crypto.into(),
            "master" => i.master.into(),
            "reply" => i.reply.into(),
            "antenna" => i.antenna.into(),
            "m4_code" => i64::from(i.m4 == 2),
            "m1" => self.ufc.xpdr.on[0].into(),
            "m2" => self.ufc.xpdr.on[1].into(),
            "m3" => self.ufc.xpdr.on[2].into(),
            "mc" => self.ufc.xpdr.on[3].into(),
            _ => -1,
        }
    }

    /// The MODE 4 caution: a mode 4 selected with the codes zeroized.
    #[func]
    fn f15_mode4_caution(&self) -> bool {
        self.ufc.f15.nav.iff.mode4_caution()
    }

    /// The precision velocity update (A/G radar PVU): the INS's drift rate taken out (`ins::InsNav::pvu`).
    #[func]
    fn f15_pvu(&mut self) {
        self.ufc.f15.nav.ins.pvu();
    }

    /// The INS's velocity error (m/s east, north; `ins::InsNav::vel_err`).
    #[func]
    fn f15_ins_vel_err(&self) -> Vector2 {
        let v = self.ufc.f15.nav.ins.vel_err();
        Vector2::new(v[0] as f32, v[1] as f32)
    }

    /// The DED's five lines of 24 characters.
    #[func]
    fn lines(&self, nav: VarDictionary) -> PackedStringArray {
        self.ufc.lines(&nav_of(&nav)).iter().map(GString::from).collect()
    }

    /// The selected TACAN station in reach: {name, bearing (°, grid), range_m (0 in REC), aa (A/A: another aircraft, for
    /// the HSI alone)}, {} none.
    #[func]
    fn tacan(&self, nav: VarDictionary) -> VarDictionary {
        self.ufc.tacan(&nav_of(&nav)).map_or_else(VarDictionary::new, |(name, b, r)| {
            vdict! { "name" => name, "bearing" => b, "range_m" => r, "aa" => self.ufc.tcn_mode == 2 }
        })
    }

    /// The F-15I's ADF (`Ufc::adf`): {name, bearing (true °)} of the transmitter on UHF 1; {} with ADF off or none in
    /// reach.
    #[func]
    fn adf(&self, nav: VarDictionary) -> VarDictionary {
        self.ufc
            .adf(&nav_of(&nav))
            .map_or_else(VarDictionary::new, |(name, b)| vdict! { "name" => name, "bearing" => b })
    }

    /// The F-15I's HUD CG (`Ufc::f15_cg`): the command ground speed (kt) while DATA 2's CG is selected, -1 none.
    #[func]
    fn cg(&self, nav: VarDictionary) -> i64 {
        self.ufc.f15_cg(&nav_of(&nav)).unwrap_or(-1)
    }

    /// The settings the cockpit reads: {page, alow_ft, floor_ft, tcn_chan, tcn_y, tcn_mode, uhf_khz, vhf_khz, backup
    /// (the backup panel's channel, 0 none), auto_seq, laser_code, bull, bull_no}; for the F-35I's CNI also uhf_preset,
    /// vhf_preset (0 a typed frequency), xpdr_on [modes 1, 2, 3/A, C], xpdr_codes [1, 2, 3/A] and ident_until (tod);
    /// for the F-15I's UFC tcn_on, adf (UHF 1's ADF), f15_page, f15_speed (the HUD's and ADI's speed: 0 C, 1 T, 2 G),
    /// f15_ralt (the radar altitude shown), f15_cg (DATA 2's CG selected for the HUD), law (LAW enabled; its height alow_ft), ils_on and emis (EMIS LMT).
    #[func]
    fn state(&self) -> VarDictionary {
        let u = &self.ufc;
        vdict! {
            "page" => u.page.name(), "alow_ft" => u.alow_ft, "floor_ft" => u.floor_ft,
            "tcn_chan" => i64::from(u.tcn_chan), "tcn_y" => u.tcn_y, "tcn_mode" => i64::from(u.tcn_mode),
            "uhf_khz" => i64::from(u.uhf.khz(&UHF_PRESETS)), "vhf_khz" => i64::from(u.vhf.khz(&VHF_PRESETS)),
            "backup" => i64::from(u.uhf_backup.unwrap_or(0)), "auto_seq" => u.auto_seq,
            "laser_code" => i64::from(u.laser_code), "bull" => u.bull, "bull_no" => i64::from(u.bull_no),
            "uhf_preset" => u.uhf.manual.map_or(i64::from(u.uhf.preset), |_| 0),
            "vhf_preset" => u.vhf.manual.map_or(i64::from(u.vhf.preset), |_| 0),
            "xpdr_on" => &u.xpdr.on.iter().map(|b| b.to_variant()).collect::<VarArray>(),
            "xpdr_codes" => &u.xpdr.codes.iter().map(|c| i64::from(*c)).collect::<PackedInt64Array>(),
            "ident_until" => u.xpdr.ident_until,
            "tcn_on" => u.tcn_on, "adf" => u.f15.adf, "f15_page" => u.f15.page.name(),
            "f15_speed" => i64::from(u.f15.speed), "f15_cg" => u.f15.cg,
            "f15_ralt" => u.f15.ralt, "law" => u.f15.law, "ils_on" => u.f15.ils_on, "emis" => u.f15.emis,
        }
    }

    /// The IFF IDENT button at `tod` (time of day, s): the transponder's IDENT for 18 s.
    #[func]
    fn ident(&mut self, tod: f64) {
        self.ufc.ident(tod);
    }

    /// The TACAN tuned to the station nearest UTM 36N (e, n): the jet's home base at the start.
    #[func]
    fn tune_nearest(&mut self, e: f64, n: f64) {
        self.ufc.tune_nearest(e, n);
    }

    /// The F-15I's UHF 1 on the home base's tower preset (the station nearest UTM 36N (e, n)), at the start.
    #[func]
    fn tune_home_uhf(&mut self, e: f64, n: f64) {
        self.ufc.tune_home_uhf(e, n);
    }

    /// The F-15I's radios (`iaf_avionics::comms`, docs/f15i.md §4.5): what they make of the line `template` with `args`
    /// (`tower`: the speaking tower's base name, `exchange`: inside its exchange; `phrases::agency`). {heard (false: no
    /// radio hears it), sound ("clear", "cipher" the KY-58's noise, "garbled"), radio (0 UHF 1, 1 UHF 2), gain (that
    /// radio's volume knob), agency (`Agency::code`), guard}.
    #[func]
    fn hear(&self, template: GString, args: VarArray, tower: GString, exchange: bool) -> VarDictionary {
        let args: Vec<String> = args.iter_shared().map(|v| v.stringify().to_string()).collect();
        let (a, guard) = phrases::agency(&template.to_string(), &args, &tower.to_string(), exchange);
        let c = &self.ufc.f15.comms;
        let h = c.hear(self.ufc.f15_khz(), a, guard);
        let sound = match h.map(|h| h.sound) {
            Some(Sound::Cipher) => "cipher",
            Some(Sound::Garbled) => "garbled",
            _ => "clear",
        };
        let k = h.map_or(c.tx, |h| h.radio);
        vdict! {
            "heard" => h.is_some(), "sound" => sound, "radio" => k as i64, "gain" => c.radio_gain(k),
            "agency" => a.code(), "guard" => guard,
        }
    }

    /// Whether the player's call reaches `kind` ("tower" of base `tower`, "eitam", "tanker", "flight"): {ok, radio (0
    /// UHF 1, 1 UHF 2), why ("off", "tune", "plain", "garbled", "fill"), preset (the one to tune, for "tune")}.
    #[func]
    fn reach(&self, kind: GString, tower: GString) -> VarDictionary {
        let a = match kind.to_string().as_str() {
            "tower" => phrases::tower_station(&tower.to_string()).map_or(Agency::Own, Agency::Tower),
            "eitam" => Agency::Eitam,
            "tanker" => Agency::Tanker,
            "flight" => Agency::Flight,
            _ => Agency::Own,
        };
        match self.ufc.f15.comms.reach(self.ufc.f15_khz(), a) {
            Ok(k) => vdict! { "ok" => true, "radio" => k as i64 },
            Err(r) => {
                let (why, k, p) = match r {
                    Refusal::Off(k) => ("off", k, 0),
                    Refusal::Tune(k, p) => ("tune", k, p),
                    Refusal::Plain(k) => ("plain", k, 0),
                    Refusal::Secure(k) => ("secure", k, 0),
                    Refusal::Garbled(k) => ("garbled", k, 0),
                    Refusal::Fill(k) => ("fill", k, 0),
                };
                vdict! { "ok" => false, "why" => why, "radio" => k as i64, "preset" => i64::from(p) }
            }
        }
    }

    /// The throttle's microphone switch: forward (0) transmits on UHF 1, aft (1) on UHF 2 (TO p. 1-116).
    #[func]
    fn comm_switch(&mut self, radio: i64) {
        self.ufc.f15.comms.tx = usize::from(radio == 1);
    }

    /// The radios' levels and switches for the sounds and the cockpit: {khz1, khz2 (each radio's frequency), uhf1,
    /// uhf2, r3, r4, brt, ics, wpn, tacan, ils (0–1), tx, both_tx, only (the cipher text selector at ONLY), jam, mic
    /// (the MIC switch: 0 OFF, 1 ON, 2 RAD ORIDE)}.
    #[func]
    fn comms_state(&self) -> VarDictionary {
        let c = &self.ufc.f15.comms;
        let khz = self.ufc.f15_khz();
        vdict! {
            "khz1" => i64::from(khz[0]), "khz2" => i64::from(khz[1]),
            "uhf1" => c.uhf[0].vol, "uhf2" => c.uhf[1].vol, "r3" => c.r3, "r4" => c.r4, "brt" => c.brt,
            "ics" => c.ics, "wpn" => c.wpn, "tacan" => c.tacan, "ils" => c.ils, "tx" => c.tx as i64,
            "both_tx" => c.both_tx, "only" => c.ky.only, "jam" => c.jam, "mic" => i64::from(c.mic),
        }
    }

    /// A knob's level `v` (0–1) by name (`Comms::level_mut`: uhf1, uhf2, r3, r4, brt, ics, wpn, tacan, ils); the
    /// switches "only" (the cipher text selector, 1 ONLY), "mic" (0 OFF, 1 ON, 2 RAD ORIDE) and "jam" (the
    /// enemy's comms jamming, a mission's data).
    #[func]
    fn set_level(&mut self, name: GString, v: f64) {
        let c = &mut self.ufc.f15.comms;
        match name.to_string().as_str() {
            "only" => c.ky.only = v > 0.5,
            "jam" => c.jam = v > 0.5,
            "mic" => c.mic = (v.round() as i64).clamp(0, 2) as u8,
            n => {
                if let Some(l) = c.level_mut(n) {
                    *l = v.clamp(0.0, 1.0);
                }
            }
        }
    }

    /// The Morse ident of the base `name`'s localizer (`ils`) or TACAN (`iaf_avionics::ident`), one loop of 16-bit mono
    /// samples at 8 kHz; empty for a place without one.
    #[func]
    fn station_ident(name: GString, ils: bool) -> PackedByteArray {
        let s = iaf_avionics::ident::samples(&name.to_string(), ils);
        s.iter().flat_map(|v| v.to_le_bytes()).collect()
    }

    /// The voice warning silence pushbutton at `tod` (s of the day): the voice warnings and tones silenced a minute.
    #[func]
    fn silence(&mut self, tod: f64) {
        self.ufc.f15.comms.silence_until = tod + SILENCE_S;
    }

    /// The voice warnings silenced at `tod`.
    #[func]
    fn silenced(&self, tod: f64) -> bool {
        self.ufc.f15.comms.silenced(tod)
    }

    /// The backup UHF panel's channel knob one channel on (the UHF goes to BACKUP).
    #[func]
    fn backup_channel(&mut self) {
        self.ufc.backup_channel();
    }

    /// The F-15I's ground beacons, UTM 36N (e, n): the stored TACAN stations (the A/G radar's beacon mode).
    #[func]
    fn beacons(&self) -> PackedVector2Array {
        self.ufc.beacons().into_iter().map(|p| Vector2::new(p[0] as f32, p[1] as f32)).collect()
    }

    /// UTM 36N (e, n) → (lon, lat) degrees.
    #[func]
    fn geo(e: f64, n: f64) -> Vector2 {
        let [lon, lat] = iaf_avionics::frame::utm36n_geo(e, n);
        Vector2::new(lon as f32, lat as f32)
    }

    /// The grid's turn from true north at UTM 36N (e, n) (°, clockwise; `frame::convergence`): a true heading is the
    /// grid one plus this (Settings.north in Modern IAF).
    #[func]
    fn north(e: f64, n: f64) -> f64 {
        iaf_avionics::frame::convergence(e, n)
    }
}

/// What a key did, for the host (press's dictionary).
fn effect(fx: Effect) -> VarDictionary {
    match fx {
        Effect::None => VarDictionary::new(),
        Effect::Steer(i) => vdict! { "kind" => "steer", "index" => i as i64 },
        Effect::Edit(i, p) => {
            let mut d = stpt_dict(i as i64, p);
            d.set("kind", "edit");
            d
        }
        Effect::Mark(p) => {
            let mut d = stpt_dict(-1, p);
            d.set("kind", "mark");
            d
        }
        Effect::Bingo(v) => vdict! { "kind" => "bingo", "value" => v },
        Effect::Master(aa) => vdict! { "kind" => "master", "aa" => aa },
        Effect::Cmds(CmdsEdit::Program { index, flare, d }) => {
            let v = PackedFloat64Array::from(&[d.bq as f64, d.bi, d.sq as f64, d.si]);
            vdict! { "kind" => "cmds_program", "index" => index as i64, "flare" => flare, "d" => &v }
        }
        Effect::Cmds(CmdsEdit::Bingo(b)) => {
            vdict! { "kind" => "cmds_bingo", "chaff" => i64::from(b[0]), "flares" => i64::from(b[1]) }
        }
        Effect::Cmds(CmdsEdit::Opts(o)) => {
            vdict! { "kind" => "cmds_opts", "opts" => &PackedByteArray::from(&o.map(u8::from)) }
        }
        Effect::Autopilot(m) => vdict! { "kind" => "autopilot", "mode" => i64::from(m) },
        Effect::ApRadar(ft) => vdict! { "kind" => "ap_radar", "ft" => ft },
        Effect::NavFlir(a) => vdict! { "kind" => "nav_flir", "action" => a },
        Effect::TfScp(ft) => vdict! { "kind" => "tf_scp", "ft" => ft },
        Effect::Dlvry(m) => vdict! { "kind" => "dlvry", "sub" => m.name() },
        Effect::HudRet(mr) => vdict! { "kind" => "hud_ret", "mr" => mr },
        Effect::InsPp => vdict! { "kind" => "ins_pp" },
        Effect::Tod(two) => vdict! { "kind" => "tod", "radio" => i64::from(two) },
    }
}
