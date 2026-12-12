# Upload BeforeCam to the App Store: guide for a junior

This is the one document to follow from "nothing set up" to "submitted for review". It links to the other docs instead of repeating them. Do the steps in order and tick them off. Nothing here needs a Mac.

**About the app:** BeforeCam is a native SwiftUI iPhone app (iOS 18+, built with Xcode 26) that takes sealed check-in and check-out photos of any stay. It is **paid through four plans, each sold monthly, yearly or as a lifetime purchase** (twelve in-app purchases); the download itself is free. It has no server, no account and no analytics.

> Expo Go cannot run this app. It is native Swift, not React Native. It is built on a hosted Mac instead: Expo Workflows (the main route, see README.md, "Build and TestFlight with Expo") or the GitHub macOS build. Xcode on your own Mac also works.

## 0. What you need before you start

| Item | Who | Notes |
|---|---|---|
| Apple Developer Program membership (99 USD/year) | Owner | Needed for everything below |
| Paid Apps agreement signed, bank and tax info filled in | Owner | Already signed per the owner; confirm in App Store Connect › Business. Subscriptions cannot go on sale without it |
| GitHub access to `hvndal/bnbCam` | You | Repo is private |
| A hosted Mac to build on | Owner | Either an **Expo account** with an Expo project for this app (README.md, "Build and TestFlight with Expo"), or GitHub Actions. GitHub Actions is **currently blocked by a billing notice** on the GitHub account, because macOS runners cost money on private repos (fix under GitHub › Settings › Billing) |
| A Windows/Linux/Mac computer with `git`, `gh` (GitHub CLI) and Ruby | You | Ruby is only needed for the fastlane text upload in step 7 |

## 1. Merge order (important)

The pull requests are stacked: each one is built on the one before. Merge them **in this order**, oldest first, and let GitHub retarget the next one to `main` after each merge:

1. PR 1: the full v1 app, fastlane metadata and docs
2. PR 2: subscriptions, onboarding, TestFlight workflow and README
3. PR 3: localized product page art (`marketing/product-page-art/`)
4. PR 4: four plans sold monthly, yearly or lifetime, improved App Store subtitles and keywords for 13 locales, this guide, the screen gallery and the Expo workflows

Do not merge PR 4 first; it would drag the others in unreviewed. After merging, work from `main`. Until then, build from the PR 4 branch `claude/project-thread-643w26`, which contains PRs 1, 2 and 4.

## 2. Set up Apple identifiers

1. Developer portal › Certificates, Identifiers & Profiles › Identifiers › add an **App ID** with bundle id **`com.beforecam.app`**. It can never be changed after the first upload. (To use another id, change `BUNDLE_ID` in `project.yml` first.)
2. Note your 10-character **Team ID** (Membership details). Put it in `project.yml` under `DEVELOPMENT_TEAM` and in `fastlane/Appfile` (`team_id`, `apple_id`).
3. App Store Connect › Apps › **+** › New App: platform iOS, name **BeforeCam**, primary language English (U.S.), bundle id above, SKU `beforecam-ios`.

## 3. Create the in-app purchases (4 plans x monthly, yearly, lifetime)

The app shows prices from the App Store, and a TestFlight build **cannot create a stay until these exist**. There are twelve products: eight auto-renewable subscriptions and four non-consumable one-time purchases. `<plan>` below is `single`, `duo`, `trio` or `portfolio`.

**A. Subscriptions.** App Store Connect › your app › Monetization › Subscriptions. Create **one subscription group** (for example "BeforeCam plans") and add eight subscriptions to it:

| Plan | Covers | Monthly ID `com.beforecam.app.sub.<plan>.monthly` | Yearly ID `com.beforecam.app.sub.<plan>.yearly` |
|---|---|---|---|
| single | 1 property | `...sub.single.monthly` at 1.99 USD, duration 1 month | `...sub.single.yearly` at 19.99 USD, duration 1 year |
| duo | 2 properties | `...sub.duo.monthly` at 3.99 USD | `...sub.duo.yearly` at 39.99 USD |
| trio | 3 properties | `...sub.trio.monthly` at 9.99 USD | `...sub.trio.yearly` at 99.99 USD |
| portfolio | unlimited | `...sub.portfolio.monthly` at 19.99 USD | `...sub.portfolio.yearly` at 199.99 USD |

Set the **subscription ranking (level)** inside the group, highest level first: portfolio yearly, portfolio monthly, trio yearly, trio monthly, duo yearly, duo monthly, single yearly, single monthly. This makes moving up an upgrade and moving down a downgrade in Apple's rules.

**A2. 7-day free trial.** For each of the eight subscriptions: open it › Subscription Prices › **Introductory Offers** › **+** › all countries › type **Free**, duration **1 week**. The app reads the trial from the App Store and only then shows "Start 7-day free trial" and the "7 days free" badge; without this step those lines simply do not appear. Apple gives each Apple ID one trial per subscription group. Lifetime purchases cannot have a trial.

**B. Lifetime.** App Store Connect › your app › Monetization › In-App Purchases › **+**, type **Non-Consumable**, reference name for example "Lifetime, one property":

| Plan | Product ID | Price |
|---|---|---|
| single | `com.beforecam.app.lifetime.single` | 39.99 USD |
| duo | `com.beforecam.app.lifetime.duo` | 79.99 USD |
| trio | `com.beforecam.app.lifetime.trio` | 199.99 USD |
| portfolio | `com.beforecam.app.lifetime.portfolio` | 399.99 USD |

**Prices.** The owner set the monthly prices on 2026-12-11. The yearly prices (about two months free) and lifetime prices (about two years of yearly) are proposals; change any of them freely, the app reads every price from the App Store and works out the "Save X%" badge itself. Lifetime at about 20 months of monthly use is the intended "best value" choice, so keep it well below ten times the yearly price.

For each product add a display name, a description and a review screenshot of the plans screen (take it from a TestFlight build). Upload the first products together with the first app version: Apple reviews them together. Add a short note for review that the lifetime products are one-time purchases that never renew.

## 4. Publish the privacy policy and support pages

App Store Connect will not let you submit without these two URLs, and both are **currently empty**.

1. Publish `docs/legal/PRIVACY-POLICY.md` at a public web address (GitHub Pages, Notion page or the owner's domain).
2. Make a simple support page with a contact email.
3. Set `BCPrivacyURL` in `project.yml` to the privacy policy address. Apple requires that link on the plans screen inside the app.
4. Paste both URLs into App Store Connect › App Information (Privacy Policy URL) and the version page (Support URL).

## 5. Build and send to TestFlight (no Mac)

Signing and archiving only run on macOS, so a hosted Mac does it. **The app has never been compiled**, so run the build check first and fix what it reports.

1. App Store Connect › Users and Access › Integrations › App Store Connect API › create a key with the **Admin** role. Download the `.p8` file **once**; you cannot download it again. Note the Key ID and the Issuer ID.
2. You now have the four values every route needs:

| Name | Value |
|---|---|
| `ASC_KEY_ID` | Key ID of the API key |
| `ASC_ISSUER_ID` | Issuer ID shown above the keys list |
| `ASC_KEY_P8` | Full text of the `.p8` file |
| `APPLE_TEAM_ID` | Your 10-character Team ID |

3. **Main route, Expo.** Follow README.md, "Build and TestFlight with Expo": create the Expo project, connect the GitHub repo, add the four values to the project's **production** environment variables as Secret, run the **Build check** workflow until it passes, then run the **TestFlight** workflow. The build number is the date and time, so every run is a new build.
4. **Other route, GitHub Actions** (once the billing notice is cleared). Add the four values under GitHub repo › Settings › Secrets and variables › Actions, then run `gh workflow run testflight.yml` and `gh run watch` (or Actions tab › **TestFlight** › Run workflow). The run number becomes the build number.
5. After Apple finishes processing (5 to 30 minutes) the build appears under TestFlight. Add yourself as an internal tester and install it with the TestFlight app on a real iPhone.

Neither route has been tried against the owner's Apple account yet, so expect a fix or two (usually a missing app record or an API key with the wrong role). README.md, "If a run fails", lists the common messages and what to do. Each run keeps its logs: under Artifacts on the Expo run page, or as the `testflight-logs` artifact on GitHub.

## 6. Test on a real iPhone

The simulator has no camera. Check:

- Create a stay, take photos in each room, record a short video **with sound**
- Location and microphone prompts appear and read well (try two languages)
- Open a photo and tap Verify
- Export: build the PDF and ZIP report and share it to Files and Mail or Gmail
- First launch (delete the app first): launch takes under a second, then 3 onboarding screens (welcome, who's taking the photos, permissions). After the permissions screen the camera opens by itself; take **one** photo, watch "Locking proof…", and the finished photo card opens with the green Sealed badge and the time / GPS / device stamp
- Without a plan: Save to Photos, Share, Export, a second photo, a video or a new property all open the plans screen with a short reason line. With a sandbox trial started, all of them work
- TestFlight only: Settings › Developer has "Replay onboarding" and "Free first photo available" to run the first-launch flow again without reinstalling
- Plans screen: every plan shows a price for monthly, yearly and lifetime, and a sandbox purchase works for each. Use a sandbox tester (App Store Connect › Users and Access › Sandbox)

## 7. Upload the product page text and screenshots

**Text (already written, 50 locales):** `fastlane/metadata/<locale>/` holds `name`, `subtitle`, `keywords`, `description` and `promotional_text`. Limits: name and subtitle 30, keywords 100, promotional text 170, description 4000 characters.

Before uploading, fill in the review contact fields in `fastlane/Deliverfile` (`first_name`, `last_name`, `phone_number`, `email_address`). Demo login is not needed because the app has no sign-in. The descriptions already say that the app is free to download with monthly plans; no prices are written in the text because they differ per country and are set in App Store Connect.

Upload the text from any computer:

```
bundle install
set ASC_KEY_ID=...  ASC_ISSUER_ID=...  ASC_KEY_FILE=C:\path\AuthKey_XXXX.p8
bundle exec fastlane text
```

**Screenshots:** 250 images (5 per locale × 50, 6.9-inch, 1320 × 2868) are designed in Figma file `UMXOue1AAXoBUvdNKETNMI`, page "App Store Screenshots". The **five en-US screenshots are already exported** into `fastlane/screenshots/en-US/`. That is enough to submit: App Store Connect shows the primary-language screenshots in any locale that has none of its own. For localized screenshots, export the other frames from Figma following `fastlane/screenshots/README.md` (select all frames, Export, JPG, into `fastlane/screenshots/`), then run `bundle exec fastlane metadata` to upload text and screenshots together. A product page art set also lives in `marketing/product-page-art/` (see its README).

Check before uploading: the en-US screenshots show the word "Airbnb" in the caption and in a stay label. Apple can reject screenshots that use another company's brand, so consider swapping it for a generic word like "rental" in Figma first.

**App icon:** already in the app (`BeforeCam/Resources/Assets.xcassets/AppIcon.appiconset`). There is no app preview video yet, and AI-generated footage cannot be used for one; Apple requires real app footage.

## 8. Fill in the App Store Connect questions

Use the answers in `docs/APP-STORE-SUBMISSION.md` section 5:

- **App Privacy:** Data Not Collected (no server, analytics or ads)
- **Export compliance:** no non-exempt encryption (only SHA-256 hashing)
- **Age rating:** answer None to everything, giving 4+
- **Category:** Productivity, secondary Utilities
- **Price:** the app is Free to download, with the twelve plan products (monthly, yearly and lifetime) as in-app purchases
- **Sign-in required:** No
- **Review notes:** already in `fastlane/review_notes.txt`

On the version page, pick the build you tested in step 6, attach all twelve products, and set release to **manual**.

## 9. Submit

Press **Add for Review** only when every row below is true:

- [ ] Privacy and support URLs filled in, `BCPrivacyURL` set
- [ ] Eight subscriptions (one group, levels set) and four lifetime purchases created and attached, prices confirmed by the owner
- [ ] Tested on a real iPhone via TestFlight (step 6)
- [ ] Screenshots uploaded (en-US is enough; export the rest from Figma if you want them localized)
- [ ] Review contact details filled in

Review usually takes one to two days. If Apple rejects it, the message appears in the Resolution Center; reply there or fix and upload a new build (re-run step 5).

## Keywords and subtitles (PR 4)

Subtitles and keywords for 13 locales were rewritten for App Store search (en-US/GB/AU/CA, es-ES/MX, de-DE, fr-FR, it, pt-BR, ja, ko, zh-Hans). When you edit them, keep each subtitle at 30 characters or fewer, each keyword field at 100 or fewer, comma-separated with no spaces, and never repeat a word between the name, subtitle and keywords. Do not add Airbnb, Booking or Vrbo to the keywords; the generic words "bnb" and "bed and breakfast" are fine. `docs/app-store-metadata.csv` is the same text as one spreadsheet; the text files are the source of truth.

## Where to look for more

| Topic | File |
|---|---|
| Start here, every build route, what the app does | `README.md` |
| What the screens look like | `docs/SCREENS.md` |
| Expo build and TestFlight workflows | `.eas/workflows/`, `tools/ci/` |
| Checklist and Apple answers | `docs/APP-STORE-SUBMISSION.md` |
| Plans and subscription code | `BeforeCam/Models/Plan.swift`, `BeforeCam/Services/SubscriptionStore.swift` |
| Product page art | `docs/PRODUCT-PAGE-ASSETS.md`, `marketing/product-page-art/` |
| Languages | `docs/LOCALE-AND-AUDIENCE.md` |
| Project status | `docs/PROJECT-STATE.md` |
