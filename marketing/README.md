# Store and marketing assets

Everything visual for the App Store page and for promotion. All of it is in the new brand except the App Store screenshots (see the main README, "Screenshots").

| File or folder | What it is | Size | Rebuild with |
|---|---|---|---|
| `app-icon-1024.png` | App icon, the painted woman on royal blue with the oat label | 1024 x 1024 | Source painting, do not regenerate |
| `logo-lockup-dark-text.png` | Icon plus royal wordmark, for light backgrounds | 1600 x 400, transparent | `node tools/make_brand_graphics.js` |
| `logo-lockup-white-text.png` | Icon plus cream wordmark, for dark backgrounds | 1600 x 400, transparent | same |
| `banner-1500x500.png` | Wide banner (X header, email header) | 1500 x 500 | same |
| `header-1920x1080.png`, `header-1920x1080-dark.png` | Website or video header, cream and royal versions | 1920 x 1080 | same |
| `social-2400x1260.png` | Link preview card | 2400 x 1260 | same |
| `brand-art/` | The 16 source paintings: plans, roles, how-it-works steps, in-app illustrations, the woman cut out | 1024 x 1024 | Source paintings, do not regenerate |
| `product-page-art/original-16x9/` | The four painted product page scenes, two takes each | 16:9 | Source paintings |
| `product-page-art/art-4x5-1080x1350/` | The scenes cropped to 4:5, no text | 1080 x 1350 | `python3 tools/make_art.py` |
| `product-page-art/art-4x5-captioned-1080x1350/` | The scenes with English captions | 1080 x 1350 | same |
| `product-page-art/localized/<locale>/` | The four captioned scenes for each of the 50 store locales | 1080 x 1350 | `python3 tools/make_localized_art.py` |
| `product-page-art/captions.en.json`, `captions.i18n.json` | Caption text, English and 45 languages | | Edit by hand, then rebuild |

| `i18n/copy.json` | Launch-language copy for the headers and videos (en-US, de-DE, ja, fr-FR, es-ES). Plain language, no technical terms. **Needs a native-speaker review before publishing** | | Edit by hand, then rebuild |
| `localized/<locale>/` | Header 1920 x 1080, banner 1500 x 500 and social card 2400 x 1260 for each launch language. Same layout and art as the English ones, plus who it is for (guests, hosts, B&Bs, inns), three plain-language benefits and "free first proof" | | `node tools/make_localized_headers.js` |
| `video/<locale>/` | Cinematic 9:16 preview video (1080 x 1920, 34.5 s, silent, captions burned in) for each launch language. **Not committed** (git-ignored, no video binaries in the repo); build it locally | | `node tools/make_preview_video.js` |

Related, outside this folder:

- App Store text for 50 locales: `fastlane/metadata/<locale>/`.
- App Store screenshots: `fastlane/screenshots/` and `tools/make_store_screenshots.py`. Layout preview: `docs/store-screenshots-preview.jpg`.
- The icon as the app uses it (light, dark, tinted): `BeforeCam/Resources/Assets.xcassets/AppIcon.appiconset`.

## Launch languages and videos

Five languages first, chosen for rental relevance and App Store spend (a reasoned choice, not measured revenue): English, German, Japanese, French, Spanish. The other 45 locales come later with the same scripts: add an entry to `i18n/copy.json`.

**What the video says, in plain words.** Story, not jargon: a guest checks out, the host finds a damaged table, the repair quote is 1,800, the guest says it was already like that. Without proof it is one word against another. Dated photos from check-in show how it looked before. Each photo is saved with its date, time and place, and if anyone changes it later, it shows. Then compare check-in with check-out, export a PDF for the claim, and the first proof is free.

**Rules for these assets.**
- The repair-cost story is a fictional example and is labelled that way on screen. No real case, statistic, savings figure or promise of an outcome is claimed anywhere. Do not add one without a source.
- No "metadata", "hash" or "chain" on screen. The sealing is explained as "locked with date, time and place; changes show".
- Audience is guests, hosts, bed and breakfasts and inns. Keep that line in headers and the end card.
- Motion follows the app: the slow-reveal curve (0.22, 1, 0.36, 1), the gentle spring for entrances, the drifting royal hero glow, the seal ring and check from the capture moment, light grain. It is a designed explainer, not a recording of the app.
- Translations were written for these assets, apart from the scene captions, which are the approved product-page strings. Get a native review first.
- Fonts: Bogart (Adobe Fonts kit, network needed) and Noto Sans/Serif JP for Japanese (`FONT_DIR`, default `./fonts`).

Brand rules for stills: royal `#1B2C85`, ink `#101A4D`, oat `#E9DFC9`, cream `#F8F2E4`, oat shadow `#CDB98F`, rust `#B5562B`. Headlines in Bogart Bold. Flat colour and painted pictures for stills, no glass, no vector drawings of the woman. The app itself and the videos use the royal gradient hero and grain from `BeforeCam/Design/Backdrop.swift`.
