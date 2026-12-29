//! `IafStores`: the stores of one aircraft (`iaf_avionics::stores`) for `shared/weapons/stores.gd`.

use crate::world::{get, num, vec3, vector3};
use godot::prelude::*;
use iaf_avionics::stores::{self, Category, Hang, STATIONS, Station, Stores, Weapon};

/// A station index from GDScript (negative → none).
fn idx(i: i64) -> usize {
    usize::try_from(i).unwrap_or(usize::MAX)
}

/// The [weapon id, count] pairs of a bdb `armament` {hardpoints: [id, n, id, n, ...]}.
fn pairs(d: &VarDictionary) -> Vec<(i64, i64)> {
    let h: VarArray = get::<VarDictionary>(d, "armament").and_then(|a| get(&a, "hardpoints")).unwrap_or_default();
    let n = |i: usize| {
        h.get(i).and_then(|v| v.try_to::<i64>().ok().or_else(|| v.try_to::<f64>().ok().map(|f| f as i64))).unwrap_or(0)
    };
    (0..h.len() / 2).map(|k| (n(2 * k), n(2 * k + 1))).collect()
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafStores {
    stores: Stores,
}

#[godot_api]
impl IafStores {
    /// The loadout an aircraft spawns with (`FUN_0058f110`) from the entity's and the object's armament: [[id, n] × 14].
    #[func]
    fn loadout(entity: VarDictionary, object: VarDictionary) -> VarArray {
        stores::loadout(&pairs(&entity), &pairs(&object)).iter().map(|&(id, n)| varray![id, n].to_variant()).collect()
    }

    /// The stores' weight (`iaf_tools::loadout::weigh`, both games' arming rule): `base` plus each store's mass
    /// `masses[i]` at its arm `arms[i]` (+ toward the right wing, 0 the middle): {total, left, right, moment}.
    #[func]
    fn weigh(base: f64, arms: PackedFloat64Array, masses: PackedFloat64Array) -> VarDictionary {
        let s: Vec<(f64, f64)> = arms.as_slice().iter().copied().zip(masses.as_slice().iter().copied()).collect();
        let w = iaf_tools::loadout::weigh(base, &s);
        vdict! { "total" => w.total, "left" => w.left, "right" => w.right, "moment" => w.moment }
    }

    /// stores::unmet: the needs no `gives` meets.
    #[func]
    fn unmet(needs: PackedStringArray, gives: PackedStringArray) -> PackedStringArray {
        let s = |a: &PackedStringArray| a.as_slice().iter().map(GString::to_string).collect::<Vec<_>>();
        let (n, g) = (s(&needs), s(&gives));
        let g: Vec<&str> = g.iter().map(String::as_str).collect();
        stores::unmet(&n.iter().map(String::as_str).collect::<Vec<_>>(), &g).into_iter().map(GString::from).collect()
    }

    /// Weapon category (`FUN_004d72a0`): 0 gun, 1 AA, 2 AG, 3 other.
    #[func]
    fn category(type_code: i64) -> i64 {
        match Category::of(type_code) {
            Category::Gun => 0,
            Category::AirToAir => 1,
            Category::AirToGround => 2,
            Category::Other => 3,
        }
    }

    /// The store positions of a station (glTF); `pilon` the store's Pilon helper or null.
    #[func]
    fn slots(index: i64, attach: Vector3, count: i64, bomb: bool, pilon: Variant) -> VarArray {
        let pilon = pilon.try_to::<Vector3>().ok().map(vec3);
        stores::slots(idx(index), vec3(attach), count, bomb, pilon)
            .into_iter()
            .map(|p| vector3(p).to_variant())
            .collect()
    }

    /// The 14 stations (stores.rs STATIONS): {} none, else {type, name, weight_lb, empty_lb (a tank's own, optional), drag, rounds_per_tick
    /// (optional), count, arm (the attach
    /// point's glTF x, + right), rails (optional: the pylon's rails' x, `stores::rail_arm`), rack_kg / rack_drag (optional: the rack the stores hang on)}.
    #[func]
    fn setup(&mut self, stations: VarArray, player: bool, weight_fix: bool, unlimited: bool) {
        let station = |i: usize| {
            let d = stations.get(i)?.try_to::<VarDictionary>().ok().filter(|d| !d.is_empty())?;
            let weapon = Weapon {
                type_code: num(&d, "type").unwrap_or_default() as i64,
                name: get::<GString>(&d, "name").unwrap_or_default().to_string(),
                weight_lb: num(&d, "weight_lb").unwrap_or_default(),
                drag: num(&d, "drag").unwrap_or_default(),
                rounds_per_tick: num(&d, "rounds_per_tick"),
                empty_lb: num(&d, "empty_lb").unwrap_or_default(),
            };
            let count = num(&d, "count").unwrap_or_default();
            let arm = num(&d, "arm").unwrap_or_default();
            let (rack_kg, rack_drag) =
                (num(&d, "rack_kg").unwrap_or_default(), num(&d, "rack_drag").unwrap_or_default());
            let rails = get::<PackedFloat64Array>(&d, "rails").map_or_else(Vec::new, |r| r.to_vec());
            Some(Station { weapon, count, initial: count, unlimited: false, arm, rails, rack_kg, rack_drag })
        };
        self.stores.player = player;
        self.stores.weight_fix = weight_fix;
        self.stores.set_unlimited(unlimited);
        self.stores.setup(std::array::from_fn(station));
    }

    #[func]
    fn cur(&self) -> i64 {
        self.stores.cur as i64
    }

    #[func]
    fn set_cur(&mut self, i: i64) {
        self.stores.cur = idx(i);
    }

    #[func]
    fn displayed(&self, i: i64) -> i64 {
        self.stores.displayed(idx(i))
    }

    #[func]
    fn total(&self, type_code: i64, name: GString) -> i64 {
        self.stores.total(type_code, &name.to_string())
    }

    /// The selection cycle (`FUN_0053b8b0`): kind 1 AA, 2 AG.
    #[func]
    fn cycle(&mut self, kind: i64, allow_gun: bool) {
        self.stores.cycle(if kind == 1 { Category::AirToAir } else { Category::AirToGround }, allow_gun);
    }

    #[func]
    fn select_station(&mut self, i: i64) -> bool {
        self.stores.select_station(idx(i))
    }

    /// The station that fires next, −1 none.
    #[func]
    fn fire_station(&mut self) -> i64 {
        self.stores.fire_station().map_or(-1, |i| i as i64)
    }

    /// The station that fires next without changing the selection (the displays' question), −1 none.
    #[func]
    fn next_station(&self) -> i64 {
        self.stores.next_station().map_or(-1, |i| i as i64)
    }

    /// Extras "Bomb release" Real: the stations of the next release pulse (pairs mode or single); the selection moves to
    /// the first.
    #[func]
    fn real_pulse(&mut self, pairs: bool) -> PackedInt32Array {
        self.stores.real_pulse(pairs).into_iter().map(|i| i as i32).collect()
    }

    /// The jet's normal release sequence, pylon indexes (its definition's `weapons.release_order`); empty: outboard
    /// first.
    #[func]
    fn set_order(&mut self, order: PackedInt32Array) {
        self.stores.order = order.as_slice().iter().filter_map(|&i| usize::try_from(i).ok()).collect();
    }

    /// Whether the store about to leave station `i` stays on it, with the flight's release failure `hang`
    /// (IafFlight.failures `hang_store`): 0 none, 1 a jettison frees it, 2 nothing does.
    #[func]
    fn hold(&mut self, i: i64, hang: i64, jettison: bool) -> bool {
        self.stores.hold(idx(i), [Hang::No, Hang::Freed, Hang::Stuck][hang.clamp(0, 2) as usize], jettison)
    }

    #[func]
    fn fired(&mut self, i: i64) {
        self.stores.fired(idx(i));
    }

    #[func]
    fn jettisoned(&mut self, i: i64) {
        self.stores.jettisoned(idx(i));
    }

    #[func]
    fn jettison_rack(&mut self, i: i64) {
        self.stores.jettison_rack(idx(i));
    }

    #[func]
    fn consume(&mut self, i: i64) {
        self.stores.consume(idx(i));
    }

    #[func]
    fn set_unlimited(&mut self, on: bool) {
        self.stores.set_unlimited(on);
    }

    /// The SRM and MRM rounds over every station: [srm, mrm].
    #[func]
    fn missile_counts(&self) -> VarArray {
        let (srm, mrm) = iaf_avionics::hud::missile_counts(&self.stores);
        varray![srm, mrm]
    }

    /// The F-16's loading category for the STORES CONFIG caution light: 1 or 3 (iaf-avionics `loading_category`).
    #[func]
    fn loading_category(&self) -> i64 {
        i64::from(self.stores.loading_category())
    }

    #[func]
    fn reload(&mut self) {
        self.stores.reload();
    }

    /// {counts [14] (−1 none), unlimited [14], last_fired, releases, unlimited_all, fm_mass, fm_di_left, fm_di_right,
    /// has_tank, tank_fuel, tank_fuel_centre, roll_moment, tank_moment, hung (the station of a hung store, −1 none)}.
    #[func]
    fn state(&self) -> VarDictionary {
        let s = &self.stores;
        let counts: PackedFloat64Array = (0..STATIONS).map(|i| s.station(i).map_or(-1.0, |st| st.count)).collect();
        let unl: VarArray = (0..STATIONS).map(|i| s.station(i).is_some_and(|st| st.unlimited).to_variant()).collect();
        let load = s.load();
        vdict! {
            "counts" => &counts, "unlimited" => &unl, "last_fired" => s.last_fired() as i64,
            "releases" => s.releases() as i64, "unlimited_all" => s.unlimited(), "fm_mass" => load.mass,
            "fm_di_left" => load.di_left, "fm_di_right" => load.di_right, "has_tank" => s.has_tank(),
            "tank_fuel" => s.tank_fuel(), "tank_fuel_centre" => s.tank_fuel_centre(), "roll_moment" => s.roll_moment(),
            "tank_moment" => s.tank_moment(), "hung" => s.hung().map_or(-1, |i| i as i64),
        }
    }
}
