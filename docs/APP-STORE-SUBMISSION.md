# App Store submission checklist

Everything below is already in the repo except the items marked **you**.

## 1. Accounts and identifiers (you)

- Apple Developer Program membership (99 USD a year).
- Register the bundle id **`com.beforecam.app`** in Certificates, Identifiers & Profiles. It cannot change after the first upload; change `BUNDLE_ID` in `project.yml` first if you want another.
- Put your Team ID in `project.yml` (`DEVELOPMENT_TEAM`) and `fastlane/Appfile`.
- Create the app in App Store Connect: name **BeforeCam**, primary language English (U.S.), SKU e.g. `beforecam-ios`.

## 2. Build and upload

Builds need macOS with Xcode 26 (the iOS 26 SDK is required for uploads since 28 April 2026). With no Mac, run the `TestFlight` GitHub workflow (`gh workflow run testflight.yml`); setup is in the README under "TestFlight".

```
brew install xcodegen
xcodegen generate
open BeforeCam.xcodeproj   # Product › Archive › Distribute App › App Store Connect
```

The `iOS build` workflow in `.github/workflows/ios.yml` compiles the app and runs the unit tests on every pull request (unsigned).

## 3. Product page (already prepared)

| Item | Where |
|---|---|
| Name, subtitle, keywords, description, promotional text in 50 locales | `fastlane/metadata/<locale>/` |
| Screenshots, 6.9-inch, 5 per locale × 50 | Figma page "📲 App Store Screenshots", export steps in `fastlane/screenshots/README.md` |
| App icon 1024 (light, dark, tinted) | `BeforeCam/Resources/Assets.xcassets/AppIcon.appiconset` |
| Header and promo graphics, logo lockups | `marketing/` |
| Review notes | `fastlane/review_notes.txt` |

Upload text and screenshots with `fastlane metadata` once `fastlane/Appfile` is filled in.

## 4. URLs (you)

App Store Connect requires a **Privacy Policy URL** and a **Support URL**. The policy text is ready in `docs/legal/PRIVACY-POLICY.md`. Publish it anywhere public (a GitHub Pages site, Notion page or your domain) and paste both URLs into App Store Connect › App Information. The support URL can be a simple page with a contact email.

## 5. Answers for App Store Connect

- **App Privacy**: "Data Not Collected". The app has no server, analytics or ads. Its only network use is two requests to Apple while the camera is open: one for the time (an HTTP `Date` header) and, when location is allowed, one to Apple's geocoder for a street name. The developer receives nothing. `PrivacyInfo.xcprivacy` declares no tracking, no collected data, and the required-reason APIs it uses (UserDefaults CA92.1, file timestamps C617.1, system boot time 35F9.1).
- **Encryption / export compliance**: `ITSAppUsesNonExemptEncryption` is `NO`. The app only uses Apple's CryptoKit SHA-256 for hashing, which is exempt.
- **Age rating**: answer "None" to every content question, giving 4+.
- **Category**: Productivity (primary), Utilities (secondary).
- **Price**: Free to download, with four plans sold monthly, yearly or lifetime (see the README, "Plans and subscriptions").
- **Content rights**: the app does not show third-party content.
- **Sign-in required**: No.

## 6. Before you press Submit

- Test on a real iPhone through TestFlight: camera, video with sound, location prompt, export to Gmail and Files.
- Confirm the camera, microphone and location prompts read well in a couple of languages.
- Pick a release option (manual release is set in `fastlane/Deliverfile`).
