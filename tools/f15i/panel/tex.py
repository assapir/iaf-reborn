# The panel's face texture from rectified FO-3 (US Government work): colour by item kind, legends white, seams dark.
import json,numpy as np,scipy.ndimage as nd,subprocess
H,W=1612,1205
g=np.fromfile('fo3r.gray',np.uint8).reshape(H,W).astype(float)/255
it=json.load(open('items.json')); lab=np.load('labr.npy')
yy,xx=np.mgrid[0:H,0:W]
def mask(v,grow=0):
    if 'p' in v:
        from matplotlib.path import Path
        m=Path(v['p']).contains_points(np.c_[xx.ravel(),yy.ravel()]).reshape(H,W)
    elif 'r' in v: x,y,X,Y=v['r']; m=(xx>=x)&(xx<=X)&(yy>=y)&(yy<=Y)
    else: cx,cy,r=v['c']; m=(xx-cx)**2+(yy-cy)**2<=r*r
    return nd.binary_dilation(m,iterations=grow) if grow>0 else m
from palette import srgb, PANEL, BEZEL, BLACK, SCREEN, YEL, WHITE, AMBER, RED  # the shared paint
img=np.zeros((H,W,3))+PANEL
dark_items=['9L','9R','20','5','10','17','14','34','11','8','24','25','E1']  # 8: P1's fire panel near black; 24, 25: P1's armament and gear panels; E1: P1's EMIS LMT light dark
for k in dark_items: img[mask(it[k])]=BEZEL
# the hydraulic panel (12): P1's grey plate, its two upper windows one dark block and the UTL gauge in a dark inset
for r in ([944,686,992,755],[946,759,1012,818]): img[mask({'r':r})]=BEZEL
# (P1's plate a plain rectangle to 10 px under the PC gauges, 736 of 1420 x 950; items.json 12 ends at 871, review 28)
# its grey brighter than the panel's: P1 100-115 of 255 round the PC gauges, the panel's grey read 30-75 there, x1.6 ~70 (reviews 25, 26)
p12=mask(it['12'])&~mask({'r':[944,686,992,759]})&~mask({'r':[946,759,1012,818]}); img[p12]*=1.45  # (P1 109 p50 under the PC gauges; x2.4 read 173 (review 28), x1.6 122, x1.3 97)
# its upper block: P1 a dark brown window block (25/15/10 of 255), no placards, down to the UTL inset (review 27: ours
# black with white marks, a pale line between the two)
UB=mask({'r':[944,686,992,759]})
# gauge dials: the circles inside the gauge cases, black
for k in ['15','16','21','22','23','28','29','18']:
    img[mask(it[k])]=BEZEL
gl=np.fromfile('fo3r.gray',np.uint8).reshape(H,W)<200
# dial faces = large enclosed regions inside gauges with roundish shape: take the region under each gauge's centre ring
dials={'15':(733,935),'16':(733,1025),'21':(389,935),'22':(307,935),'23':(229,935),'28':(229,1012),'29':(307,1012),'27':(200,1124),'32':(642,1140)}
for k,(x,y) in dials.items():
    v=it[k]; m=mask(v)
    if 'c' in v: img[m]=BLACK; continue
    x0,y0,x1,y1=v['r'] if 'r' in v else (*np.min(v['p'],0),*np.max(v['p'],0)); cx,cy=(x0+x1)/2,(y0+y1)/2; r=min(x1-x0,y1-y0)*0.44
    img[(xx-cx)**2+(yy-cy)**2<=r*r]=BLACK
for k in ['13']: img[mask(it[k])]=BEZEL
# screens: regions 178,179,489 (MPDs, MPCD) and the UFC's window 98
scr=np.isin(lab,[178,179,489,98]); scr=nd.binary_dilation(scr,iterations=1)
img[scr]=SCREEN
# EMD inner window and fuel tape: darker
img[mask({'r':[797,976,894,1068]})]=BLACK  # P1's window, as the EMD screen (cockpit3d.py)
# the UFC's face round its windows (item 5): P1 dark grey, 37-52 of 255 by the option buttons and 25-45 by the keypad
# (BEZEL read 13 there; review 24)
img[mask(it['5'])&~scr]=BEZEL*2.6
img[mask(it['5'])&(yy<=494)]=srgb([0.30,0.30,0.31])  # its top edge under the shelf: P1 ~55 of 255 (BLACK read 1-8; review 28)
for sx,sy in ((501.7,497.4),(622.5,496.9)): img[(xx-sx)**2+(yy-sy)**2<=6.5]=srgb([0.55,0.55,0.57])  # P1's two screws at its (660, 418), (860, 418)
# ink: legends white, seams (within 2 px of an item outline) dark
ink=g<0.6
outl=np.zeros((H,W),bool)
for k,v in it.items():
    if k.startswith('_') or k.endswith('_old'): continue
    m=mask(v); outl|=m^nd.binary_erosion(m,iterations=1)
outl=nd.binary_dilation(outl,iterations=2)
a=np.clip((0.75-g)/0.45,0,1)[...,None]
legend=ink&~outl&~scr&~nd.binary_dilation(lab==98,iterations=4)  # not FO-3's line round the UFC's window (read a pale line over it, P1 none; review 29)
# the legends themselves are text on the panel (front_legends.json, cockpit3d.py front_legends): their ink here erased,
# 2 px round each; under a black one a yellow plate
plates=[]
for p in json.load(open('front_legends.json'))['parts']:
    for t,x,y,*r in p['legends']:
        cap,rot,stack=(r+[4,0,0][len(r):])[:3]; ls=list(t) if stack else t.split('|')
        w=0.45*cap*max(map(len,ls))+2; h=((stack or 1.65*cap)*(len(ls)-1)+cap)/2+2; h+=w*abs(np.sin(np.radians(rot)))
        b=(abs(xx-x)<=w)&(abs(yy-y)<=h); legend&=~b
        if p.get('ink')=='black': plates.append(b)
# and the drawn art the built parts stand on: the gear lights' boxes and handle, AMAD FIRE's box, the jettison knob, the
# MASTER ARM, hook and brake hold switches, the JFS handle, the UFC's knobs; the two FLAP lights and the
# radio call's number (not legible), the words on MASTER CAUTION and the engine fire lights, the valve drawn under EMERG LG (not built); then the crumbs under 10 px left beside erased legends
for x,y,X,Y in ((80,1107,157,1138),(80,1139,126,1190),(140,771,170,802),(122,942,168,988),(146,1013,172,1047),(368,1277,390,1303),(986,1144,1014,1172),(922,1106,970,1184),(355,1358,394,1390),(368,1412,415,1428),(112,805,203,845),(355,594,396,624),(294,1361,348,1421)): legend&=~mask({'r':[x,y,X,Y]})
for x,y,rd in json.load(open('panel_data.json'))['knobs']: legend&=(xx-x)**2+(yy-y)**2>(rd+8)**2
lb,n=nd.label(legend,np.ones((3,3)))
for i,sl in enumerate(nd.find_objects(lb),1):
    if max(q.stop-q.start for q in sl)<10: legend[sl]&=lb[sl]!=i
img=np.where(legend[...,None],img*(1-a)+WHITE*a,img)
img=np.where((ink&outl)[...,None],img*(1-a)+BLACK*a,img)
# between the UFC's option buttons P1 shows dim grey ridges (60-85 of 255), not white legends (review 24)
img[mask(it['5'])&((xx<491)|(xx>639))&(yy>505)&(yy<640)]=srgb([0.24,0.24,0.24])  # (and the face round the caps: P1 46 of 255, ours read 29; review 28)
# hazard stripes: ink black on yellow
for k in ['31','35']:  # 39 (the emergency gear handle) is the yellow grip itself (cockpit3d.py ALT_GEAR), not paint
    m=mask(it[k])
    hat=m&nd.binary_opening(g<0.45,iterations=1)  # the thick filled bands
    near=nd.binary_dilation(hat,iterations=6)&m
    img[near&~hat]=YEL; img[hat]=BLACK
for k,c in (('6',AMBER),('2',srgb([0.05,0.25,0.08]))): 
    m=mask(it[k]); img[m]=c  # (MASTER CAUTION's words are on its lens)
for k in ['1L','1R']: img[mask(it[k])]=BEZEL
# the push buttons' caps: P1's pale grey (114-123 / 255), plain (P1)
rng=np.random.default_rng(15)
# Review 25 (P1 of 1420 x 950, ours read with 0.45): the UFC's caps flat pale (140-160, ours 91 with FO-3's ink as a
# black slit), the MPDs' top caps in the hood's shade (55-70, ours 103-116), their bottom caps 125-145 (ours 104) on a
# grey strip (55-75, ours 14), the MPCD's 135-145 (ours 80-110); the MPDs' BRT / CONT rockers dark
PD=json.load(open('panel_data.json'))
# the strip the whole bezel wide (review 29's crops: P1 56-60 between and beside the caps, ours 12-20 there), and the
# right MPD's lower outer corner a paler plate with its CONT control (P1 78-96 at its (1157-1182, 703-735))
for k,sn in (('9L','MPD_L'),('9R','MPD_R')):
    img[mask(it[k])&(yy>=int(PD['screens'][sn][3])+2)&(yy<=869)]=srgb([0.26,0.26,0.27])
img[mask(it['9R'])&(xx>=919)&(yy>=850)&(yy<=869)]=srgb([0.36,0.36,0.37])
for x,y,X,Y,h in PD['buttons']:
    c=(slice(int(y)+1,int(Y)),slice(int(x)+1,int(X)))
    img[c]=srgb([0.45,0.46,0.48])*(1.4 if h=='5' else 0.55 if h in ('9L','9R') and y<650 else 1.3 if h in ('9L','9R') else 1.45 if h=='20' else 1.0)
for x,y,X,Y,h in PD.get('rockers',[]): img[int(y)+1:int(Y),int(x)+1:int(X)]=srgb([0.14,0.14,0.15])
# the UFC's keypad (FO-3 item 5's 5 x 4 keys; FO-3 draws their outlines as ink, which read as a white grid): P1's dark
# black caps in black gaps (P1), each cap's lower lip catching the light
KX=[501,526,551,576,601,627]; KY=[661,685,710,735,758]
img[KY[0]:KY[-1],KX[0]:KX[-1]]=BLACK
for x0,x1 in zip(KX,KX[1:]):
    for y0,y1 in zip(KY,KY[1:]):
        c=(slice(y0+3,y1-2),slice(x0+3,x1-2)); cell=np.zeros((H,W),bool); cell[c]=True
        img[cell]=srgb([0.12,0.11,0.11]); img[y1-5:y1-2,x0+3:x1-2]=srgb([0.55,0.55,0.55])  # P1: keys 55/51/49
# the emergency jettison button's plate (item 30, P1): yellow with sparse black diagonal bars, the round button in a
# yellow ring inside the plate, the legend black on the yellow along the bottom
pl=mask(it['30']); bar=((xx+yy)%18)<4; cx,cy=408,1042  # the ring: 56 % down the plate (P1: its dark centre at (595, 863) of 1420 x 950; review 26)
rr=np.hypot(xx-cx,yy-cy)
# P1: yellow in FO-3's traced outline (p_old: the round guard over the button, P1's yellow dome from its y 826, and
# the strip along the plate's foot) and the ring, hatched left of the ring; the rest of the plate grey (97/103/106;
# review 29), no dark line round the ring (P1's ring yellow to the grey)
yl=pl&(mask({'p':it['30']['p_old']})|(rr<=23)); img[pl]=srgb([0.40,0.42,0.43]); img[yl]=YEL; img[yl&bar&(xx<385)&(yy>=1038)]=BLACK
img[pl&(rr<14.5)]=BLACK  # P1: a wide yellow ring (43 px) round the dark button
img[pl&(yy>=1066)]=YEL
for b in plates: img[b]=YEL
img[UB]=srgb([0.10,0.06,0.04])
# the lower right group's bar under its gauges: P1 a pale blue-grey band, 98-116 of 255, 8-10 px tall (review 27)
img[(xx>=700)&(xx<=918)&(yy>=1099)&(yy<=1111)]=srgb([0.40,0.42,0.46])
# the lower left group's the same under its airspeed / AoA gauges: P1 96-110 at its (378-430, 896-912), ours read 72
# (review 31; rays: page x 181-230, y 1096-1112)
img[(xx>=178)&(xx<=240)&(yy>=1096)&(yy<=1111)]=srgb([0.40,0.42,0.46])
# the dark band under the right MPD's bezel: P1 17-24 of 255, maroon 35/23/28 at its middle, ours read 11 (review 31;
# rays: page x 817-940, y 928-943)
bd=(xx>=808)&(xx<=952)&(yy>=914)&(yy<=950)&(img.mean(axis=2)<0.12); img[bd]*=srgb([1.8,1.4,1.4])
# the fire panel's lower plate (E3): P1 blank, pale (105-120 of 255; review 25)
img[mask(it['E3'])]=srgb([0.47,0.47,0.47])
# the striped plate left of the left MPD (item 8's hatched box, P1): yellow cells in two columns and three rows divided
# by black lines, each cell crossed by black bars falling to the left
hb=mask(it['8'])&(yy>=720)&(yy<=764)&(xx>=128)&(xx<=196)
cell=hb&((xx-128)%34>=3)&((yy-720)%15>=2)
img[hb]=BLACK; img[cell]=YEL; img[cell&(((xx+yy)%22)<6)]=BLACK
# the main face's top band under the glareshield's lip (page rows above 630, outside the UFC column): P1 has it in the
# hood's shade, 20-55 of 255 where the open face reads 63-85, its legends unreadable (review 23: ours 70-78, pale marks)
sh=(yy<630)&~((xx>=450)&(xx<=692)); dk=np.zeros((H,W),bool)
for k in dark_items: dk|=mask(it[k])
img[sh&legend]=np.where(dk[sh&legend][:,None],BEZEL,PANEL); img[sh]*=0.55
# the face left of the left MPD down to the fire panel in the left lobe's shade too: P1 33-55 of 255 at its (250-310,
# 500-600), the panel's grey read 63-91 (review 30; rays: page x 144-200, y 630-715)
img[(yy>=630)&(yy<698)&(xx<196)&~dk]*=0.6
# except at its top left, where the left lobe's nose stands in front of it from the seat (rays): P1 a rounded hump, its
# top lit 185-200 of 255 fading over 30-40 px into a body of 35-45 (review 31). The face carries that light as a gain
# per node of an 8 page px grid (bilinear between nodes), measured as P1 / ours in the game's day light, page x from
# NG_X0, y from NG_Y0 (rows y, columns x)
NG_X0,NG_Y0,NG_C=128,576,8
# (node row 2, column 17 by hand at 5.00: it was 1.00 between lit nodes, a dark notch in the lit top edge at its page x
# 258-270, P1 lit there; review 32)
NG=np.array([
    [1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,5.00,5.38,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,5.65,5.65,6.00,5.29,2.95,1.52,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,5.08,4.52,4.92,4.75,3.08,1.59,1.31,1.40,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,5.20,5.07,5.33,6.00,3.52,1.63,1.44,1.37,1.30,1.31,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,5.44,5.45,6.00,4.87,1.58,1.31,1.34,1.37,1.13,1.15,0.93,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.00,1.00,4.84,4.98,4.22,3.85,3.62,2.64,2.26,2.03,1.51,0.49,1.26,1.78,0.74,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.00,1.00,4.39,1.00,3.18,2.20,2.64,2.10,2.06,2.15,1.88,0.68,1.10,2.25,1.15,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.00,1.58,1.09,1.00,3.40,0.55,2.28,2.08,1.07,0.30,0.54,0.77,0.87,0.30,0.77,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.00,1.11,1.53,1.00,2.14,2.41,1.75,1.77,1.62,6.00,1.00,1.00,3.60,3.72,3.49,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.18,1.30,1.44,1.00,3.43,1.39,1.59,2.30,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.00,1.13,1.45,1.00,0.54,0.33,0.34,0.31,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,0.86,1.24,1.02,0.79,1.00,1.46,0.41,0.90,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.35,1.01,0.68,0.67,1.22,1.00,0.48,0.30,0.51,0.65,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,0.89,0.92,1.68,1.62,1.12,1.00,1.18,1.19,0.99,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,0.60,1.14,4.86,3.95,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00],
    [1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00,1.00],
])
box=(xx>=NG_X0)&(xx<=NG_X0+NG_C*(NG.shape[1]-1))&(yy>=NG_Y0)&(yy<=NG_Y0+NG_C*(NG.shape[0]-1))
img[box]*=nd.map_coordinates(NG,[(yy[box]-NG_Y0)/NG_C,(xx[box]-NG_X0)/NG_C],order=1,mode='nearest')[:,None]
# the lower right group's face (clock, cabin altimeter, engine monitor, fuel quantity): P1 has it in shade, 40-54 of
# 255 where the panel's grey read 69-82 in the game's light (review 25 sweep)
img[(xx>=662)&(xx<1011)&(yy>=880)&(yy<1205)&~((xx>=700)&(xx<=918)&(yy>=1099)&(yy<=1111))]*=0.65  # (not its pale bar, below)
# right of the fuel quantity indicator (item 18 ends at x 1011) its face in the light: P1 82-99 of 255, ours read 42 (review 28)
img[(xx>=1011)&(xx<1040)&(yy>=880)&(yy<1205)]*=1.15
# wear: a faint mottle (1-2 cm) on every face, lighter scuffs along the items' edges (P1, P2)
mott=nd.gaussian_filter(rng.standard_normal((H,W)),12); mott/=mott.std()

scuff=nd.gaussian_filter((rng.random((H,W))>0.9985).astype(float),2.5); scuff=np.clip(scuff/scuff.max()*3,0,1)*nd.binary_dilation(outl,iterations=6)
lum=img.mean(axis=2,keepdims=True)
img=img*(1+0.035*mott[...,None])+0.05*scuff[...,None]*(lum<0.5)
img[scr]=SCREEN
out=(np.clip(img,0,1)*255).astype(np.uint8)
out.tofile('tex.rgb'); subprocess.run(['magick','-size',f'{W}x{H}','-depth','8','rgb:tex.rgb','-filter','Lanczos','-resize','200%','tex.png'])
print('ok')
