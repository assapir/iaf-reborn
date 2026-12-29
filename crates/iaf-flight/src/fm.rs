//! The flight model a flight flies: the original game's ([`Aircraft`]) or the Modern IAF sim's 6-DoF ([`SixDof`]),
//! chosen by the flight data. A `bd.ibx` section with `Model = 6dof` flies the 6-DoF; the original game's sections
//! have no `Model` key, so it never reaches it (modern-iaf/docs/flight-model.md §9.12).

use crate::aircraft::{Aircraft, ApView, Controls, Start, State};
use crate::autopilot::Host;
use crate::sixdof::flight::SixDof;
use crate::sixdof::jets;
use crate::{Envelope, Params};

pub enum Fm {
    Original(Box<Aircraft>),
    SixDof(Box<SixDof>),
}

impl Fm {
    /// Starts type `name` loaded as `params` / `envelope`: the 6-DoF when its section asked for it
    /// ([`Params::model_6dof`], read with the section: no extra file read) and the 6-DoF has the jet
    /// ([`jets::by_type`]), else the original model.
    pub fn start(name: &str, params: Params, envelope: Envelope, st: Start) -> Fm {
        Fm::start_with(name, params, envelope, st, false)
    }

    /// [`Fm::start`], with `cft` the jet's optional conformal tanks on ([`jets::Jet::with_cft`]; a jet without the
    /// option, and the original model, fly as they are).
    pub fn start_with(name: &str, params: Params, envelope: Envelope, st: Start, cft: bool) -> Fm {
        let jet = jets::by_type(name).filter(|_| params.model_6dof);
        match jet.map(|j| if cft { j.with_cft() } else { j }) {
            Some(jet) => Fm::SixDof(Box::new(SixDof::start(params, envelope, jet, st))),
            None => Fm::Original(Box::new(Aircraft::start(params, envelope, st))),
        }
    }

    /// The scene frame's origin moved by `d` (east, north, m; rendering.md §11).
    pub fn rebase_origin(&mut self, d: [f64; 2]) {
        match self {
            Fm::Original(a) => a.rebase_origin(d),
            Fm::SixDof(s) => s.rebase_origin(d),
        }
    }

    pub fn original(&mut self) -> Option<&mut Aircraft> {
        match self {
            Fm::Original(a) => Some(a),
            Fm::SixDof(_) => None,
        }
    }

    pub fn original_ref(&self) -> Option<&Aircraft> {
        match self {
            Fm::Original(a) => Some(a),
            Fm::SixDof(_) => None,
        }
    }

    /// The 6-DoF's start sequence and its switches (the canopy, `sixdof::start::Start`); None on the original model.
    pub fn sequence(&self) -> Option<&crate::sixdof::start::Start> {
        match self {
            Fm::SixDof(s) => Some(s.sequence()),
            Fm::Original(_) => None,
        }
    }

    pub fn sequence_mut(&mut self) -> Option<&mut crate::sixdof::start::Start> {
        match self {
            Fm::SixDof(s) => Some(s.sequence_mut()),
            Fm::Original(_) => None,
        }
    }

    pub fn step(&mut self, dt: f64) {
        match self {
            Fm::Original(a) => a.step(dt),
            Fm::SixDof(s) => s.step(dt),
        }
    }

    pub fn state(&self) -> State {
        match self {
            Fm::Original(a) => a.state(),
            Fm::SixDof(s) => s.state(),
        }
    }

    /// The AoA the cockpit shows, deg: the original's α; the 6-DoF's probe ([`SixDof::indicated_aoa`]).
    pub fn indicated_aoa(&self) -> f32 {
        match self {
            Fm::Original(a) => a.state().alpha.to_degrees(),
            Fm::SixDof(s) => s.indicated_aoa() as f32,
        }
    }

    /// The 6-DoF's trailing-edge flaps, deg down (the flaperons' droop); none on the original model and on a jet
    /// whose flaps are not flaperons (the Ra'am's, on its flap switch: its model keeps its flap key).
    pub fn tef_deg(&self) -> Option<f32> {
        match self {
            Fm::SixDof(s) if s.jet.tef_deg > 0.0 && s.jet.flap_switch.is_none() => Some(s.surfaces().dtef as f32),
            _ => None,
        }
    }

    /// The F-15s' buffet at high angle of attack ([`SixDof::buffet_level`]); 0 on the original model.
    pub fn buffet_level(&self) -> f64 {
        match self {
            Fm::SixDof(s) => s.buffet_level(),
            _ => 0.0,
        }
    }

    /// The 6-DoF's limits so far ([`SixDof::limits`]); none on the original model.
    pub fn limits(&self) -> Option<crate::sixdof::flight::LimitsState> {
        match self {
            Fm::SixDof(s) => Some(s.limits()),
            _ => None,
        }
    }

    pub fn params(&self) -> &Params {
        match self {
            Fm::Original(a) => &a.params,
            Fm::SixDof(s) => &s.params,
        }
    }

    pub fn stick(&self) -> (f32, f32) {
        match self {
            Fm::Original(a) => a.stick(),
            Fm::SixDof(s) => s.stick(),
        }
    }

    /// The roll trim and the stick the roll command takes (the 6-DoF adds its trim inside the control system: the
    /// stick itself).
    pub fn roll_trim(&self) -> f32 {
        match self {
            Fm::Original(a) => a.roll_trim(),
            Fm::SixDof(s) => s.roll_trim(),
        }
    }

    pub fn roll_stick(&self) -> f32 {
        match self {
            Fm::Original(a) => a.roll_stick(),
            Fm::SixDof(s) => s.stick().0,
        }
    }

    /// The 6-DoF's [`SixDof::corner_speed`]; None on the original model.
    pub fn corner_speed(&self) -> Option<f32> {
        match self {
            Fm::Original(_) => None,
            Fm::SixDof(s) => s.corner_speed(),
        }
    }

    pub fn engine_on(&self) -> bool {
        match self {
            Fm::Original(a) => a.engine_on,
            Fm::SixDof(s) => s.engine_on,
        }
    }

    pub fn vortex(&self) -> bool {
        self.original_ref().is_some_and(|a| a.vortex)
    }

    pub fn ground_height(&self) -> f32 {
        match self {
            Fm::Original(a) => a.ground_height,
            Fm::SixDof(s) => s.ground_height,
        }
    }

    pub fn gear_clearance(&self) -> f32 {
        match self {
            Fm::Original(a) => a.gear_clearance,
            Fm::SixDof(s) => s.gear_clearance,
        }
    }

    pub fn internal_fuel_kg(&self) -> f32 {
        match self {
            Fm::Original(a) => a.internal_fuel_kg(),
            Fm::SixDof(s) => s.internal_fuel_kg(),
        }
    }

    /// The F-16's fuel quantity indicator at its FUEL QTY SEL knob: [the FR pointer, the AL pointer, the totalizer],
    /// lb (the 6-DoF's tanks, `sixdof::fuel`). The original model has one tank and no knob: NORM, its internal fuel
    /// split in two.
    pub fn fuel_gauge(&self) -> [f64; 3] {
        match self {
            Fm::SixDof(s) => s.fuel_gauge(),
            Fm::Original(a) => {
                let total = a.state().fuel_kg as f64 / crate::units::LB;
                let half = total.min(a.internal_fuel_kg() as f64 / crate::units::LB) / 2.0;
                [half, half, total]
            }
        }
    }

    /// The F-16's [AFT, FWD] FUEL LOW caution lights: the 6-DoF's reservoirs; the original model's one tank under
    /// 500 and 800 lb (inferred: the reservoirs drained alike).
    pub fn fuel_low(&self) -> [bool; 2] {
        match self {
            Fm::SixDof(s) => s.fuel_low(),
            Fm::Original(a) => {
                let total = a.state().fuel_kg as f64 / crate::units::LB;
                [total < 500.0, total < 800.0]
            }
        }
    }

    pub fn fuel_capacity_kg(&self) -> f32 {
        match self {
            Fm::Original(a) => a.fuel_capacity_kg(),
            Fm::SixDof(s) => s.fuel_capacity_kg(),
        }
    }

    pub fn fuel_flow(&self) -> f32 {
        match self {
            Fm::Original(a) => a.fuel_flow,
            Fm::SixDof(s) => s.fuel_flow,
        }
    }

    pub fn set_ground_height(&mut self, h: f32) {
        match self {
            Fm::Original(a) => a.ground_height = h,
            Fm::SixDof(s) => s.set_ground_height(h),
        }
    }

    pub fn set_engine_on(&mut self, on: bool) {
        match self {
            Fm::Original(a) => a.set_engine(on),
            Fm::SixDof(s) => s.set_engine_on(on),
        }
    }

    /// The "start engine" command (the 6-DoF's start sequence); the original model starts by any throttle command.
    pub fn start_engine(&mut self) {
        if let Fm::SixDof(s) = self {
            s.start_engine();
        }
    }

    /// One start-up checklist step by its key (the 6-DoF's, IAF 2026's start-up mission); the original model none.
    pub fn start_step(&mut self, step: &str) -> Result<(), &'static str> {
        match self {
            Fm::SixDof(s) => s.start_step(step),
            Fm::Original(_) => Ok(()),
        }
    }

    /// A start-up checklist switch set (the 6-DoF's `start_switch`: `want` 1 on, -1 off, 0 the other way).
    pub fn start_switch(&mut self, step: &str, want: i8) -> Result<(), &'static str> {
        match self {
            Fm::SixDof(s) => s.start_switch(step, want),
            Fm::Original(_) => Ok(()),
        }
    }

    /// A start-up checklist switch's position: always on in the original model.
    pub fn start_on(&self, step: &str) -> bool {
        match self {
            Fm::SixDof(s) => s.start_on(step),
            Fm::Original(_) => true,
        }
    }

    /// The position of a switch of three positions (the 6-DoF's `start_position`: MAIN PWR 0..2, the JFS -1..1, RDR ALT
    /// 0..2): in the original model MAIN PWR and RDR ALT on (2), the JFS at OFF.
    pub fn start_position(&self, step: &str) -> i8 {
        match self {
            Fm::SixDof(s) => s.start_position(step),
            Fm::Original(_) => 2 * i8::from(step != "starter"),
        }
    }

    /// A fuel or brake switch set (the 6-DoF's `set_switch`); the original model has none (false).
    pub fn set_switch(&mut self, name: &str, pos: i8) -> bool {
        match self {
            Fm::SixDof(s) => s.set_switch(name, pos),
            Fm::Original(_) => false,
        }
    }

    /// A fuel or brake switch's position (the 6-DoF's `switch`); -1 in the original model.
    pub fn switch(&self, name: &str) -> i8 {
        match self {
            Fm::SixDof(s) => s.switch(name),
            Fm::Original(_) => -1,
        }
    }

    /// The INS knob's position (the 6-DoF's, 0 OFF .. 5 ATT): NAV (3) in the original model.
    pub fn ins_knob(&self) -> u8 {
        match self {
            Fm::SixDof(s) => s.ins_knob(),
            Fm::Original(_) => 3,
        }
    }

    /// The INS alignment (the 6-DoF's: seconds run, its length, done); the original model's is always done.
    pub fn ins_status(&self) -> (f64, f64, bool) {
        match self {
            Fm::SixDof(s) => s.ins_status(),
            Fm::Original(_) => (0.0, 0.0, true),
        }
    }

    /// The F-15E's INS: (on HOLD, a GC alignment); the original model's neither.
    pub fn ins_mode(&self) -> (bool, bool, bool) {
        match self {
            Fm::SixDof(s) => s.ins_mode(),
            Fm::Original(_) => (false, false, false),
        }
    }

    /// A new present position entered: the F-15E's INS realigns as GC in an alignment mode on the ground.
    pub fn ins_new_pp(&mut self) -> bool {
        match self {
            Fm::SixDof(s) => s.ins_new_pp(),
            Fm::Original(_) => false,
        }
    }

    /// The electrical power (0 none, 1 the battery, 2 the displays up): the original model's is always up.
    pub fn power(&self) -> u8 {
        match self {
            Fm::Original(_) => 2,
            Fm::SixDof(s) => s.power(),
        }
    }

    /// System `name` of `sixdof::start::SYSTEMS` up: always in the original model.
    pub fn system(&self, name: &str) -> bool {
        match self {
            Fm::Original(_) => true,
            Fm::SixDof(s) => s.system(name),
        }
    }

    /// The avionics up: always in the original model.
    pub fn avionics(&self) -> bool {
        match self {
            Fm::Original(_) => true,
            Fm::SixDof(s) => s.avionics(),
        }
    }

    /// The RPM the throttle goes to idle at in the start, % (the 6-DoF jet's; the original model's 20).
    pub fn lightoff_rpm(&self) -> f64 {
        match self {
            Fm::Original(_) => 20.0,
            Fm::SixDof(s) => s.lightoff_rpm(),
        }
    }

    /// The start sequence's step: "" in the original model.
    pub fn start_phase(&self) -> &'static str {
        match self {
            Fm::Original(_) => "",
            Fm::SixDof(s) => s.start_phase(),
        }
    }

    pub fn set_fuel(&mut self, kg: f32) {
        match self {
            Fm::Original(a) => a.set_fuel(kg),
            Fm::SixDof(s) => s.set_fuel(kg),
        }
    }

    /// Ours: `kg` aboard, the tanks' capacity kept (the original model has one total: [`Self::set_fuel`]).
    pub fn set_fuel_aboard(&mut self, kg: f32) {
        match self {
            Fm::Original(a) => a.set_fuel(kg),
            Fm::SixDof(s) => s.set_fuel_aboard(kg),
        }
    }

    /// Ours (air refuelling): `kg` more fuel, up to the tanks' capacity (kept).
    pub fn add_fuel(&mut self, kg: f32) {
        match self {
            Fm::Original(a) => a.add_fuel(kg),
            Fm::SixDof(s) => s.add_fuel(kg),
        }
    }

    /// The external tanks' fuel at the start, `centre_kg` of it the centreline tank's (the 6-DoF's EXT CTR gauge; the
    /// original model has one fuel figure).
    pub fn set_fuel_capacity(&mut self, extra_kg: f32, centre_kg: f32) {
        match self {
            Fm::Original(a) => a.set_fuel_capacity(extra_kg),
            Fm::SixDof(s) => s.set_fuel_capacity(extra_kg, centre_kg),
        }
    }

    /// Ours: external tanks leave with their fuel, `ext_kg` of capacity staying (6-DoF). False: the original model,
    /// which has one total (`set_fuel`).
    pub fn jettison_tanks(&mut self, ext_kg: f32, centre_kg: f32) -> bool {
        match self {
            Fm::Original(_) => false,
            Fm::SixDof(s) => {
                s.jettison_tanks(ext_kg, centre_kg);
                true
            }
        }
    }

    pub fn set_stores(&mut self, mass_kg: f32, di_left: f32, di_right: f32) {
        match self {
            Fm::Original(a) => a.set_stores(mass_kg, di_left, di_right),
            Fm::SixDof(s) => s.set_stores(mass_kg, di_left, di_right),
        }
    }

    pub fn set_unlimited_fuel(&mut self, on: bool) {
        match self {
            Fm::Original(a) => a.unlimited_fuel = on,
            Fm::SixDof(s) => s.unlimited_fuel = on,
        }
    }
}

impl Host for Fm {
    fn flap_lever(&self) -> bool {
        match self {
            Fm::Original(_) => true,
            Fm::SixDof(s) => s.jet.flap_switch.is_some(),
        }
    }
    fn ap_view(&self) -> ApView {
        match self {
            Fm::Original(a) => a.ap_view(),
            Fm::SixDof(s) => s.ap_view(),
        }
    }
    fn vmin(&self, alt: f32, g: f32) -> f32 {
        match self {
            Fm::Original(a) => a.vmin(alt, g),
            Fm::SixDof(s) => s.vmin(alt, g),
        }
    }
    fn controls(&self) -> Controls {
        match self {
            Fm::Original(a) => a.controls(),
            Fm::SixDof(s) => s.controls(),
        }
    }
    fn set_controls(&mut self, c: Controls) {
        match self {
            Fm::Original(a) => a.set_controls(c),
            Fm::SixDof(s) => s.set_controls(c),
        }
    }
    fn set_stores_trim(&mut self, on: bool) {
        match self {
            Fm::Original(a) => a.stores_trim = on,
            Fm::SixDof(s) => s.set_ap_flying(on),
        }
    }
    fn set_ai_since(&mut self, t: f64) {
        if let Fm::Original(a) = self {
            a.ai_since = t;
        }
    }
    fn set_ai_mode(&mut self, mode: u8) {
        if let Fm::Original(a) = self {
            a.ai_mode = mode;
        }
    }
    fn replace_on_ground(&mut self, x: f64, y: f64, heading: f32) {
        match self {
            Fm::Original(a) => a.replace_on_ground(x, y, heading),
            Fm::SixDof(s) => s.replace_on_ground(x, y, heading),
        }
    }
    fn set_pivot(&mut self, target: Option<f32>) {
        match self {
            Fm::Original(a) => a.set_pivot(target),
            Fm::SixDof(s) => s.set_pivot(target),
        }
    }
    fn engine_off(&mut self) {
        match self {
            Fm::Original(a) => a.engine_off(),
            Fm::SixDof(s) => s.engine_off(),
        }
    }
}
