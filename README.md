# bnbCam (iOS)

An iPhone app for short-term-rental hosts: before and after photos of every room, stamped with tamper-evident metadata, compiled into an evidence pack (PDF + ZIP with a SHA-256 manifest) for damage claims. Global audience, United States and Canada first. Working design name: StayShot (final brand name not chosen yet).

> **Status: starter only. Nothing in this repo has been compiled or run.** There is no Mac, Xcode or Swift toolchain on the development machine. See [docs/PROJECT-STATE.md](docs/PROJECT-STATE.md) for what exists, what was decided and what comes next.

## Start here

- [docs/PROJECT-STATE.md](docs/PROJECT-STATE.md): decisions, pricing ladder, design tokens, known gaps, next steps.
- [docs/LOCALE-AND-AUDIENCE.md](docs/LOCALE-AND-AUDIENCE.md): the global / US-Canada-first rules (no region-specific defaults).
- [docs/localization/LANGUAGES.md](docs/localization/LANGUAGES.md): the multi-language plan (English variants, French, German, Spanish, Italian, Japanese first) and the `tools/l10n` checker.
- [tools/workflows/README.md](tools/workflows/README.md): how to run the multi-agent build workflow later.
- Design: Figma file key `3nH5SjFK581zba2yJK8QLY`; screenshots in `docs/design/`.

## Open in Xcode (needs a Mac or a cloud macOS build)

1. `brew install xcodegen`
2. From the repo root: `xcodegen generate`
3. Open `BnbCam.xcodeproj` and run.

The Xcode project is generated from `project.yml`, so edit that file rather than the `.xcodeproj` (which is git-ignored). Building and running iOS apps needs Xcode 26 or later on macOS; Apple requires Xcode 26 / the iOS 26 SDK for App Store uploads since 2026-04-28.
