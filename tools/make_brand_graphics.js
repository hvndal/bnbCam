#!/usr/bin/env node
// Regenerates the marketing graphics in marketing/ in the new BeforeCam brand.
// Run from the repo root:  node tools/make_brand_graphics.js
// Needs Node `playwright` (chromium) and network access for the Adobe Fonts kit only.
const path = require('path');
const fs = require('fs');
const os = require('os');
const { pathToFileURL } = require('url');
const { chromium } = require('playwright');

const ROOT = path.resolve(__dirname, '..');
const OUT = path.join(ROOT, 'marketing');
const ART = path.join(__dirname, '..', 'marketing', 'brand-art') + path.sep;
const ICON = path.join(OUT, 'app-icon-1024.png');
const KIT = 'https://use.typekit.net/rgw3psa.css';

const C = { royal: '#1B2C85', ink: '#101A4D', oat: '#E9DFC9', cream: '#F8F2E4', oatShadow: '#CDB98F', rust: '#B5562B' };
const FONT = `"bogart","DejaVu Serif","Liberation Serif",serif`;
const u = (p) => pathToFileURL(p).href;
const art = (n) => u(path.join(ART, n));

const BASE = `
<link rel="stylesheet" href="${KIT}">
<style>
*{margin:0;padding:0;box-sizing:border-box}
html,body{overflow:hidden}
body{font-family:"Inter","Helvetica Neue",Arial,sans-serif;color:${C.ink}}
.abs{position:absolute}
.icon{border-radius:22%;display:block;object-fit:cover}
.word{font-family:${FONT};font-weight:700;letter-spacing:-0.01em;line-height:1;white-space:nowrap}
.sub{font-weight:800;text-transform:uppercase;letter-spacing:0.28em;color:${C.rust};white-space:nowrap}
.tag{font-family:${FONT};font-weight:700;letter-spacing:-0.01em;line-height:1.05}
.line{font-weight:500;line-height:1.4}
.blend{mix-blend-mode:multiply;-webkit-mask-image:radial-gradient(ellipse 50% 50% at 50% 50%,#000 74%,transparent 100%);mask-image:radial-gradient(ellipse 50% 50% at 50% 50%,#000 74%,transparent 100%)}
.fadeL{-webkit-mask-image:linear-gradient(to right,transparent 0,#000 30%),linear-gradient(to bottom,transparent 0,#000 12%);-webkit-mask-composite:source-in;mask-image:linear-gradient(to right,transparent 0,#000 30%),linear-gradient(to bottom,transparent 0,#000 12%);mask-composite:intersect}
</style>`;

const page = (w, h, bg, body) =>
  `<!doctype html><html><head><meta charset="utf-8">${BASE}</head>
<body style="width:${w}px;height:${h}px;background:${bg};position:relative">${body}</body></html>`;

const lockup = (color) => {
  const body = `
  <img class="abs icon" src="${u(ICON)}" style="left:20px;top:20px;width:360px;height:360px">
  <div class="abs" style="left:440px;top:0;height:400px;display:flex;flex-direction:column;justify-content:center;gap:34px">
    <div class="word" style="font-size:196px;color:${color}">BeforeCam</div>
    <div class="sub" style="font-size:36px;letter-spacing:0.3em;color:${color === C.cream ? C.oatShadow : C.rust}">For rental proofs</div>
  </div>`;
  return page(1600, 400, 'transparent', body);
};

const banner = () => page(1500, 500, C.cream, `
  <img class="abs icon" src="${u(ICON)}" style="left:70px;top:70px;width:360px;height:360px">
  <div class="abs" style="left:490px;top:0;height:500px;display:flex;flex-direction:column;justify-content:center;gap:22px">
    <div class="word" style="font-size:92px;color:${C.royal}">BeforeCam</div>
    <div class="tag" style="font-size:40px;color:${C.ink}">Prove the place was fine.</div>
    <div class="line" style="font-size:25px;color:${C.ink};opacity:.78;width:480px">Sealed check-in and check-out photos for every stay.</div>
  </div>
  <img class="abs blend" src="${art('village.png')}" style="right:-20px;top:10px;width:480px;height:480px">`);

const header = () => page(1920, 1080, C.cream, `
  <img class="abs icon" src="${u(ICON)}" style="left:150px;top:150px;width:200px;height:200px">
  <div class="abs" style="left:150px;top:400px;width:900px">
    <div class="word" style="font-size:130px;color:${C.royal}">BeforeCam</div>
    <div class="sub" style="font-size:28px;margin-top:30px">For rental proofs</div>
    <div class="tag" style="font-size:76px;color:${C.ink};margin-top:60px;width:760px">Prove the place<br>was fine.</div>
    <div class="line" style="font-size:34px;color:${C.ink};opacity:.78;margin-top:34px;width:800px;white-space:nowrap">Sealed check-in and check-out photos for every stay.</div>
  </div>
  <img class="abs blend" src="${art('how-seal.png')}" style="right:20px;top:90px;width:900px;height:900px">`);

const headerDark = () => page(1920, 1080, C.royal, `
  <img class="abs fadeL" src="${art('welcome-lady-cutout.png')}" style="right:-130px;bottom:0;width:1500px;height:844px">
  <img class="abs icon" src="${u(ICON)}" style="left:150px;top:150px;width:200px;height:200px">
  <div class="abs" style="left:150px;top:400px;width:900px">
    <div class="word" style="font-size:130px;color:${C.cream}">BeforeCam</div>
    <div class="sub" style="font-size:28px;margin-top:30px;color:${C.oatShadow}">For rental proofs</div>
    <div class="tag" style="font-size:76px;color:${C.cream};margin-top:60px;width:760px">Prove the place<br>was fine.</div>
    <div class="line" style="font-size:36px;color:${C.oat};opacity:.9;margin-top:34px;width:700px">Sealed check-in and check-out photos for every stay.</div>
  </div>`);

const social = () => page(2400, 1260, C.cream, `
  <img class="abs icon" src="${u(ICON)}" style="left:170px;top:170px;width:230px;height:230px">
  <div class="abs" style="left:170px;top:450px;width:1200px">
    <div class="word" style="font-size:170px;color:${C.royal}">BeforeCam</div>
    <div class="sub" style="font-size:34px;margin-top:34px">For rental proofs</div>
    <div class="tag" style="font-size:96px;color:${C.ink};margin-top:80px;width:1000px">Prove the place<br>was fine.</div>
    <div class="line" style="font-size:42px;color:${C.ink};opacity:.78;margin-top:36px;width:1100px;white-space:nowrap">Sealed check-in and check-out photos for every stay.</div>
  </div>
  <img class="abs blend" src="${art('how-seal.png')}" style="right:40px;top:90px;width:1080px;height:1080px">`);

const JOBS = [
  ['banner-1500x500.png', 1500, 500, banner(), false],
  ['header-1920x1080.png', 1920, 1080, header(), false],
  ['header-1920x1080-dark.png', 1920, 1080, headerDark(), false],
  ['social-2400x1260.png', 2400, 1260, social(), false],
  ['logo-lockup-dark-text.png', 1600, 400, lockup(C.royal), true],
  ['logo-lockup-white-text.png', 1600, 400, lockup(C.cream), true],
];

(async () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'bc-brand-'));
  const browser = await chromium.launch();
  let fontUsed = null;
  for (const [name, w, h, html, transparent] of JOBS) {
    const ctx = await browser.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 1 });
    const pg = await ctx.newPage();
    const f = path.join(tmp, name + '.html');
    fs.writeFileSync(f, html);
    await pg.goto(u(f), { waitUntil: 'networkidle' });
    await pg.evaluate(async () => { await document.fonts.load('700 100px bogart', 'BeforeCam'); await document.fonts.ready; });
    const ok = await pg.evaluate(() => [...document.fonts].some((x) => x.family.replace(/"/g, '') === 'bogart' && x.status === 'loaded'));
    fontUsed = ok ? 'Bogart Bold (Adobe Fonts kit rgw3psa)' : 'FALLBACK: DejaVu Serif Bold (kit did not load)';
    if (!ok) console.warn(`WARNING: Bogart not loaded for ${name}`);
    await pg.screenshot({ path: path.join(OUT, name), omitBackground: transparent, clip: { x: 0, y: 0, width: w, height: h } });
    console.log('wrote', name, `${w}x${h}`);
    await ctx.close();
  }
  await browser.close();
  fs.rmSync(tmp, { recursive: true, force: true });
  console.log('font:', fontUsed);
})().catch((e) => { console.error(e); process.exit(1); });
