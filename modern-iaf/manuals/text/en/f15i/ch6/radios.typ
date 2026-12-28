#import "src.typ": *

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
  - The Ra'am hears a radio call only on a radio tuned to the one who speaks. The channels are the sim's own (inferred): presets 1 to 5 the air bases (#other("game", "tower") names each one's), 6 the Eitam, 7 the tanker, 8 the flight. The jet starts with UHF 1 on its home base's channel and UHF 2 on 8, the flight, with its guard receiver on: turn UHF 1 to 6 for the Eitam after take-off and back to the base's channel for landing. The Eitam's ballistic missile warnings and the base's go-around call come on guard as well (inferred).
  - The radio menu's calls (#other("game", "tower")) go out on the radio the microphone switch chose: #key("Microphone switch forward: transmit on UHF 1 and call") for UHF 1, #key("Microphone switch aft: transmit on UHF 2 and call") for UHF 2; both also open the menu. When the one called is not on that radio's channel, no one answers, and the menu says why.
  - The KY-58 ciphers UHF 2 at the start. The tanker and the flight talk ciphered, the air bases in the clear, and the Eitam in the mode of your radio, clear or ciphered (inferred); a ciphered call on a radio in the clear is heard as noise. Have Quick's anti-jam needs the time of day and the word of the day.
  - The #term("WSO") is on the intercom, at its ICS level, whatever the radios' channels. #row("RIC_VW_SILENCE") (#key("Voice warnings and tones silenced for a minute")) is the voice warning silence pushbutton.
  - #row("RIC_MIC") at RAD ORIDE turns both radios down to a quarter (inferred), so that the #term("WSO") stands out; the voice warnings and the tones keep their level. ON is the normal position. OFF cuts your own microphone on the intercom: the sim has no line of yours there, so it changes nothing you hear. The headset's outlet, #row("OXY_COMM_COMM"), has no effect either: the crew is always connected.
  - The intercom panel works CIPHER TEXT, CRYPTO (ZERO zeroizes the mode 4 codes) and its volume knobs; the IFF panel MODE 4, the reply switch, MASTER and the antenna.
  - *Mode 4.* The Eitam and the bases' radars interrogate, each every 10 seconds (inferred). A reply lights #row("lamp_m4_reply_0") for a second, with #row("IFF_M4_LIGHT") at LIGHT or AUDIO; AUDIO adds a tone. MODE 4 at OUT or zeroized codes give no reply. #row("IFF_ANT_SEL") at UPPER answers only from above the wings, at LOWER only from below.
  - *Identification tones.* #row("RIC_ILS") sets the level of the localizer's Morse letters, heard every 10 seconds within 18 NM of the runway with ILSN or ILST selected; #row("RIC_TACAN") the tuned TACAN station's, every 30 seconds. The letters are the sim's own: the stations' are not public (inferred).
  - #term("Not modelled"): the ground crew's intercom, the UHF antenna selectors, the tone selector, the JTIDS voice and radio 4, and the interference blanker.
]
