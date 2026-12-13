#!/usr/bin/env python3
"""35mm film strip cover for the product page and social posts, one per store locale.

Run from the repo root:
  python3 tools/make_cover_35mm.py                       # all store locales -> marketing/cover-35mm/<locale>.jpg (2400x1260)
  python3 tools/make_cover_35mm.py --locales en-US,ja    # limit the run
Also writes marketing/cover-35mm-1920x1080.jpg (English, 16:9).

Look : royal background, a strip of 35mm film with four painted scenes as frames (check-in, host,
       check-out, proof), film edge print, Bogart wordmark and one translated headline.
Text : headline = scene 4 headline, small line = scene 1 subtitle, both from
       marketing/product-page-art/captions.i18n.json (already translated; no new strings).
Fonts and rendering: same as tools/make_store_screenshots.py (Bogart kit, Noto fallbacks, Node Playwright).
"""
import argparse, base64, json, os, subprocess, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_store_screenshots as S  # noqa: E402  (changes into the repo root)

ART = "marketing/product-page-art/original-16x9"
FRAMES = ["style-sample-2.png", "scene1-guest-checkin-a.png", "scene2-host-bedroom-b.png",
          "scene3-checkout-compare-a.png", "scene4-relief-claim.png", "style-sample-1.png"]
EDGE = ["", "1", "2", "3", "4", ""]
ICON = "marketing/app-icon-1024.png"
FILM = "#0A1038"


def html(lang, headline, line, w, h, bogart_css, noto_css, stack):
    rtl = lang in S.RTL
    tall = lang in S.TALL
    k = w / 2400                      # everything is drawn for 2400 wide and scaled
    fh, fw, gap = 404, 606, 30        # frame size (3:2) and gap
    strip_h = fh + 2 * 122
    holes = "".join('<i></i>' for _ in range(48))
    frames = ""
    for name, n in zip(FRAMES, EDGE):
        p = os.path.abspath(f"{ART}/{name}")
        mark = (f'<b class="no">{n}</b><b class="noa">{n}A</b><b class="arrow">&#9654;</b>' if n else "")
        frames += f'<div class="fr"><img src="file://{p}">{mark}</div>'
    icon = os.path.abspath(ICON)
    wb = 'auto-phrase' if lang in S.NOSPACE else ('keep-all' if lang == 'ko' else 'normal')
    return f"""<!doctype html><html lang="{lang}" dir="{'rtl' if rtl else 'ltr'}"><head><meta charset="utf-8">
<style>
{bogart_css}
{noto_css}
*{{box-sizing:border-box;margin:0;padding:0}}
html,body{{width:{w}px;height:{h}px;overflow:hidden;background:{S.ROYAL}}}
#stage{{position:absolute;left:0;top:0;width:2400px;height:{h / k}px;transform:scale({k});transform-origin:0 0;overflow:hidden;
  background:radial-gradient(1500px 900px at 30% 18%,#2638A0 0,{S.ROYAL} 55%,#15236E 100%)}}
#leak{{position:absolute;right:-260px;bottom:-200px;width:1100px;height:900px;background:radial-gradient(closest-side,rgba(181,86,43,.55),rgba(181,86,43,0));mix-blend-mode:screen}}
#brand{{position:absolute;top:84px;inset-inline-start:120px;display:flex;align-items:center;gap:30px;direction:ltr}}
#brand img{{width:118px;height:118px;border-radius:26px;box-shadow:0 0 0 3px rgba(248,242,228,.35)}}
#brand .w{{font-family:"Bogart",serif;font-weight:700;font-size:74px;line-height:1;color:{S.CREAM};letter-spacing:-0.01em}}
#brand .s{{font-family:Inter,"Helvetica Neue",Arial,sans-serif;font-weight:800;font-size:21px;letter-spacing:.3em;text-transform:uppercase;color:{S.OAT_SHADOW};margin-top:12px}}
#roll{{position:absolute;top:96px;inset-inline-end:120px;direction:ltr;font-family:"DejaVu Sans Mono","Liberation Mono",monospace;font-weight:700;font-size:26px;letter-spacing:.16em;
  color:{S.OAT};border:3px solid {S.OAT_SHADOW};border-radius:14px;padding:16px 26px;display:flex;gap:22px;align-items:center}}
#roll em{{font-style:normal;background:{S.RUST};color:{S.CREAM};border-radius:8px;padding:6px 14px;letter-spacing:.1em}}
#txt{{position:absolute;inset-inline-start:120px;top:244px;width:1560px;height:336px;overflow:hidden;text-align:start}}
#h{{font-family:{stack};font-weight:700;font-size:116px;line-height:{1.36 if tall else 1.06};letter-spacing:-0.012em;color:{S.CREAM};text-wrap:balance;overflow-wrap:break-word;word-break:{wb};line-break:strict}}
#s{{font-family:{stack};font-weight:400;font-size:40px;line-height:{1.5 if tall else 1.3};margin-top:22px;color:{S.OAT};overflow-wrap:break-word;max-width:1180px}}
#strip{{position:absolute;left:-360px;top:{h / k - strip_h - 58}px;width:3900px;height:{strip_h}px;background:{FILM};transform:rotate(-4deg);transform-origin:50% 50%;direction:ltr;
  box-shadow:0 40px 80px rgba(5,8,30,.55), 0 0 0 2px rgba(248,242,228,.06)}}
.perf{{position:absolute;left:0;right:0;height:62px;display:flex;gap:39px;padding-left:14px}}
.perf.t{{top:18px}} .perf.b{{bottom:18px}}
.perf i{{flex:none;width:44px;height:62px;border-radius:11px;background:#22339A;box-shadow:inset 0 0 0 2px rgba(0,0,0,.25)}}
#frames{{position:absolute;left:96px;top:122px;display:flex;gap:{gap}px}}
.fr{{position:relative;flex:none;width:{fw}px;height:{fh}px;border-radius:10px;background:#000}}
.fr img{{width:100%;height:100%;object-fit:cover;border-radius:10px;display:block;filter:saturate(1.06) contrast(1.03)}}
.fr::after{{content:"";position:absolute;inset:0;border-radius:10px;box-shadow:inset 0 0 60px rgba(60,20,0,.28);background:linear-gradient(180deg,rgba(255,200,120,.10),rgba(0,0,0,0) 40%)}}
.fr b{{position:absolute;font-family:"DejaVu Sans Mono","Liberation Mono",monospace;font-weight:700;font-size:25px;letter-spacing:.08em;color:#E39A4B}}
.fr .no{{top:-38px;left:8px}} .fr .noa{{top:-38px;left:{fw // 2 + 8}px}} .fr .arrow{{bottom:-37px;left:8px;font-size:17px}}
.edge{{position:absolute;bottom:86px;font-family:"DejaVu Sans Mono","Liberation Mono",monospace;font-weight:700;font-size:25px;letter-spacing:.2em;color:#E39A4B;white-space:nowrap}}
#grain{{position:absolute;inset:0;opacity:.16;mix-blend-mode:overlay;pointer-events:none}}
</style></head><body><div id="stage">
<div id="leak"></div>
<div id="brand"><img src="file://{icon}"><div><div class="w">BeforeCam</div><div class="s">For rental proofs</div></div></div>
<div id="roll"><span>35MM</span><em>36 EXP</em><span>ISO 400</span></div>
<div id="txt"><div id="h">{S.esc(headline)}</div><div id="s">{S.esc(line)}</div></div>
<div id="strip">
  <div class="perf t">{holes}</div><div class="perf b">{holes}</div>
  <div id="frames">{frames}</div>
  <div class="edge" style="left:{96 + (fw + gap) + 60}px">BEFORECAM 400</div>
  <div class="edge" style="left:{96 + 3 * (fw + gap) + 60}px">SEALED &#10003; SAFETY FILM</div>
</div>
<svg id="grain" width="100%" height="100%"><filter id="n"><feTurbulence type="fractalNoise" baseFrequency=".9" numOctaves="2" stitchTiles="stitch"/><feColorMatrix values="0 0 0 0 .5  0 0 0 0 .5  0 0 0 0 .5  0 0 0 1 0"/></filter><rect width="100%" height="100%" filter="url(#n)"/></svg>
</div>
<script>
async function fit(){{
  await document.fonts.ready;
  await Promise.all([...document.images].map(i=>i.decode().catch(()=>0)));
  const box=document.getElementById('txt'),h=document.getElementById('h'),s=document.getElementById('s');
  const need=()=>s.getBoundingClientRect().bottom-box.getBoundingClientRect().top+8*{k};
  const ok=()=>need()<=box.getBoundingClientRect().height && h.scrollWidth<=h.clientWidth+1 && s.scrollWidth<=s.clientWidth+1;
  for(let hs=116;hs>=44;hs-=4){{ h.style.fontSize=hs+'px'; s.style.fontSize=Math.min(40,Math.round(hs*0.36))+'px'; if(ok()) break; }}
  window.__fit={{h:h.style.fontSize,s:s.style.fontSize,ok:ok()}};
  window.__ready=true;
}}
fit();
</script></body></html>"""


RENDER_JS = r"""
const {chromium} = require('playwright');
const fs = require('fs');
(async () => {
  const jobs = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
  const browser = await chromium.launch();
  let bad = 0;
  for (const j of jobs) {
    const ctx = await browser.newContext({viewport:{width:j.w,height:j.h}, deviceScaleFactor:1});
    const page = await ctx.newPage();
    try {
      await page.goto('file://' + j.html);
      await page.waitForFunction('window.__ready === true', null, {timeout: 60000});
      const fit = await page.evaluate('window.__fit');
      if (!fit.ok) console.log('WARN text does not fit: ' + j.out + ' ' + JSON.stringify(fit));
      fs.mkdirSync(require('path').dirname(j.out), {recursive:true});
      await page.screenshot({path:j.out, type:'jpeg', quality:90});
    } catch (e) { bad++; console.log('FAIL ' + j.out + ': ' + e.message); }
    await ctx.close();
  }
  await browser.close();
  process.exit(bad ? 1 : 0);
})();
"""


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--locales", help="comma separated store locales (default: all in fastlane/metadata)")
    ap.add_argument("--fonts", help="folder with Noto fallback fonts (default /tmp/fonts, build/fonts)")
    a = ap.parse_args()
    T = json.load(open(S.CAPTIONS, encoding="utf-8"))
    locs = [l.strip() for l in a.locales.split(",")] if a.locales else S.store_locales()

    faces = S.bogart_faces()
    bogart_css = "".join(
        f'@font-face{{font-family:"Bogart";font-weight:{w};src:url(data:font/woff2;base64,'
        f'{base64.b64encode(open(p, "rb").read()).decode()}) format("woff2");}}\n' for w, p in faces.items())
    dirs = S.font_dirs(a.fonts)
    noto_css, have = "", set()
    for stem in S.GF:
        b, m = S.find_font(stem, "Bold", dirs), S.find_font(stem, "Medium", dirs)
        if b and m:
            have.add(stem)
            noto_css += (f'@font-face{{font-family:"Noto{stem}";font-weight:700;src:url("file://{b}");}}\n'
                         f'@font-face{{font-family:"Noto{stem}";font-weight:400;src:url("file://{m}");}}\n')

    def stack(lang):
        fam = ['"Bogart"'] + [f'"Noto{s}"' for s in ("Serif", S.FONT.get(lang)) if s in have]
        if S.FONT.get(lang) and S.FONT[lang] not in have:
            print(f"WARNING: no Noto font file for {lang}; run tools/make_store_screenshots.py --fetch-fonts")
        return ", ".join(fam + ["serif"])

    os.makedirs("build/cover-html", exist_ok=True)
    jobs = []

    def add(loc, w, h, out):
        lang = S.lang_of(loc, T)
        if lang not in T:
            sys.exit(f"No caption language for locale {loc}")
        cap = T[lang]
        hp = os.path.abspath(f"build/cover-html/{loc}-{w}.html")
        open(hp, "w", encoding="utf-8").write(html(lang, cap[6], cap[1], w, h, bogart_css, noto_css, stack(lang)))
        jobs.append({"html": hp, "out": os.path.abspath(out), "w": w, "h": h})

    for loc in locs:
        add(loc, 2400, 1260, f"marketing/cover-35mm/{loc}.jpg")
    if "en-US" in locs:
        add("en-US", 1920, 1080, "marketing/cover-35mm-1920x1080.jpg")

    jp, rj = os.path.abspath("build/cover-html/jobs.json"), os.path.abspath("build/cover-html/render.js")
    json.dump(jobs, open(jp, "w"))
    open(rj, "w").write(RENDER_JS)
    env = dict(os.environ)
    groot = S.sh("npm", "root", "-g").stdout.strip()
    env["NODE_PATH"] = os.pathsep.join(p for p in (env.get("NODE_PATH", ""), groot) if p)
    t0 = time.time()
    if subprocess.run(["node", rj, jp], env=env).returncode:
        sys.exit("Rendering failed (see messages above).")
    print(f"Rendered {len(jobs)} covers in {time.time() - t0:.1f}s -> marketing/cover-35mm/")


if __name__ == "__main__":
    main()
