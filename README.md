# BeforeCam (iOS)

Sealed check-in and check-out photos for any stay: hotels, rentals, inns and long-term lets, for guests and hosts alike. Each photo and video is hashed with its time, place and device the moment it is taken, and every seal links to the one before it, so any later edit or deletion shows. Reports export as a PDF plus a ZIP of the originals through the share sheet (Gmail, Mail, Files, Drive, Dropbox).

Local-only: no account, no server, no analytics. iPhone, iOS 18 and later, built with Xcode 26 (SwiftUI, SwiftData, AVFoundation, CryptoKit). 52 languages in the app, 50 App Store locales.

**Uploading to the App Store?** Follow [docs/UPLOAD-GUIDE.md](docs/UPLOAD-GUIDE.md), a step-by-step guide for a junior.

## Build

You need macOS with Xcode 26 to compile iOS apps. If you have no Mac, GitHub builds it for you.

On a Mac:

1. `brew install xcodegen`
2. `xcodegen generate`
3. Open `BeforeCam.xcodeproj`, pick an iPhone and run. Set your Team ID under Signing to run on a real iPhone.

Edit `project.yml`, not the generated `.xcodeproj` (git-ignored). The bundle id (`com.beforecam.app`) lives in `project.yml` and cannot change after the first App Store upload.

Without a Mac: the **iOS build** workflow (`.github/workflows/ios.yml`) checks the string catalogs, then builds and runs the unit tests on a macOS runner for every pull request and push to main. The simulator has no camera, so the capture screen shows an "unavailable" state there; test capture on a real iPhone through TestFlight.

## Plans and subscriptions

BeforeCam is paid through four plans, each sold monthly, yearly or once (lifetime). Monthly and yearly are auto-renewable subscriptions (StoreKit 2); lifetime is a one-time non-consumable purchase. The app download itself stays free in App Store Connect; the plans are in-app purchases. The paywall opens on Lifetime with a "Best value" badge.

| Plan | Covers | Monthly | Yearly | Lifetime |
| --- | --- | --- | --- | --- |
| One property | 1 property | $1.99 | $19.99 | $39.99 |
| Two properties | 2 properties | $3.99 | $39.99 | $79.99 |
| Three properties | 3 properties | $9.99 | $99.99 | $199.99 |
| Unlimited (portfolio) | no limit | $19.99 | $199.99 | $399.99 |

Monthly prices are the owner's. Yearly (about two months free) and lifetime (about two years of yearly) are proposed and can be changed freely in App Store Connect; the app reads every price from the App Store.

Product IDs, exactly as they must be created in App Store Connect (`<plan>` is `single`, `duo`, `trio` or `portfolio`):

- `com.beforecam.app.sub.<plan>.monthly` and `com.beforecam.app.sub.<plan>.yearly`: auto-renewable, all eight in **one subscription group**, ranked from the portfolio plan down to the one-property plan so Apple treats moving up as an upgrade and moving down as a downgrade. Rank yearly above monthly within a plan.
- `com.beforecam.app.lifetime.<plan>`: four non-consumable in-app purchases.
- Create all twelve products with exactly these IDs. Until they exist, a TestFlight build cannot create a stay.
- A property is a stay name. It counts against the plan only while it has a current or upcoming stay, so past stays never block anything.
- Without a plan, nothing new can be added, but existing photos, seal checks and exports keep working.
- Set `BCPrivacyURL` in `project.yml` to the privacy policy address. Apple requires that link on the plans screen. Terms of Use points to Apple's standard licence.
- Code: `BeforeCam/Models/Plan.swift` (plans and limits), `BeforeCam/Services/SubscriptionStore.swift`, `BeforeCam/Views/Paywall/PaywallView.swift`. Debug builds with no products behave as the unlimited lifetime plan.

## TestFlight (from a Windows PC, no Mac)

Apple signing and archiving only run on macOS, so the upload runs on a GitHub macOS runner. From your PC you only start it.

One-time setup:

1. Join the Apple Developer Program and register the bundle id `com.beforecam.app` (Certificates, Identifiers & Profiles).
2. In App Store Connect create the app (name BeforeCam, bundle id above, SKU `beforecam-ios`).
3. In App Store Connect › Users and Access › Integrations › App Store Connect API, create a key with the **Admin** or **App Manager** role. Download the `.p8` file once.
4. In this GitHub repo › Settings › Secrets and variables › Actions, add four repository secrets:

| Secret | Value |
|---|---|
| `ASC_KEY_ID` | Key ID of the API key |
| `ASC_ISSUER_ID` | Issuer ID shown above the keys list |
| `ASC_KEY_P8` | Full text of the `.p8` file (or its base64) |
| `APPLE_TEAM_ID` | 10-character Team ID (Membership details) |

Each upload:

```
gh workflow run testflight.yml
gh run watch
```

or open the repo's **Actions** tab › **TestFlight** › **Run workflow**. The workflow generates the project, archives with automatic cloud signing (no certificates to manage), exports with `destination: upload`, and uses the run number as the build number. The build appears in App Store Connect › TestFlight after Apple finishes processing (usually 5 to 30 minutes). Add yourself as an internal tester and install through the TestFlight app. If it fails, the `testflight-logs` artifact on the run has the archive and export logs.

Nothing here has been run against your Apple account yet, so expect the first run to need a fix or two (typically a missing app record or the wrong API key role).

## Product page (App Store listing)

| Asset | Where |
|---|---|
| Name, subtitle, keywords, promotional text, description, 50 locales | `fastlane/metadata/<locale>/*.txt` |
| Screenshots (6.9-inch, 5 per locale) | Figma file `UMXOue1AAXoBUvdNKETNMI`, page "App Store Screenshots"; export steps in `fastlane/screenshots/README.md` |
| App icon (light, dark, tinted) | `BeforeCam/Resources/Assets.xcassets/AppIcon.appiconset` |
| Header, banner and logo graphics | `marketing/` |
| Review notes, privacy answers, checklist | `fastlane/review_notes.txt`, `docs/APP-STORE-SUBMISSION.md`, `docs/legal/PRIVACY-POLICY.md` |

All listing text is within Apple's limits (name and subtitle 30, keywords 100, promotional text 170, description 4000 characters) in every locale.

Upload the text and screenshots from any computer, including Windows (needs Ruby and `bundle install`; no Mac required):

```
set ASC_KEY_ID=...  ASC_ISSUER_ID=...  ASC_KEY_FILE=C:\path\AuthKey_XXXX.p8
bundle exec fastlane text        # text only
bundle exec fastlane metadata    # text + screenshots in fastlane/screenshots
```

Fill in `app_identifier`/`team_id` in `fastlane/Appfile` and the review contact fields in `fastlane/Deliverfile` first. The app preview video is not made yet (see `docs/APP-STORE-SUBMISSION.md`).

## Layout

| Path | What |
|---|---|
| `BeforeCam/App` | App entry and tab bar |
| `BeforeCam/Models` | SwiftData models: Stay, Room, Capture |
| `BeforeCam/Services` | Camera, capture recorder, sealing (SHA-256 chain), location, report builder (PDF + ZIP) |
| `BeforeCam/Views` | Stays, capture, evidence detail, compare, export, timeline, reports, settings, onboarding |
| `BeforeCam/Resources` | Assets, `Localizable.xcstrings` and `InfoPlist.xcstrings`, privacy manifest |
| `BeforeCamTests` | Sealing unit tests |
| `fastlane/` | Product page text, screenshot steps, `beta`/`text`/`metadata` lanes |
| `tools/l10n` | String catalog checker (also run in CI) |
| `docs/` | Submission checklist, project state, privacy policy, design references |
