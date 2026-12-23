"""Render captioned 4:5 art for every App Store locale.
Run from repo root: python3 -I tools/make_localized_art.py [fonts_dir]
Needs Pillow with raqm and Noto fonts (see FONT map). Output: marketing/product-page-art/localized/<locale>/<n>.jpg"""
import json, os, sys
from PIL import Image, ImageDraw, ImageFont
R="marketing/product-page-art/"
FD=sys.argv[1] if len(sys.argv)>1 else "/tmp/fonts"
T=json.load(open(R+"captions.i18n.json"))
BASE=["scene1-guest-checkin-a","scene2-host-bedroom-b","scene3-checkout-compare-native-a","scene4-relief-claim-native-a"]
FONT={"ar":"SansArabic","ur":"SansArabic","he":"SansHebrew","hi":"SansDevanagari","mr":"SansDevanagari","bn":"SansBengali",
 "gu":"SansGujarati","kn":"SansKannada","ml":"SansMalayalam","or":"SansOriya","pa":"SansGurmukhi","ta":"SansTamil",
 "te":"SansTelugu","th":"SansThai","ja":"SansJP","ko":"SansKR","zh-Hans":"SansSC","zh-Hant":"SansTC"}
RTL={"ar","ur","he"}; TALL={"hi","mr","bn","gu","kn","ml","or","pa","ta","te","th","ar","ur"}
NOSPACE={"ja","zh-Hans","zh-Hant"}
LOCALES="ar-SA bn-BD ca cs da de-DE el en-AU en-CA en-GB en-US es-ES es-MX fi fr-CA fr-FR gu-IN he hi hr hu id it ja kn-IN ko ml-IN mr-IN ms nl-NL no or-IN pa-IN pl pt-BR pt-PT ro ru sk sl sv ta-IN te-IN th tr uk ur vi zh-Hans zh-Hant".split()
def lang(loc): return loc if loc in T else loc.split("-")[0]
def font(l,w,size):
    n=FONT.get(l,"Sans"); ext="otf" if n.startswith(("SansJP","SansKR","SansSC","SansTC")) else "ttf"
    return ImageFont.truetype(f"{FD}/Noto{n}-{w}.{ext}",size,layout_engine=ImageFont.Layout.RAQM)
FALLBACK={"ar","ur","he","hi","mr","bn","gu","kn","ml","or","pa","ta","te","th"}  # fonts without Latin/ASCII
def runs(t,l):
    """Split into (text,is_ascii) runs; spaces join the preceding run."""
    if l not in FALLBACK: return [(t,False)]
    out=[]
    for ch in t:
        a=ord(ch)<128 and ch!=" "
        if ch==" " and out: out[-1][0]+=ch; continue
        if out and out[-1][1]==a: out[-1][0]+=ch
        else: out.append([ch,a])
    return [(x,a) for x,a in out]
class F:
    def __init__(s,l,w,size): s.l=l; s.size=size; s.main=font(l,w,size); s.lat=font("en",w,size)
def tl(d,t,f):
    return sum(d.textlength(x,font=(f.lat if a else f.main)) for x,a in runs(t,f.l))
def put(d,x,y,t,f,fill,rtl):
    rs=runs(t,f.l)
    if rtl:
        for x0,a in rs:
            fo=f.lat if a else f.main; w=d.textlength(x0,font=fo)
            kw={} if a else dict(direction="rtl",language=f.l)
            d.text((x-w,y),x0,font=fo,fill=fill,**kw); x-=w
    else:
        for x0,a in rs:
            fo=f.lat if a else f.main; d.text((x,y),x0,font=fo,fill=fill); x+=d.textlength(x0,font=fo)
def wrap(d,t,f,w,l):
    toks=list(t) if l in NOSPACE else t.split(); sep="" if l in NOSPACE else " "
    out,line=[],""
    for x in toks:
        c=(line+sep+x) if line else x
        if tl(d,c,f)<=w: line=c
        else: out.append(line); line=x
    return out+[line]
W,H=1080,1350; M=60
def scrim(im):
    ov=Image.new("RGBA",(W,H),(0,0,0,0)); od=ImageDraw.Draw(ov)
    for i in range(520): od.line([(0,H-520+i),(W,H-520+i)],fill=(10,38,46,int(250*(i/520)**1.1)))
    return Image.alpha_composite(im.convert("RGBA"),ov)
base=[scrim(Image.open(f"{R}art-4x5-1080x1350/{n}.png")) for n in BASE]
for loc in LOCALES:
    l=lang(loc); rtl=l in RTL; lh=1.45 if l in TALL else 1.2
    for i,im0 in enumerate(base):
        h,s=T[l][2*i],T[l][2*i+1]
        for sz in (68,62,56,50,46):
            im=im0.copy(); d=ImageDraw.Draw(im)
            f1=F(l,"Bold",sz); f2=F(l,"Medium",round(sz*0.53))
            a=wrap(d,h,f1,W-2*M,l); b=wrap(d,s,f2,W-2*M,l)
            hh=len(a)*sz*lh+len(b)*sz*0.53*lh+10
            if len(a)<=3 and len(b)<=2 and hh<=400: break
        y=H-65-hh
        x=W-M if rtl else M
        for t in a: put(d,x,y,t,f1,"white",rtl); y+=sz*lh
        y+=10
        for t in b: put(d,x,y,t,f2,(255,226,170),rtl); y+=sz*0.53*lh
        os.makedirs(f"{R}localized/{loc}",exist_ok=True)
        im.convert("RGB").save(f"{R}localized/{loc}/{i+1}_{BASE[i]}.jpg",quality=88)
print("done",len(LOCALES))
