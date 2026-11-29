//! The extension's own threads at the quit (docs/rendering.md §1.5 "Threads at exit"): Godot unloads the library
//! after its last deinit stage, and a job still running on one of its threads then runs on in unmapped code (Windows:
//! an access violation in `iaf_godot.dll_unloaded` after the game's last line). Each job holds a `Busy` while it runs;
//! the last deinit stage waits until none runs, DRAIN at most. A thread idle in its queue's `recv` is not woken again.
//! A job that runs on past DRAIN (a setup step, the update's wait for the old copy to quit) is covered by `pin`: in the
//! game (not the editor, which reloads the library) the library stays mapped until the process ends.

use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::{Duration, Instant};

static RUNNING: AtomicUsize = AtomicUsize::new(0);
/// The longest wait for the running jobs at the quit (a scenery cell builds in well under a second; inferred margin).
const DRAIN: Duration = Duration::from_secs(10);
/// After the last job: its thread's few instructions back into its queue or out of its closure.
const SETTLE: Duration = Duration::from_millis(50);

/// A job running: counted until dropped.
pub struct Busy(());

impl Busy {
    pub fn start() -> Busy {
        RUNNING.fetch_add(1, Ordering::SeqCst);
        Busy(())
    }
}

impl Drop for Busy {
    fn drop(&mut self) {
        RUNNING.fetch_sub(1, Ordering::SeqCst);
    }
}

/// Waits until no job runs (DRAIN at most).
// ponytail: a counter and a short settle, not joined threads; join them if a job ever outlives DRAIN.
pub fn drain() {
    let t0 = Instant::now();
    while RUNNING.load(Ordering::SeqCst) > 0 && t0.elapsed() < DRAIN {
        std::thread::sleep(Duration::from_millis(10));
    }
    std::thread::sleep(SETTLE);
}

/// Keeps the library mapped until the process ends (Windows: `GetModuleHandleExW` with the PIN flag; Unix: `dlopen`
/// with `RTLD_NODELETE`), so a thread still running at the quit ends with the process, not in unmapped code.
pub fn pin() {
    let addr = pin as *const ();
    #[cfg(windows)]
    {
        #[link(name = "kernel32")]
        unsafe extern "system" {
            fn GetModuleHandleExW(flags: u32, name: *const u16, module: *mut *mut std::ffi::c_void) -> i32;
        }
        const PIN: u32 = 0x1;
        const FROM_ADDRESS: u32 = 0x4;
        let mut module = std::ptr::null_mut();
        // SAFETY: the address lies in this library; the call only takes a reference on it.
        unsafe { GetModuleHandleExW(PIN | FROM_ADDRESS, addr.cast(), &mut module) };
    }
    #[cfg(unix)]
    // SAFETY: dladdr fills `info` for an address in this library; dlopen with RTLD_NOLOAD only adds RTLD_NODELETE to
    // the library already loaded (its handle is kept on purpose).
    unsafe {
        let mut info: libc::Dl_info = std::mem::zeroed();
        if libc::dladdr(addr.cast(), &mut info) != 0 && !info.dli_fname.is_null() {
            libc::dlopen(info.dli_fname, libc::RTLD_NOW | libc::RTLD_NOLOAD | libc::RTLD_NODELETE);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn drain_waits_for_a_running_job() {
        let busy = Busy::start();
        let t = std::thread::spawn(move || {
            std::thread::sleep(Duration::from_millis(200));
            drop(busy);
        });
        let t0 = Instant::now();
        drain();
        assert!(t0.elapsed() >= Duration::from_millis(200));
        assert_eq!(RUNNING.load(Ordering::SeqCst), 0);
        t.join().unwrap();
    }
}
