//! Starting a program that holds nothing of this one: no open file, and a working folder of the caller's choice.

use std::io;
use std::path::Path;

/// A program [`spawn_alone`] started.
pub struct Proc {
    #[cfg(unix)]
    child: std::process::Child,
    #[cfg(windows)]
    handle: std::os::windows::io::OwnedHandle,
    #[cfg(windows)]
    pid: u32,
}

/// Starts `exe` with `args` in `cwd`, holding none of this program's open files (on Linux and macOS its standard input
/// and output still pass on). The game keeps its own `.pck` open while it reads it; a program it starts that held that
/// file would keep the folder it is in from being moved or removed (Windows) until that program ends. So would a
/// working folder `cwd` inside it. The updater starts the game this way, telemetry its `curl`.
#[cfg(unix)]
pub fn spawn_alone(exe: &Path, args: &[String], cwd: &Path) -> io::Result<Proc> {
    use std::os::unix::process::CommandExt;
    use std::process::Command;
    let mut c = Command::new(exe);
    c.args(args).current_dir(cwd);
    // SAFETY: sysconf is not async-signal-safe, so it runs here, before the fork.
    let max = unsafe { libc::sysconf(libc::_SC_OPEN_MAX) }.clamp(256, 65_536) as libc::c_int;
    // SAFETY: between fork and exec only fcntl, which is async-signal-safe, and no allocation.
    unsafe {
        c.pre_exec(move || {
            for fd in 3..max {
                let flags = libc::fcntl(fd, libc::F_GETFD);
                if flags >= 0 && flags & libc::FD_CLOEXEC == 0 {
                    libc::fcntl(fd, libc::F_SETFD, flags | libc::FD_CLOEXEC);
                }
            }
            Ok(())
        });
    }
    Ok(Proc { child: c.spawn()? })
}

#[cfg(unix)]
impl Proc {
    pub fn id(&self) -> u32 {
        self.child.id()
    }

    pub fn ended(&mut self) -> io::Result<bool> {
        Ok(self.child.try_wait()?.is_some())
    }

    pub fn stop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}

/// Windows: `CreateProcessW` with handle inheritance off (the standard library always passes every inheritable handle
/// on, and the C runtime's files, Godot's among them, are inheritable).
#[cfg(windows)]
pub fn spawn_alone(exe: &Path, args: &[String], cwd: &Path) -> io::Result<Proc> {
    use std::os::windows::ffi::OsStrExt;
    use std::os::windows::io::FromRawHandle;
    use windows_sys::Win32::Foundation::CloseHandle;
    use windows_sys::Win32::System::Threading::{
        CREATE_NO_WINDOW, CREATE_UNICODE_ENVIRONMENT, CreateProcessW, PROCESS_INFORMATION, STARTUPINFOW,
    };
    let mut line: Vec<u16> = std::iter::once(exe.as_os_str().to_string_lossy().into_owned())
        .chain(args.iter().cloned())
        .map(|a| quote_arg(&a))
        .collect::<Vec<_>>()
        .join(" ")
        .encode_utf16()
        .chain([0])
        .collect();
    let dir: Vec<u16> = cwd.as_os_str().encode_wide().chain([0]).collect();
    // SAFETY: plain C structs, zeroed as the API expects, with their size set.
    let mut si: STARTUPINFOW = unsafe { std::mem::zeroed() };
    si.cb = std::mem::size_of::<STARTUPINFOW>() as u32;
    let mut pi: PROCESS_INFORMATION = unsafe { std::mem::zeroed() };
    // SAFETY: `line` and `dir` are NUL-terminated and outlive the call; `line` is writable as the API needs.
    let ok = unsafe {
        CreateProcessW(
            std::ptr::null(),
            line.as_mut_ptr(),
            std::ptr::null(),
            std::ptr::null(),
            0,
            CREATE_UNICODE_ENVIRONMENT | CREATE_NO_WINDOW,
            std::ptr::null(),
            dir.as_ptr(),
            &si,
            &mut pi,
        )
    };
    if ok == 0 {
        return Err(io::Error::last_os_error());
    }
    // SAFETY: both handles are ours, from the call above; the thread's is not needed.
    unsafe { CloseHandle(pi.hThread) };
    Ok(Proc { handle: unsafe { std::os::windows::io::OwnedHandle::from_raw_handle(pi.hProcess) }, pid: pi.dwProcessId })
}

#[cfg(windows)]
impl Proc {
    pub fn id(&self) -> u32 {
        self.pid
    }

    pub fn ended(&mut self) -> io::Result<bool> {
        use std::os::windows::io::AsRawHandle;
        use windows_sys::Win32::Foundation::WAIT_OBJECT_0;
        use windows_sys::Win32::System::Threading::WaitForSingleObject;
        // SAFETY: the handle is ours and open.
        Ok(unsafe { WaitForSingleObject(self.handle.as_raw_handle(), 0) } == WAIT_OBJECT_0)
    }

    pub fn stop(&mut self) {
        use std::os::windows::io::AsRawHandle;
        use windows_sys::Win32::System::Threading::{TerminateProcess, WaitForSingleObject};
        // SAFETY: the handle is ours and open.
        unsafe {
            TerminateProcess(self.handle.as_raw_handle(), 1);
            WaitForSingleObject(self.handle.as_raw_handle(), 5_000);
        }
    }
}

/// One argument of a Windows command line, quoted as the C runtime's parser reads it back.
#[cfg(any(windows, test))]
fn quote_arg(a: &str) -> String {
    if !a.is_empty() && !a.contains([' ', '\t', '"']) {
        return a.into();
    }
    let (mut out, mut slashes) = (String::from('"'), 0);
    for ch in a.chars() {
        if ch == '\\' {
            slashes += 1;
            continue;
        }
        // Backslashes count only before a quote: doubled there, and the quote escaped.
        out.extend(std::iter::repeat_n('\\', if ch == '"' { slashes * 2 + 1 } else { slashes }));
        out.push(ch);
        slashes = 0;
    }
    out.extend(std::iter::repeat_n('\\', slashes * 2));
    out.push('"');
    out
}

#[cfg(test)]
mod tests {
    use super::quote_arg;

    #[test]
    fn windows_arguments_are_quoted_as_the_c_runtime_reads_them() {
        assert_eq!(quote_arg("--update-done"), "--update-done");
        assert_eq!(quote_arg(r"C:\Games\Modern IAF"), r#""C:\Games\Modern IAF""#);
        assert_eq!(quote_arg(""), r#""""#);
        assert_eq!(quote_arg(r#"a "b" c"#), r#""a \"b\" c""#);
        assert_eq!(quote_arg(r"a dir\"), r#""a dir\\""#);
        assert_eq!(quote_arg(r#"x\"y"#), r#""x\\\"y""#);
    }
}
