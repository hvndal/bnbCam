"""Crop the 16:9 ElevenLabs art to 4:5, upscale to 1080x1350 and overlay captions.
Run from repo root: python3 -I tools/make_art.py   (needs Pillow, Inter fonts)."""
import json, os
from PIL import Image, ImageDraw, ImageFont
R="marketing/product-page-art/"
X={"scene1-guest-checkin-a":85,"scene1-guest-checkin-b":95,"scene2-host-bedroom-a":275,
   "scene2-host-bedroom-b":15}
NATIVE=["scene3-checkout-compare-native-a","scene3-checkout-compare-native-b",
        "scene4-relief-claim-native-a","scene4-relief-claim-native-b"]  # generated natively at 4:5
caps=json.load(open(R+"captions.en.json"))
F="/usr/share/fonts/opentype/inter/"
W,H=1080,1350
def wrap(d,t,f,w):
    out,line=[],""
    for word in t.split():
        c=(line+" "+word).strip()
        if d.textlength(c,font=f)<=w: line=c
        else: out.append(line); line=word
    return out+[line]
for n in list(X)+NATIVE:
    if n in X:
        im=Image.open(f"{R}original-16x9/{n}.png").convert("RGB"); x=X[n]
        im=im.crop((x,0,x+round(im.height*4/5),im.height))
    else:
        im=Image.open(f"{R}native-4x5-1824x2288/{n}.png").convert("RGB")
        im=im.crop((0,0,im.width,round(im.width*5/4)))
    im=im.resize((W,H),Image.LANCZOS)
    im.save(f"{R}art-4x5-1080x1350/{n}.png")
    # bottom scrim
    ov=Image.new("RGBA",(W,H),(0,0,0,0)); od=ImageDraw.Draw(ov)
    for i in range(520):
        od.line([(0,H-520+i),(W,H-520+i)],fill=(10,38,46,int(250*(i/520)**1.1)))
    im=Image.alpha_composite(im.convert("RGBA"),ov); d=ImageDraw.Draw(im)
    h1=ImageFont.truetype(F+"InterDisplay-Bold.otf",68); h2=ImageFont.truetype(F+"Inter-Medium.otf",36)
    l1=wrap(d,caps[n][0],h1,W-120); l2=wrap(d,caps[n][1],h2,W-120)
    y=H-70-len(l2)*48-len(l1)*80
    for t in l1: d.text((60,y),t,font=h1,fill="white"); y+=80
    y+=6
    for t in l2: d.text((60,y),t,font=h2,fill=(255,226,170)); y+=48
    im.convert("RGB").save(f"{R}art-4x5-captioned-1080x1350/{n}.png")
