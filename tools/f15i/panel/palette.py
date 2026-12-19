# The cockpit's paint, shared by the main panel's texture (tex.py) and the consoles' (consoles.py): sRGB 0-1.
import numpy as np
srgb=lambda c:np.array(c,float)
# P1 sampled: panel 63-85 / 255, bezels near black
PANEL=srgb([0.31,0.32,0.32]); BEZEL=srgb([0.075,0.075,0.08]); BLACK=srgb([0.035,0.035,0.035]); SCREEN=srgb([0.02,0.03,0.025])
YEL=srgb([0.62,0.48,0.22]); WHITE=srgb([0.88,0.88,0.86]); AMBER=srgb([0.55,0.33,0.05]); RED=srgb([0.45,0.06,0.04])  # YEL: P1's yellow beside its panel grey (0.85/0.66 read pale in the sun; blue 0.03 read 135/96/10 vs P1 136/105/47, review 29)
