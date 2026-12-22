//! The sender's `curl` holds none of the game's files and not its folder, so an update can move the folder while a
//! send still waits for its answer. On Windows, where either hold would block the move.
//!
//! One test, in its own test binary: it changes the working folder and holds an inheritable file open. The server is
//! this test on 127.0.0.1; nothing leaves the machine.

use std::io::{Read, Write};
use std::net::TcpListener;
use std::time::{Duration, Instant};

use iaf_telemetry::{Group, Telemetry};

#[test]
fn a_send_in_flight_leaves_the_games_folder_free() {
    let d = std::env::temp_dir().join(format!("iaf-telemetry-holds-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&d);
    let (game, moved) = (d.join("game"), d.join("game.old"));
    std::fs::create_dir_all(&game).unwrap();
    std::fs::write(game.join("game.pck"), "x").unwrap();
    let t = Telemetry::new(d.join("data"), "abc", "dev");
    let now = 1_796_653_979; // 2026-12-07
    t.set_consent(Group::Usage, true, now);
    t.record(serde_json::json!({"t": "campaign", "id": "epic_fury", "day": 3, "result": "day_done"}), now);
    assert!(d.join("data/spool.jsonl").is_file(), "an event waits");

    // As the game: started in its own folder, its .pck open as the C runtime opens it (inheritable).
    std::env::set_current_dir(&game).unwrap();
    let pck = std::fs::File::open("game.pck").unwrap();
    #[cfg(windows)]
    {
        use std::os::windows::io::AsRawHandle;
        use windows_sys::Win32::Foundation::{HANDLE_FLAG_INHERIT, SetHandleInformation};
        // SAFETY: the handle is open.
        assert!(unsafe { SetHandleInformation(pck.as_raw_handle(), HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT) } != 0);
    }
    let server = TcpListener::bind("127.0.0.1:0").unwrap();
    let url = format!("http://{}", server.local_addr().unwrap());
    // No proxy of the machine's between curl and this server.
    // SAFETY: the only test of its binary, no other thread runs yet.
    unsafe { std::env::set_var("NO_PROXY", "127.0.0.1") };
    let sender = t.clone();
    let send = std::thread::spawn(move || sender.send(&url, now));
    server.set_nonblocking(true).unwrap();
    let end = Instant::now() + Duration::from_secs(20);
    let mut c = loop {
        if let Ok((c, _)) = server.accept() {
            break c;
        }
        assert!(Instant::now() < end, "curl did not connect");
        std::thread::sleep(Duration::from_millis(20));
    };
    c.set_nonblocking(false).unwrap();
    c.set_read_timeout(Some(Duration::from_secs(20))).unwrap();

    // The game quits (closes its file, leaves its folder) and the update moves the folder, curl still waiting.
    drop(pck);
    std::env::set_current_dir(&d).unwrap();
    std::fs::rename(&game, &moved).expect("curl holds neither a file in the folder nor the folder");

    let mut got = Vec::new();
    while !String::from_utf8_lossy(&got).contains("epic_fury") {
        let mut buf = [0; 4096];
        let n = c.read(&mut buf).unwrap();
        assert!(n > 0, "the event did not arrive");
        got.extend_from_slice(&buf[..n]);
    }
    c.write_all(b"HTTP/1.1 200 OK\r\nContent-Length: 0\r\nConnection: close\r\n\r\n").unwrap();
    send.join().unwrap();
    assert!(!d.join("data/sending.jsonl").exists() && !d.join("data/spool.jsonl").exists(), "the 200 was read");
    std::env::set_current_dir(std::env::temp_dir()).unwrap();
    std::fs::remove_dir_all(d).unwrap();
}
