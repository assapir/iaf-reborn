// Chapter 3's parts, shared by its sections: chapter 1's sources and the mark of each emergency's state in the sim.
#import "../ch1/src.typ": *
/// The line under an emergency's heading: whether the sim can produce it.
#let state(s) = block(above: 5pt, below: 7pt, sticky: true, sim-chip(s))
