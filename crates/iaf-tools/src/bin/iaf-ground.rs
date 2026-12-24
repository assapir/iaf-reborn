//! The setups' ready-made data (`iaf_tools::ground`, modern-iaf/docs/ground-package.md, docs/imagery-package.md).
//! `iaf-ground pack <israel|iran|scenery|survey-bases|survey|sentinel2> <assets> <modern-iaf/data> <out>
//! [manifest.json]`: a finished tree as a package; with the manifest of the package it follows, only the files that
//! changed go into new parts.
//! `iaf-ground fetch <pin.json> <base URL> <assets>`: a package into an assets folder (`file://` works too).
//! `iaf-ground sources <assets> <out>`: our copies of the scenery's sources, as the server holds them.
//! `iaf-ground cut <assets> <osm_israel.zip>`: the coastline and lakes the game carries (`iaf_tools::sim_coast`).

use std::path::Path;
use std::sync::atomic::AtomicBool;

use anyhow::{Context, Result, bail};
use iaf_tools::ground::{Got, Kind, Pin, fetch, pack, pack_copies};
use iaf_tools::progress::Stdout;
use iaf_tools::sim_coast::pack_cut;

fn main() -> Result<()> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let kind = |n: &str| Kind::ALL.into_iter().find(|k| k.name() == n).with_context(|| format!("{n}: no package"));
    match args[..] {
        ["pack", name, assets, data, out, ref on @ ..] if on.len() < 2 => {
            let on = on.first().map(Path::new);
            pack(kind(name)?, Path::new(assets), Path::new(data), Path::new(out), on, &Stdout)?;
        }
        ["fetch", pin, base, assets] => {
            let name = Path::new(pin).file_stem().unwrap_or_default().to_string_lossy();
            let pin = Pin::parse(kind(&name)?, &std::fs::read_to_string(pin)?, base).context("not a pin")?;
            if let Got::Unavailable(why) = fetch(&pin, Path::new(assets), &Stdout, &AtomicBool::new(false))? {
                bail!("unavailable: {why}");
            }
        }
        ["sources", assets, out] => pack_copies(Path::new(assets), Path::new(out), &Stdout)?,
        ["cut", assets, out] => pack_cut(Path::new(assets), Path::new(out))?,
        _ => bail!(
            "usage: iaf-ground pack <name> <assets> <data> <out> [manifest] | fetch <pin> <url> <assets> | sources <assets> <out> | cut <assets> <zip>"
        ),
    }
    Ok(())
}
