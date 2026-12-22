//! The program the update starts holds none of this one's open files: the copy's `.pck` in the unpacked download
//! kept that folder from being removed on Windows.
//!
//! One test, in its own test binary: it holds a file open and inheritable, and every program a test on another thread
//! started meanwhile (`std::process::Command` passes all inheritable handles on) would hold that file too.

use std::path::Path;

use iaf_setup::update::{launch, wait_exit};

#[test]
fn a_started_program_holds_none_of_our_files() {
    let d = std::env::temp_dir().join(format!("iaf-update-inherit-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&d);
    std::fs::create_dir_all(&d).unwrap();
    let held = d.join("held.pck");
    std::fs::write(&held, "x").unwrap();
    #[cfg(unix)]
    {
        use std::os::fd::AsRawFd;
        // As the C runtime opens it (Godot's files): without close-on-exec.
        let f = std::fs::File::open(&held).unwrap();
        // SAFETY: the descriptor is open for the whole block.
        unsafe { libc::fcntl(f.as_raw_fd(), libc::F_SETFD, 0) };
        let fd = f.as_raw_fd();
        let c = format!("if [ -e /dev/fd/{fd} ]; then echo held > out.txt; else echo free > out.txt; fi");
        let pid = launch(Path::new("sh"), &["-c".into(), c], &d).unwrap();
        assert!(wait_exit(pid, 10.0));
        assert_eq!(std::fs::read_to_string(d.join("out.txt")).unwrap().trim(), "free");
    }
    #[cfg(windows)]
    {
        use std::os::windows::fs::OpenOptionsExt;
        use std::os::windows::io::AsRawHandle;
        use windows_sys::Win32::Foundation::{HANDLE_FLAG_INHERIT, SetHandleInformation};
        // As the C runtime opens it (Godot's files): inheritable, shared for reading and writing only.
        let f = std::fs::OpenOptions::new().read(true).share_mode(0x1 | 0x2).open(&held).unwrap();
        // SAFETY: the handle is open for the whole block.
        assert!(unsafe { SetHandleInformation(f.as_raw_handle(), HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT) } != 0);
        let args = ["-n", "4", "127.0.0.1"].map(String::from);
        let pid = launch(Path::new("ping"), &args, &d).unwrap();
        drop(f);
        let removed = std::fs::remove_file(&held);
        assert!(wait_exit(pid, 20.0));
        removed.expect("the started program does not hold the file");
    }
    std::fs::remove_dir_all(d).unwrap();
}
