// Chapters 4 and 5's parts, shared by their sections: chapter 1's sources, and the line that says whose figures a
// section holds.
#import "/modern-iaf/manuals/text/en/f15i/ch1/src.typ": *
/// The line at the head of a section whose real figures are the F-15E's flight manual's.
#let block-head = block(below: 8pt)[_The real jet's figures in this section are the F-15E's, from its public flight manual; that they hold for the #jet.short is inferred._]
/// The performance appendix's figures are for the F-15E with the F100-PW-220; the #jet.short has the F100-PW-229.
#let e220 = [The flight manual's performance charts are for the F-15E with two F100-PW-220 engines; its appendix for the F100-PW-229, the #jet.short's engine, holds no charts. The -229 gives more thrust, so these figures are bounds for the #jet.short: its own distances and times are shorter, and its own figures are open.]
