# Project state (single source of truth)

Last updated: 2026-12-02. Read this first in any new session.

## What this is

An iPhone app for short-term-rental (Airbnb) hosts, co-hosts and cleaners. It takes **before and after photos** of every room of a stay, stamps each with tamper-evident metadata (capture time, GPS, heading, device), and compiles an **evidence pack** (PDF + ZIP with a SHA-256 manifest) that can be shared through Messages, Mail or Files. No accounts, no backend: photos stay on the iPhone until the user exports.

Audience: **global, United States and Canada first.** See [LOCALE-AND-AUDIENCE.md](LOCALE-AND-AUDIENCE.md). Nothing may default to one city or country.

## Honest status

| Area | State |
|---|---|
| Design (Figma) | Done to ~50 screens, warm-luxe re-theme applied. Not final: see "Known design gaps". |
| Plan and research | Decided in conversation (below). The research workflow was **stopped before finishing**; no research files exist yet. |
| Swift code | **Starter only** (`BnbCam/BnbCamApp.swift`, `ContentView.swift`). Nothing else is written. |
| Compiled or run | **Never.** No Mac, no Xcode and no Swift toolchain exist on the dev machine. Nothing in this repo has been built. |
| GitHub | Private repo `hvndal/bnbCam`. |

## Decisions already made

- **No Mac.** Builds happen in cloud macOS CI (GitHub Actions or Xcode Cloud); camera testing needs a real iPhone via TestFlight. (Decided 2026-12-02.)
- **Cloud-first, deferred:** downloading the Swift 6.4.3 Linux toolchain (1,122,979,117 bytes, Ubuntu 26.04 x86_64, from download.swift.org) and the Fraunces + IBM Plex Mono fonts (OFL, Google Fonts) were postponed by the owner.
- **Zero third-party dependencies.** SwiftUI + Observation + SwiftData + StoreKit 2. One local Swift package (`Packages/BnbCamCore`, pure Swift) for the testable logic.
- **Multi-language from day one** (decided 2026-12-02 at the owner's request). Wave 1: English US (source) + en-CA/en-GB/en-AU, French (fr, fr-CA), German, Spanish (es, es-MX), Italian, Japanese. Wave 2: pt-BR, pt-PT, nl, sv, da, nb, fi, pl. Wave 3 by demand. Plan: [docs/localization/LANGUAGES.md](localization/LANGUAGES.md); list: `docs/localization/languages.json`. The only code that exists for it so far is `tools/l10n/check_catalog.py` (checks a String Catalog for missing strings and broken `%@` placeholders; 8 unit tests pass in Python). The app has no String Catalog yet; the build workflow creates it. Translations will be AI drafts: a native speaker must review them before release.
- **Deployment target iOS 18.0**, built with Xcode 26 / iOS 26 SDK (Apple requires Xcode 26 or later for App Store uploads since 2026-04-28, per developer.apple.com/support/upcoming-requirements). Liquid Glass APIs only behind an iOS 26 availability check with a material fallback. No iOS 27 APIs.
- **Swift 5 language mode** (`SWIFT_VERSION 5.0`) so Swift 6 strict-concurrency errors do not appear before the first compile.
- **Brand name is NOT chosen.** The Figma file calls the app StayShot; the code uses `BnbCam` internally. The name must live in one place (`Brand.swift` + one `project.yml` variable). Do **not** register a bundle id or create the App Store Connect record until the name is final (a bundle id cannot change after the first upload).
  - Candidates checked only against the US App Store (prefix match) and .com RDAP on 2026-12-02, not trademark-searched: **Waxmark** (wax seal = authenticity), **Keymint** (key + mint condition), **Sealstay** (.com unregistered). Most .com names were already registered; plan on .app or .co.
- **Fonts.** In-app display serif: Fraunces (OFL, free to embed). Adobe Fonts (for example Warbler Display, Proxima Nova) are for web and marketing only: Adobe's licence forbids embedding its fonts in a mobile app (helpx.adobe.com/fonts/web/font-licensing/font-licensing.html) and none are installed in Figma. Until the font files are bundled, the app falls back to Apple's system serif.

## Evidence rules (product promises in the design copy)

1. The original photo bytes are never edited after capture. EXIF/GPS metadata is embedded at write time with ImageIO.
2. The SHA-256 is computed over the exact bytes written to disk.
3. The amber stamp is rendered onto a **separate derivative** copy, never the original.
4. Camera capture only. No camera-roll import (Airbnb rejects AI-edited or unverifiable photos).
5. Time = device clock **plus** a monotonic uptime reading so clock tampering can be flagged.
6. Photos live in the app container, not the Photos library, unless the user explicitly saves a copy.
7. Simulator and CI have no camera, so every hardware service sits behind a protocol with a Fake implementation.

## Pricing ladder (proposed, not yet applied to the paywall frames)

One auto-renewable subscription group with levels Solo < Duo < Host < Portfolio (monthly and yearly each), plus one non-consumable lifetime purchase per tier. Prices in USD; the App Store localizes price points (CAD etc.). Product ids are placeholders: `bnbcam.sub.<tier>.<monthly|yearly>` and `bnbcam.lifetime.<tier>`.

| Plan | Properties | Monthly | Yearly | Lifetime |
|---|---|---|---|---|
| Starter | 1, last 3 stays | Free | none | none |
| Solo | 1 | $3.99 | $29.99 | $79.99 |
| Duo | 2 | $6.99 | $49.99 | $129.99 |
| Host | up to 5 | $11.99 | $89.99 | $229.99 |
| Portfolio | up to 25 + co-host and cleaner seats | $24.99 | $199.99 | $499.99 |

Market check (from search-result snippets on 2026-12-02, **re-verify before quoting**): PropertyLenz free for 3 properties, $20/mo for 25; CheckEasy about 7 EUR per property per month plus 3.50 EUR per report; ScanStay 0.99 EUR per stay with no subscription. Airbnb damage claims must be filed within 14 days.

Lifetime is only safe while photos stay on-device or in iCloud. Cap hosted verification links per year, or lifetime becomes an open-ended cost. Apple's commission is 15% under the Small Business Program (verify the current terms). Show renewal terms on the paywall (App Review guideline 3.1.2).

On a downgrade below the property cap: existing data stays readable and exportable, new properties are blocked.

## Figma

- File key: `3nH5SjFK581zba2yJK8QLY` (design file "Field Ledger", app StayShot). Pages: 00 Cover, 01 Foundations, 02 Components, 03 App 01 (screens), 04 App Store and Paywall, 05 Web, 06 Handoff, 07 New App Template.
- Fully variable-driven: Primitives → Color (modes Mid = default canvas, Light = sheets, Dark) → App Accent (`app/name`, accent). Re-theming means re-valuing variables. Never restyle screens by hand.
- Screenshots of the current state: [docs/design/figma-state-2026-12-02.png](design/figma-state-2026-12-02.png). Before vs after of the re-theme: [docs/design/palette-before-after.png](design/palette-before-after.png).
- **Sample data** was changed from India-specific values to North American: Cedar Lane Loft (Mount Pleasant, Vancouver BC), Garden Studio (East Austin TX), PST, coordinates 49.26340 N 123.10050 W, USD.

### Current color values

Mid canvas `#FAF5EA`, card/surface `#FFFDF8`; Light canvas `#FDFAF3`, surface `#FFFFFF`; ink `#2A1B14`, secondary text `#6B5648`; hairlines `#E2D6C0` (Mid) and `#EDE3D0` (Light). Dark: canvas `#1E1511`, surface `#2B2019`, `#382B22`, secondary text `#CDBDA9`, hairline `#4A3B30`. Accent "clay": `#B84A32` fill (white text 5.17:1), `#8F3320` text on light, `#EBA088` text on dark. Camera stamp amber `#F2A900`. Danger `#A3162F` (dark `#F29AAB`), warning `#7A4F00` (dark `#E3B35A`), success green `#2F7D5B` / `#1F5C42` / `#5DB38A`.

Type: Large Title and Title Fraunces Regular 34/28; Headline SF Pro Semibold 17; Body SF Pro 17; Callout 16; Footnote 13; Caption 12; Stamp IBM Plex Mono Medium 11/13; Numeral IBM Plex Mono 40.

### Rollback values (before the re-theme)

putty `#D8D2C4`, paper `#EEEAE0`, bone `#F4F1EA`, chalk `#FBF9F4`, ink `#1B1B1A`, ink-2 `#55534D`, hairline `#B9B3A5`, hairline-light `#D3CDBF`, char `#1E1D1B`, char-2 `#2A2926`, char-3 `#35332F`, smoke `#B3AEA3`, hairline-dark `#45423C`, scrim and glass tint-dark `#1B1B1A`, red/600 `#9A2F25`, red/300 `#E58A7F`; accent was green (`#2F7D5B` / `#1F5C42` / `#5DB38A`); serif was Newsreader Medium. The same list is in the Figma cover STATUS log and in decision D27. (Primitives were renamed: putty→sand, paper→cream, bone→linen; bindings survive renames.)

### Known design gaps

- The 12 existing paywall frames still show the **old single-plan pricing** (Host $29.99/yr, Portfolio $79.99/yr, Claim Pack $3.99). The new ladder is only in the frame `Doc/Pricing Ladder (proposed)` on page 04.
- The 6 App Store screenshots are baked PNG renders of the old palette and old sample data. They must be re-rendered.
- The selected-tab tint on some tab bars (Export, Settings) still shows iOS system blue in the comps: it is locked inside the iOS UI kit. The real app sets it with `.tint()`.
- The CSS-variables block (page 05) and SwiftUI-names block (page 06) still show the old token names (putty, paper, bone).
- The black-and-white Garden Studio photo clashes with the warm look. Replacement photos (image generation or stock licensing) cost money or credits, so nobody has been asked to spend them yet.
- **Another process was editing the Figma file** while this work happened (frames labelled "Pass 4" to "Pass 10" appeared; the Export screen changed between screenshots). Nothing on this machine does it (no other Claude session, no schedules, no cron). It is probably another chat. If it is still running it may collide with changes; stop it before doing more Figma work.
- Figma's API cannot save a named version. Before any big Figma change, save one by hand (File > Save to version history).

## How to run the build later

The whole build is encoded as a multi-agent workflow in [tools/workflows/ios-foundation.js](../tools/workflows/ios-foundation.js). See [tools/workflows/README.md](../tools/workflows/README.md). Short version: open this repo in Claude Code with the Figma connector enabled and say "run the workflow in tools/workflows/ios-foundation.js". It researches (5 agents), reads Figma into specs (3 agents), freezes a Swift contract, builds the pure-Swift core + app shell + plan docs, then reviews everything adversarially (6 lenses, 2 skeptics per finding) and writes an honest `docs/STATUS.md`.

The first run was started and stopped before any agent finished; only the design screenshots it fetched exist (kept outside the repo because they showed the old sample data).

## Next steps, in order

1. Run the foundation workflow (above). Read `docs/STATUS.md` it writes.
2. Add a GitHub Actions macOS workflow (`xcodegen generate` then `xcodebuild build`) so the first real compile happens in CI. This is the only real compile check available without a Mac. Confirm the runner image and Xcode 26 availability first.
3. Vertical slice workflow: property → stay → capture → review → PDF/ZIP export → share.
4. Onboarding, settings, paywall and entitlements (StoreKit 2).
5. Pick the final name, then register the bundle id, create the App Store Connect record, and set up TestFlight (needs a paid Apple Developer account; verify the current price and enrollment steps on developer.apple.com).
6. Privacy policy and terms (photos and precise GPS): US state privacy laws and Canada (PIPEDA, Quebec Law 25). Take this to a professional.

## Open decisions owed by the owner

Final app name; market and currency details beyond "US and Canada first"; Apple Developer account type (individual or organization); whether to spend credits on warm replacement photos; whether to bundle the Fraunces and IBM Plex Mono font files now.
