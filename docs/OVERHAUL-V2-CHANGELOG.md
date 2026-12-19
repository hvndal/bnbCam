# BeforeCam 2.0 overhaul: slice 1

Branch `claude/blissful-gauss-wzetmr`, based on `9e49faf`.

**Status:** first slice only. Nothing has been compiled, run on a simulator or device, or built by CI. CI is blocked by the GitHub account's billing (see Not verified).

## What changed

### Brand and tokens
- `BeforeCam/Design/Theme.swift`: five tokens added (`royalLift`, `royalDeep`, `ember`, `sealGlow`, `oatLight`). `brandGradient` and `storeGradient` now run royalLift, royal, royalDeep. They were flat royal. This reverses the December 2026 "flat colour, no gradients" rule in `docs/PROJECT-STATE.md` (see Owner decisions).
- `StoreHeadline`: the subtitle on the royal backdrop is full cream. At 0.82 it fell to 3.7:1 on the royalLift stop in dark mode. No call site uses that path yet.
- `BeforeCam/Design/Backdrop.swift` (new): `BCBackdrop` (iOS 18 `MeshGradient` for the hero, adaptive canvas), `GrainOverlay` (tiled grain, overlay blend, 0.05 light and 0.07 dark), and `SealRing`.

### Screens
- **Stays list** (`StaysListView.swift`): brand canvas and grain behind the list. Plain `bgPrimary` under Reduce Transparency, as before.
- **Paywall** (`PaywallView.swift`): 280 pt brand hero with grain, fading out under the content. Cream title. Opaque card under the limit banner. Cream rim on the BrandMark so its royal half reads on the royal hero.
- **Capture** (`CaptureView.swift`, `Views/Capture/SealMomentOverlay.swift` new): seal moment after each successful seal (ring, then check, then fade over 0.9 s). Reduce Motion gets a 0.15 s check fade. Non-blocking and hidden from VoiceOver. No save, StoreKit or plan logic changed.
- **Splash** (`SplashRevealView.swift`): the "ready" line is 16 pt callout at full cream (contrast fix).
- **Compare** (`CompareView.swift`): active chip is royal to royalDeep (contrast fix: white on the chip went from 5.2:1 to 12.0:1).

### Assets
- `BeforeCam/Resources/Assets.xcassets/GrainTile.imageset`: 256 px seamless grain from `tools/redesign/make_assets.py` (seed 20261219, Pillow only).
- `marketing/v2/PROVENANCE.md`: source, parameters and licence position for each generated or edited file.
- `tools/redesign/assets/`: grain preview, and `WelcomeArt-expanded.png` (Adobe generative expand). Neither is used by the app.

### Figma (file `UMXOue1AAXoBUvdNKETNMI`)
- Added pages `v2 / Foundations` and `v2 / Screens`.
- Extended the Color and Dimension variable collections (no variables removed). Added a Motion collection (18 variables).
- Added styles: `BC/Gradient/hero`, `canvasLight`, `canvasDark`, `cta`, `glassStroke`, `seal`, and `BC/Elevation/e1` to `e4`.
- Added one token-validation frame, `01 Stays / Light / iPhone 17 Pro`. Its content is placeholder booking-app UI ("Reserve stay", Explore/Trips/Profile tabs), not BeforeCam's Stays screen. It shows the colour and glass tokens only. No faithful render of the slice 1 look exists yet.
- Saved a baseline version, "Before v2 foundations", for rollback.

## Verified
- `python3 tools/l10n/check_catalog.py --catalog BeforeCam/Resources/Localizable.xcstrings --strict`: no problems (450 keys, 52 locales). No new `L()` keys were added.
- `python3 -m unittest discover -s tools/l10n -p 'test_*.py'`: 8 tests, OK.
- Swift syntax, tree-sitter Swift grammar: 0 syntax-error nodes in the 39 Swift files at `HEAD` and in the 41 files in the working tree, with a self-test showing the detector flags broken input. This is a syntax check only. It does not type-check and cannot see SwiftUI types.
- Every `BC.Color` and `BC.Motion` name used by the changed code exists in `Theme.swift`. `UIColor(hex:)` exists.
- Contrast, computed from the final colours with WCAG luminance and sRGB alpha blending. The new text passes at its worst stop, except the open items below.
- `GrainTile.png`: 256 × 256 greyscale, identical SHA-256 across repeated runs, no visible seam at the wrap.
- Adversarial review: verdict FAIL on two important contrast findings. Both were fixed (Splash, Compare). Remaining findings are listed below.

## Not verified
- **Nothing compiled.** No Xcode or Swift toolchain on the machine used. `*.xcodeproj` is git-ignored, so the new files join the target only after `xcodegen generate`. A macOS build is the first real check.
- **Nothing rendered.** No simulator or device run. Layout, safe areas, overscroll, Dynamic Type and Reduce Transparency are unchecked.
- **CI is not running.** GitHub reports that recent account payments failed or the spending limit needs increasing, so the `strings` and `build` jobs never start. The fix is in the account's Billing & plans settings.
- **Figma** frames were checked by screenshot and computed contrast. Not checked on device. `MeshGradient` is code-only and cannot be represented in Figma.
- `tools/redesign/build_overhaul_prompt.py --check` now reports stale facts, as it should: section 1 describes the pre-slice repo. Regenerate the prompt against the new baseline before the next slice.

## Motion
- Hero backdrop (paywall): the mesh drifts slowly. The centre point and edge midpoints move on 6 to 11 s sine cycles, corners fixed (`BCBackdrop.driftedPoints`, `TimelineView` at 30 fps). Still under Reduce Motion.
- Every `BCBackdrop` eases in over about 0.95 s (`BC.Motion.slowReveal`); instant under Reduce Motion.
- Seal moment on capture: ring draw, check spring, fade.
- Not done: drift on the Stays canvas, parallax, animated gradients on buttons, tab bar and onboarding motion. Existing `softReveal` entrances are unchanged. None of this has been seen running.

## Upgrade pass 2 (touch, canvas, flow)
Prompt: `tools/redesign/BEFORECAM_UPGRADE_PROMPT.md`, built by `tools/redesign/build_upgrade_prompt.py` (about 3,400 words, roughly 7 pages at 500 words a page). Upgrade of the existing design, not a redesign.
- `PressableCardStyle` on stay cards, the latest-seal banner, Timeline photo tiles and paywall plan rows (they were `.plain`, with no press state).
- `cardScrollFade` on stay cards (fade and scale at the edges; off under Reduce Motion).
- Canvas glow drifts (13 s and 17 s cycles, 15 fps `TimelineView`; fixed under Reduce Motion).
- `.brandCanvas()` on Timeline, Reports, the "How sealing works" explainer and onboarding, so all tabs share one environment. The main Settings `Form` hides its grey (`scrollContentBackground(.hidden)`) and uses the canvas too; grouped rows stay opaque.
- Splash uses the hero mesh with grain, no fade-in.
- `Haptics.selection()` on tab change; paywall plan choice uses `.sensoryFeedback(.selection)`.
- Camera button: `FabPressStyle` (sink to 0.92, `pressDown`) and a breathing `FabHalo` that stops once the free proof is used.
- `PrimaryButtonStyle` gets a top-lit white sheen (0.20 to 0).
- Seal-banner shield bounces once (`symbolEffect`).
- Not compiled or run. Syntax-only check (tree-sitter) passed. Check on device: the halo against first-proof conversion, `scrollTransition` hitches, the 15 fps canvas energy cost, and the press style inside `NavigationLink`.

## Open items
1. `brandGradient` is now royal to royalDeep (white labels 12:1). The spec 3.2 CTA recipe (white highlight, royal shadow) is not built.
2. The seal moment plays over the full camera preview. Spec 5.7 places it on the thumbnail layer.
3. The splash opens on royalLift over a flat `#1B2C85` launch background. The middle stop matches; the top does not.
4. Reduce Transparency fills with `bgPrimary`, not the spec's `bgSecondary`. Deliberate: those users see the screen they had before.
5. `make_assets.py` imports Pillow, which the repo does not declare. Dev tool only.
6. `GettingStartedGuide.swift:160-166` AddPlaceCard footnote is 4.48:1 on the oat canvas. Outside this slice.
7. Nothing compiled or rendered, so every item above is unconfirmed on device.

Fixed in the follow-up pass: paywall hero is 300 pt and opaque to 216 pt (title cannot fade); empty-state subtitle uses `labelPrimary` at 0.85; "Sealed" is announced to VoiceOver on each seal (existing `seal.sealed` key); `GrainTile` has 2x and 3x tiles; small white labels on `brandGradient` no longer drop to 5.2:1.

## Owner decisions
1. **Brand rule.** `docs/PROJECT-STATE.md` says "flat colour, no gradients". This slice overturns it. Confirm the change, or revert the gradient tokens and the backdrops.
2. **WelcomeArt-expanded.png.** Generated with Adobe. The Adobe terms for the account were not reviewed. The source painting's origin is not recorded, and an uploaded copy of it remains in the Adobe cloud account. Confirm the licence, and delete the cloud copy if it should not be kept.
3. **Palette.** Plum is omitted (palette rule). `canvasDark` `#0E1330` is off-palette and kept, per spec.
4. **Still open from the earlier prompt:** default billing on the paywall, the trial experiment, the Pro lever list, and Family Sharing.

## Next steps
1. On macOS: `xcodegen generate`, then build and run the unit tests. Fix what the compiler reports first.
2. Look at the Stays list, paywall, capture seal and splash on a device, in light and dark, with Reduce Transparency and Reduce Motion on.
3. Re-generate the overhaul prompt against this baseline, then start the next slice: paywall triggers, the tab bar, widgets, Protected Nights. Onboarding is already 3 steps in code (`stepCount = 3`), so the earlier "7 to 4 steps" item is moot.
