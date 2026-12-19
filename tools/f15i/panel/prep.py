# FO-3 -> panel_data.json: the panel's face polygons per fold group, the items, buttons and knobs (rectified q592 px).
import json,numpy as np,scipy.ndimage as nd,matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
H,W=1612,1205; lab=np.load('labr.npy'); it=json.load(open('items.json'))
yy,xx=np.mgrid[0:H,0:W]
bg=lab==1
pan=~bg; pan[:488]=False
pan&=~((xx>955)&(yy>1235)); pan&=~((xx>880)&(yy<480))   # the "3" callout insets
pan=nd.binary_opening(pan,iterations=2)
pan=nd.binary_fill_holes(pan)
lab2,n=nd.label(pan); sizes=nd.sum(pan,lab2,range(1,n+1)); 
pan=np.isin(lab2,1+np.nonzero(sizes>3000)[0])
grp=np.full((H,W),'M',dtype='<U3')
grp[(xx>=450)&(xx<=692)&(yy<=833)]='U'
grp[(xx<436)&((yy>1232)|((xx>226)&(yy>1172)))]='WL'
grp[(xx>691)&(yy>1205)]='WR'
grp[(xx>=436)&(xx<=691)&(yy>1100)]='P'
def polys(m):
    cs=plt.contour(nd.gaussian_filter(m.astype(float),0.8),[0.5]); out=[]
    for p in cs.allsegs[0]:
        x=p[:,0];y=p[:,1]; a=0.5*abs(np.dot(x,np.roll(y,1))-np.dot(y,np.roll(x,1)))
        if a>1500:
            # decimate: keep points 1.5 px apart off the straight line
            keep=[0]
            for i in range(1,len(p)):
                if np.hypot(*(p[i]-p[keep[-1]]))>3: keep.append(i)
            out.append(p[keep].round(1).tolist())
    plt.close('all'); return out
faces={k:polys(pan&(grp==k)) for k in ['M','U','WL','WR','P']}
# items: kind and depth (m proud of the face)
kind={'9L':'display','9R':'display','20':'display','5':'ufc','10':'panel','17':'case','18':'case','14':'panel','13':'panel',
 '15':'case','16':'case','21':'case','22':'case','23':'case','28':'case','29':'case','27':'gauge','32':'knobc','12':'panel',
 '6':'lamp','11':'lamp','8':'panel','24':'panel','25':'panel','26':'panel','19':'panel','30':'panel','31':'panel','33':'grille',
 '34':'panel','35':'panel','36':'panel','37':'lamp','38':'panel','39':'dhandle','7':'emis','1L':'bow','1R':'bow','2':'bow','3':'bow','4':'hud','E1':'lamp','E2':'panel','E3':'panel','E4':'panel','E5':'panel','E6':'panel','E7':'panel'}
depth={'display':0.025,'ufc':0.03,'panel':0.004,'case':0.012,'gauge':0.008,'knobc':0.012,'lamp':0.008,'grille':0.002,'dhandle':0.004,'emis':0.04,'bow':0.02,'hud':0.0}
items={}
for k,v in it.items():
    if k.startswith('_') or k.endswith('_old'): continue
    c=(np.mean(np.array(v['p'])[:,0]),np.mean(np.array(v['p'])[:,1])) if 'p' in v else ((v['r'][0]+v['r'][2])/2,(v['r'][1]+v['r'][3])/2) if 'r' in v else v['c'][:2]
    g=grp[int(c[1]),int(c[0])] if pan[int(c[1]),int(c[0])] else 'B'
    if k=='4': g='H'
    items[k]=dict(shape={kk:v[kk] for kk in ('p','r','c') if kk in v and not (kk=='r' and 'p' in v)},kind=kind[k],depth=depth[kind[k]],group=g)
# screens (regions): MPD L/R, MPCD, UFC window
scr={}; scrp={}
for name,rid in (('MPD_L',178),('MPD_R',179),('MPCD',489),('UFC',98)):
    ys,xs=np.nonzero(nd.binary_dilation(lab==rid)); scr[name]=[int(xs.min()),int(ys.min()),int(xs.max())+1,int(ys.max())+1]
    scrp[name]=max(polys(nd.binary_dilation(lab==rid)),key=len)  # the window's own outline (rounded corners)
# buttons: small square regions inside the displays, the UFC, the HUD panel
btn=[]
sl=nd.find_objects(lab)
def bb(v):
    if 'p' in v: P=np.array(v['p']); return P[:,0].min(),P[:,1].min(),P[:,0].max(),P[:,1].max()
    if 'r' in v: return v['r']
    cx,cy,r=v['c']; return cx-r,cy-r,cx+r,cy+r
def inside(x,y,k): x0,y0,x1,y1=bb(it[k]); return x0<x<x1 and y0<y<y1
for i,s in enumerate(sl):
    if s is None: continue
    h=s[0].stop-s[0].start; w=s[1].stop-s[1].start; a=(lab[s]==i+1).sum()
    if not (7<=w<=26 and 7<=h<=26 and a>=0.6*w*h and max(w,h)/min(w,h)<1.9): continue
    cx=(s[1].start+s[1].stop)/2; cy=(s[0].start+s[0].stop)/2
    host=[k for k in ('9L','9R','20','5','10','11','34','19','25','8','24','36','37') if inside(cx,cy,k)]
    if not host: continue
    if any(inside(cx,cy,'x') for _ in []): pass
    sc_=[n for n,b in scr.items() if b[0]-2<=cx<=b[2]+2 and b[1]-2<=cy<=b[3]+2]
    if sc_: continue
    btn.append([s[1].start-1,s[0].start-1,s[1].stop+1,s[0].stop+1,host[0]])
# not buttons: a keypad cell (507, 716) and, on item 11, the dark gap between P1's first two red lamps (762, 597)
btn=[b for b in btn if b[:2] not in ([507,716],[762,597])]
# The UFC's option buttons where P1 shows them (review 24): five a side, 18 x 13 px, centred on page x 471 / 655 and rows
# 515.5-617 (P1's (610-626, 446-562) and (912-894, 445-561) of 1420 x 950 through the U fold); FO-3's auto-found ones
# sat 7-10 px lower and 6 px in, three on the right
btn=[b for b in btn if not (b[4]=='5' and 519<=b[1]<=621 and (470<=b[0]<=474 or 645<=b[0]<=648))]
btn+=[[cx-9,cy-6.5,cx+9,cy+6.5,'5'] for cx in (471,655) for cy in (515.5,541,567,592,617)]
# not caps: FO-3's lugs' marks (456.5, 568.5), (673.5, 569) and its knobs' circles (467, 650), (662.5, 650.5), (648, 703.5),
# bare once the knobs stand at P1's places (P1 dark panel there, 36-50 of 255; review 27)
btn=[b for b in btn if not (b[4]=='5' and any(abs((b[0]+b[2])/2-x)<2 and abs((b[1]+b[3])/2-y)<2 for x,y in ((456.5,568.5),(673.5,569),(467,650),(662.5,650.5),(648,703.5))))]
# the MPDs' option buttons 13 px square about FO-3's centres (P1's caps 15-16 px of 1420 x 950, FO-3's 10 read 12 x 10)
btn=[[(b[0]+b[2])/2-6.5,(b[1]+b[3])/2-6.5,(b[0]+b[2])/2+6.5,(b[1]+b[3])/2+6.5,b[4]] if b[4] in ('9L','9R') else b for b in btn]
# (the small ring under the keypad, page (580.5, 795), is no knob: drawn flat, the UFC's light sensor, inferred)
# (the UFC's upper small knobs where P1 shows them, (609, 597) and (913, 597) of 1420 x 950, 10-13 px outboard of
# FO-3's; its two tall volume knobs' tops at P1's 617-620, 12 px over FO-3's: review 25)
knobs=[[476.8,692.5,7],[647,692.5,7],[478,742,6],[459.5,644,8],[669.5,641,8],[474,782,6],[515,782,5],[565.5,782,5],[621,782,6],[656.8,782,6]]
# Review 25, P1 (1420 x 950): no cap at the left MPD's top left (330, 503), only its BIT legend; the MPDs' bottom caps
# 20 px tall (712-733), FO-3's 13 read 15; the right MPD's right column at x 1173, FO-3's at 1180 (6 page px in); the
# MPCD's top row at y 750 and its bottom row at 936, FO-3's at 742 and 944 (7.4 page px each toward its middle)
btn=[b for b in btn if not (b[4]=='9L' and abs((b[0]+b[2])/2-208)<2 and abs((b[1]+b[3])/2-658)<2)]
btn=[[b[0],b[1]-2.5,b[2],b[3]+2.5,b[4]] if b[4] in ('9L','9R') and b[1]>845 else b for b in btn]
btn=[[b[0]-6,b[1],b[2]-6,b[3],b[4]] if b[4]=='9R' and b[0]>915 else b for b in btn]
btn=[[b[0],b[1]+7.4*((b[1]<875)-(b[1]>1045)),b[2],b[3]+7.4*((b[1]<875)-(b[1]>1045)),b[4]] if b[4]=='20' else b for b in btn]
# the MPDs' glass: the left one's foot 8 px of P1 lower (703, FO-3's 695), the right one's right edge 5 px in (P1 1150-1153)
# (stretched over the lower / right third, so the rounded corners keep their order)
scrp['MPD_L']=[[x,y+7.0*min(1,max(0,(y-780)/62))] for x,y in scrp['MPD_L']]; scr['MPD_L'][3]+=7
scrp['MPD_R']=[[x-4.5*min(1,max(0,(x-850)/64)),y] for x,y in scrp['MPD_R']]; scr['MPD_R'][2]-=4.5
# the MPDs' BRT / CONT rockers at their bottom corners (P1 (343, 717), (585, 717), (922, 710), (1165, 710)), upright
# oblongs as FO-3 draws them (~7 x 20 px)
rockers=[[x-3.5,y-9,x+3.5,y+9,h] for x,y,h in ((206.8,847,'9L'),(419.6,848,'9L'),(711.4,842.7,'9R'),(912.5,843.5,'9R'))]
json.dump(dict(rockers=rockers,scale=0.00085,cx=566,faces=faces,items=items,screens=scr,screens_p=scrp,buttons=btn,knobs=knobs),open('panel_data.json','w'))
print({k:len(v) for k,v in faces.items()}, len(btn), scr)
print({k:v['group'] for k,v in items.items()})
