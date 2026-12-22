# BeforeCam (iOS)

Sealed check-in and check-out photos for any stay: hotels, rentals, inns and long-term lets, for guests and hosts alike. Every shutter press saves two files: the untouched original straight from the camera and a separate watermarked proof copy. The original is fingerprinted (SHA-256) the moment it is taken, sealed with its time, place and device, and every seal links to the one before it, so any later edit or deletion shows. A claim packet exports as a PDF report, the untouched originals and a `manifest.json`, through Files, Google Drive or the share sheet.

Local-only: no account, no login, no server, no analytics, no paid services. The only network use is asking Apple for the time and a street name while the camera is open (see "How a photo is proven"). iPhone, iOS 18 and later, built with Xcode 26 (SwiftUI, SwiftData, AVFoundation, CryptoKit). 52 languages in the app, 50 App Store locales.

## Read this first (junior dev or AI assistant)

**The branch to build and upload to the App Store is `main`, once pull request 8 is merged into it.** PR 8 (`claude/project-thread-h2ad86`) is the final release: it contains everything from PR 7 plus the proof upgrade and the TestFlight pre-flight. Merge PR 8 only. PR 7 then has nothing left and can be closed. Until PR 8 is merged, build from PR 8's branch. Pull requests 1 to 6 are closed and outdated.

**What is in it:** the complete app, the new brand, the store text for 50 locales, the product page art, the build scripts and this guide.

**The brand, in one glance**

| Thing | Value |
|---|---|
| Name and subtitle in the logo | BeforeCam, "For rental proofs" |
| App icon | Painted woman in side profile with a phone, flat royal blue, oat label at the bottom. `marketing/app-icon-1024.png` |
| Colours | Royal `#1B2C85`, ink `#101A4D`, oat `#E9DFC9`, cream `#F8F2E4`, oat shadow `#CDB98F`, rust `#B5562B` |
| Headline font | Bogart Bold in graphics (Adobe Fonts). In the app, the system serif, because Bogart cannot be shipped inside an app |
| Pictures | Painted gouache scenes. No flat vector drawings of the woman, no glass. Stills stay flat; the app and videos use the royal gradient hero (see `marketing/README.md`) |
| In code | `BeforeCam/Design/Theme.swift` (`BC.Color`, `BC.Typeface`, `BC.Motion`) |

**What is done and what is left**

| Piece | State | Who |
|---|---|---|
| App code | Written. Last real build compiled; newer screens are checked by reading only | Run the build check, fix what it reports |
| Store text, 50 locales | Done, passes `tools/aso/check_metadata.py` | Nobody |
| Icon, banner, headers, logo lockups | Done in the new brand | Nobody |
| Launch-language headers (en, de, ja, fr, es) and 9:16 preview videos | Built (`marketing/localized/`; videos made with `node tools/make_preview_video.js`, not committed). Copy needs a native-speaker review before publishing | Owner: arrange the review |
| Painted product page art, 50 locales | Done | Nobody |
| **App Store screenshots** | Done in the new brand for 50 locales (designed screens in the phones). Optional: swap in real captures with `tools/make_store_screenshots.py` | Nobody, unless you want real captures |
| A Mac to build on | Expo project exists (`@hermanify/beforecam`) but its free minutes are used up until 1 January 2027 | Owner: add an Expo plan or wait |
| App Store Connect app record, twelve in-app purchases | Not created | Owner |
| Privacy policy link (`BCPrivacyURL` in `project.yml`) | Set. The published page must be updated to match `docs/legal/PRIVACY-POLICY.md` (it now mentions the time and address requests to Apple) | Owner |
| Review contact details (`fastlane/Deliverfile`) | Empty | Owner |

**What to do next, in order**

1. Owner: add an Expo plan (or wait for 1 January 2027), so a Mac can build the app.
2. Run the build check and fix any Swift errors it reports. Repeat until it prints `BUILD CHECK PASSED`.
3. Owner: create the App Store Connect app record and the twelve in-app purchases, publish the privacy policy and set `BCPrivacyURL`, fill in `fastlane/Deliverfile`.
4. Add the four Apple values to Expo and run the TestFlight workflow. Test on a real iPhone.
5. Capture four screens from the running app, drop them in `fastlane/screenshots/raw/`, run `python3 tools/make_store_screenshots.py`.
6. Upload text and screenshots with `bundle exec fastlane metadata`, answer Apple's questions, submit.

**Where every store asset is:** [marketing/README.md](marketing/README.md) lists each image, its size and the command that rebuilds it. Store text is in `fastlane/metadata/`.

Each step is spelled out under "The steps, in order" below, and the store side continues in [docs/UPLOAD-GUIDE.md](docs/UPLOAD-GUIDE.md). Designed screens are in [docs/SCREENS.md](docs/SCREENS.md) (older colours, same layouts).

## Start here (junior dev)

BeforeCam is a **native Swift app**. It is not React Native, so **Expo Go cannot open it** and the standard Expo build (`eas build`) does not fit it. Expo's Macs can still compile it and send it to TestFlight through **Expo Workflows**, which runs plain build commands on an Expo-hosted Mac. That is the first route below. You do not need a Mac for any route except "Build on your own Mac".

### Where the code is

The final release is **pull request 8** (`claude/project-thread-h2ad86`, into `main`). It holds everything from PR 7 (the whole app, the new brand, the store listing, the product page art and the store assets) plus the proof upgrade and the TestFlight pre-flight. The owner merges PR 8 into `main`; after that, `main` is the only branch to build and upload, and PR 7 can be closed.

The six older pull requests (1 to 6) are **outdated** and closed. Their content is all inside the release. Their branches are kept only as history. Do not build from them and do not merge them.

What the release holds:

| Area | What |
|---|---|
| App | Full v1 app: guided capture by room, sealed photos, timeline, compare, PDF and ZIP export, 52 languages |
| Plans | Four plans (1, 2, 3 or unlimited properties), each monthly, yearly or lifetime. The plans screen opens on lifetime. No free trial |
| Brand | Painted app icon on royal blue with the oat label, royal blue, oat and rust colours, painted pictures in the role picker, plans screen and in-app illustrations |
| Onboarding | Three screens, no typing, under 20 seconds: the problem, a ghost overlay preview, and "how many places?" whose answer pre-selects the plan on the plans screen. Camera and location are asked for by the camera screen on the first photo |
| Proof | Dual-file capture, SHA-256 of the original, ten verification signals, claim packet with PDF, originals and manifest. See "How a photo is proven" |
| Stays screen | "Your next step" guide card, "Add another place" card, press and hold to delete a stay |
| Store listing | Name, subtitle, keywords, promotional text and description for 50 locales, with no other company's brand names |
| Product page art | `marketing/product-page-art/` (painted scenes with translated captions) |

### Honest status

- **Last real build: passed compiling.** On 12 December 2026 an Expo build check on Xcode 27.1 compiled the app and ran 16 unit tests. 15 passed and one crashed (`testExecutivePDFReportRendersValidPDF`, a Swift exclusive-access error in `ReportBuilder.swift`). That crash is fixed in the release, but the fix has **not been run on a Mac yet**.
- **Code added after that build has not been compiled**: the new brand, the five-screen onboarding, the Stays guide and the first-photo flow. It passed a Swift syntax check, a missing-asset check and the string catalog check on Linux, and was read line by line. A syntax check cannot catch type errors, so expect the next build check to report a few Swift errors to fix.
- **Expo's free minutes are used up.** The free plan gives 60 Mac minutes a month and the account `hermanify` has spent them. Expo refuses new runs until 1 January 2027, or until a paid plan is added at expo.dev › Account settings › Billing. GitHub's macOS runners are also blocked by a billing notice on the GitHub account.
- The Expo project already exists: account `hermanify`, project `beforecam` (its ID is in `app.json`). You do not need to create one.
- Still to do by the owner: Expo billing (or wait for January), the App Store Connect app record, the twelve in-app purchases, republishing the privacy policy (`docs/legal/PRIVACY-POLICY.md` changed on 13 December 2026), and the review contact details in `fastlane/Deliverfile`.
- **The 13 December 2026 proof update has not been compiled either**: dual-file capture, seal format 2, the clock checks, the new report and manifest, the export sheet, the three-screen onboarding and 24 new unit tests in `BeforeCamTests/VerificationTests.swift`. It passed the same Linux syntax check and the string catalog check. No Mac build was possible.
- Translations of the newest screens were made and checked by AI, not by native speakers. The 227 strings added on 13 December are translated for English, French, German, Spanish, Italian, Brazilian Portuguese and Japanese. The other languages show English for those strings and are marked `needs_review` in the catalog.

### The steps, in order

1. **Get the code.**
   ```
   git clone https://github.com/hvndal/bnbCam.git
   cd bnbCam
   git checkout main    # or claude/project-thread-h2ad86 until PR 8 is merged
   ```
2. **Set up Expo once**: "Build and TestFlight with Expo", one-time setup, steps 1 to 4.
3. **Run the build check** and fix compile errors until it passes: "Run the build check".
4. **Set up Apple once**: "Apple keys" below.
5. **Create the twelve in-app purchases**: [docs/UPLOAD-GUIDE.md](docs/UPLOAD-GUIDE.md) step 3. A TestFlight build cannot create a stay until they exist.
6. **Republish the privacy policy** from `docs/legal/PRIVACY-POLICY.md` at the address in `BCPrivacyURL`: upload guide step 4.
7. **Send a build to TestFlight**: "Run the TestFlight upload".
8. **Test on a real iPhone**: upload guide step 6. The simulator has no camera.
9. **Upload the listing text and screenshots**, answer Apple's questions and submit: upload guide steps 7 to 9.

Rules for this repo: edit `project.yml`, never the generated `.xcodeproj` (git ignores it). The bundle id `com.beforecam.app` cannot change after the first upload. Do not commit keys; `build/` is git-ignored and is where the scripts put them.

## Build and TestFlight with Expo (no Mac)

Two workflow files live in `.eas/workflows/`. Both run on an Expo-hosted Mac (`macos-medium`, image `latest`, which had Xcode 27.1 on the last run). Both are **manual only**: they have no `on:` trigger, so a push never starts one.

| Workflow | File | Needs | What it does |
|---|---|---|---|
| Build check | `.eas/workflows/build-check.yml` | Nothing from Apple | Installs XcodeGen, generates the project, builds for the iPhone simulator, runs the unit tests, attaches the simulator app (`BeforeCam-simulator.tar.gz`) and the logs to the run |
| TestFlight | `.eas/workflows/testflight.yml` | The four Apple values below | Archives a signed App Store build with Apple's automatic cloud signing and uploads it to TestFlight. The build number is the UTC date and time, so every run is a new build |

The workflows only call three scripts, so the same commands work on any Mac: `tools/ci/generate-project.sh`, `tools/ci/build-check.sh` and `tools/ci/testflight.sh`.

`app.json`, `eas.json` and `package.json` in the repo root exist only so Expo can recognise the folder as a project. There is no JavaScript in the app and nothing to `npm install`.

### One-time setup

1. **Expo account.** Sign in at [expo.dev](https://expo.dev). Mac workers are billed to the account, so check Billing first (see "What a run costs").
2. **The Expo project already exists.** It is `@hermanify/beforecam`, and its project ID is already in `app.json` (`extra.eas.projectId`). Only create a new one (expo.dev › **Create a project**) if you are building under a different Expo account; then use that project's name and ID everywhere below.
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

- **Ask Claude (Expo connector).** Say: "Run the Expo workflow `build-check.yml` for `@hermanify/beforecam` on branch `main`." Claude needs the project's full name and steps 1 to 3 done. It reads the logs back and can fix compile errors and run it again.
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

- **Ask Claude**: "Run the Expo workflow `testflight.yml` for `@hermanify/beforecam` on branch `main`."
- **Command line**: `npx eas-cli@latest workflow:run .eas/workflows/testflight.yml --wait`

When the log ends with `Uploaded build <number>`, Apple processes the build for 5 to 30 minutes. It then shows in App Store Connect › TestFlight. Add yourself as an internal tester and install it with the TestFlight app on an iPhone.

### What a run costs

Runs are billed to the Expo account that owns the project. Expo's published examples price an iOS build on a medium Mac at 2 USD and on a large Mac at 4 USD, and the Starter plan (19 USD a month) includes 45 USD of build credit. Expo does not publish a separate price for a custom workflow job like these, so check expo.dev › Billing › Usage after the first run. The free plan includes 60 Mac minutes a month. A build check that passes takes a few minutes. The runs on 12 December 2026 took about 11 minutes each because one test crashed and Xcode then waited 10 minutes collecting diagnostics; `tools/ci/build-check.sh` now sets test timeouts and skips that collection, so a crash fails fast.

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

## How a photo is proven

Everything below happens on the iPhone. There is no backend, no login and nothing to pay for.

### Two files per shutter press

| File | Name in the app's storage | What it is |
|---|---|---|
| Untouched original | `<id>-original.heic` (or `.jpg`) | The bytes the camera produced, written straight to disk. Never re-encoded, cropped, filtered or drawn on. EXIF intact |
| Proof copy | `<id>-proof.jpg` | A separate JPEG with the watermark: date, time, time zone, GPS coordinates, property and room, and the first characters of the original's SHA-256 |

The SHA-256 of the original is computed at capture and sealed into the hash chain (seal format `v2`). Photos sealed by earlier builds (format `v1`) still verify. Code: `Services/CaptureRecorder.swift`, `Services/ForensicImagePackager.swift`, `Services/Sealer.swift`.

### The ten signals

| # | Signal | Where it shows |
|---|---|---|
| 1 | Bit-for-bit original in every claim packet | Packet folders |
| 2 | SHA-256 of the original, taken at capture | Photo details, PDF, manifest |
| 3 | "Captured live in camera" or "Imported". Imports are never called live | Photo details, PDF, manifest |
| 4 | Clock checks: UTC and local time zone, a rollback check against the uptime counter, and "Network-Verified Time" or "Device Time (Offline)" | Photo details, PDF, manifest |
| 5 | Device model, iOS version, lens, ISO, shutter speed, pixel size | Photo details, manifest |
| 6 | GPS, accuracy radius, altitude, street and city when online | Watermark, PDF, manifest |
| 7 | Compass heading, pitch and roll at the shutter press | Photo details, PDF, manifest |
| 8 | Walkthrough log: "Shot 01/12 at 14:02:11", elapsed time between shots | Camera, PDF, manifest |
| 9 | `manifest.json` and a matching "Verification summary and hash table" page | Packet, last pages of the PDF |
| 10 | Vector PDF with Title, Author, Creator and creation date set | The report |

**The time check** (`Services/TimeAuthority.swift`): while the camera is open the app sends one `HEAD` request to an Apple test page and reads the `Date` header. Nothing about the user or the photo is sent. Offline, photos are tagged "Device Time (Offline)" and everything else works. If the clock is set back during a walkthrough, every later photo of that walkthrough is flagged.

### Stays, checklist, ghost overlay, deadlines

- A stay has an optional guest or reference label. Exports are filed as `Property / YYYY-MM-DD_Guest / Check-In (Before)` and `Check-Out (After)`.
- Free-form: the camera works without a stay or a room. Pictures taken before anything is set up go to "Quick captures"; rooms a home does not have can be skipped. See `docs/SCREEN-AUDIT.md`.
- Every capture is written to an inbox on disk before it is stamped and sealed (`Services/CaptureJournal.swift`, `Services/CapturePipeline.swift`). Anything unfinished is completed at the next launch.
- Videos are sealed as recorded. A second copy, `<id>-stamped.mp4`, carries a running clock.
- "Quick turnover" when adding a stay creates seven areas: kitchen, bathroom, bedroom, living area, floors and walls, appliances, exterior.
- At check-out, the camera shows the check-in photos of the same room. Tap one to lay it over the viewfinder at 30% (slider and on/off button) to match the angle.
- Recent stays show two small countdowns after check-out: a 14-day guest claim window and a 30-day host damage protection deadline. The wording is generic on purpose and names no platform.
- Settings has an optional 60 or 90 day clean-up reminder per stay (a local notification).

### Export

The export screen has two buttons:

- **Export full claim packet**: PDF report, untouched originals in the folders above, `manifest.json`, all inside one ZIP.
- **Export PDF report only**.

Then **Save to Files or Drive** opens Apple's document picker (Google Drive, Dropbox and iCloud Drive appear there when their apps are installed; no Google sign-in in BeforeCam), and **Share** opens the share sheet.

The PDF has a cover block (property, stay dates, guest label, first and last capture times, photo count), before and after pages by room with captions (time, GPS accuracy, heading, short hash), the walkthrough log, and the verification summary and hash table. Code: `Services/ReportBuilder.swift`, `Views/Export/ExportView.swift`.

To check a packet by hand: `shasum -a 256 <original file>` must equal `original_sha256` for that file in `manifest.json` and the hash printed in the PDF.

## Xcode Archive to TestFlight checklist

For anyone with a Mac. Without a Mac, use the Expo route above; it runs the same steps.

1. **Generate the project.** `brew install xcodegen`, then `xcodegen generate`, then open `BeforeCam.xcodeproj`.
2. **Build and test first.** Pick an iPhone simulator, press Cmd+U. All tests in `BeforeCamTests` must pass. Fix compile errors before going on: the newest code has only had a syntax check.
3. **Try the plans screen.** Press Run. The scheme loads `StoreKit/BeforeCam.storekit`, so all twelve products show with prices. Buy one, then test Restore Purchases.
4. **Run on a real iPhone.** The simulator has no camera. Take a check-in and a check-out photo, try the ghost overlay, export a full claim packet to Files, unzip it and compare one original's SHA-256 with the manifest.
5. **Check signing.** Target BeforeCam › Signing & Capabilities: Team `UM7HFC7Z5H` (or yours), bundle id `com.beforecam.app`, automatic signing.
6. **Set the version.** In `project.yml`: `MARKETING_VERSION` (1.0.0) and `CURRENT_PROJECT_VERSION` (raise by one for every upload; Apple refuses a repeated build number). Run `xcodegen generate` again.
7. **Confirm the pre-flight items** (already true in this repo, re-check after edits):
   - Usage texts for camera, microphone, location and saving to Photos are in `project.yml` and translated in `Resources/InfoPlist.xcstrings`.
   - `Resources/PrivacyInfo.xcprivacy` declares no tracking, no collected data and three required-reason APIs: UserDefaults `CA92.1`, file timestamps `C617.1`, system boot time `35F9.1` (used by the clock rollback check).
   - `ITSAppUsesNonExemptEncryption` is `false`: the app only uses Apple's built-in hashing and signing, which is exempt, so TestFlight does not ask the export question.
   - App icon is 1024 by 1024 with no transparency. The launch screen is set in `project.yml`.
8. **Archive.** Choose the destination "Any iOS Device (arm64)", then Product › Archive.
9. **Upload.** In the Organizer: Distribute App › TestFlight & App Store › Distribute. Wait for the "ready" email (10 to 30 minutes).
10. **Create the products before testing purchases on TestFlight.** The twelve products must exist in App Store Connect (see "Plans and subscriptions"); TestFlight uses the sandbox, so buying is free for testers.
11. **Internal testing.** App Store Connect › TestFlight › Internal Testing › add a group, add yourself, pick the build. Install it from the TestFlight app on the iPhone.
12. **Test on the phone:** onboarding (three screens), plans screen and Restore, first photo and permission prompts, denying camera or location (the app must explain and offer Settings, not crash), check-out with ghost overlay, export to Files and to Drive, the rating prompt appearing only after an export.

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
- `BCPrivacyURL` in `project.yml` holds the privacy policy address. Apple requires that link on the plans screen. Terms of Use points to Apple's standard licence.
- Code: `BeforeCam/Models/Plan.swift` (plans and limits), `BeforeCam/Services/SubscriptionStore.swift`, `BeforeCam/Views/Paywall/PaywallView.swift`. Debug builds with no products behave as the unlimited lifetime plan.
- **Testing purchases without App Store Connect:** `StoreKit/BeforeCam.storekit` holds the same twelve products and prices. The `BeforeCam` scheme uses it when you press Run in Xcode, so the plans screen, buying, restoring and renewals can be tried in the simulator (Xcode › Debug › StoreKit › Manage Transactions). It has no effect on Archive or TestFlight builds, which read the real products.
- The plans screen shows the App Store's own localized prices, has Restore Purchases, Terms of Use and Privacy Policy links, and no free trial or trial switch.
- The App Store rating prompt appears only after a claim packet or report has been exported and the share sheet closed, at most once per app version. Never on first launch.

## Product page (App Store listing)

Everything Apple shows on the store page, where it lives, and whether it is on the new brand (painted icon, royal blue, oat, rust, Bogart serif headlines).

| Asset | Where | Languages | New brand? |
|---|---|---|---|
| Name, subtitle, keywords, promotional text, description | `fastlane/metadata/<locale>/*.txt` (same text as one spreadsheet: `docs/app-store-metadata.csv`) | All 50 store locales | Text only, nothing to restyle |
| App icon (light, dark, tinted) | `BeforeCam/Resources/Assets.xcassets/AppIcon.appiconset`, copy in `marketing/app-icon-1024.png` | Same everywhere | Yes |
| Banner, headers, social card, logo lockups, source paintings | `marketing/*.png` and `marketing/brand-art/` (map in `marketing/README.md`), rebuilt by `node tools/make_brand_graphics.js` | English | Yes |
| Painted product page art (4 scenes, 4:5 and 16:9) | `marketing/product-page-art/`, one folder per store locale in `localized/` | All 50 store locales (45 caption languages) | Painting style matches. Captions are still in the older sans-serif font |
| App Store screenshots (6.9-inch, 1320 x 2868) | `fastlane/screenshots/<locale>/`, built by `python3 tools/make_store_screenshots.py` | All 50 store locales, 5 per locale | Yes. Phones show the designed screens until real captures replace `raw/1..4.png`; number 5 is a "How it works" panel |
| 35mm film strip cover (2400 x 1260, plus 1920 x 1080 English) | `marketing/cover-35mm/<locale>.jpg`, built by `python3 tools/make_cover_35mm.py` | All 50 store locales | Yes |
| App preview video | Not made | | Must be real app footage, so it waits for a build |
| Review notes, privacy answers, checklist | `fastlane/review_notes.txt`, `docs/APP-STORE-SUBMISSION.md`, `docs/legal/PRIVACY-POLICY.md` | English | Not applicable |

The 50 store locales: ar-SA, bn-BD, ca, cs, da, de-DE, el, en-AU, en-CA, en-GB, en-US, es-ES, es-MX, fi, fr-CA, fr-FR, gu-IN, he, hi, hr, hu, id, it, ja, kn-IN, ko, ml-IN, mr-IN, ms, nl-NL, no, or-IN, pa-IN, pl, pt-BR, pt-PT, ro, ru, sk, sl, sv, ta-IN, te-IN, th, tr, uk, ur, vi, zh-Hans, zh-Hant. The app itself has 52 languages. Keyword research went into the major markets (English, German, French, Spanish, Italian, Dutch, Portuguese, Japanese, Korean, Chinese, Nordics, Polish, Turkish, Russian). Indian languages and smaller markets have working text and are parked for now.

### Screenshots and the 35mm cover

Both are done in the new brand for all 50 store locales:

- **Screenshots:** five per locale in `fastlane/screenshots/<locale>/`. Numbers 1 to 4 show a phone (Stays, camera, before/after, export proof) with a translated caption; number 5 is a "How it works" panel with the three painted steps, translated from the app's own strings.
- **35mm cover:** a film strip with the four painted scenes, in `marketing/cover-35mm/<locale>.jpg` (2400 x 1260) and `marketing/cover-35mm-1920x1080.jpg` (English). Use it for the website header, social posts and press. It is not an App Store upload slot.

The phones currently show the **designed screens**, not captures of a running build, and the text inside the phone is English in every locale. Apple expects screenshots to match the real app, so once a build runs, compare the app with these and, if it looks different, save real captures over `fastlane/screenshots/raw/1.png` to `4.png` and render again:

```
python3 tools/make_store_screenshots.py --fetch-fonts   # once, downloads Noto fonts for non-Latin scripts
python3 tools/make_store_screenshots.py                 # 250 screenshots, about half a minute
python3 tools/make_cover_35mm.py                        # 51 covers
```

Upload with `bundle exec fastlane metadata`. More detail: `fastlane/screenshots/README.md`.

### Checking the listing text

All listing text is within Apple's limits (name and subtitle 30, keywords 100, promotional text 170, description 4000 characters) in every locale. Check it after every edit:

```
python3 tools/aso/check_metadata.py           # limits, keyword format, repeated words, other companies' brand names
python3 tools/aso/check_metadata.py --write   # the same, and rebuilds docs/app-store-metadata.csv
```

Never name Airbnb, Booking.com, Vrbo or any competitor in the name, subtitle, keywords, promotional text or description. The generic words "bnb" and "bed and breakfast" are fine.

### Uploading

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
| `BeforeCamTests` | Unit tests: sealing, plans, clock checks, deadlines, export naming |
| `StoreKit/` | Local StoreKit testing file with the twelve products |
| `project.yml` | XcodeGen project definition: bundle id, version, permissions text |
| `.eas/workflows/` | Expo Workflows: build check and TestFlight |
| `app.json`, `eas.json`, `package.json` | Only there so Expo recognises the project. No JavaScript |
| `.github/workflows/` | The same two jobs for GitHub Actions |
| `tools/ci` | The build scripts that every route runs |
| `tools/l10n` | String catalog checker (also run in the build check) |
| `fastlane/` | Product page text, screenshots, `beta`/`text`/`metadata` lanes |
| `docs/` | Upload guide, screen gallery, submission checklist, privacy policy, design references |

## Store screenshots and 35mm cover (2026-12-13)

- `fastlane/screenshots/<locale>/1..5_iphone69.jpg`: five screenshots per store locale. Numbers 1 to 4 are the Stays, camera, compare and export screens with captions; number 5 is the "How it works" panel. The phones show the designed screens, not captures of a build.
- `marketing/cover-35mm/<locale>.jpg` (2400 x 1260) and `marketing/cover-35mm-1920x1080.jpg`: the 35mm film cover, rebuilt by `python3 tools/make_cover_35mm.py`.
