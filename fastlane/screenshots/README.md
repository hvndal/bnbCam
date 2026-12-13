# App Store screenshots (6.9-inch iPhone, 1320 x 2868)

`tools/make_store_screenshots.py` turns four raw iPhone captures into framed, captioned
JPGs for all 50 store locales (new royal/oat brand, Bogart headlines, translated captions
from `marketing/product-page-art/captions.i18n.json`).

## Which four screens to capture

Light mode, 6.9-inch device or simulator (iPhone 17 Pro Max / 16 Pro Max), status bar clean (9:41):

1. **Stays** home (the list with the "Check-in sealed" banner)
2. **Capture** (the camera view with the room checklist)
3. **Compare** before / after (check-in vs check-out, side by side)
4. **Export proof** (the PDF report screen)

## Steps

1. Save the captures as `fastlane/screenshots/raw/1.png`, `2.png`, `3.png`, `4.png`
   (any portrait iPhone size; they are scaled into the phone frame).
   Optional: `fastlane/screenshots/raw/<locale>/<n>.png` overrides one screen for one locale
   (for example a German capture in `raw/de-DE/1.png`).
2. One-time font setup for non-Latin scripts: `python3 tools/make_store_screenshots.py --fetch-fonts`
   (downloads Noto fonts into `build/fonts`; the tool also reads `/tmp/fonts` or `--fonts DIR`).
   Bogart itself is fetched automatically from the Adobe Fonts kit.
3. Render: `python3 tools/make_store_screenshots.py`
   (add `--locales en-US,de-DE` to limit the run). Needs Node with `playwright` installed.
   Output: `fastlane/screenshots/<locale>/<n>_iphone69.jpg`, exactly 1320 x 2868.
4. Look at a few results (en-US, de-DE, ja, ar-SA, hi).
5. Upload: `bundle exec fastlane metadata`

No captures yet? `python3 tools/make_store_screenshots.py --standin` uses the mock-ups in
`docs/screens/light/` and writes to `build/screenshots-preview/` (git-ignored) instead.

## Note

The five en-US JPGs currently committed (`en-US/1_iphone69.jpg` ... `5_iphone69.jpg`) are the
old cobalt-gradient design. The first real run replaces `1`-`4`; delete `en-US/5_iphone69.jpg`
(and any other locale's old fifth image) so stale designs are not uploaded.

Apple scales 6.9-inch screenshots down for smaller iPhones, so this one size covers every iPhone.
