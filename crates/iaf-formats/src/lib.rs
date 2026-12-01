//! Parsers for the data files of Jane's IAF: Israeli Air Force (1998), and a few outside formats the tools and the
//! game read (FlightGear's AC3D models, USB HID report descriptors).

pub mod ac3d;
pub mod bytes;
pub mod crt;
pub mod emf;
pub mod esa;
pub mod hid;
pub mod ini;
pub mod iso9660;
pub mod lzo;
pub mod mcr;
pub mod menu;
pub mod model;
pub mod pe;
pub mod ptt;
pub mod refs;
pub mod rgn;
pub mod rtf;
pub mod ssf;
pub mod terrain_types;
pub mod winfnt;
pub mod xfile;

#[derive(Debug)]
pub enum Error {
    Io(std::io::Error),
    Format(String),
}

impl std::fmt::Display for Error {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        match self {
            Error::Io(e) => write!(f, "I/O error: {e}"),
            Error::Format(s) => write!(f, "bad format: {s}"),
        }
    }
}

impl std::error::Error for Error {
    fn source(&self) -> Option<&(dyn std::error::Error + 'static)> {
        match self {
            Error::Io(e) => Some(e),
            Error::Format(_) => None,
        }
    }
}

impl From<std::io::Error> for Error {
    fn from(e: std::io::Error) -> Self {
        Error::Io(e)
    }
}
