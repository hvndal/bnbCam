#!/usr/bin/env node
// Localized header, banner and social card for the launch languages (marketing/i18n/copy.json).
// Same layout, art and brand as tools/make_brand_graphics.js, plus a row of what the app does.
// Run from the repo root:  node tools/make_localized_headers.js [locale ...]
// Needs Node `playwright`, network for the Adobe Fonts kit (Bogart), and Noto CJK for Japanese:
//   FONT_DIR=/path/with/NotoSansJP-Bold.otf and NotoSerifJP-Bold.otf   (default: ./fonts)
const path = require('path'), fs = require('fs'), os = require('os');
const { pathToFileURL } = require('url');
const { chromium } = require('playwright');
const ROOT = path.resolve(__dirname, '..');
const COPY = JSON.parse(fs.readFileSync(path.join(ROOT, 'marketing/i18n/copy.json'), 'utf8'));
const FONT_DIR = process.env.FONT_DIR || path.join(ROOT, 'fonts');
const u = (p) => pathToFileURL(p).href;
const art = (n) => u(path.join(ROOT, 'marketing/brand-art', n));
const ICON = u(path.join(ROOT, 'marketing/app-icon-1024.png'));
const C = { royal: '#1B2C85', ink: '#101A4D', oat: '#E9DFC9', cream: '#F8F2E4', oatShadow: '#CDB98F', rust: '#B5562B' };

const base = (lang) => `
<link rel="stylesheet" href="https://use.typekit.net/rgw3psa.css">
<style>
@font-face{font-family:"BCJPSerif";font-weight:700;src:url("${u(path.join(FONT_DIR, 'NotoSerifJP-Bold.otf'))}")}
@font-face{font-family:"BCJPSans";font-weight:500;src:url("${u(path.join(FONT_DIR, 'NotoSansJP-Medium.otf'))}")}
@font-face{font-family:"BCJPSans";font-weight:700;src:url("${u(path.join(FONT_DIR, 'NotoSansJP-Bold.otf'))}")}
*{margin:0;padding:0;box-sizing:border-box}html,body{overflow:hidden}
body{font-family:${lang === 'ja' ? '"BCJPSans"' : '"Inter"'},"Helvetica Neue",Arial,sans-serif;color:${C.ink}}
.abs{position:absolute}.icon{border-radius:22%;display:block;object-fit:cover}
.word{font-family:"bogart","DejaVu Serif",serif;font-weight:700;letter-spacing:-0.01em;line-height:1;white-space:nowrap}
.sub{font-weight:800;text-transform:uppercase;letter-spacing:0.28em;color:${C.rust};white-space:nowrap}
.tag{font-family:${lang === 'ja' ? '"BCJPSerif"' : '"bogart"'},"DejaVu Serif",serif;font-weight:700;letter-spacing:-0.01em;line-height:1.12}
.line{font-weight:500;line-height:1.4}
.chips{display:flex;gap:14px;flex-wrap:wrap;max-width:1000px}
.chip{display:flex;align-items:center;gap:12px;background:#FFFDF8;border:2px solid ${C.oatShadow};border-radius:999px;font-weight:700;color:${C.ink};white-space:nowrap}
.chip i{display:block;border-radius:50%;background:${C.royal}}
.who{font-weight:700;color:${C.rust};white-space:nowrap}
.free{font-weight:700;color:${C.royal};white-space:nowrap}
.blend{mix-blend-mode:multiply;-webkit-mask-image:radial-gradient(ellipse 50% 50% at 50% 50%,#000 74%,transparent 100%);mask-image:radial-gradient(ellipse 50% 50% at 50% 50%,#000 74%,transparent 100%)}
</style>`;
const page = (lang, w, h, body) => `<!doctype html><html><head><meta charset="utf-8">${base(lang)}</head><body style="width:${w}px;height:${h}px;background:${C.cream};position:relative">${body}</body></html>`;
const chips = (c, fs, pad, dot) => `<div class="chips">${c.chips.map((t) => `<div class="chip" style="font-size:${fs}px;padding:${pad}"><i style="width:${dot}px;height:${dot}px"></i>${t}</div>`).join('')}</div>`;
const tag = (c, size) => `<div class="tag" style="font-size:${Math.round(size * c.headScale)}px;color:${C.ink}">${c.tagline.join('<br>')}</div>`;

const header = (c) => page(c.lang, 1920, 1080, `
  <img class="abs icon" src="${ICON}" style="left:150px;top:140px;width:170px;height:170px">
  <div class="abs" style="left:150px;top:340px;width:1000px">
    <div class="word" style="font-size:112px;color:${C.royal}">BeforeCam</div>
    <div class="sub" style="font-size:25px;margin-top:22px">For rental proofs</div>
    <div style="margin-top:44px">${tag(c, 76)}</div>
    <div class="line" style="font-size:31px;color:${C.ink};opacity:.8;margin-top:26px;width:900px">${c.line}</div>
    <div class="who" style="font-size:25px;margin-top:10px">${c.who}</div>
    <div style="margin-top:38px">${chips(c, 25, '13px 24px 13px 20px', 12)}</div>
    <div class="free" style="font-size:25px;margin-top:26px">${c.free}</div>
  </div>
  <img class="abs blend" src="${art('how-seal.png')}" style="right:-70px;top:90px;width:900px;height:900px">`);

const banner = (c) => page(c.lang, 1500, 500, `
  <img class="abs icon" src="${ICON}" style="left:70px;top:70px;width:360px;height:360px">
  <div class="abs" style="left:490px;top:0;height:500px;width:530px;display:flex;flex-direction:column;justify-content:center;gap:16px">
    <div class="word" style="font-size:84px;color:${C.royal}">BeforeCam</div>
    ${tag({ ...c, tagline: [c.tagline.join(' ')] }, 36)}
    <div class="line" style="font-size:21px;color:${C.ink};opacity:.8">${c.line}</div>
    <div class="who" style="font-size:20px">${c.who}</div>
    <div class="free" style="font-size:18px;white-space:normal">${c.free}</div>
  </div>
  <img class="abs blend" src="${art('village.png')}" style="right:-60px;top:10px;width:480px;height:480px">`);

const social = (c) => page(c.lang, 2400, 1260, `
  <img class="abs icon" src="${ICON}" style="left:170px;top:120px;width:200px;height:200px">
  <div class="abs" style="left:170px;top:350px;width:1300px">
    <div class="word" style="font-size:150px;color:${C.royal}">BeforeCam</div>
    <div class="sub" style="font-size:30px;margin-top:28px">For rental proofs</div>
    <div style="margin-top:56px">${tag(c, 96)}</div>
    <div class="line" style="font-size:38px;color:${C.ink};opacity:.8;margin-top:30px;width:1150px">${c.line}</div>
    <div class="who" style="font-size:31px;margin-top:10px">${c.who}</div>
    <div style="margin-top:44px">${chips(c, 31, '16px 30px 16px 24px', 14)}</div>
    <div class="free" style="font-size:31px;margin-top:30px">${c.free}</div>
  </div>
  <img class="abs blend" src="${art('how-seal.png')}" style="right:20px;top:90px;width:1080px;height:1080px">`);

(async () => {
  const want = process.argv.slice(2);
  const locales = want.length ? want : COPY.launch;
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'bc-lh-'));
  const browser = await chromium.launch();
  for (const loc of locales) {
    const c = COPY.locales[loc]; if (!c) throw new Error('no copy for ' + loc);
    const dir = path.join(ROOT, 'marketing/localized', loc); fs.mkdirSync(dir, { recursive: true });
    for (const [name, w, h, html] of [['header-1920x1080.png', 1920, 1080, header(c)], ['banner-1500x500.png', 1500, 500, banner(c)], ['social-2400x1260.png', 2400, 1260, social(c)]]) {
      const ctx = await browser.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 1 });
      const pg = await ctx.newPage(); const f = path.join(tmp, loc + name + '.html'); fs.writeFileSync(f, html);
      await pg.goto(u(f), { waitUntil: 'networkidle' });
      await pg.evaluate(async () => { await document.fonts.load('700 100px bogart', 'BeforeCam'); await document.fonts.ready; });
      const ok = await pg.evaluate(() => [...document.fonts].some((x) => x.family.replace(/"/g, '') === 'bogart' && x.status === 'loaded'));
      if (!ok) console.warn(`WARNING: Bogart not loaded for ${loc}/${name}`);
      await pg.screenshot({ path: path.join(dir, name), clip: { x: 0, y: 0, width: w, height: h } });
      console.log('wrote', loc, name); await ctx.close();
    }
  }
  await browser.close(); fs.rmSync(tmp, { recursive: true, force: true });
})().catch((e) => { console.error(e); process.exit(1); });
