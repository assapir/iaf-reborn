#import "../src.typ": *

The jet has two UHF radios, UHF 1 and UHF 2, a transponder that answers when others ask who it is, an interrogator that asks them, and a data link.

=== The radios

Each radio works from 225.000 to 399.975~MHz, on a frequency set by hand or on one of 20 preset channels. The guard channel, 243.000~MHz, is for emergencies#to[pages 1-45 and 1-47].

- *On the up-front display:* the COMM tab opens a radio's page. Type a channel, 1 to 20, or a frequency, and press the option.
- *By knob:* #row("BAZ_UFCD_K1") turns UHF 1's channel, #row("BAZ_UFCD_K3") UHF 2's.
- *On the left console:* #row("BAZ_UHF_CHAN") sets UHF 1's channel, #row("BAZ_UHF_MODE") chooses it or a frequency, and the three windows beside it set the frequency. #row("BAZ_UHF_SET") stores that frequency in the channel, and #row("BAZ_UHF_VOL") sets the volume. #row("BAZ_GREC") turns the guard receiver on, #row("BAZ_ADF") the direction finder.

#block(breakable: false)[
The radio's page has these options:

#facts(
  [M-, P-], [The frequency set by hand; the preset channel's. The one in use is framed.],
  [CH], [The channel. Type another and press.],
  [ADF], [UHF 1 only: a symbol on the HSI page points to the station that transmits.],
  [KY-58], [The secure voice page.],
  [PRST LIST], [The 20 channels. Type a frequency to store it; press with an empty scratchpad to select.],
  [ON], [The radio on or off.],
  [TR, TR+G], [The radio alone, or with a watch on guard.],
)
]
BOTH, on the top edge, transmits on both radios together.

#display("ufcd_comm", [UHF 1's page on the up-front display.], width: 46%)

=== Secure voice

A ciphered call is noise to anyone with no key. The flight manual's set works with one radio at a time#to[page 1-51]. #row("BAZ_CIPHER_UHF") turns it on; the KY-58 page chooses the radio and the key. #row("RIC_CIPHER") at ONLY lets secure voice alone be heard, and at NORM clear voice too.

=== Who is a friend

The transponder answers in modes 1, 2, 3/A, 4 and C. Modes 1 to 3/A are codes, mode C is the altitude, and mode 4 is the secret one#to[page 1-78].

- #row("IFF_MASTER") at NORM answers as set. At EMERG it sends the emergency reply#to[page 1-79].
- #row("BAZ_IFF_M1"), #row("BAZ_IFF_M2"), #row("BAZ_IFF_M3") and #row("BAZ_IFF_MC") switch the modes on or out.
- #row("IFF_MODE4") lets mode 4 answer, and #row("BAZ_IFF_M4AB") picks its code.

The interrogator asks the contacts ahead. Turn #row("BAZ_AAI_MASTER") on, then press #key("AIFF: scan interrogation (TMS left)"). A circle on the radar scope is a friend and a diamond is unknown. _Unknown is not hostile_: it is an aircraft that did not answer.

=== Data link

#row("BAZ_DL_1") turns the data link on. The map then shows the other jets of the flight, by number, and the aircraft that the airborne radar aircraft, the Eitam, sees, friend or hostile. The Israeli upgrade has data links#twz-f15d\; which ones is not public.

#in-sim[
  - *Who is where.* The preset channels are the sim's own: 1 to 5 the air bases (#other("game", "tower") names them), 6 the Eitam, 7 the tanker, 8 the flight. A call is heard only on a radio tuned to the one who speaks.
  - *Calling.* #key("Microphone switch forward: transmit on UHF 1 and call") and #key("Microphone switch aft: transmit on UHF 2 and call") open the list of calls and choose the radio.
  - *Secure calls.* The tanker and the flight speak ciphered, the air bases in the clear, and the Eitam in the mode of your radio, clear or ciphered (inferred). A ciphered call on a radio in the clear is heard as noise.
  - *Identification.* #key("IFF IDENT") marks the jet for the ground. #key("AIFF: line-of-sight interrogation (TMS left held)") asks only the contact at the cursor.
  - *Volumes.* #row("TEWS_LAUNCH_VOL"), #row("TEWS_VOL"), #row("RIC_WPN") and #row("RIC_ICS") set the tones and the intercom. #row("RIC_VW_SILENCE") silences the voice and the tones for a minute.
  - *Mode 4.* The Eitam and the bases' radars interrogate, each every 10 seconds (inferred). A reply lights #row("lamp_m4_reply_0") for a second, with #row("IFF_M4_LIGHT") at LIGHT or AUDIO; AUDIO adds a tone. MODE 4 at OUT or zeroized codes give no reply. #row("IFF_MASTER") at LOW answers mode 4 as before.
  - *#term("Not modelled").* The antenna switch; the second data link switch.
]
