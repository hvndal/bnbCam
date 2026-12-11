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
- Original files are never modified; the date/time/place stamp is drawn only in the PDF.
- No photo-library permission (PhotosPicker); camera required, location optional.
- Translations ship as final; the owner does not want native-review gating.

## Next

1. Get the CI build green and fix any compile errors it reports.
2. TestFlight on a real iPhone (camera, video sound, location, export).
3. Owner steps in `docs/APP-STORE-SUBMISSION.md`: developer account, bundle id, privacy and support URLs, export screenshots from Figma, upload with fastlane.
