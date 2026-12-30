//! Modern IAF's AI (modern-iaf/docs/ai-plan.md): behaviour trees per role and the flight lead over the autopilot's
//! loops (`iaf_flight::autopilot`), which fly every AI jet on the same flight model as the player's. The 1998 game
//! keeps its own brain (`shared/ai/brain.gd`). The air-defence sites (`site`) and their network (`net`): docs/ai.md
//! §15; the one-way attack drones (`drone`): §16; a unit's skill (`skill`): §17; the enemy fighters (`fighter`, the
//! network's vector `net::Gci`): §18; the air-to-ground attack (`strike`): §8.10; the sort of the bandits between the
//! jets (`sort`): §8.11; the moving ground vehicles (`convoy`): §19; the target drones of the range and the lessons
//! (`target`): §21; Scramble's rules (`free_combat`): §23; the AWACS controller (`awacs`) and the Eitam (`eitam`): §24;
//! the training round against an aggressor with simulated shots (`aggressor`): §26; the ballistic missiles
//! (`ballistic`) and Israel's batteries in `site`: §27; a raid on Israel flown as a mission (`raid`, the prologue): §28;
//! the ballistic-missile launchers of a launcher hunt (`launcher`): §29; the crews that eject (`eject`): §30.
//! Shared with the 1998 game: its damage model (`damage`, docs/damage.md).

pub mod aggressor;
pub mod awacs;
pub mod ballistic;
pub mod bfm;
pub mod bt;
pub mod combat;
pub mod convoy;
pub mod damage;
pub mod drone;
pub mod eitam;
pub mod eject;
pub mod fighter;
pub mod flight;
pub mod free_combat;
pub mod launcher;
pub mod net;
pub mod raid;
pub mod range_marks;
pub mod site;
pub mod skill;
pub mod sort;
pub mod strike;
pub mod tanker;
pub mod target;
pub mod wingman;

pub use fighter::Bogey;
pub use flight::{
    Bandit, CLOSE_STEPS, Call, Decoy, Flight, LEAD_CALLS, LeadStep, Member, Order, SHAPES, TAC_G, Tactic, Threat, apply,
};
pub use skill::Skill;
