#!/usr/bin/env node
// Cinematic 9:16 preview video per launch language, built from the brand art and marketing/i18n/copy.json.
// It is a designed explainer, not a recording of the app. Silent, captions burned in.
// Run from the repo root:  node tools/make_preview_video.js [locale ...]
// Needs Node `playwright`, ffmpeg, network for the Adobe Fonts kit (Bogart), Noto JP via FONT_DIR (see make_localized_headers.js).
// Output: marketing/video/<locale>/beforecam-preview-<locale>-1080x1920.mp4 (git-ignored; do not commit video binaries).
// Motion follows the app: BC.Motion.slowReveal timing curve (0.22, 1, 0.36, 1) over 0.95 s for fades,
// gentleSpring (response 0.56, damping 0.84) for entrances, the hero mesh/ember glow drifting as in BCBackdrop,
// the seal ring and check from SealMomentOverlay, and grain at 0.05 to 0.07.
const path = require('path'), fs = require('fs'), os = require('os'), cp = require('child_process');
const { pathToFileURL } = require('url');
const { chromium } = require('playwright');
const ROOT = path.resolve(__dirname, '..');
const COPY = JSON.parse(fs.readFileSync(path.join(ROOT, 'marketing/i18n/copy.json'), 'utf8'));
const CAP = JSON.parse(fs.readFileSync(path.join(ROOT, 'marketing/product-page-art/captions.i18n.json'), 'utf8'));
const FONT_DIR = process.env.FONT_DIR || path.join(ROOT, 'fonts');
const u = (p) => pathToFileURL(p).href;
const FPS = 30, DUR = 34.5, W = 1080, H = 1920;
const ART = (n) => u(path.join(ROOT, 'marketing/product-page-art/art-4x5-1080x1350', n + '.png'));
const BRAND = (n) => u(path.join(ROOT, 'marketing/brand-art', n));
const GRAIN = u(path.join(ROOT, 'BeforeCam/Resources/Assets.xcassets/GrainTile.imageset/GrainTile@2x.png'));
const ICON = u(path.join(ROOT, 'marketing/app-icon-1024.png'));

const html = (c, cap) => `<!doctype html><html><head><meta charset="utf-8">
<link rel="stylesheet" href="https://use.typekit.net/rgw3psa.css">
<style>
@font-face{font-family:"BCJPSerif";font-weight:700;src:url("${u(path.join(FONT_DIR, 'NotoSerifJP-Bold.otf'))}")}
@font-face{font-family:"BCJPSans";font-weight:500;src:url("${u(path.join(FONT_DIR, 'NotoSansJP-Medium.otf'))}")}
@font-face{font-family:"BCJPSans";font-weight:700;src:url("${u(path.join(FONT_DIR, 'NotoSansJP-Bold.otf'))}")}
:root{--royal:#1B2C85;--ink:#101A4D;--oat:#E9DFC9;--cream:#F8F2E4;--shadow:#CDB98F;--rust:#B5562B;--deep:#0B1238;--lift:#2E45B8;--ember:#D9703A;--glow:#34D98A}
*{margin:0;padding:0;box-sizing:border-box}html,body{width:${W}px;height:${H}px;overflow:hidden;background:#000}
body{font-family:${c.lang === 'ja' ? '"BCJPSans"' : '"Inter"'},"Helvetica Neue",Arial,sans-serif;color:var(--ink);position:relative}
.scene{position:absolute;inset:0;overflow:hidden}.abs{position:absolute}
.hd{font-family:${c.lang === 'ja' ? '"BCJPSerif"' : '"bogart"'},"DejaVu Serif",serif;font-weight:700;letter-spacing:-0.01em;line-height:1.12}
.word{font-family:"bogart","DejaVu Serif",serif;font-weight:700;letter-spacing:-0.01em;line-height:1}
.body{font-weight:500;line-height:1.35}
.cream{background:linear-gradient(#FFF8E8,#F8F2E4 55%,#E9DFC9)}
.card{position:absolute;background:#FFFDF8;padding:14px;border-radius:10px;box-shadow:0 40px 80px rgba(16,26,77,.22),0 6px 14px rgba(16,26,77,.12)}
.card .in{width:100%;height:100%;overflow:hidden;border-radius:4px}.card img{width:100%;height:100%;display:block;object-fit:cover}
.chip{position:absolute;border-radius:999px;font-weight:800;white-space:nowrap}
.fx{position:absolute;inset:0;pointer-events:none}
</style></head><body>
<div id="stage"></div>
<div class="fx" id="vig" style="background:radial-gradient(ellipse 85% 75% at 50% 50%,transparent 55%,rgba(11,18,56,.22))"></div>
<div class="fx" id="grain" style="background:url(${GRAIN});background-size:256px;mix-blend-mode:overlay;opacity:.06"></div>
<script>
const C=${JSON.stringify(c)},CAP=${JSON.stringify(cap)},DUR=${DUR};
const art=${JSON.stringify({ s1: ART('scene1-guest-checkin-a'), s2: ART('scene2-host-bedroom-a'), s3: ART('scene3-checkout-compare-native-a'), s4: ART('scene4-relief-claim-native-a'), village: BRAND('village.png') })};
const ICON=${JSON.stringify(ICON)};
const cl=(x,a=0,b=1)=>Math.min(b,Math.max(a,x));
function bez(x1,y1,x2,y2){return t=>{t=cl(t);let a=t;for(let i=0;i<8;i++){const cx=3*x1,bx=3*(x2-x1)-cx,ax=1-cx-bx;const x=((ax*a+bx)*a+cx)*a-t;const dx=(3*ax*a+2*bx)*a+cx;if(Math.abs(x)<1e-5||!dx)break;a-=x/dx;a=cl(a)}
 const cy=3*y1,by=3*(y2-y1)-cy,ay=1-cy-by;return((ay*a+by)*a+cy)*a}}
const slow=bez(.22,1,.36,1);
function spring(t,resp=.56,z=.84){if(t<=0)return 0;const w=2*Math.PI/resp,wd=w*Math.sqrt(1-z*z);return 1-Math.exp(-z*w*t)*(Math.cos(wd*t)+(z*w/wd)*Math.sin(wd*t))}
const HS=${c.headScale};
const hero=(inner)=>'<div class="scene hero"><div class="abs hb" style="inset:0"></div>'+inner+'</div>';
const R=(html,o={})=>'<div class="rv" data-d="'+(o.d||0)+'" data-y="'+(o.y??18)+'" data-s="'+(o.s??.98)+'" style="position:absolute;left:0;right:0;'+(o.style||'')+'">'+html+'</div>';
const ring=(size,id,nocheck)=>'<svg width="'+size+'" height="'+size+'" viewBox="0 0 240 240" id="'+id+'"><defs><linearGradient id="g'+id+'" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#4A62D8"/><stop offset="1" stop-color="#6FF0B0"/></linearGradient></defs>'+(nocheck?'':'<circle cx="120" cy="120" r="104" fill="rgba(11,18,56,.35)"/>')+'<circle class="rg" cx="120" cy="120" r="104" fill="none" stroke="url(#g'+id+')" stroke-width="9" stroke-linecap="round" transform="rotate(-90 120 120)" stroke-dasharray="653.4" stroke-dashoffset="653.4"/>'+(nocheck?'':'<path class="ck" d="M76 124 L106 152 L166 88" fill="none" stroke="#6FF0B0" stroke-width="15" stroke-linecap="round" stroke-linejoin="round" stroke-dasharray="190" stroke-dashoffset="190"/>')+'</svg>';
const prop=(cls,s)=>'<div class="'+cls+'" style="'+s+'"></div>';
const scenes=[
 {s:0,e:4.0+.95,html:hero(
   R('<div style="display:flex;justify-content:center"><div style="position:relative;width:300px;height:300px"><img src="'+ICON+'" style="width:300px;height:300px;border-radius:22%;display:block;box-shadow:0 30px 70px rgba(0,0,0,.45)"><div class="abs" style="left:-30px;top:-30px">'+ring(360,'r0',true)+'</div></div></div>',{d:.2,y:30,style:'top:520px'})
  +R('<div class="hd" style="text-align:center;color:var(--cream);font-size:'+Math.round(104*HS)+'px;padding:0 70px">'+C.tagline.join('<br>')+'</div>',{d:1.5,style:'top:1040px'})
  +R('<div class="word" style="text-align:center;color:var(--oat);font-size:46px;opacity:.9">BeforeCam</div>',{d:2.3,style:'top:1480px'}))},
 {s:4.0,e:12.5+.95,html:'<div class="scene cream">'
   +R('<div style="padding:0 90px;font-weight:800;letter-spacing:.2em;text-transform:uppercase;color:var(--rust);font-size:28px">'+C.story.ex+'</div>',{d:.1,style:'top:110px'})
   +'<div class="card kb" data-rot="-2" style="left:200px;top:190px;width:680px;height:850px"><div class="in"><img src="'+art.village+'"></div></div>'
   +'<div class="chip pop" data-d="2.3" data-rot="-6" style="left:650px;top:215px;background:var(--rust);color:#fff;font-size:58px;padding:16px 38px;box-shadow:0 14px 30px rgba(181,86,43,.4)">'+C.story.amount+'</div>'
   +R('<div class="body" style="padding:0 90px;font-size:50px">'+C.story.s1+'</div>',{d:.5,style:'top:1120px'})
   +R('<div class="body" style="padding:0 90px;font-size:50px">'+C.story.s2+'</div>',{d:2.5,style:'top:1300px'})
   +R('<div class="hd" style="padding:0 90px;font-size:'+Math.round(62*HS)+'px;color:var(--royal)">'+C.story.s3+'</div>',{d:5.0,style:'top:1560px'})+'</div>'},
 {s:12.5,e:17.0+.95,html:'<div class="scene cream">'
   +'<div class="card kb" data-rot="1.5" style="left:180px;top:190px;width:720px;height:900px"><div class="in"><img src="'+art.s1+'"></div></div>'
   +'<div class="chip rvc" data-d="1.4" style="left:225px;top:950px;background:#FFFDF8;border:3px solid var(--shadow);color:var(--ink);font-size:34px;padding:14px 30px;display:flex;gap:14px;align-items:center"><span style="display:block;width:16px;height:16px;border-radius:50%;background:var(--royal)"></span>14.01 · 15:42 · ◉</div>'
   +R('<div class="hd" style="padding:0 90px;font-size:'+Math.round(70*HS)+'px;color:var(--royal)">'+C.story.proof+'</div>',{d:.8,style:'top:1240px'})
   +R('<div class="body" style="padding:0 90px;font-size:46px;opacity:.85">'+C.who+'</div>',{d:2.6,style:'top:1560px;color:var(--rust);font-weight:700'})+'</div>'},
 {s:17.0,e:22.0+.95,html:hero(
   R('<div style="display:flex;justify-content:center">'+ring(420,'r1')+'</div>',{d:.2,y:30,style:'top:400px'})
  +R('<div class="hd" style="text-align:center;color:var(--cream);font-size:'+Math.round(90*HS)+'px;padding:0 80px">'+C.how.title+'</div>',{d:1.2,style:'top:960px'})
  +R('<div class="body" style="text-align:center;color:var(--oat);font-size:44px;padding:0 50px">'+C.how.l1+'</div>',{d:2.3,style:'top:1330px'})
  +R('<div class="body" style="text-align:center;color:var(--cream);font-size:46px;font-weight:700;padding:0 50px">'+C.how.l2+'</div>',{d:3.3,style:'top:1540px'}))},
 {s:22.0,e:26.0+.95,html:'<div class="scene cream">'
   +'<div class="card kb" data-rot="-1.5" style="left:180px;top:200px;width:720px;height:900px"><div class="in"><img src="'+art.s3+'"></div></div>'
   +R('<div class="hd" style="padding:0 90px;font-size:'+Math.round(72*HS)+'px;color:var(--royal)">'+CAP[C.lang][4]+'</div>',{d:.7,style:'top:1250px'})
   +R('<div class="body" style="padding:0 90px;font-size:46px;opacity:.85">'+CAP[C.lang][5]+'</div>',{d:1.6,style:'top:1520px'})+'</div>'},
 {s:26.0,e:30.0+.95,html:'<div class="scene cream">'
   +'<div class="card kb" data-rot="1.5" style="left:180px;top:200px;width:720px;height:900px"><div class="in"><img src="'+art.s4+'"></div></div>'
   +R('<div class="hd" style="padding:0 90px;font-size:'+Math.round(72*HS)+'px;color:var(--royal)">'+CAP[C.lang][6]+'</div>',{d:.7,style:'top:1250px'})
   +R('<div class="body" style="padding:0 90px;font-size:46px;opacity:.85">'+CAP[C.lang][7]+'</div>',{d:1.6,style:'top:1520px'})+'</div>'},
 {s:30.0,e:DUR+5,html:hero(
   R('<div style="display:flex;justify-content:center"><img src="'+ICON+'" style="width:280px;height:280px;border-radius:22%;box-shadow:0 30px 70px rgba(0,0,0,.45)"></div>',{d:.2,y:30,style:'top:440px'})
  +R('<div class="word" style="text-align:center;color:var(--cream);font-size:130px">BeforeCam</div>',{d:.9,style:'top:820px'})
  +R('<div class="hd" style="text-align:center;color:var(--cream);font-size:'+Math.round(72*HS)+'px;padding:0 80px">'+C.cta+'</div>',{d:1.7,style:'top:1110px'})
  +R('<div class="body" style="text-align:center;color:var(--oat);font-size:42px;padding:0 90px">'+C.cta2+'</div>',{d:2.6,style:'top:1390px'})
  +R('<div class="body" style="text-align:center;color:#F29A62;font-size:38px;font-weight:700;padding:0 90px">'+C.who+'</div>',{d:3.2,style:'top:1570px'}))}
];
document.getElementById('stage').innerHTML=scenes.map((s,i)=>'<div class="sc" id="sc'+i+'" style="position:absolute;inset:0">'+s.html+'</div>').join('');
function heroBg(el,t){const s=(p,ph)=>Math.sin(t/p*2*Math.PI+ph);
 const c1=[50+10*s(8,2),50+10*s(6,3)],c2=[20+8*s(9,0),15+6*s(11,1)],c3=[85+6*s(10,4),60+6*s(7,5)];
 el.style.background='radial-gradient(ellipse 70% 55% at '+c1[0]+'% '+c1[1]+'%,rgba(74,98,216,.85),transparent 70%),radial-gradient(ellipse 80% 60% at '+c2[0]+'% '+c2[1]+'%,#2E45B8,transparent 70%),radial-gradient(ellipse 70% 60% at '+c3[0]+'% '+c3[1]+'%,#1B2C85,transparent 72%),radial-gradient(circle at 100% 100%,rgba(217,112,58,.35),transparent 48%),linear-gradient(#0B1238,#101A4D)'}
window.setT=function(t){
 scenes.forEach((s,i)=>{const el=document.getElementById('sc'+i);const fin=i==0?1:slow((t-s.s)/.95);const fout=i==scenes.length-1?0:slow((t-(s.e-.95))/.95);
  const op=(t<s.s?0:fin)*(1-fout);el.style.opacity=op;el.style.display=op<=0.001?'none':'block';if(op<=0.001)return;
  const ls=t-s.s;
  el.querySelectorAll('.hb').forEach(b=>heroBg(b,t));
  el.querySelectorAll('.rv').forEach(r=>{const d=+r.dataset.d,y=+r.dataset.y,sc=+r.dataset.s;const p=spring(ls-d),o=slow((ls-d)/.6);r.style.opacity=o;r.style.transform='translateY('+((1-p)*y)+'px) scale('+(sc+(1-sc)*p)+')'});
  el.querySelectorAll('.kb').forEach(k=>{const rot=+k.dataset.rot;const p=spring(ls-.1);k.style.opacity=slow(ls/.7);k.style.transform='rotate('+rot+'deg) translateY('+((1-p)*24+Math.sin(ls/3)*4)+'px) scale('+(.97+.03*p)+')';const im=k.querySelector('img');im.style.transform='scale('+(1.02+0.06*cl(ls/6))+') translate('+(-ls*2)+'px,'+(-ls*1.5)+'px)'});
  el.querySelectorAll('.pop').forEach(k=>{const d=+k.dataset.d,rot=+k.dataset.rot;const p=spring(ls-d,.5,.62);k.style.opacity=ls<d?0:1;k.style.transform='rotate('+rot+'deg) scale('+(.4+.6*p)+')'});
  el.querySelectorAll('.rvc').forEach(k=>{const d=+k.dataset.d;const p=spring(ls-d);k.style.opacity=slow((ls-d)/.5);k.style.transform='translateY('+((1-p)*18)+'px)'});
  el.querySelectorAll('svg').forEach(sv=>{const d=sv.id=='r0'?.6:.6;const rg=sv.querySelector('.rg'),ck=sv.querySelector('.ck')||{setAttribute(){}};const rp=slow((ls-d)/.5);rg.setAttribute('stroke-dashoffset',653.4*(1-rp));const cp=cl((ls-d-.4)/.5);ck.setAttribute('stroke-dashoffset',190*(1-slow(cp)));sv.style.transform='scale('+(1+.04*Math.max(0,spring(ls-d-.5)-0))+')'});
 });
 document.getElementById('grain').style.opacity=.06;
};
document.fonts.ready.then(()=>{window.__ready=true});
</script></body></html>`;

(async () => {
  const want = process.argv.slice(2); const locales = want.length ? want : COPY.launch;
  const browser = await chromium.launch();
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'bc-vid-'));
  const work = async (loc) => {
    const c = COPY.locales[loc]; const lang = c.lang;
    const f = path.join(tmp, loc + '.html'); fs.writeFileSync(f, html(c, CAP));
    const fr = path.join(tmp, 'f-' + loc); fs.mkdirSync(fr);
    const ctx = await browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: 1 });
    const pg = await ctx.newPage(); await pg.goto(u(f), { waitUntil: 'networkidle' });
    await pg.evaluate(async () => { await document.fonts.load('700 100px bogart', 'BeforeCam'); await document.fonts.ready; });
    const ok = await pg.evaluate(() => [...document.fonts].some((x) => x.family.replace(/"/g, '') === 'bogart' && x.status === 'loaded'));
    if (!ok) console.warn('WARNING: Bogart not loaded for', loc);
    if (process.env.STILLS) { // STILLS="1.5,6,9" STILLS_DIR=/tmp/x : write stills only, no video
      for (const t of process.env.STILLS.split(',')) { await pg.evaluate((x) => setT(x), +t); await pg.screenshot({ path: path.join(process.env.STILLS_DIR || '.', `${loc}-${t}.png`) }); }
      await ctx.close(); return; }
    const n = Math.round(DUR * FPS);
    for (let i = 0; i < n; i++) { await pg.evaluate((t) => setT(t), i / FPS); await pg.screenshot({ path: path.join(fr, `f${String(i).padStart(5, '0')}.jpg`), type: 'jpeg', quality: 92 }); }
    await ctx.close();
    const out = path.join(ROOT, 'marketing/video', loc); fs.mkdirSync(out, { recursive: true });
    const mp4 = path.join(out, `beforecam-preview-${loc}-1080x1920.mp4`);
    cp.execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(fr, 'f%05d.jpg'), '-c:v', 'libx264', '-crf', '17', '-preset', 'medium', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', mp4]);
    fs.rmSync(fr, { recursive: true, force: true });
    console.log('wrote', mp4);
  };
  const queue = [...locales]; const pool = Math.min(3, queue.length);
  await Promise.all(Array.from({ length: pool }, async () => { while (queue.length) await work(queue.shift()); }));
  await browser.close(); fs.rmSync(tmp, { recursive: true, force: true });
})().catch((e) => { console.error(e); process.exit(1); });
