# Screenshots (6.9-inch iPhone, 1320 × 2868)

The 250 localized screenshots (5 per locale × 50 locales) live in the Figma file
`UMXOue1AAXoBUvdNKETNMI`, page **📲 App Store Screenshots**. Every frame is named
`<locale>/<n>_iphone69` and has a JPG 1x export setting, so one export produces
exactly the folders fastlane expects:

1. Open the page in Figma, select all (⌘A), then choose **Export** in the right panel
   (or File › Export frames to…).
2. Export into this folder (`fastlane/screenshots/`). You get `en-US/1_iphone69.jpg` … `zh-Hant/5_iphone69.jpg`.
3. Run `bundle exec fastlane metadata` (or `fastlane metadata`) to upload text and screenshots.

Apple scales 6.9-inch screenshots down for smaller iPhones, so this one size covers every iPhone.
