//! Windows: what the player opens from the game does not keep an update from moving the game's folder, and an update
//! that something else blocks changes nothing.
//!
//! One test, in its own test binary: it changes the working folder. The "manual" is a script, so that the program
//! Windows opens it with runs on and reports where it is.
#![cfg(windows)]

use std::os::windows::fs::OpenOptionsExt;
use std::time::{Duration, Instant};

use iaf_setup::update::{old_dir, open_outside, swap};

#[test]
fn a_program_opened_from_the_game_does_not_block_an_update() {
    let d = std::env::temp_dir().join(format!("iaf-update-opened-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&d);
    let (game, new, report) = (d.join("game"), d.join("new"), d.join("report.txt"));
    std::fs::create_dir_all(&game).unwrap();
    std::fs::create_dir_all(&new).unwrap();
    std::fs::write(new.join("v"), "2").unwrap();
    let manual = game.join(format!("manual-{}.cmd", std::process::id()));
    let script = format!(
        "@echo off\r\n(echo %~f0\r\necho %CD%\r\necho end)> \"{}\"\r\nping -n 6 127.0.0.1 >nul\r\n",
        report.display()
    );
    std::fs::write(&manual, script).unwrap();

    // As the game: its working folder is its own.
    std::env::set_current_dir(&game).unwrap();
    assert!(open_outside(manual.to_str().unwrap(), &game));
    std::env::set_current_dir(&d).unwrap();
    let end = Instant::now() + Duration::from_secs(20);
    let lines = loop {
        let text = std::fs::read_to_string(&report).unwrap_or_default();
        if text.lines().count() == 3 {
            break text.to_lowercase();
        }
        assert!(Instant::now() < end, "the opened program did not run");
        std::thread::sleep(Duration::from_millis(100));
    };
    let folder = game.to_string_lossy().to_lowercase();
    assert!(!lines.contains(&folder), "it runs a copy, outside the game's folder: {lines}");

    // A file held open inside the folder (the player's own viewer): the update stops before it changes anything.
    let held = std::fs::OpenOptions::new().read(true).share_mode(0x1 | 0x2).open(&manual).unwrap();
    assert!(swap(&game, &new).is_err());
    assert!(manual.is_file() && !old_dir(&game).exists() && !game.join("v").exists());
    drop(held);

    // The opened program may still run: the folder moves.
    swap(&game, &new).expect("nothing holds the game's folder");
    assert!(game.join("v").is_file());

    std::thread::sleep(Duration::from_secs(6));
    let _ = std::fs::remove_file(std::env::temp_dir().join("IAF-opened").join(manual.file_name().unwrap()));
    std::env::set_current_dir(std::env::temp_dir()).unwrap();
    std::fs::remove_dir_all(d).unwrap();
}
