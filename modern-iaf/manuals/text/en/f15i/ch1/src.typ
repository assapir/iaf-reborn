// The F-15I manual's sources and the jet's own data, shared by every chapter's sections.
#import "/modern-iaf/manuals/layout/manual.typ": *
#let jet = book.jet
/// The first footnote to the F-15E's flight manual, with its full reference (used once, in the aircraft section).
#let to-full(place) = footnote[USAF, Technical Order 1F-15E-1, _Flight Manual, USAF Series F-15E Aircraft_, 15 August 1990 with Change 2 of 15 March 1991, #place. A public copy: #link("https://archive.org/details/f-15-e"). Read 15 December 2026.]
/// A footnote to the same flight manual, with the exact place: its section and heading, the page where the scan's page number was read, a figure.
#let to(place) = footnote[Flight manual TO 1F-15E-1 (its full reference is in @aircraft), #place.]
/// The line under a heading for a figure that is the F-15E's: that the Ra'am's is the same is inferred.
#let f15e-note = [The figures are the F-15E's; that they hold for the #jet.short is inferred.]
// The secondary sources of the Israeli jet, as docs/f15i.md recorded them.
#let wp-e = footnote[Wikipedia, "McDonnell Douglas F-15E Strike Eagle", the F-15I section, #link("https://en.wikipedia.org/wiki/McDonnell_Douglas_F-15E_Strike_Eagle"). Read 2 November 2026; not read again for this chapter.]
#let baugher = footnote[J. Baugher, "F-15I for Israel", #link("https://www.aircraftinformation.info/JB_AIF/usaf_fighters/f15_22.html"). Read 2 November 2026; not read again for this chapter.]
#let f15einfo = footnote[F-15E.info, "F-15I Differences" (a fan site citing S. Davies, _Boeing F-15E Strike Eagle_, 2003, and S. Aloni, _Israeli F-15 Eagle Units in Combat_, 2006), #link("https://web.archive.org/web/20120602205352/http://www.f-15e.info/joomla/en/export-variants/f-15i-raam/197-f-15i-differences"). Read 2 November 2026; not read again for this chapter.]
#let f15einfo-cft = footnote[F-15E.info, "Conformal Fuel Tanks" (a fan site), archived 30 July 2013. Read 2 November 2026; not read again for this chapter.]
#let iaf = footnote[Israeli Air Force, the F-15I (Ra'am) page, archived 21 September 2022, #link("https://web.archive.org/web/20220921104106/https://www.iaf.org.il/187-he/IAF.aspx"). Read 2 November 2026; not read again for this chapter.]
#let toi = footnote[M. Ginsburg, "Top guns, top geeks", _The Times of Israel_, 2 December 2012, #link("https://www.timesofisrael.com/me-and-the-top-geeks/"). Read 2 November 2026; not read again for this chapter.]
#let usaf = footnote[US Air Force, "F-15E Strike Eagle" fact sheet, current as of April 2019, #link("https://www.af.mil/About-Us/Fact-Sheets/Display/Article/104499/f-15e-strike-eagle/"). Read in November 2026; not read again for this chapter.]
/// The line after a part of the jet the game does not have yet.
#let nig = [This is not in the game yet.]
