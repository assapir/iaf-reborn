//! The 1998 mission runtime's rules (docs/mission-runtime.md) for `shared/mission/mission_runtime.gd`, on values the
//! bridge (`IafMissionRules`) reads from the loaded mission's records: the spawn and the flights before take-off
//! (docs/front-end.md §8.1, §15), the event conditions and counters (§3), and the debrief's tally (§5).
//! `spawned_row` is the runtime's rule (jet picked: Player2.. skipped), not `mission_edit::spawned` (the editor's
//! checks, which skip unplaced Player slots).

/// FUN_004b74f0 → FUN_0058f110: an entity row that the single-player spawn creates: every row but the editor's
/// placeholder (0x14 ≠ 0); with a jet picked on the Jet list (`jet_picked`) not Player2.. ("player" and a last digit
/// above 1).
pub fn spawned_row(flag_0x14: i64, name: &str, jet_picked: bool) -> bool {
    if flag_0x14 != 0 {
        return false;
    }
    let name = name.to_lowercase();
    // GDScript's String.right(1).to_int(): the last character's digit, 0 for none.
    let last = name.chars().last().and_then(|c| c.to_digit(10)).unwrap_or(0);
    !(jet_picked && name.starts_with("player") && last > 1)
}

/// A formation as the flight rules read it: its id (0x1e), flight number (0x3f2), and whether one of its two member
/// slots holds a spawned object.
#[derive(Clone, Copy, Debug)]
pub struct Formation {
    pub id: i64,
    pub number: i64,
    pub spawned_member: bool,
}

/// FUN_005bd2b0's flight number: 1..10 kept, -1 → 8, else 0.
fn flight_number(n: i64) -> i64 {
    if n == -1 {
        8
    } else if (1..=10).contains(&n) {
        n
    } else {
        0
    }
}

/// The Arming table's slots (FUN_004d2900, FUN_004f0330 → FUN_005bce10): (formation id, slot k) in slot order.
pub fn flight_slots(formations: &[Formation]) -> Vec<(i64, i64)> {
    let mut exists = [false; 64];
    let mut next = 7;
    for id in 0..50 {
        // The formation map keeps the last one read under an id.
        let Some(f) = formations.iter().rev().find(|f| f.id == id) else { continue };
        if f.spawned_member {
            let n = flight_number(f.number);
            if (1..=6).contains(&n) {
                exists[n as usize] = true;
            } else {
                exists[next] = true;
                next += 1;
            }
        }
    }
    // The map's order: by bucket (id >> 4), the latest inserted first within a bucket.
    let mut order: Vec<usize> = (0..formations.len()).collect();
    order.sort_by(|&i, &j| (formations[i].id >> 4).cmp(&(formations[j].id >> 4)).then(j.cmp(&i)));
    let mut out = Vec::new();
    for k in 1..=10 {
        if exists[k as usize]
            && let Some(&i) = order.iter().find(|&&i| flight_number(formations[i].number) == k)
        {
            out.push((formations[i].id, k));
        }
    }
    out
}

/// A formation as the player's-flight rule reads it: its id, flight number, and whether its leader (member 0) spawned.
#[derive(Clone, Copy, Debug)]
pub struct Lead {
    pub id: i64,
    pub number: i64,
    pub has_leader: bool,
}

/// FUN_004bb439: the formation (index) whose leader the player flies, and its flight. `wanted` 1..4 = that flight's
/// first formation with a leader; else the formation with id 1, else 2, 3, 4 (only the first with that id).
pub fn player_flight(formations: &[Lead], wanted: i64) -> Option<(usize, i64)> {
    if (1..=4).contains(&wanted)
        && let Some(i) = formations.iter().position(|f| f.number == wanted && f.has_leader)
    {
        return Some((i, wanted));
    }
    for id in 1..=4 {
        if let Some(i) = formations.iter().position(|f| f.id == id)
            && formations[i].has_leader
        {
            return Some((i, formations[i].number));
        }
    }
    None
}

/// FUN_004b5e6a: counter value `v` against `x` by operator `op` (0 ==, 1 >, 2 <, 3 >=, 4 <=, 5 !=; others false).
pub fn compare(v: i64, op: i64, x: i64) -> bool {
    match op {
        0 => v == x,
        1 => v > x,
        2 => v < x,
        3 => v >= x,
        4 => v <= x,
        5 => v != x,
        _ => false,
    }
}

/// FUN_004ba4ce: the counter's new value by action `op` (6 =, 7 +=, 8 -=, 9 --, 10 ++); None leaves it.
pub fn counter_action(v: i64, op: i64, x: i64) -> Option<i64> {
    match op {
        6 => Some(x),
        7 => Some(v + x),
        8 => Some(v - x),
        9 => Some(v - 1),
        10 => Some(v + 1),
        _ => None,
    }
}

/// Ours, Modern IAF: the pilot hangs under the open parachute, its kit down, this long before the flight ends (s;
/// inferred: the fly-by view needs about 3 s to reach the parachute it turned to at 5 s).
pub const CHUTE_HANG_S: f64 = 3.0;
/// The earliest end after an ejection: rule 1's delay (s, `ALL_DEAD_DELAY`; FUN_00599da0).
pub const EJECT_END_S: f64 = 5.0;

/// The same, with a parachute: the view turns to it 5 s after the pull (terrain_view.gd `EJECT_CHUTE_VIEW`).
pub const CHUTE_SEEN_S: f64 = 5.0 + CHUTE_HANG_S;

/// Ours, Modern IAF: when the flight may end after an ejection, s after the last pull. `chute_open`: when the
/// player's parachute opened (None: none did), `kit_down`: how long after that its survival kit is down.
pub fn eject_end(chute_open: Option<f64>, kit_down: f64) -> f64 {
    chute_open.map_or(EJECT_END_S, |t| (t + kit_down + CHUTE_HANG_S).max(CHUTE_SEEN_S))
}

/// FUN_0059a0f0's bonus: the mission's MissBonus when passed, else trunc(-0.5 · bonus).
pub fn debrief_bonus(bonus: i64, passed: bool) -> i64 {
    if passed { bonus } else { (-0.5 * bonus as f64) as i64 }
}

/// A destroyed unit is the player's side's loss (side 1 without a player), else a kill.
pub fn is_loss(side: i64, player_side: Option<i64>) -> bool {
    side == player_side.unwrap_or(1)
}

/// FUN_0059a480's verdict: (blue won, a draw). By Kills blue wins when its score [blue, red] beats red's, a draw when
/// they are equal; By Target blue wins when the mission passed.
pub fn mc_verdict(score: [i64; 2], by_kills: bool, passed: bool) -> (bool, bool) {
    let blue = if by_kills { score[1] < score[0] } else { passed };
    (blue, by_kills && !blue && score[0] == score[1])
}

/// FUN_0059a480's headline from the [Debrief] texts (`text(key, default)`): the draw line, or "Congratulations," /
/// "Too bad," for the player's side (`player_red`: None without a player) and "<side> team won.". Returns (headline,
/// result).
pub fn mc_headline(
    score: [i64; 2],
    by_kills: bool,
    passed: bool,
    player_red: Option<bool>,
    text: &dyn Fn(&str, &str) -> String,
) -> (String, i64) {
    let (blue, draw) = mc_verdict(score, by_kills, passed);
    if draw {
        return (text("Draw", "Red team/Blue team draw.") + "\n\n\n\n", 0);
    }
    let mut head = String::new();
    let mut result = 0;
    if let Some(red) = player_red {
        result = i64::from(blue != red);
        head = if result == 1 { text("Congratulations", "Congratulations,") } else { text("Too_Bad", "Too bad,") };
        head.push(' ');
    }
    head += &if blue { text("blue_team_won", "blue team won.") } else { text("red_team_won", "red team won.") };
    (head + "\n\n\n\n", result)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn spawn_rows() {
        assert!(spawned_row(0, "Player2", false));
        assert!(!spawned_row(0, "Player2", true));
        assert!(spawned_row(0, "Player1", true));
        assert!(!spawned_row(1, "MiG", false));
    }

    #[test]
    fn slots_and_player() {
        let f = |id, number, spawned_member| Formation { id, number, spawned_member };
        assert_eq!(flight_slots(&[f(1, 1, true), f(2, 2, true), f(4, 9, true), f(3, 3, false)]), [(1, 1), (2, 2)]);
        assert_eq!(flight_slots(&[f(1, 1, true), f(4, -1, true), f(5, 7, true)]), [(1, 1), (5, 7), (4, 8)]);
        let l = |id, number, has_leader| Lead { id, number, has_leader };
        assert_eq!(player_flight(&[l(1, 1, true), l(2, 2, true)], 2), Some((1, 2)));
        assert_eq!(player_flight(&[l(2, 3, true), l(1, 1, false)], 4), Some((0, 3)));
        assert_eq!(player_flight(&[l(1, 1, false), l(1, 2, true)], 0), None);
    }

    #[test]
    fn the_flight_waits_for_the_parachute() {
        // Out of the seat at about 2.4 s, the kit down 2 s later: the view has just reached the parachute at 8 s.
        assert_eq!(eject_end(Some(2.4), 2.0), 8.0);
        assert!((eject_end(Some(3.7), 2.0) - 8.7).abs() < 1e-9);
        assert!((eject_end(Some(4.1), 2.0) - 9.1).abs() < 1e-9);
        assert_eq!((eject_end(None, 2.0), eject_end(Some(-1.0), 2.0)), (EJECT_END_S, CHUTE_SEEN_S));
    }

    #[test]
    fn counters_and_debrief() {
        assert!(compare(3, 3, 3) && !compare(3, 5, 3) && !compare(1, 9, 1));
        assert_eq!(
            (counter_action(2, 7, 3), counter_action(2, 9, 0), counter_action(2, 11, 0)),
            (Some(5), Some(1), None)
        );
        assert_eq!((debrief_bonus(500, true), debrief_bonus(501, false)), (500, -250));
        let t = |_: &str, d: &str| d.to_string();
        assert_eq!(mc_headline([2, 2], true, false, None, &t).0, "Red team/Blue team draw.\n\n\n\n");
        assert_eq!(mc_headline([3, 1], true, false, Some(true), &t), ("Too bad, blue team won.\n\n\n\n".into(), 0));
    }
}
