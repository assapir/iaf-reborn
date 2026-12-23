//! The F-15I's selective jettison and its armament control system's (PACS) training mode (TO 1F-15E-1 pp. 1-163 to
//! 1-167, figs. 1-55 to 1-57; docs/f15i.md §4.2): the SELECT JETT knob, the CBT JETT programs and the A/A and A/G
//! jettison pages of the ARMT format. `jett` returns what leaves the jet; the sim drops it.

/// The knob's positions (the nuclear ones, ALTN REL, MAN RET and MAN FF, are not modelled).
pub const OFF: u8 = 0;
pub const COMBAT: u8 = 1;
pub const AA: u8 = 2;
pub const AG: u8 = 3;

/// A station's facts, bits of the array the sim hands in (pylon indexes 0..8).
pub const STORE: i32 = 1;
pub const AAM: i32 = 2;
pub const POD: i32 = 4;
pub const RACK: i32 = 8;

/// The stations of the top row's five push buttons (PB20 to PB16; inferred: fig. 1-55 draws five buttons and names
/// the wing pylons and the centreline, the CFTs between them ours): their pylon indexes and program letters.
pub const GROUPS: [(&[usize], &str); 5] =
    [(&[1, 0], "L"), (&[3, 2], "LC"), (&[4], "C"), (&[5, 6], "RC"), (&[7, 8], "R")];
/// The A/A page's items: push button and pylon indexes, the CFT missile stations (front, rear) and the wing pylons
/// with their rails. As fig. 1-56 draws them, but the right rear missile: the figure's PB11 is the frame's M, so PB12.
pub const AA_ITEMS: [(u8, &[usize]); 6] = [(1, &[3]), (5, &[2]), (15, &[5]), (12, &[6]), (2, &[1, 0]), (14, &[7, 8])];
/// The wing rails' indexes: their missiles go with the pylon.
const RAILS: [usize; 2] = [0, 8];

#[derive(Clone, Copy, PartialEq, Eq, Debug, Default)]
pub enum Susp {
    #[default]
    Store,
    Rack,
    Pylon,
}

impl Susp {
    pub fn name(self) -> &'static str {
        match self {
            Susp::Store => "STORE",
            Susp::Rack => "RACK",
            Susp::Pylon => "PYLON",
        }
    }
    fn of_pb(pb: u8) -> Option<Susp> {
        match pb {
            2 => Some(Susp::Rack),
            3 => Some(Susp::Store),
            4 => Some(Susp::Pylon),
            _ => None,
        }
    }
}

/// A combat jettison program: the groups (bit per `GROUPS` entry) and the suspension.
#[derive(Clone, Copy, PartialEq, Eq, Debug, Default)]
pub struct Program {
    pub groups: u8,
    pub susp: Susp,
}

/// One pylon to jettison, at this level; `late` 65 ms after the others (the wing station after its side's CFT).
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub struct Release {
    pub station: usize,
    pub susp: Susp,
    pub late: bool,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Page {
    Main,
    Cbt,
    Aa,
    Ag,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Jettison {
    pub knob: u8,
    /// The CBT JETT display is up.
    cbt_open: bool,
    /// The programs (none until programmed; the real jet loads them with the mission data).
    pub programs: [Program; 2],
    /// The program being entered (0 or 1) and its picks.
    pub editing: Option<(usize, Program)>,
    /// COMBAT presses since the CBT JETT display was last selected.
    pushes: usize,
    /// The A/G page's picks: the groups and the suspension picked (none: STORE with a store aboard, else PYLON).
    pub ag_groups: u8,
    pub ag_susp: Option<Susp>,
    /// The A/A page's pick (an `AA_ITEMS` index).
    pub aa_sel: Option<usize>,
    /// The PACS training mode: releases are simulated, nothing leaves the jet (inferred: its cue alone is in the TO).
    pub trng: bool,
}

fn has(facts: &[i32], i: usize, bit: i32) -> bool {
    facts.get(i).is_some_and(|f| f & bit != 0)
}

/// Pylon `i` has something a jettison at `susp` takes. The pods stay (their stations are not released); the A-A
/// missiles leave by the A/A page, or with their pylon.
fn takes(facts: &[i32], i: usize, susp: Susp) -> bool {
    if has(facts, i, POD) {
        return false;
    }
    let aa = has(facts, i, AAM);
    match susp {
        Susp::Store => has(facts, i, STORE) && !aa,
        Susp::Rack => (has(facts, i, STORE) || has(facts, i, RACK)) && !aa,
        Susp::Pylon => (has(facts, i, STORE) || has(facts, i, RACK)) && (!aa || RAILS.contains(&i)),
    }
}

/// An A/A item holds something: a missile on a CFT station, or anything on a wing pylon.
pub fn aa_item_loaded(facts: &[i32], item: usize) -> bool {
    let (_, st) = AA_ITEMS[item];
    if st.len() == 1 {
        has(facts, st[0], AAM) && has(facts, st[0], STORE)
    } else {
        st.iter().any(|&i| takes(facts, i, Susp::Pylon))
    }
}

/// Something a STORE jettison takes is aboard.
pub fn store_aboard(facts: &[i32]) -> bool {
    (0..9).any(|i| takes(facts, i, Susp::Store))
}

/// The picked groups' pylons at `susp`: the CFTs first, then each wing station of a side whose CFT goes (late).
fn drops(facts: &[i32], groups: u8, susp: Susp) -> Vec<Release> {
    let mut out = Vec::new();
    for g in [1, 3, 0, 2, 4] {
        if groups & (1 << g) == 0 {
            continue;
        }
        let late = (g == 0 && groups & 2 != 0) || (g == 4 && groups & 8 != 0);
        for &station in GROUPS[g].0 {
            if takes(facts, station, susp) {
                out.push(Release { station, susp, late });
            }
        }
    }
    out
}

/// "CBT 1 L R PYLON"; an unprogrammed one is its number alone.
pub fn program_line(n: usize, p: Program) -> String {
    let st: Vec<&str> = [0, 1, 2, 3, 4].iter().filter(|&&g| p.groups & (1 << g) != 0).map(|&g| GROUPS[g].1).collect();
    if st.is_empty() { format!("CBT {}", n + 1) } else { format!("CBT {} {} {}", n + 1, st.join(" "), p.susp.name()) }
}

impl Jettison {
    pub fn page(&self) -> Page {
        match self.knob {
            AA => Page::Aa,
            AG => Page::Ag,
            _ if self.cbt_open => Page::Cbt,
            _ => Page::Main,
        }
    }

    /// The knob turned a step either way, round.
    pub fn turn(&mut self, d: i64) {
        self.knob = (i64::from(self.knob) + d).rem_euclid(4) as u8;
    }

    /// The effective suspension of the A/G page.
    pub fn ag_effective(&self, facts: &[i32]) -> Susp {
        // A STORE pick ends with the last store (fig. 1-57's note).
        let store = store_aboard(facts);
        self.ag_susp.filter(|s| store || *s != Susp::Store).unwrap_or(if store { Susp::Store } else { Susp::Pylon })
    }

    /// The ARMT format's push button (the TO's PB). False: not the jettison's, the format's own (a station select).
    pub fn press(&mut self, pb: u8, facts: &[i32]) -> bool {
        // PB20 to PB16 are the groups L to R.
        let group = (16..=20).contains(&pb).then(|| 1u8 << (20 - pb));
        match self.page() {
            Page::Main => match pb {
                5 => {
                    self.cbt_open = true;
                    self.pushes = 0;
                    self.editing = None;
                }
                10 => self.trng = !self.trng,
                _ => return false,
            },
            Page::Cbt => match pb {
                5 => {
                    self.cbt_open = false;
                    self.editing = None;
                }
                6 | 7 => self.editing = Some((usize::from(pb - 6), Program::default())),
                10 => self.enter(),
                _ => {
                    if let Some((_, p)) = self.editing.as_mut() {
                        if let Some(g) = group {
                            p.groups ^= g;
                        } else if let Some(s) = Susp::of_pb(pb) {
                            p.susp = s;
                        }
                    }
                }
            },
            Page::Aa => {
                if let Some(k) = AA_ITEMS.iter().position(|a| a.0 == pb)
                    && aa_item_loaded(facts, k)
                {
                    self.aa_sel = (self.aa_sel != Some(k)).then_some(k);
                }
            }
            Page::Ag => {
                if let Some(g) = group {
                    self.ag_groups ^= g;
                } else if let Some(s) = Susp::of_pb(pb) {
                    self.ag_susp = Some(s);
                }
            }
        }
        true
    }

    /// ENTER (the display's PB10, or the UFC's ENTR): the program being entered is stored.
    pub fn enter(&mut self) {
        if self.page() == Page::Cbt
            && let Some((n, p)) = self.editing.take()
        {
            self.programs[n] = p;
        }
    }

    /// The JETT button (the knob's centre). The landing gear handle down de-energises it unless the armament safety
    /// switch is at OVERRIDE; the master arm does not matter.
    pub fn jett(&mut self, facts: &[i32], gear_down: bool, oride: bool) -> Vec<Release> {
        if gear_down && !oride {
            return Vec::new();
        }
        match self.knob {
            COMBAT => {
                let Some(&p) = self.programs.get(self.pushes) else { return Vec::new() };
                self.pushes += 1;
                drops(facts, p.groups, p.susp)
            }
            AA => {
                let Some(k) = self.aa_sel.take() else { return Vec::new() };
                let st = AA_ITEMS[k].1;
                if st.len() == 1 {
                    let ok = aa_item_loaded(facts, k);
                    ok.then(|| Release { station: st[0], susp: Susp::Store, late: false }).into_iter().collect()
                } else {
                    st.iter()
                        .filter(|&&i| takes(facts, i, Susp::Pylon))
                        .map(|&station| Release { station, susp: Susp::Pylon, late: false })
                        .collect()
                }
            }
            AG => {
                let susp = self.ag_effective(facts);
                drops(facts, std::mem::take(&mut self.ag_groups), susp)
            }
            _ => Vec::new(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Rails with AIM-9s (0, 8), a tank under each wing (1, 7) and on the centreline (4), bombs on the left CFT (3, 2),
    /// AIM-120s on the right CFT (5, 6).
    fn facts() -> [i32; 9] {
        let aam = STORE | AAM;
        [aam, STORE | RACK, STORE, STORE, STORE, aam, aam, STORE | RACK, aam]
    }

    fn stations(d: &[Release]) -> Vec<usize> {
        d.iter().map(|d| d.station).collect()
    }

    #[test]
    fn combat_programs_go_one_a_press() {
        let f = facts();
        let mut j = Jettison::default();
        assert!(j.press(5, &f), "CBT JETT");
        for pb in [6, 18, 10] {
            j.press(pb, &f); // program 1: the centreline, STORE
        }
        for pb in [7, 20, 19, 16, 4, 10] {
            j.press(pb, &f); // program 2: the wings and the left CFT, PYLON
        }
        assert_eq!(program_line(0, j.programs[0]), "CBT 1 C STORE");
        assert_eq!(program_line(1, j.programs[1]), "CBT 2 L LC R PYLON");
        assert!(j.jett(&f, false, false).is_empty(), "the knob OFF");
        j.turn(1);
        assert_eq!(stations(&j.jett(&f, false, false)), [4]);
        let second = j.jett(&f, false, false);
        assert_eq!(stations(&second), [3, 2, 1, 0, 7, 8], "the CFT first; the rails with their pylons");
        assert!(second.iter().all(|d| d.late == (d.station < 2)), "the left wing after its CFT");
        assert!(j.jett(&f, false, false).is_empty(), "two pushes");
        j.press(5, &f); // closed
        j.press(5, &f); // selected again: back to CBT 1
        assert_eq!(stations(&j.jett(&f, false, false)), [4]);
    }

    #[test]
    fn a_g_takes_the_picked_stations_and_keeps_the_missiles() {
        let f = facts();
        let mut j = Jettison { knob: AG, ..Default::default() };
        for pb in [19, 17, 20] {
            j.press(pb, &f);
        }
        assert_eq!(j.ag_effective(&f), Susp::Store);
        assert!(j.jett(&f, true, false).is_empty(), "the gear handle down");
        assert_eq!(stations(&j.jett(&f, true, true)), [3, 2, 1], "OVERRIDE; no AAM, no rail");
        assert_eq!(j.ag_groups, 0);
        let mut bare = [0; 9];
        bare[1] = RACK;
        assert_eq!(j.ag_effective(&bare), Susp::Pylon, "no store aboard");
        j.ag_susp = Some(Susp::Store);
        assert_eq!(j.ag_effective(&bare), Susp::Pylon, "a STORE pick with no store left");
        j.ag_susp = None;
        j.press(2, &bare);
        j.press(20, &bare);
        assert_eq!(j.jett(&bare, false, false), [Release { station: 1, susp: Susp::Rack, late: false }]);
    }

    #[test]
    fn a_a_one_item_at_a_time() {
        let f = facts();
        let mut j = Jettison { knob: AA, ..Default::default() };
        j.press(1, &f);
        assert_eq!(j.aa_sel, None, "a bomb station is no MRM");
        j.press(15, &f);
        j.press(12, &f);
        assert_eq!(stations(&j.jett(&f, false, false)), [6]);
        assert!(j.jett(&f, false, false).is_empty(), "the pick is used");
        j.press(14, &f);
        assert_eq!(stations(&j.jett(&f, false, false)), [7, 8], "the pylon with its missile");
    }

    #[test]
    fn main_page_buttons_and_training_mode() {
        let f = facts();
        let mut j = Jettison::default();
        assert!(!j.press(20, &f), "a station button stays the format's");
        assert!(j.press(10, &f) && j.trng);
        assert!(j.press(10, &f) && !j.trng);
    }
}
