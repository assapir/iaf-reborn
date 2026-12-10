//! `IafNotebook`: the pilot's notebook's pages and rules (`iaf_tools::notebook`, modern-iaf/docs/training.md §11)
//! for `modern-iaf/flight/kneeboard.gd` and `notebook.gd`.

use godot::prelude::*;
use iaf_tools::notebook;
use serde_json::Value;

use crate::airframe::variant;

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafNotebook {}

fn lines(a: &PackedStringArray) -> Vec<String> {
    a.as_slice().iter().map(|s| s.to_string()).collect()
}

#[godot_api]
impl IafNotebook {
    /// A section's blocks cut into pages: [[first block, end block], ...] (`heights` at the body's width, `heads`
    /// the heading blocks).
    #[func]
    fn paginate(heights: PackedFloat64Array, heads: PackedByteArray, body_h: f64, sep: f64) -> VarArray {
        let heads: Vec<bool> = heads.as_slice().iter().map(|b| *b != 0).collect();
        notebook::paginate(heights.as_slice(), &heads, body_h, sep)
            .iter()
            .map(|p| varray![p[0] as i64, p[1] as i64].to_variant())
            .collect()
    }

    /// The page turned by `way` from section `tab`'s page `page` (`counts` each section's pages): [tab, page], []
    /// past the notebook's ends.
    #[func]
    fn turn(counts: PackedInt64Array, tab: i64, page: i64, way: i64) -> PackedInt64Array {
        let counts: Vec<usize> = counts.as_slice().iter().map(|c| (*c).max(0) as usize).collect();
        notebook::turn(&counts, tab.max(0) as usize, page, way)
            .map(|(t, p)| PackedInt64Array::from(&[t as i64, p as i64]))
            .unwrap_or_default()
    }

    /// The page of `pages` ([[first, end], ...]) holding block `block`, 0 when none.
    #[func]
    fn page_of(pages: VarArray, block: i64) -> i64 {
        let pages: Vec<[usize; 2]> = pages
            .iter_shared()
            .map(|p| {
                let a: VarArray = p.try_to().unwrap_or_default();
                let at = |i: usize| a.get(i).and_then(|v| v.try_to::<i64>().ok()).unwrap_or(0).max(0) as usize;
                [at(0), at(1)]
            })
            .collect();
        notebook::page_of(&pages, block.max(0) as usize) as i64
    }

    /// A checklist item's block (`he`: the screen in Hebrew).
    #[func]
    fn step(
        i: i64,
        text: GString,
        lines_under: PackedStringArray,
        state: GString,
        fault: GString,
        he: bool,
    ) -> GString {
        let l = lines(&lines_under);
        notebook::step(i, &text.to_string(), &l, &state.to_string(), &fault.to_string(), he).as_str().into()
    }

    /// A table block of `rows` (each an Array of cells) of `cols` cells, the first column bold.
    #[func]
    fn table(rows: VarArray, cols: i64) -> GString {
        let rows: Vec<Vec<String>> = rows
            .iter_shared()
            .map(|r| {
                r.try_to::<VarArray>().unwrap_or_default().iter_shared().map(|c| c.stringify().to_string()).collect()
            })
            .collect();
        notebook::table(&rows, cols.max(1) as usize).as_str().into()
    }

    /// "N31°14.56′ E034°38.48′".
    #[func]
    fn latlon(lat: f64, lon: f64) -> GString {
        notebook::latlon(lat, lon).as_str().into()
    }

    /// The runway row of end `designator` at base `base` from the airbase files in `dir` (`heading` the true
    /// heading from the runway's ends, −1 the data's): {text, icao}, {} without the base.
    #[func]
    fn runway(dir: GString, base: GString, designator: GString, heading: f64, he: bool) -> VarDictionary {
        let r = notebook::runway(
            std::path::Path::new(&dir.to_string()),
            &base.to_string(),
            &designator.to_string(),
            heading,
            he,
        );
        variant(&r).try_to().unwrap_or_default()
    }

    /// What the current item still misses: [the string key, its argument] ("" none); `facts` as JSON text
    /// (notebook::hint).
    #[func]
    fn hint(facts: GString) -> VarArray {
        let f: Value = serde_json::from_str(&facts.to_string()).unwrap_or_default();
        let (k, a) = notebook::hint(&f);
        varray![k.as_str(), &variant(&a)]
    }

    /// The notebook's sections from the kneeboard's facts `ctx` (JSON text): {sections, cur_block}.
    #[func]
    fn sections(ctx: GString) -> VarDictionary {
        let c: Value = serde_json::from_str(&ctx.to_string()).unwrap_or_default();
        let (secs, cur) = notebook::sections(&c);
        vdict! {"sections" => &variant(&Value::Array(secs)), "cur_block" => cur as i64}
    }
}
