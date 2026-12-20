// Chapter 6's parts, shared by its sections: the sources and a reaction.
#import "/modern-iaf/manuals/text/en/f15i/ch1/src.typ": *
/// The reaction to an action.
#let then(body) = [#sym.arrow.r *#body*]
/// The line at the head of a section whose real content is the flight manual's section I.
#let to-line = block(below: 8pt)[_The real jet's content of this section is the F-15E's, from the flight manual's section I. That the #jet.short's is the same is inferred._]
/// The line at the head of a section whose real content is in a manual that is not public.
#let not-public = block(below: 8pt)[_The flight manual gives no more than a reference for this system: its description and operation are in the avionics manual, TO 1F-15E-34-1-1, which is not public. What follows is what the project's own sources say; the rest is open._]
/// The reference the flight manual gives for what is not in it.
#let to34 = to[section I, the system's own heading: "Refer to TO 1F-15E-34-1-1 for description and operation"]
