#import "src.typ": *

#to-line

=== Intercom

The intercom (ICS) connects the two crew members and the ground crew, through a receptacle and a volume knob on the jet's outside. The controls are on the remote intercom control panel in the front cockpit and the intercom set control panel in the rear: the ICS volume knob and the MIC switch (RAD ORIDE, ON, OFF). RAD ORIDE lowers the radio in favour of the intercom; the voice warnings are not lowered, and neither are the tones of yaw rate, angle of attack, unsafe landing, over-g and TEWS launch#to[section I, "Intercom system", "Intercom controls"].

=== UHF radios

Two UHF receiver-transmitters (UHF 1 and UHF 2) give air-to-air and air-to-ground communication, automatic direction finding and a guard (emergency) watch. Each transmits on a frequency chosen by hand or on one of 20 presets in the 225.000 to 399.975 MHz band, and can work in the Have Quick anti-jam mode. Both can take a KY-58 speech unit for secure speech#to[section I, "UHF communications system"].

The radios are worked from the intercom panels, the throttles' communication switch (forward: radio 1 or 3; aft: radio 2 or 4, @hotas), the rear cockpit's foot switches and the UFC, whose R1 to R4 volume controls, G REC / M keys and rotary knobs choose the channel (@ufc)#to[section I, "UHF controls and indicators"].

=== Secure speech and Have Quick

The KY-58 codes or decodes the audio of both radios. Its cipher text selector switch has ONLY (the radio receives only ciphered text) and NORM (both ciphered and clear)#to[section I, "Secure speech system (KY-58)"]. The Have Quick radio hops frequencies many times a second; every radio in a net must hold the same word of the day, time of day, net number and stored frequencies#to[section I, "Have Quick system"].

=== Identification

The IFF transponder replies to interrogators automatically in modes 1, 2, 3/A, 4 and C. Modes 1, 2 and 3/A are the selective identification feature; mode 4 is the high-confidence crypto mode, and mode C reports altitude. The codes of modes 1 and 3/A are set in the cockpit; mode 2 is set in the door 3R control box and cannot be changed in flight; mode 4 is keyed by maintenance, and can be changed between 4A and 4B in flight or zeroised. The controls are the mode 4 selector (B, A, OUT), the mode 4 reply switch, the master switch, the antenna selector and the crypto switch, on the remote intercom control panel and the UFC. The UFC's I/P key asks for an identification of position#to[section I, "Identification system", "IFF transponder set"]. The air-to-air interrogator (AAI) of the radar asks other aircraft in the air-to-air modes; the avionics manual describes it (@radar).

=== Interference blanker

The interference blanker system prevents or reduces electromagnetic interference between the TEWS and the other systems that transmit and receive#to[section I, "Interference blanker system (IBS)"].

#in-sim[
  - In the sim the radio calls of the flight work without a channel, frequency or code (#other("game", "tower")); that the Ra'am uses the same calls is inferred.
  - #term("Not modelled"): both UHF radios, the UFC's channel and guard controls, the KY-58, Have Quick, the intercom's controls, the IFF's modes and codes, and the interference blanker. #nig
]
