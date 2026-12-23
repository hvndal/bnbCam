# Project state

Last updated: 2026-12-05. This page is older than the plans, onboarding and Expo work. For the current state and every step, read README.md, "Start here".

## What this is

**BeforeCam**: an iPhone app that takes sealed check-in and check-out photos and videos of any place you stay or rent, room by room, and exports a proof report. One flow for guests, tenants, hosts and landlords. Local-only (no account, no backend).

## Status

| Area | State |
|---|---|
| Design | Figma file `UMXOue1AAXoBUvdNKETNMI` (BeforeCam design system, Liquid Glass screens, 50-locale screenshots). Approved by the owner on 2026-12-05. |
| Swift code | Full v1 written: stays, guided capture with live stamp, sealing chain, evidence detail with verify, compare, export (PDF + ZIP + share sheet), timeline, reports, settings, onboarding. |
| Compiled | Not on the dev machine (Linux, no Xcode). The `iOS build` GitHub Actions workflow is the first compile; check its result on the PR. |
| Localization | 134 strings × 52 languages in `BeforeCam/Resources/Localizable.xcstrings`; permission prompts in `InfoPlist.xcstrings`. `tools/l10n/check_catalog.py --strict` passes. |
| App Store | Metadata for 50 locales in `fastlane/metadata`; screenshots in Figma; privacy manifest; privacy policy text. Remaining owner steps in `docs/APP-STORE-SUBMISSION.md`. |

## Key decisions

- Name **BeforeCam**, bundle id `com.beforecam.app` (confirm before registering; it cannot change after the first upload).
- iOS 18.0 minimum, built with Xcode 26; Liquid Glass (`glassEffect`) on iOS 26 with a material fallback.
- Swift 5 language mode, zero third-party dependencies, XcodeGen project.
- Sealing: `seal = SHA256(previous + "\n" + canonical metadata + "\n" + fileHash)`, genesis 64 zeros. Notes and the damage flag are not sealed. Sealed captures can only be deleted with their whole stay; imported photos are marked not sealed and can be deleted.
- Original files are never modified. The date/time/place stamp is only ever on a separate copy (photo proof JPEG, stamped video) or in the PDF.
- One action colour: `BC.Color.action` (rust) marks the main button and nothing else. See `docs/SCREEN-AUDIT.md`.
- No photo-library permission (PhotosPicker); camera required, location optional.
- Translations ship as final; the owner does not want native-review gating.

## Brand (December 2026)

- Logo: painted portrait (side profile, phone raised) on royal blue with an oat label reading "BeforeCam / FOR RENTAL PROOFS". It is the app icon (`AppIcon.appiconset`: light, dark with a dark label, tinted grayscale), `BrandMark`, and `marketing/app-icon-1024.png`.
- Palette (gradients are allowed since the overhaul: `BCBackdrop` hero and canvas, `brandGradient` royal to royalDeep, grain; see `docs/OVERHAUL-V2-CHANGELOG.md`): royal `#1B2C85`, ink `#101A4D`, oat `#E9DFC9`, cream `#F8F2E4`, oat shadow `#CDB98F`, rust `#B5562B`. Tokens are in `BeforeCam/Design/Theme.swift` (`BC.Color`). `brandGradient` and `storeGradient` are real gradients now.
- Headlines use the system serif (`BC.Typeface.display`). The logo wordmark is Bogart Bold from Adobe Fonts, which cannot be bundled inside an app.
- Paintings in the asset catalog: `PlanSingle`, `PlanDuo`, `PlanTrio`, `PlanPortfolio` (plan picker) and `RoleOwner`, `RoleManager`, `RoleGuest` (role picker), plus `WelcomeArt`.
- Motion: screens change with `AnyTransition.pageTurn` (onboarding steps) and `.stageChange` (launch, onboarding, app) on `BC.Motion.page`; main buttons give a soft press-down haptic and each new screen a light landing haptic. Reduce Motion gets a cross-fade.
- Not yet updated to the new brand: the Figma file, the App Store screenshots, and the other files in `marketing/`.

## Next

1. Get the CI build green and fix any compile errors it reports.
2. TestFlight on a real iPhone (camera, video sound, location, export).
3. Owner steps in `docs/APP-STORE-SUBMISSION.md`: developer account, bundle id, privacy and support URLs, export screenshots from Figma, upload with fastlane.
