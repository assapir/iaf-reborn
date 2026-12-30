//! The player's avionics of Jane's IAF (1998) — radar, gun, weapon sights, HUD values — re-implemented from the
//! reverse-engineered notes in `docs/`; the Real HUDs; Modern IAF's own jet systems (ICP / DED, MFD formats, EWS,
//! CMDS, AIFF, data link, GPS bombs, Betty) and the world data they read (terrain frame, roads, scenery, city
//! lights). Pure Rust, no engine dependencies; `iaf-godot` exposes it to GDScript.

pub mod aiff;
pub mod betty;
pub mod bombs;
pub mod city_lights;
pub mod cmds;
pub mod cockpit3d;
pub mod comms;
pub mod datalink;
pub mod delivery;
pub mod ecm;
pub mod emd;
pub mod eo;
pub mod ews;
pub mod f15_formats;
pub mod f16_mfd;
pub mod fctrl;
pub mod frame;
pub mod fx;
pub mod gaaf;
pub mod gps;
pub mod green;
pub mod guided;
pub mod gun;
pub mod harm;
pub mod heights;
pub mod hud;
pub mod ident;
pub mod imode;
pub mod ins;
pub mod jettison;
pub mod lod;
pub mod map_clip;
pub mod master;
pub mod missile;
pub mod monitors;
pub mod mpd;
pub mod nav_pod;
pub mod nvg;
pub mod pcd;
pub mod phrases;
pub mod pvu;
pub mod radar;
pub mod real_hud;
pub mod release;
pub mod roads;
pub mod ruin;
pub mod rwr;
pub mod scenery;
pub mod sight;
pub mod sky;
pub mod smoke;
pub mod snow;
pub mod stores;
pub mod strokes;
pub mod ufc;
pub mod wreck;

pub use iaf_flight::vec3::{self, Vec3};
