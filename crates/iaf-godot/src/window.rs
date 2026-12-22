//! The game's window on Windows, where Godot 4.7.2 leaves two things out:
//! - the shutdown and the sign-out (modern-iaf/docs/telemetry-plan.md §2.7): Windows tells each window with
//!   WM_ENDSESSION and then ends the process, so the extension's last stage (telemetry::close) never runs. A subclass
//!   of the window hears it;
//! - the quit: the window stays up, not answering, while the last stage waits for the jobs still running
//!   (workers::drain: a setup step stopping at its next item, 10 s at most). It is hidden first; the jobs end as before.

use std::sync::atomic::{AtomicIsize, Ordering};
use windows_sys::Win32::Foundation::{HWND, LPARAM, LRESULT, WPARAM};
use windows_sys::Win32::UI::Shell::{DefSubclassProc, SetWindowSubclass};
use windows_sys::Win32::UI::WindowsAndMessaging::{SW_HIDE, ShowWindow, WM_ENDSESSION};

/// The window watched, 0 before.
static WINDOW: AtomicIsize = AtomicIsize::new(0);

unsafe extern "system" fn hear(w: HWND, msg: u32, wp: WPARAM, lp: LPARAM, _id: usize, _data: usize) -> LRESULT {
    // wp 0: the shutdown was called off.
    if msg == WM_ENDSESSION && wp != 0 {
        crate::telemetry::close();
    }
    // SAFETY: the message passed on as it came.
    unsafe { DefSubclassProc(w, msg, wp, lp) }
}

/// Subclasses `window`, a window of the calling thread. The library stays mapped to the end (workers::pin).
pub fn watch(window: isize) {
    // SAFETY: `hear` matches SUBCLASSPROC; a handle that is no window of this thread is refused (0).
    if unsafe { SetWindowSubclass(window as HWND, Some(hear), 1, 0) } == 0 {
        godot::global::godot_warn!("the window's shutdown message is not watched");
        return;
    }
    WINDOW.store(window, Ordering::Relaxed);
}

/// Hides the window watched: the quit's last stage, on the window's thread, before Godot deletes it.
pub fn hide() {
    let w = WINDOW.load(Ordering::Relaxed);
    if w != 0 {
        // SAFETY: the window lives until Godot deletes its display server, after the extension's last stage.
        unsafe { ShowWindow(w as HWND, SW_HIDE) };
    }
}
