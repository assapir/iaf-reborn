// The F-15C manual's sources and the jet's own data, shared by every chapter's sections.
#import "/modern-iaf/manuals/layout/manual.typ": *
#let jet = book.jet
/// The first footnote to the F-15C's flight manual, with its full reference (used once, in the aircraft section).
#let to-full(place) = footnote[USAF, Technical Order 1F-15A-1, _Flight Manual, F-15A/B/C/D Aircraft, Block 7 and up_, 15 January 1984 with Change 5 of 1 March 1986, #place. A public copy: #link("https://archive.org/details/f-15-a-b-c-d-block7-flight-manual"). Read 23 December 2026.]
/// A footnote to the same flight manual, with the page.
#let to(place) = footnote[Flight manual TO 1F-15A-1 (its full reference is in @aircraft), #place.]
/// A two-column table of controls or terms and what they do.
#let facts(..cells) = table(
  columns: (32%, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  ..cells,
)
// The Israeli jet's own sources, as docs/research/f15baz.md recorded them.
#let hamichlol = footnote[Hamichlol (a Hebrew encyclopedia), "מקדונל דאגלס F-15 איגל", #link("https://www.hamichlol.org.il/מקדונל_דאגלס_F-15_איגל"). Read 21 December 2026.]
#let jvl = footnote[Jewish Virtual Library, "IAF Aircraft Inventory: McDonnell Douglas F-15 Eagle", #link("https://www.jewishvirtuallibrary.org/mcdonnell-douglas-f-15-eagle"). Read 21 December 2026.]
#let twz-f15d = footnote[T. Rogoway, "Israel Is Treating America's Throwaway F-15D Eagles As New Found Treasure", _The War Zone_, 19 December 2017, #link("https://www.twz.com/17102/israel-is-treating-americas-throw-away-f-15d-eagles-as-new-found-treasure"). It describes the converted two-seaters.]
#let twz-cockpit = footnote[T. Newdick, "F-15A 'Baz' upgraded cockpit seen in rare Israeli Air Force photo", _The War Zone_, 11 January 2024, #link("https://www.twz.com/f-15a-baz-upgraded-cockpit-seen-in-rare-israeli-air-force-photo").]
#let twz-photos = footnote["These Are The Best Photos Of Israeli F-15 Baz Eagles We've Ever Seen", _The War Zone_, 4 November 2022, #link("https://www.twz.com/these-are-the-best-photos-of-israeli-f-15-baz-eagles-weve-ever-seen").]
#let isradecal = footnote[IsraDecal Publications, _Aircraft of the Israeli Air Force 5: F-15 Baz_, the photographs on pages 118 to 123, #link("https://archive.org/details/F-15BAZ"). Read 23 December 2026.]
#let ufcd-src = footnote[Astronautics Corporation of America, "Up Front Control Display", product page, picture and data sheet, #link("https://www.astronautics.co.il/up-front-control-display-ufcd"). Read 23 December 2026.]
