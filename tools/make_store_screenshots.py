#!/usr/bin/env python3
"""Frame raw iPhone captures into captioned App Store screenshots (6.9", 1320x2868 JPG).

Run from the repo root:
  python3 tools/make_store_screenshots.py                       # real captures -> fastlane/screenshots/<locale>/
  python3 tools/make_store_screenshots.py --standin             # design mock-ups -> build/screenshots-preview/
  python3 tools/make_store_screenshots.py --locales en-US,de-DE # limit the run
  python3 tools/make_store_screenshots.py --fetch-fonts         # download the Noto fallback fonts once

Inputs : fastlane/screenshots/raw/1.png..4.png  (optional per-locale override raw/<locale>/<n>.png)
Captions: marketing/product-page-art/captions.i18n.json (scene1..scene4 = screenshots 1..4)
Screenshot 5 is a "How it works" panel without a phone: three painted steps (HowCapture/HowSeal/HowReport
         imagesets) with the app's own translated onb.how.* strings from Localizable.xcstrings.
Fonts  : Bogart (Adobe Fonts kit rgw3psa, Latin only, family "bogart") for headlines; scripts it lacks
         fall back to Noto fonts from --fonts DIR (default: /tmp/fonts, then build/fonts), the same
         NotoSans<Script>-Bold/Medium files tools/make_localized_art.py uses.
Rendering: HTML in build/store-html/, rendered with Node Playwright (chromium.launch(), no install step).
"""
import argparse, base64, fnmatch, json, os, re, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)
CAPTIONS = "marketing/product-page-art/captions.i18n.json"
KIT_CSS = "https://use.typekit.net/rgw3psa.css"
BOGART_FAMILY = "bogart"
W, H = 1320, 2868
ROYAL, INK, OAT, CREAM, OAT_SHADOW, RUST = "#1B2C85", "#101A4D", "#E9DFC9", "#F8F2E4", "#CDB98F", "#B5562B"

# --- locale / language handling, same approach as tools/make_localized_art.py ----------------------
FONT = {"ar": "SansArabic", "ur": "SansArabic", "he": "SansHebrew", "hi": "SansDevanagari", "mr": "SansDevanagari",
        "bn": "SansBengali", "gu": "SansGujarati", "kn": "SansKannada", "ml": "SansMalayalam", "or": "SansOriya",
        "pa": "SansGurmukhi", "ta": "SansTamil", "te": "SansTelugu", "th": "SansThai", "ja": "SansJP", "ko": "SansKR",
        "zh-Hans": "SansSC", "zh-Hant": "SansTC"}
RTL = {"ar", "ur", "he"}
TALL = {"hi", "mr", "bn", "gu", "kn", "ml", "or", "pa", "ta", "te", "th", "ar", "ur"}
NOSPACE = {"ja", "zh-Hans", "zh-Hant"}
# Google Fonts family names for --fetch-fonts (file stem -> family)
GF = {"SansArabic": "Noto Sans Arabic", "SansHebrew": "Noto Sans Hebrew", "SansDevanagari": "Noto Sans Devanagari",
      "SansBengali": "Noto Sans Bengali", "SansGujarati": "Noto Sans Gujarati", "SansKannada": "Noto Sans Kannada",
      "SansMalayalam": "Noto Sans Malayalam", "SansOriya": "Noto Sans Oriya", "SansGurmukhi": "Noto Sans Gurmukhi",
      "SansTamil": "Noto Sans Tamil", "SansTelugu": "Noto Sans Telugu", "SansThai": "Noto Sans Thai",
      "SansJP": "Noto Sans JP", "SansKR": "Noto Sans KR", "SansSC": "Noto Sans SC", "SansTC": "Noto Sans TC",
      "Serif": "Noto Serif", "Sans": "Noto Sans"}


def lang_of(loc, T):
    return loc if loc in T else loc.split("-")[0]


def store_locales():
    return sorted(d for d in os.listdir("fastlane/metadata") if os.path.isdir(f"fastlane/metadata/{d}"))


def sh(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True)


def curl(url, out=None):
    r = subprocess.run(["curl", "-sSL", "--fail", "-m", "120", *(["-o", out] if out else []), url],
                       capture_output=True, text=(out is None))
    if r.returncode:
        raise RuntimeError(f"download failed: {url}: {r.stderr.strip() if isinstance(r.stderr, str) else r.stderr.decode()}")
    return r.stdout


# --- fonts -----------------------------------------------------------------------------------------
def bogart_faces():
    """Return {weight: path} of Bogart woff2 files, fetched from the Adobe Fonts kit CSS and cached."""
    cache = "build/font-cache"
    os.makedirs(cache, exist_ok=True)
    want = {700: "bogart700.woff2", 400: "bogart400.woff2"}
    if all(os.path.exists(f"{cache}/{f}") for f in want.values()):
        return {w: f"{cache}/{f}" for w, f in want.items()}
    css = curl(KIT_CSS)
    blocks = re.findall(r"@font-face\s*\{(.*?)\}", css, re.S)
    got = {}
    for b in blocks:
        fam = re.search(r'font-family:\s*"([^"]+)"', b).group(1)
        wt = int(re.search(r"font-weight:\s*(\d+)", b).group(1))
        st = re.search(r"font-style:\s*(\w+)", b).group(1)
        if fam == BOGART_FAMILY and st == "normal" and wt in want:
            got[wt] = re.search(r'url\("([^"]+)"\)\s*format\("woff2"\)', b).group(1)
    if set(got) != set(want):
        sys.exit(f"Could not find Bogart 400/700 in {KIT_CSS} (family '{BOGART_FAMILY}'). Check the kit.")
    for w, u in got.items():
        curl(u, f"{cache}/{want[w]}")
    return {w: f"{cache}/{f}" for w, f in want.items()}


def font_dirs(arg):
    return [d for d in ([arg] if arg else []) + ["/tmp/fonts", "build/fonts"] if d and os.path.isdir(d)]


def find_font(stem, weight, dirs):
    for d in dirs:
        for ext in ("ttf", "otf"):
            p = os.path.abspath(f"{d}/Noto{stem}-{weight}.{ext}")
            if os.path.exists(p):
                return p
    return None


def fetch_fonts(dest):
    os.makedirs(dest, exist_ok=True)
    for stem, fam in GF.items():
        for wname, w in (("Bold", 700), ("Medium", 500)):
            out = f"{dest}/Noto{stem}-{wname}.ttf"
            if os.path.exists(out):
                continue
            css = curl("https://fonts.googleapis.com/css2?family=" + fam.replace(" ", "+") + f":wght@{w}")
            m = re.search(r"url\((https://[^)]+)\)", css)
            if not m:
                print(f"  no URL for {fam} {w}")
                continue
            curl(m.group(1), out)
            print(f"  fetched {out}")


# --- inputs ----------------------------------------------------------------------------------------
def find_raw(loc, n, raw_dir):
    for base in (f"{raw_dir}/{loc}", raw_dir):
        for ext in ("png", "PNG", "jpg", "jpeg", "JPG"):
            p = f"{base}/{n}.{ext}"
            if os.path.exists(p):
                return os.path.abspath(p)
    return None


STANDIN_PATTERNS = ["*stays*", "*camera*", "*before-after*", "*export-proof*"]


def standin_files():
    files = sorted(os.listdir("docs/screens/light"))
    print("docs/screens/light/:", ", ".join(files))
    out = []
    for pat in STANDIN_PATTERNS:
        m = [f for f in files if fnmatch.fnmatch(f, pat)]
        if not m:
            sys.exit(f"No stand-in screen matching {pat} in docs/screens/light/")
        out.append(os.path.abspath(f"docs/screens/light/{m[0]}"))
    print("Stand-ins:", [os.path.basename(f) for f in out])
    return out


# --- HTML ------------------------------------------------------------------------------------------
def esc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def build_html(loc, lang, idx, headline, sub, img, bogart_css, noto_css, stack_h, stack_s, warn_fonts):
    dark = idx % 2 == 1  # 1 cream, 2 royal, 3 cream, 4 royal
    bg, hc, sc, rule, bezel, bezel_edge = ((ROYAL, CREAM, OAT, RUST, INK, OAT_SHADOW) if dark
                                           else (CREAM, ROYAL, INK, RUST, INK, INK))
    rtl = lang in RTL
    lh = 1.42 if lang in TALL else 1.1
    return f"""<!doctype html><html lang="{lang}" dir="{'rtl' if rtl else 'ltr'}"><head><meta charset="utf-8">
<style>
{bogart_css}
{noto_css}
*{{box-sizing:border-box;margin:0;padding:0}}
html,body{{width:{W}px;height:{H}px;overflow:hidden;background:{bg}}}
#txt{{position:absolute;left:110px;right:110px;top:150px;height:800px;overflow:hidden;color:{hc};text-align:start}}
#rule{{width:120px;height:14px;background:{rule};border-radius:7px;margin-bottom:46px}}
#h{{font-family:{stack_h};font-weight:700;font-size:132px;line-height:{lh};letter-spacing:-0.01em;color:{hc};text-wrap:balance;overflow-wrap:break-word;word-break:{'auto-phrase' if lang in NOSPACE else ('keep-all' if lang == 'ko' else 'normal')};line-break:strict}}
#s{{font-family:{stack_s};font-weight:400;font-size:56px;line-height:{1.5 if lang in TALL else 1.32};margin-top:38px;color:{sc};overflow-wrap:break-word}}
#phone{{position:absolute;left:{(W-1010)//2}px;top:1010px;width:1010px;height:2300px;background:{bezel};
  border-radius:150px;padding:24px;box-shadow:0 0 0 6px {bezel_edge}}}
#scr{{width:100%;height:100%;border-radius:126px;overflow:hidden;background:#fff}}
#scr img{{display:block;width:100%;height:auto}}
</style></head><body>
<div id="txt"><div id="rule"></div><div id="h">{esc(headline)}</div><div id="s">{esc(sub)}</div></div>
<div id="phone"><div id="scr"><img src="file://{img}"></div></div>
<script>
async function fit(){{
  await document.fonts.ready;
  const box=document.getElementById('txt'),h=document.getElementById('h'),s=document.getElementById('s');
  const lhPx=()=>parseFloat(getComputedStyle(h).lineHeight);
  const ok=()=>box.scrollHeight<=box.clientHeight && h.scrollWidth<=h.clientWidth+1 && s.scrollWidth<=s.clientWidth+1
     && Math.round(h.getBoundingClientRect().height/lhPx())<=4;
  for(let hs=132;hs>=40;hs-=4){{
    h.style.fontSize=hs+'px'; s.style.fontSize=Math.min(56,Math.round(hs*0.46))+'px';
    if(ok()) break;
  }}
  window.__fit={{h:h.style.fontSize,s:s.style.fontSize,ok:ok()}};
  window.__ready=true;
}}
fit();
</script></body></html>"""


# --- screenshot 5: "How it works" panel (no phone; three painted steps) ---------------------------
STRINGS = "BeforeCam/Resources/Localizable.xcstrings"
HOW_ART = ["HowCapture", "HowSeal", "HowReport"]
XC_ALIAS = {"en-US": "en", "no": "nb", "es-MX": "es-419", "es-ES": "es", "fr-FR": "fr", "de-DE": "de", "nl-NL": "nl"}


def how_strings(loc):
    """Texts for the panel from the app's string catalog, or None when a language is missing."""
    cat = json.load(open(STRINGS, encoding="utf-8"))["strings"]
    langs = cat["onb.how.title"]["localizations"]
    code = next((c for c in (loc, XC_ALIAS.get(loc), loc.split("-")[0]) if c and c in langs), None)
    if not code:
        return None

    def t(key):
        u = cat[key]["localizations"].get(code) or cat[key]["localizations"]["en"]
        return u["stringUnit"]["value"]
    return {"title": t("onb.how.title"), "sub": t("onb.how.subtitle"),
            "steps": [(t("onb.how.step1.title"), [t("onb.how.step1.body")]),
                      (t("onb.how.step2.title"), [t("onb.how.stamp.when"), t("onb.how.stamp.where"), t("onb.how.stamp.device")]),
                      (t("onb.how.step3.title"), [t("onb.how.step3.body")])]}


def how_art():
    out = []
    for name in HOW_ART:
        d = f"BeforeCam/Resources/Assets.xcassets/{name}.imageset"
        f = sorted(x for x in os.listdir(d) if x.lower().endswith((".jpg", ".jpeg", ".png")))
        out.append(os.path.abspath(f"{d}/{f[0]}"))
    return out


def build_how_html(lang, texts, art, bogart_css, noto_css, stack_h):
    rtl = lang in RTL
    tall = lang in TALL
    wb = 'auto-phrase' if lang in NOSPACE else ('keep-all' if lang == 'ko' else 'normal')
    cards = ""
    for i, (title, lines) in enumerate(texts["steps"]):
        body = "".join(f'<div class="l{" many" if len(lines) > 1 else ""}">{esc(x)}</div>' for x in lines)
        cards += (f'<div class="card"><div class="pic"><img src="file://{art[i]}"><div class="n">{i + 1}</div></div>'
                  f'<div class="tx"><div class="in"><div class="t">{esc(title)}</div><div class="b">{body}</div></div></div></div>')
    return f"""<!doctype html><html lang="{lang}" dir="{'rtl' if rtl else 'ltr'}"><head><meta charset="utf-8">
<style>
{bogart_css}
{noto_css}
*{{box-sizing:border-box;margin:0;padding:0}}
html,body{{width:{W}px;height:{H}px;overflow:hidden;background:{CREAM};font-family:{stack_h};text-align:start}}
#txt{{position:absolute;left:110px;right:110px;top:150px;height:560px;overflow:hidden}}
#rule{{width:120px;height:14px;background:{RUST};border-radius:7px;margin-bottom:46px}}
#h{{font-weight:700;font-size:132px;line-height:{1.42 if tall else 1.1};letter-spacing:-0.01em;color:{ROYAL};text-wrap:balance;overflow-wrap:break-word;word-break:{wb};line-break:strict}}
#s{{font-weight:400;font-size:56px;line-height:{1.5 if tall else 1.32};margin-top:38px;color:{INK};overflow-wrap:break-word;text-wrap:balance}}
#cards{{position:absolute;left:80px;right:80px;top:770px;bottom:110px;display:flex;flex-direction:column;gap:46px}}
.card{{flex:1;min-height:0;display:flex;align-items:stretch;gap:52px;background:#FFFDF8;border:3px solid {OAT};border-radius:72px;padding:48px;box-shadow:0 18px 0 -6px {OAT}}}
.pic{{position:relative;flex:none;align-self:center;width:440px;height:440px}}
.pic img{{width:100%;height:100%;object-fit:cover;border-radius:52px;border:3px solid {OAT_SHADOW};display:block}}
.n{{position:absolute;top:-26px;inset-inline-start:-26px;width:104px;height:104px;border-radius:52px;background:{RUST};color:{CREAM};
  font-family:"Bogart",serif;font-weight:700;font-size:58px;display:flex;align-items:center;justify-content:center;box-shadow:0 0 0 8px #FFFDF8}}
.tx{{flex:1;min-width:0;overflow:hidden;display:flex;flex-direction:column;justify-content:center}}
.in{{min-width:0;hyphens:auto}}
.t{{font-weight:700;font-size:68px;line-height:{1.4 if tall else 1.12};color:{INK};text-wrap:balance;overflow-wrap:break-word;word-break:{wb}}}
.b{{margin-top:26px;font-weight:400;font-size:40px;line-height:{1.5 if tall else 1.34};color:#4B5068;overflow-wrap:break-word;word-break:{wb}}}
.l.many{{padding-inline-start:34px;position:relative;margin-top:10px}}
.l.many::before{{content:"";position:absolute;inset-inline-start:0;top:.58em;width:14px;height:14px;border-radius:7px;background:{RUST}}}
</style></head><body>
<div id="txt"><div id="rule"></div><div id="h">{esc(texts["title"])}</div><div id="s">{esc(texts["sub"])}</div></div>
<div id="cards">{cards}</div>
<script>
async function fit(){{
  await document.fonts.ready;
  await Promise.all([...document.images].map(i=>i.decode().catch(()=>0)));
  const box=document.getElementById('txt'),h=document.getElementById('h'),s=document.getElementById('s');
  const top=()=>box.scrollHeight<=box.clientHeight && h.scrollWidth<=h.clientWidth+1;
  for(let hs=132;hs>=48;hs-=4){{ h.style.fontSize=hs+'px'; s.style.fontSize=Math.min(56,Math.round(hs*0.46))+'px'; if(top()) break; }}
  let ok=top();
  // one size for all three cards, the largest that fits every card
  const tx=[...document.querySelectorAll('.tx')];
  const fits=()=>tx.every(x=>x.firstElementChild.offsetHeight<=x.clientHeight+1 && x.firstElementChild.scrollWidth<=x.clientWidth+1);
  let ts=78;
  for(;ts>=30;ts-=2){{
    document.querySelectorAll('.t').forEach(e=>e.style.fontSize=ts+'px');
    document.querySelectorAll('.b').forEach(e=>e.style.fontSize=Math.round(ts*0.6)+'px');
    if(fits()) break;
  }}
  ok=ok&&fits();
  window.__fit={{h:h.style.fontSize,s:s.style.fontSize,t:ts+'px',ok:ok}};
  window.__ready=true;
}}
fit();
</script></body></html>"""


RENDER_JS = r"""
const {chromium} = require('playwright');
const fs = require('fs');
(async () => {
  const jobs = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
  const conc = Math.min(4, jobs.length);
  const browser = await chromium.launch();
  const ctx = await browser.newContext({viewport:{width:1320,height:2868}, deviceScaleFactor:1});
  const pages = await Promise.all(Array.from({length:conc}, () => ctx.newPage()));
  let next = 0, bad = 0;
  await Promise.all(pages.map(async (page) => {
    while (true) {
      const i = next++; if (i >= jobs.length) break;
      const j = jobs[i];
      try {
        await page.goto('file://' + j.html);
        await page.waitForFunction('window.__ready === true', null, {timeout: 60000});
        const fit = await page.evaluate('window.__fit');
        if (!fit.ok) { console.log('WARN text does not fit: ' + j.out + ' ' + JSON.stringify(fit)); }
        fs.mkdirSync(require('path').dirname(j.out), {recursive:true});
        await page.screenshot({path:j.out, type:'jpeg', quality:86, clip:{x:0,y:0,width:1320,height:2868}});
        if (fit.h && parseInt(fit.h) < 80) console.log('NOTE shrunk to ' + fit.h + ': ' + j.out);
      } catch (e) { bad++; console.log('FAIL ' + j.out + ': ' + e.message); }
    }
  }));
  await browser.close();
  process.exit(bad ? 1 : 0);
})();
"""


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--standin", action="store_true", help="use docs/screens/light mock-ups; write to build/screenshots-preview/")
    ap.add_argument("--locales", help="comma separated store locales, e.g. en-US,de-DE (default: all in fastlane/metadata)")
    ap.add_argument("--raw", default="fastlane/screenshots/raw", help="folder with 1.png..4.png")
    ap.add_argument("--fonts", help="folder with NotoSans<Script>-Bold/Medium files (default /tmp/fonts, build/fonts)")
    ap.add_argument("--no-how", action="store_true", help="skip screenshot 5, the 'How it works' panel")
    ap.add_argument("--fetch-fonts", action="store_true", help="download Noto fallback fonts into build/fonts and exit")
    a = ap.parse_args()

    if a.fetch_fonts:
        fetch_fonts("build/fonts")
        return

    T = json.load(open(CAPTIONS))
    all_locs = store_locales()
    locs = [l.strip() for l in a.locales.split(",")] if a.locales else all_locs
    bad = [l for l in locs if l not in all_locs]
    if bad:
        sys.exit(f"Unknown locale(s): {', '.join(bad)}. Folders in fastlane/metadata: {' '.join(all_locs)}")

    if a.standin:
        stand = standin_files()
        out_root = "build/screenshots-preview"
    else:
        if not os.path.isdir(a.raw):
            sys.exit(f"Raw captures folder not found: {a.raw}\n"
                     "Put four iPhone screenshots there as 1.png, 2.png, 3.png, 4.png "
                     "(see fastlane/screenshots/README.md), or run with --standin to preview with design mock-ups.")
        out_root = "fastlane/screenshots"

    bg = bogart_faces()
    bogart_css = "".join(
        f'@font-face{{font-family:"Bogart";font-weight:{w};src:url(data:font/woff2;base64,'
        f'{base64.b64encode(open(p, "rb").read()).decode()}) format("woff2");}}\n' for w, p in bg.items())
    dirs = font_dirs(a.fonts)

    # Noto @font-face rules for the families that exist in the fonts dir.
    noto_css, have = "", set()
    for stem in GF:
        b, m = find_font(stem, "Bold", dirs), find_font(stem, "Medium", dirs)
        if b and m:
            have.add(stem)
            noto_css += (f'@font-face{{font-family:"Noto{stem}";font-weight:700;src:url("file://{b}");}}\n'
                         f'@font-face{{font-family:"Noto{stem}";font-weight:400;src:url("file://{m}");}}\n')

    def stack(lang):
        fam = ['"Bogart"']
        for stem in ("Serif", FONT.get(lang)):  # Noto Serif covers Cyrillic, Greek, Vietnamese, Latin Ext.
            if stem in have:
                fam.append(f'"Noto{stem}"')
        if FONT.get(lang) and FONT[lang] not in have:
            warned.add(f"{lang}: Noto{FONT[lang]}")
        fam += ["serif"]
        return ", ".join(fam)

    warned = set()
    os.makedirs("build/store-html", exist_ok=True)
    jobs = []
    art = how_art()
    for loc in locs:
        lang = lang_of(loc, T)
        if lang not in T:
            sys.exit(f"No caption language for locale {loc} (tried '{lang}')")
        cap = T[lang]
        for i in range(4):
            img = stand[i] if a.standin else find_raw(loc, i + 1, a.raw)
            if not img:
                sys.exit(f"Missing capture {i + 1}: expected {a.raw}/{i + 1}.png (or {a.raw}/{loc}/{i + 1}.png)")
            html = build_html(loc, lang, i, cap[2 * i], cap[2 * i + 1], img, bogart_css, noto_css,
                              stack(lang), stack(lang), warned)
            hp = os.path.abspath(f"build/store-html/{loc}-{i + 1}.html")
            open(hp, "w", encoding="utf-8").write(html)
            jobs.append({"html": hp, "out": os.path.abspath(f"{out_root}/{loc}/{i + 1}_iphone69.jpg")})
        texts = None if a.no_how else how_strings(loc)
        if texts:
            hp = os.path.abspath(f"build/store-html/{loc}-5.html")
            open(hp, "w", encoding="utf-8").write(build_how_html(lang, texts, art, bogart_css, noto_css, stack(lang)))
            jobs.append({"html": hp, "out": os.path.abspath(f"{out_root}/{loc}/5_iphone69.jpg")})
    for w in sorted(warned):
        print(f"WARNING: no Noto font file for {w}; falling back to system fonts (run --fetch-fonts or pass --fonts DIR)")

    jp = os.path.abspath("build/store-html/jobs.json")
    json.dump(jobs, open(jp, "w"))
    rj = os.path.abspath("build/store-html/render.js")
    open(rj, "w").write(RENDER_JS)
    env = dict(os.environ)
    groot = sh("npm", "root", "-g").stdout.strip()
    env["NODE_PATH"] = os.pathsep.join(p for p in (env.get("NODE_PATH", ""), groot) if p)
    t0 = time.time()
    r = subprocess.run(["node", rj, jp], env=env)
    if r.returncode:
        sys.exit("Rendering failed (see messages above). Node 'playwright' must be requirable; browsers must be installed.")
    print(f"Rendered {len(jobs)} screenshots for {len(locs)} locale(s) in {time.time() - t0:.1f}s -> {out_root}/")


if __name__ == "__main__":
    main()
