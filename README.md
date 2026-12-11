# BeforeCam (iOS)

Sealed check-in and check-out photos for any stay: hotels, rentals, inns and long-term lets, for guests and hosts alike. Each photo and video is hashed with its time, place and device the moment it is taken, and every seal links to the one before it, so any later edit or deletion shows. Reports export as a PDF plus a ZIP of the originals through the share sheet (Gmail, Mail, Files, Drive, Dropbox).

Local-only: no account, no server, no analytics. iPhone, iOS 18 and later, built with Xcode 26 (SwiftUI, SwiftData, AVFoundation, CryptoKit). 52 languages in the app, 50 App Store locales.

**New here? Read "Start here" below.** It is written for a junior developer and lists every step from a fresh clone to a build on TestFlight. The App Store listing steps continue in [docs/UPLOAD-GUIDE.md](docs/UPLOAD-GUIDE.md). To see the designed screens, open [docs/SCREENS.md](docs/SCREENS.md).

## Start here (junior dev)

BeforeCam is a **native Swift app**. It is not React Native, so **Expo Go cannot open it** and the standard Expo build (`eas build`) does not fit it. Expo's Macs can still compile it and send it to TestFlight through **Expo Workflows**, which runs plain build commands on an Expo-hosted Mac. That is the first route below. You do not need a Mac for any route except "Build on your own Mac".

### Where the code is

All work is on GitHub in four open pull requests. They are stacked: each one is built on the one before it.

| PR | Branch | What it holds |
|---|---|---|
| 1 | `claude/beforecam-app` | The full v1 app, 52-language strings, fastlane metadata for 50 locales, marketing graphics, docs |
| 2 | `claude/project-thread-lg2kvg` | First plans and paywall, 7-page onboarding, GitHub TestFlight workflow, camera rotation fix |
| 3 | `claude/project-thread-ez0zoo` | Localized product page art (`marketing/product-page-art/`) |
| 4 | `claude/project-thread-643w26` | Four plans sold monthly, yearly or lifetime; App Store keywords and subtitles; upload guide; en-US screenshots; screen gallery; **Expo workflows and this README** |

- **Until the PRs are merged, build from the PR 4 branch** (`claude/project-thread-643w26`). It contains PRs 1, 2 and 4, which is everything the app needs. PR 3 only adds product page images.
- Merge order when the owner is ready: 1, then 2, then 3, then 4. After that, work from `main`.

### Honest status

- **The app has never been compiled.** There is no Mac, and GitHub's macOS runners are blocked by a billing notice on the account. The code was reviewed by reading it, not by building it. Expect the first build to report Swift compile errors that need fixing. That is normal for a first build and is what the build check below is for.
- The Expo workflows in `.eas/workflows/` were written from Expo's documentation and have **not been run yet**. Expo's validator needs an Expo project, and none exists for this app yet.
- Still to do by the owner: an Expo project (or GitHub billing), the App Store Connect app record, the twelve in-app purchases, the privacy policy address (`BCPrivacyURL` in `project.yml` is empty), and the review contact details in `fastlane/Deliverfile`.

### The steps, in order

1. **Get the code.**
   ```
   git clone https://github.com/hvndal/bnbCam.git
   cd bnbCam
   git checkout claude/project-thread-643w26
   ```
2. **Set up Expo once**: "Build and TestFlight with Expo", one-time setup, steps 1 to 4.
3. **Run the build check** and fix compile errors until it passes: "Run the build check".
4. **Set up Apple once**: "Apple keys" below.
5. **Create the twelve in-app purchases**: [docs/UPLOAD-GUIDE.md](docs/UPLOAD-GUIDE.md) step 3. A TestFlight build cannot create a stay until they exist.
6. **Publish the privacy policy** and set `BCPrivacyURL`: upload guide step 4.
7. **Send a build to TestFlight**: "Run the TestFlight upload".
8. **Test on a real iPhone**: upload guide step 6. The simulator has no camera.
9. **Upload the listing text and screenshots**, answer Apple's questions and submit: upload guide steps 7 to 9.

Rules for this repo: edit `project.yml`, never the generated `.xcodeproj` (git ignores it). The bundle id `com.beforecam.app` cannot change after the first upload. Do not commit keys; `build/` is git-ignored and is where the scripts put them.

## Build and TestFlight with Expo (no Mac)

Two workflow files live in `.eas/workflows/`. Both run on an Expo-hosted Mac (`macos-medium`, image `macos-tahoe-26.5-xcode-26.6`, which has Xcode 26.6). Both are **manual only**: they have no `on:` trigger, so a push never starts one.

| Workflow | File | Needs | What it does |
|---|---|---|---|
| Build check | `.eas/workflows/build-check.yml` | Nothing from Apple | Installs XcodeGen, generates the project, builds for the iPhone simulator, runs the unit tests, attaches the simulator app (`BeforeCam-simulator.tar.gz`) and the logs to the run |
| TestFlight | `.eas/workflows/testflight.yml` | The four Apple values below | Archives a signed App Store build with Apple's automatic cloud signing and uploads it to TestFlight. The build number is the UTC date and time, so every run is a new build |

The workflows only call three scripts, so the same commands work on any Mac: `tools/ci/generate-project.sh`, `tools/ci/build-check.sh` and `tools/ci/testflight.sh`.

`app.json`, `eas.json` and `package.json` in the repo root exist only so Expo can recognise the folder as a project. There is no JavaScript in the app and nothing to `npm install`.

### One-time setup

1. **Expo account.** Sign in at [expo.dev](https://expo.dev). Mac workers are billed to the account, so check Billing first (see "What a run costs").
2. **Create the Expo project.** On expo.dev choose **Create a project** and name it `beforecam` (or let `eas init` in step 4 create it). Write down its full name (`@your-account/beforecam`) and its project ID. If the owner already has a project for this app, use that one and skip this step.
3. **Connect the GitHub repo.** expo.dev › the project › **GitHub** (in project settings) › install the Expo GitHub app › pick `hvndal/bnbCam` › **Connect**. Leave the base directory as the repo root. This is what lets Expo, and the Expo connector in Claude, read a branch of this repo.
4. **Link the folder (only if you will use the command line).** On any computer with a current Node.js LTS release:
   ```
   npx eas-cli@latest login
   npx eas-cli@latest init --id <project ID from step 2>
   ```
   This writes the account (`owner`) and `extra.eas.projectId` into `app.json`. Commit that change. If it says the slug does not match, let it update the slug.
5. **For TestFlight only: add the four Apple values.** expo.dev › the project › **Environment variables** › add each one to the **production** environment with visibility **Secret**. Create them first by following "Apple keys".

   | Name | Value |
   |---|---|
   | `ASC_KEY_ID` | Key ID of the App Store Connect API key |
   | `ASC_ISSUER_ID` | Issuer ID shown above the keys list |
   | `ASC_KEY_P8` | The `.p8` key. Paste the whole file text, or its base64, or upload the file as a file variable. All three work |
   | `APPLE_TEAM_ID` | The 10-character Team ID |

### Run the build check

Pick one way. All three start the same run.

- **Ask Claude (Expo connector).** Say: "Run the Expo workflow `build-check.yml` for `@your-account/beforecam` on branch `claude/project-thread-643w26`." Claude needs the project's full name and steps 1 to 3 done. It reads the logs back and can fix compile errors and run it again.
- **Command line.** From the repo folder, after step 4:
  ```
  npx eas-cli@latest workflow:run .eas/workflows/build-check.yml --wait
  ```
  This uploads the folder as it is on your computer, so it also works before the GitHub repo is connected.
- **Website.** expo.dev › the project › **Workflows** shows every run, its logs and its files. A finished run can be started again there with **Re-run workflow**.

Read the result:

- **Passed**: the log ends with `BUILD CHECK PASSED`. The run's Artifacts hold `BeforeCam-simulator.tar.gz` (the app for the iPhone simulator) and the logs.
- **Failed**: the log prints every line with `error:` and the file and line number. The full `build.log` is in the run's Artifacts. Fix the Swift errors, commit, push, run again. Repeat until it passes. To read logs from the command line: `npx eas-cli@latest workflow:view`, then `npx eas-cli@latest workflow:logs`.

Once it passes, the simulator app can be opened in an Expo-hosted iPhone simulator (a paid Expo feature) to click through the real screens and take real screenshots. Claude can do this through the Expo connector.

### Run the TestFlight upload

Do this only after the build check passes and "Apple keys" plus step 5 are done.

- **Ask Claude**: "Run the Expo workflow `testflight.yml` for `@your-account/beforecam` on branch `claude/project-thread-643w26`."
- **Command line**: `npx eas-cli@latest workflow:run .eas/workflows/testflight.yml --wait`

When the log ends with `Uploaded build <number>`, Apple processes the build for 5 to 30 minutes. It then shows in App Store Connect › TestFlight. Add yourself as an internal tester and install it with the TestFlight app on an iPhone.

### What a run costs

Runs are billed to the Expo account that owns the project. Expo's published examples price an iOS build on a medium Mac at 2 USD and on a large Mac at 4 USD, and the Starter plan (19 USD a month) includes 45 USD of build credit. Expo does not publish a separate price for a custom workflow job like these, so check expo.dev › Billing › Usage after the first run. Expect a first build to take roughly 10 to 20 minutes; that is an estimate, nothing has been measured yet.

### If a run fails

| What the log says | What to do |
|---|---|
| `error:` lines with a `.swift` file and line number | A compile error. Fix the code, push, run again |
| The image name is not found | Expo retired that image. Open Expo's "Build server infrastructure" page, pick an image with Xcode 26, and change `image:` in both workflow files |
| `no iPhone simulator on this machine` | The image has no iOS simulator runtime. Pick another image as above |
| `ASC_KEY_ID is not set` (or another of the four) | The variable is missing from the **production** environment in Expo. Add it (step 5) |
| `ASC_KEY_P8 is not a .p8 key` | The value was cut off when pasted. Paste the whole file including the `BEGIN` and `END` lines, or use the base64 of the file |
| `No profiles for 'com.beforecam.app' were found` or a cloud signing permission error | The API key needs the **Admin** role, and the bundle id must be registered (see "Apple keys") |
| `No suitable application records were found` | Create the app record in App Store Connect (see "Apple keys", step 3) |
| A bundle version or build number error | Run it again. The build number comes from the clock, so a new run gets a higher one |

## Apple keys (needed for every TestFlight route)

One-time setup in Apple's sites. The owner must do steps 1 and 4 or give you access.

1. Join the Apple Developer Program (99 USD a year). Note the 10-character **Team ID** (Membership details).
2. Developer portal › Certificates, Identifiers & Profiles › Identifiers › add an App ID with bundle id **`com.beforecam.app`**.
3. App Store Connect › Apps › **+** › New App: platform iOS, name **BeforeCam**, bundle id above, SKU `beforecam-ios`.
4. App Store Connect › Users and Access › Integrations › App Store Connect API › create a key with the **Admin** role. Download the `.p8` file. Apple lets you download it **once**, so store it in a password manager. Note the **Key ID** and the **Issuer ID**.

That gives the four values every route asks for: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` and `APPLE_TEAM_ID`. Never commit them or paste them into a chat.

## Build and TestFlight with GitHub Actions (no Mac)

The same two jobs also exist as GitHub workflows. **They are blocked right now**: GitHub shows a billing notice on the account, because macOS runners cost money on private repos. The owner fixes that under GitHub › Settings › Billing.

- **iOS build** (`.github/workflows/ios.yml`) checks the string catalogs, builds, and runs the unit tests for every pull request and push to `main`.
- **TestFlight** (`.github/workflows/testflight.yml`) is manual. Add the four values from "Apple keys" under the repo's Settings › Secrets and variables › Actions, with the same four names. Then run:
  ```
  gh workflow run testflight.yml
  gh run watch
  ```
  or open the repo's **Actions** tab › **TestFlight** › **Run workflow**. The run number becomes the build number. If it fails, the `testflight-logs` artifact on the run has the archive and export logs.

Commits here end with `[skip ci]` so that a push does not start a GitHub build. Leave that out of a commit message when you do want the iOS build to run.

## Build on your own Mac

You need macOS with Xcode 26.

To run the app:

1. `brew install xcodegen`
2. `xcodegen generate`
3. Open `BeforeCam.xcodeproj`, pick an iPhone and run. Set your Team ID under Signing to run on a real iPhone.

To run the same checks as the workflows:

```
bash tools/ci/generate-project.sh
bash tools/ci/build-check.sh
```

To upload to TestFlight from the Mac, set the four values from "Apple keys" and run the script. `ASC_KEY_P8` can be the path to the `.p8` file:

```
export ASC_KEY_ID=...  ASC_ISSUER_ID=...  APPLE_TEAM_ID=...
export ASC_KEY_P8=~/keys/AuthKey_XXXXXXXXXX.p8
bash tools/ci/testflight.sh
```

`bundle exec fastlane beta` runs the same script.

The simulator has no camera, so the capture screen shows an "unavailable" state there. Test capture on a real iPhone.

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

## Product page (App Store listing)

| Asset | Where |
|---|---|
| Name, subtitle, keywords, promotional text, description, 50 locales | `fastlane/metadata/<locale>/*.txt` (the same text as one spreadsheet: `docs/app-store-metadata.csv`) |
| Screenshots (6.9-inch, 5 per locale) | en-US is exported in `fastlane/screenshots/en-US/`. The rest are in Figma file `UMXOue1AAXoBUvdNKETNMI`, page "App Store Screenshots"; export steps in `fastlane/screenshots/README.md` |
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
| `BeforeCam/Models` | SwiftData models: Stay, Room, Capture; plans |
| `BeforeCam/Services` | Camera, capture recorder, sealing (SHA-256 chain), location, report builder (PDF + ZIP), subscriptions |
| `BeforeCam/Views` | Stays, capture, evidence detail, compare, export, timeline, reports, settings, onboarding, paywall |
| `BeforeCam/Resources` | Assets, `Localizable.xcstrings` and `InfoPlist.xcstrings`, privacy manifest |
| `BeforeCamTests` | Sealing unit tests |
| `project.yml` | XcodeGen project definition: bundle id, version, permissions text |
| `.eas/workflows/` | Expo Workflows: build check and TestFlight |
| `app.json`, `eas.json`, `package.json` | Only there so Expo recognises the project. No JavaScript |
| `.github/workflows/` | The same two jobs for GitHub Actions |
| `tools/ci` | The build scripts that every route runs |
| `tools/l10n` | String catalog checker (also run in the build check) |
| `fastlane/` | Product page text, screenshots, `beta`/`text`/`metadata` lanes |
| `docs/` | Upload guide, screen gallery, submission checklist, privacy policy, design references |
