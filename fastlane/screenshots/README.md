# App Store screenshots (6.9-inch iPhone, 1320 x 2868)

Five screenshots per store locale, in the royal / oat / cream brand with Bogart headlines:

| # | What it shows | Text comes from |
|---|---------------|-----------------|
| 1 | **Stays** home in a phone | `marketing/product-page-art/captions.i18n.json` (scene 1) |
| 2 | **Capture** camera with the room checklist | same file (scene 2) |
| 3 | **Compare** before / after | same file (scene 3) |
| 4 | **Export proof** | same file (scene 4) |
| 5 | **How it works** panel: three painted steps, no phone | the app's own `onb.how.*` strings in `Localizable.xcstrings` |

All 50 locales are committed in `fastlane/screenshots/<locale>/1..5_iphone69.jpg`.

## What is inside the phones right now

`fastlane/screenshots/raw/1.png` to `4.png` are the **designed screens** in the new colours
(from `docs/screens/brand/`, prepared by `python3 tools/make_store_mock_screens.py`, which also
removes other companies' platform names). They are designs, not captures of a running build.
The text inside the phone is English in every locale; the caption above it is translated.

When a build exists, replace them with real captures (light mode, 6.9-inch device or simulator,
status bar 9:41): save over `raw/1.png` ... `raw/4.png`, or add `raw/<locale>/<n>.png` to
override one screen for one locale, then render again.

## Render

```
python3 tools/make_store_screenshots.py --fetch-fonts   # once: Noto fonts for non-Latin scripts -> build/fonts
python3 tools/make_store_screenshots.py                 # all locales (add --locales en-US,de-DE to limit)
```

Needs Node with `playwright`. Bogart is fetched from the Adobe Fonts kit. `--no-how` skips
screenshot 5. `--standin` uses the older mock-ups in `docs/screens/light/` and writes to
`build/screenshots-preview/` only.

Look at a few results (en-US, de-DE, ja, ar-SA), then upload: `bundle exec fastlane metadata`

Apple scales 6.9-inch screenshots down for smaller iPhones, so this one size covers every iPhone.
