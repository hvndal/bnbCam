# BeforeCam (iOS)

Sealed check-in and check-out photos for any stay: hotels, rentals, inns and long-term lets, for guests and hosts alike. Each photo and video is hashed with its time, place and device the moment it is taken, and every seal links to the one before it, so any later edit or deletion shows. Reports export as a PDF plus a ZIP of the originals through the share sheet (Gmail, Mail, Files, Drive, Dropbox). Local-only: no account, no server.

## Open in Xcode

1. `brew install xcodegen`
2. `xcodegen generate`
3. Open `BeforeCam.xcodeproj` and run (Xcode 26 or later, iOS 18+ target).

Edit `project.yml`, not the generated `.xcodeproj` (git-ignored).

## Layout

| Path | What |
|---|---|
| `BeforeCam/App` | App entry and tab bar |
| `BeforeCam/Models` | SwiftData models: Stay, Room, Capture |
| `BeforeCam/Services` | Camera, capture recorder, sealing (SHA-256 chain), location, report builder (PDF + ZIP) |
| `BeforeCam/Views` | Stays, capture, evidence detail, compare, export, timeline, reports, settings, onboarding |
| `BeforeCam/Resources` | Assets (icon, illustrations, colors), `Localizable.xcstrings` and `InfoPlist.xcstrings` (52 languages), privacy manifest |
| `BeforeCamTests` | Sealing unit tests |
| `fastlane/` | App Store product page in 50 locales, screenshot export steps, review notes |
| `marketing/` | Header and promo graphics, logo lockups |
| `docs/APP-STORE-SUBMISSION.md` | What is left to do before submitting |

CI (`.github/workflows/ios.yml`) checks the string catalogs and builds and tests the app on a macOS runner.
