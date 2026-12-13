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

Related, outside this folder:

- App Store text for 50 locales: `fastlane/metadata/<locale>/`.
- App Store screenshots: `fastlane/screenshots/` and `tools/make_store_screenshots.py`. Layout preview: `docs/store-screenshots-preview.jpg`.
- The icon as the app uses it (light, dark, tinted): `BeforeCam/Resources/Assets.xcassets/AppIcon.appiconset`.

Brand rules: royal `#1B2C85`, ink `#101A4D`, oat `#E9DFC9`, cream `#F8F2E4`, oat shadow `#CDB98F`, rust `#B5562B`. Headlines in Bogart Bold. Flat colour, painted pictures, no gradients, no glass, no vector drawings of the woman.
