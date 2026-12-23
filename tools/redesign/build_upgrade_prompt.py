#!/usr/bin/env python3
"""
BeforeCam upgrade prompt builder (pass 2: "it already earns money, make it feel like it").

Writes a ~10 page, high information-per-word Markdown prompt for an AI agent that UPGRADES the
existing SwiftUI app. It is not a redesign: every item keeps the current screens, copy, palette,
evidence/sealing logic and StoreKit code, and changes only flow, backdrop, touch and motion.

    python3 tools/redesign/build_upgrade_prompt.py            # writes BEFORECAM_UPGRADE_PROMPT.md
    python3 tools/redesign/build_upgrade_prompt.py --stats    # words and pages per section
    python3 tools/redesign/build_upgrade_prompt.py --stdout
"""
from __future__ import annotations
import argparse, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
WORDS_PER_PAGE = 500
S: list[tuple[str, str]] = []

def section(title):
    def deco(fn):
        S.append((title, fn().strip()))
        return fn
    return deco

@section("0. Contract")
def _():
    return """
**Role.** You upgrade an app that already ships and earns. Users know it. A change that makes them
re-learn it is a regression. Judge every edit by one question: *would a returning user notice it
as "nicer" without noticing it as "different"?*

**Not allowed.** New screens, new copy keys, palette changes (plum stays omitted), StoreKit, sealing,
hashing, Secure Enclave, evidence storage, onboarding step count, tab order, paywall prices.
**Allowed.** Backgrounds, press and scroll behaviour, haptics, motion timing, symbol effects, spacing
inside existing components, and re-using tokens already in `BC`.

**Hard rules.**
1. Reduce Motion: no looping or travelling motion; state changes fade or snap. Reduce Transparency:
   plain `bgPrimary`, no grain. VoiceOver order and labels unchanged.
2. White text on any gradient must hold 4.5:1 at its lightest stop (use `brandGradient`, which stops at
   `royal`; never `royalLift` under small text).
3. Nothing animates on the capture path before the shutter has fired and the file has hashed.
4. One new motion idea per screen. Two competing ones is noise.
5. Every Swift change must be syntax-checked; nothing here has been compiled on a Mac. Say so.
"""

@section("1. What a paying user feels, screen by screen")
def _():
    return """
Read this as the user's inner monologue on first launch, day 3 and day 30. Each row names the
feeling, the cause in the app today, and the one fix.

| Moment | What they feel now | Cause | Upgrade |
|---|---|---|---|
| Cold launch | "A logo, then a wait." | Splash was flat `StoreBackdrop`; seal check draws once | Hero mesh with ember bloom and grain, no fade-in (launch screen is already royal), check draws as before |
| Onboarding 1-3 | "Pages, not a path." | Flat oat, same page-turn each step | Same canvas as the app so the hand-off is seamless; keep `stepAdvance` haptic |
| First Stays list | "Empty room." | Static gradient | Glow drifts over 13 s and 17 s, grain stops banding |
| Tapping a stay | "Did it register?" | `.buttonStyle(.plain)`: zero press state | `PressableCardStyle`: sink to 0.985, dim to 0.94, snappy spring back |
| Scrolling stays | "Flat list." | No edge behaviour | `scrollTransition`: cards ease to 0.55 opacity and 0.97 scale at the edges |
| Switching tabs | "Silent." | No feedback on tab change | `Haptics.selection()` on `selectedTab` change |
| Camera button | "Nice, but is it for me?" | Static circle, `.plain` | Press sinks to 0.92 with `pressDown`; breathing halo until the first free proof is used |
| Seal moment | "It worked." | Already ring plus check plus announcement | Unchanged. Do not touch. |
| Timeline, Reports, Settings | "A different app." | Flat `bgPrimary` | `.brandCanvas()` on Timeline and Reports scroll views and the Settings form background |
| Paywall plans | "Which one is picked?" | Scale 1.01 only | Press sink plus `.sensoryFeedback(.selection)` when the selected plan changes |
| Primary buttons | "Pill." | Flat gradient | Top-lit sheen: white 0.20 to 0 from top to centre |

**Day 30 test.** A host with 12 stays scrolls, taps, switches tabs, opens Reports. Nothing should
require a second look; everything should answer a touch.
"""

@section("2. Background gradient system")
def _():
    return """
One canvas, three intensities. The goal is depth you feel, not a picture you see.

**Layers, bottom to top.** (a) `bgPrimary` fill so Reduce Transparency has an exact fallback;
(b) adaptive linear gradient; (c) one radial glow; (d) grain tile overlay.

| Kind | Where | Stops | Glow | Motion |
|---|---|---|---|---|
| `.hero` | Splash, paywall header | `MeshGradient` 3x3, royalDeep to royal to royalLift, ember highlight | ember radial 0.35 | centre and edge-mid points drift on 6 to 11 s sine cycles |
| `.canvas` light | Stays, Timeline, Reports, Settings, Onboarding | oatLight to cream to oat, top to bottom | ember 0.07, bottom trailing | glow centre wanders 10% x and 6% y on 13 s and 17 s cycles |
| `.canvas` dark | same | `#0E1330` to bgPrimary to royalDeep | royalLift 0.22, top leading | same |

**Rules.**
- Glow cycles are coprime-ish (13, 17) so the loop never visibly repeats.
- `TimelineView(.animation(minimumInterval: 1/15))` for the canvas: the glow moves slowly, 15 fps is
  indistinguishable and keeps battery flat. Hero stays at 30 fps.
- Grain: tiled `GrainTile`, overlay blend, 0.05 light and 0.07 dark. It exists to stop banding on
  8-bit dark blues. Never raise it to add "texture".
- Content never sits on the glow centre. Cards use opaque `bgSecondary`; text contrast is computed
  against `bgSecondary`, not against the gradient.
- `.brandCanvas()` is the only way a screen opts in. Using `BCBackdrop` directly is for hero
  surfaces only.
- A `List` or `Form` needs `.scrollContentBackground(.hidden)` before a custom background shows.
  If the screen is not already hiding it, leave the screen alone and report.
"""

@section("3. Touch and haptics")
def _():
    return """
Touch is the cheapest premium signal. Apple's own apps answer every tap within one frame.

**Press states (visual).**
- Card or row: scale 0.985, opacity 0.94, `BC.Motion.snappySpring` (0.34 / 0.78). No shadow change
  (it costs a layer re-rasterisation).
- Primary button: scale 0.97 (existing), `pressDown` haptic (existing), plus the sheen overlay.
- Round floating button: scale 0.92, `pressDown` on touch-down only.
- Reduce Motion: cards keep the opacity dip, drop the scale.

**Haptic map** (use `Haptics`, never raw generators in views).

| Event | Haptic | Rationale |
|---|---|---|
| Tab change | `selection` | Light tick, matches system tab feel |
| FAB touch-down | `pressDown` | Physical button |
| Shutter fired | `shutter` (existing) | Unchanged |
| Hash and seal complete | `sealConfirmed` (existing) | The money moment; never dilute it |
| Paywall plan changes | `.sensoryFeedback(.selection)` | Confirms the choice |
| Purchase succeeds | `success` (existing) | Unchanged |
| Card tap | none on touch-down | Cards live in scroll views; a scroll start must not buzz |

**Budget.** At most one haptic per user action. Never haptic on appear, on scroll, or on a timer.
Never two within 120 ms.

**Hit targets.** 44 x 44 pt minimum. The 58 pt FAB and its halo ring (non-interactive,
`allowsHitTesting(false)`) must not enlarge or shrink the tap area.
"""

@section("4. Motion language")
def _():
    return """
Motion tells the user what is the most important thing right now. Current tokens are kept; this pass
only adds three behaviours and removes none.

| Token | Spec | Use |
|---|---|---|
| `slowReveal` | timing curve, 0.95 s | Backdrop and hero eases in |
| `gentleSpring` | 0.56 / 0.84 | Content entrances (`softReveal`) |
| `snappySpring` | 0.34 / 0.78 | Press release, toggles |
| `page` | 0.78 / 0.88 | Page turns |

**New behaviours.**
1. **Scroll fade.** `scrollTransition(axis: .vertical)`: `opacity` 1 to 0.55, `scale` 1 to 0.97 when
   not `phase.isIdentity`. Stay cards only. Disabled under Reduce Motion.
2. **Symbol bounce.** `.symbolEffect(.bounce, value: revealed)` on the latest-seal banner shield,
   once, when the list first appears.
3. **FAB halo.** A 2 pt ring scales 1 to 1.55 and fades 0.7 to 0 over 2.4 s, `repeatForever`, only
   while `FreeProof.isUsed == false`. After the first proof it disappears for good. It is an
   invitation, not a nag, so it must stop once the free proof is used.

**Never.** Parallax on text, springy overshoot on lists, shimmer on buttons, auto-playing loops on
the paywall price area, any motion on the capture preview before the shutter.
"""

@section("5. Screen flow (the story, not the sitemap)")
def _():
    return """
The flow is already right: splash, three onboarding steps, free first proof, paywall. The upgrade
makes the hand-offs continuous so it reads as one journey.

1. **Splash to onboarding.** Both sit on the royal family; keep the check mark's draw and hold, then
   cross-fade (existing). The hero mesh must already be running at frame 0 (`animatesIn: false`).
2. **Onboarding to Stays.** Onboarding adopts `.brandCanvas()`, so the canvas does not change at the
   hand-off and only content moves.
3. **Stays to capture.** The FAB is the only element that changes shape (halo off after first proof).
4. **Capture to seal.** Untouched. Seal ring, check, haptic, announcement.
5. **Seal to paywall.** After the first free proof the paywall appears. Its hero is `.hero`; the
   canvas below it is the same oat as the app, so it feels like the app, not an ad.
6. **Tab to tab.** Same canvas on all four, so switching tabs changes content, never environment.

**Anti-patterns.** A different background colour per tab; any tab with a flat colour next to one
with a gradient; a modal with its own backdrop style.
"""

@section("6. Implementation plan")
def _():
    return """
Small, syntax-safe, individually revertable. All in `BeforeCam/`.

| # | Change | File | Risk |
|---|---|---|---|
| 1 | `PressableCardStyle`, `FabPressStyle`, `CardScrollFade`, `.cardScrollFade()` | `Design/Theme.swift` | Low |
| 2 | Sheen overlay on `PrimaryButtonStyle` | `Design/Theme.swift` | Low |
| 3 | Canvas glow drift; `BrandCanvas` modifier; `BCBackdrop(animatesIn:)` | `Design/Backdrop.swift` | Low |
| 4 | Stay cards and seal banner: press style, scroll fade, symbol bounce; canvas via `.brandCanvas()` | `Views/Stays/StaysListView.swift` | Low |
| 5 | Timeline and Reports backgrounds; photo tile press style | `Views/Timeline`, `Views/Reports` | Low |
| 6 | "How sealing works" explainer canvas (a ScrollView). The main Settings `Form` also hides its grey and takes the canvas | `Views/Settings/SettingsView.swift` | Low |
| 7 | Tab haptic, FAB style and halo | `App/BeforeCamApp.swift` | Low |
| 8 | Splash hero backdrop | `Views/Launch/SplashRevealView.swift` | Low |
| 9 | Onboarding canvas | `Views/Onboarding/OnboardingView.swift` | Low |
| 10 | Paywall plan press style and selection haptic | `Views/Paywall/PaywallView.swift` | Low |

**Verification (no Mac available).** `tools/l10n/check_catalog.py --strict`; tree-sitter parse of
every Swift file against HEAD with zero new error nodes; manual check that every referenced token
and initialiser exists. State plainly that none of it is compiled or rendered.
"""

@section("7. Acceptance and open risks")
def _():
    return """
**Done when.** On a device, light and dark, Reduce Motion on and off, Reduce Transparency on and off:
1. Every card, row and plan answers a touch visibly within one frame.
2. The glow is perceptible only when you look for it, and never when you read.
3. All four tabs share an environment; switching tabs ticks once.
4. The FAB halo vanishes after the first free proof.
5. No text on a gradient drops below 4.5:1.
6. Scroll is 60 fps on the oldest supported device (profile the 15 fps timeline with Instruments).

**Known risks, each unverified.**
- The main Settings screen is a `Form` using `scrollContentBackground(.hidden)`; check on device that grouped rows
  stay opaque and legible in dark mode.
- `scrollTransition` inside a `ScrollView` with `LazyVStack` is fine; inside `VStack` it still
  works but evaluates all rows.
- `symbolEffect(.bounce, value:)` fires when `value` changes. It is bound to `revealed`, so it plays
  once. If `revealed` ever resets it will replay.
- Re-check `PressableCardStyle` inside `NavigationLink`: the style must be on the link, not the label.
- The `.brandCanvas()` TimelineView runs per screen. If four screens are alive in a `TabView` they
  all tick. Confirm the cost in Instruments; pause off-screen tabs if it shows.

**Brand rule.** `docs/PROJECT-STATE.md` still says "flat colour, no gradients". The owner has asked
for gradients; update the document.
"""


@section("8. Users: who they are and what they judge")
def _():
    return """
The app earns from hosts and property managers who document a stay before and after guests. They are
not design people. They judge the app by three silent tests, in this order.

1. **Trust (first 10 seconds).** "Will this hold up if a guest disputes a claim?" Trust is carried by
   restraint: calm colour, no jitter, nothing that looks like an ad. The upgrade must raise polish
   without raising volume. A glow that is noticed is a glow that is too strong.
2. **Speed (first proof).** "Did it capture and did it save?" Anything that delays the shutter or the
   seal confirmation costs conversion. Hence rule 3: no motion on the capture path before the file
   has hashed.
3. **Effort (day 3 onward).** "Do I have to think?" Press feedback, consistent environments and one
   haptic per action remove the small doubts that make an app feel unfinished.

**Personas.**

| Persona | Device | Context | What matters |
|---|---|---|---|
| Solo host, 1 to 3 properties | iPhone 13 to 16, one hand | Doing turnover in 20 minutes | Big targets, instant response, shutter that never lags |
| Co-host or cleaner | Older iPhone, bright light | Outdoors, quick | Contrast, haptics (screen hard to see in sun) |
| Property manager, 10+ units | Newer iPhone and iPad | Desk review of reports | Timeline and Reports feel as good as capture |
| Accessibility user | Any, Reduce Motion or VoiceOver on | Same jobs | Nothing lost when motion is off |

**What each persona would say in a review.** Solo host: "feels solid." Cleaner: "I can tell it
saved." Manager: "looks like a real product." Accessibility user: "nothing is hidden behind an
animation." Those four sentences are the acceptance criteria in plain words.
"""

@section("9. Per-screen specification")
def _():
    return """
For each screen: what exists, what changes, what must not change.

### 9.1 Splash
- Exists: BrandMark emblem, animated seal check (about 0.9 s), ready line (callout semibold, cream).
- Changes: backdrop is the `.hero` mesh plus grain with `animatesIn: false`. No other change.
- Must not: the check timing, the ready line contrast, the hand-off to onboarding.

### 9.2 Onboarding (3 steps)
- Exists: oat background, page-turn transitions, `stepAdvance` haptic, `StoreBackdrop` kept at opacity
  0 for an unused `onBlue` state.
- Changes: base becomes the brand canvas so splash, onboarding and Stays share an environment.
- Must not: step count, copy, the primary button, language picker behaviour.

### 9.3 Stays
- Exists: canvas backdrop, `StayCard` links, latest-seal banner, empty state, New Stay sheet.
- Changes: card links use `PressableCardStyle`; `cardScrollFade` on cards; shield bounces once; canvas
  glow drifts.
- Must not: card layout, swipe or context actions, the banner copy.

### 9.4 Timeline
- Exists: flat `bgPrimary` on two ScrollViews (list and empty state), photo tiles as buttons.
- Changes: `.brandCanvas()` on both; photo tiles get the press style.
- Must not: the tile delete badge hit area (the red circle must stay independently tappable).

### 9.5 Reports
- Exists: flat `bgPrimary`.
- Changes: `.brandCanvas()`.
- Must not: export and share flows.

### 9.6 Settings and "How sealing works"
- Changes: the explainer ScrollView and the main `Form` (with `scrollContentBackground(.hidden)`) get `.brandCanvas()`.

### 9.7 Capture
- Changes: none. The seal moment shipped in pass 1 is final.

### 9.8 Paywall
- Exists: `.hero` header, billing switcher, four plan rows (1, 2, 3, unlimited properties by monthly,
  yearly, lifetime; lifetime is the default), purchase button, restore.
- Changes: plan rows use the press style and a selection haptic when the choice changes.
- Must not: prices, defaults, product ids, any StoreKit call.

### 9.9 Floating camera button
- Exists: 58 pt `brandGradient` circle, bottom 86 pt.
- Changes: press sink with `pressDown`; halo ring until the first free proof is used.
- Must not: tap area, position, accessibility label.
"""

@section("10. Token reference")
def _():
    return """
Use only these. If you need a new value, stop and report.

**Colour** (`BC.Color`; `SwiftUI.Color` for the system type inside `BC`).

| Token | Light | Dark | Use |
|---|---|---|---|
| royal | 1B2C85 | brand lift | Primary action base |
| royalDeep | 0B1238 | 05081A | Gradient floor |
| royalLift | 2E45B8 | 4A62D8 | Glow only, never under small text |
| ember | D9703A | F29A62 | Warm highlight, 0.07 to 0.35 alpha |
| oatLight / cream / oat | FFF8E8 / F8F2E4 / E9DFC9 | 2A3166 / dark equivalents | Canvas stops |
| sealGlow | 34D98A | 6FF0B0 | Seal confirmation only |
| bgPrimary / bgSecondary | cream / FFFDF8 | 090C1F / 13183A | Fallback and opaque cards |

**Space.** xxs 4, xs 8, sm 12, md 16, lg 20, xl 24, xxl 32. No raw numbers except hit targets and the
halo geometry.

**Motion.** See section 4. No new curves.

**Contrast gate.** Compute, do not eyeball: relative luminance of text over the lightest gradient stop it
touches. White on `brandGradient` is 12:1 at the top (royal). White on `royalLift` is 5.2:1 in dark mode, so
it is banned for small text.
"""

@section("11. Accessibility matrix")
def _():
    return """
| Setting | Canvas | Cards | FAB | Haptics |
|---|---|---|---|---|
| Default | Glow drifts, grain on | Press sink, scroll fade | Halo until first proof | On |
| Reduce Motion | Glow fixed at t = 0 | Opacity dip only, no scale, no scroll fade | No halo | On |
| Reduce Transparency | `bgPrimary`, no grain, no glow layer fill | Unchanged | Unchanged | On |
| Increase Contrast | Cards keep opaque surfaces; separators stay | Unchanged | Unchanged | On |
| VoiceOver | Backdrops and halo are hidden from the tree | Labels unchanged | Label `capture.photo` unchanged | Announcements unchanged |
| Haptics disabled in system | Nothing to do; `Haptics` already no-ops | | | |
| Dynamic Type XXXL | No layout change; backdrop is not content | Cards grow, press unchanged | Fixed 58 pt | |

**Test script.** Turn each setting on in turn and walk Stays, a stay, Timeline, Reports, Paywall.
Record anything that moves under Reduce Motion, any text that loses contrast, any element VoiceOver
reads twice.
"""

@section("12. Performance and battery budget")
def _():
    return """
Backdrops are the only continuous work this pass adds, so budget them.

| Item | Budget | Check |
|---|---|---|
| Canvas timeline | 15 fps, one gradient plus one radial per tick | Instruments: SwiftUI, Core Animation FPS on an iPhone 12 |
| Hero timeline | 30 fps, paywall and splash only | Same |
| Grain | One tiled bitmap, no per-frame work | Allocations: single decode |
| Scroll fade | Per visible card, runs in the scroll pipeline | Hitches in the scroll trace under 5 ms |
| FAB halo | One animated layer | Idle power in Energy log |

**Rules.** A `TimelineView` stops when the view is off screen, so tabs not showing pay nothing. Do not add a
timer, `CADisplayLink` or `onReceive(Timer)`. If the energy impact on the Stays screen rises above the
pre-change baseline by more than 1 level, lower the canvas to 10 fps before removing the drift.

**Memory.** No new images. `GrainTile` already ships at 1x, 2x and 3x.
"""

@section("13. Anti-patterns and why users would notice")
def _():
    return """
| Anti-pattern | Why it hurts | Instead |
|---|---|---|
| Shimmer or pulse on a paying button | Reads as an ad, erodes trust | Static sheen, press sink |
| Haptic on scroll or timer | Feels broken | One haptic per deliberate action |
| Parallax on cards | Motion sickness, off-grid text | Fade and scale only |
| Gradient behind body copy | Unpredictable contrast | Opaque cards over the canvas |
| Different environment per tab | Feels like four apps | One canvas |
| Spring overshoot on lists | Jelly feel | Critically damped springs |
| Looping hero on paywall price | Distracts at the decision | Price area stays still |
| Full-screen confetti | Cheap | Seal ring and check only |
"""

@section("14. Rollout and measurement")
def _():
    return """
Ship behind no flag: the changes are visual, reversible by commit, and each is independent.

**Order.** (1) tokens and styles, (2) Stays, (3) Timeline and Reports, (4) tab haptic and FAB, (5) splash
and onboarding, (6) paywall. Stop after any step if anything misbehaves on device.

**Measure** (existing analytics only; add nothing that identifies a user).
- Day-1 to first-proof conversion: must not drop. This is the guard metric for the FAB halo.
- Paywall view to purchase: watch for a move after the plan press style. A drop means the change confused.
- Crash-free sessions: must not move.
- Session length on Stays and Timeline: a small rise is expected, not a goal.

**Rollback.** Every row in section 6 is one commit-sized edit. Revert the row, not the branch.

**What this prompt does not claim.** It does not promise revenue. It removes friction a returning user
already feels; whether that moves conversion is an experiment, not a result.
"""

def render():
    out = ["# BeforeCam upgrade prompt (pass 2)", "",
           "_Upgrade, not redesign. Generated by `tools/redesign/build_upgrade_prompt.py`._", ""]
    for t, b in S:
        out += [f"## {t}", "", b, ""]
    return "\n".join(out)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--stdout", action="store_true")
    ap.add_argument("--stats", action="store_true")
    ap.add_argument("--out", default=str(HERE / "BEFORECAM_UPGRADE_PROMPT.md"))
    a = ap.parse_args()
    if a.stats:
        tot = 0
        for t, b in S:
            w = len(b.split()); tot += w
            print(f"{w:5d} words  {w/WORDS_PER_PAGE:4.1f} pp  {t}")
        print(f"{tot:5d} words  {tot/WORDS_PER_PAGE:4.1f} pp  TOTAL")
        return
    txt = render()
    if a.stdout:
        sys.stdout.write(txt); return
    Path(a.out).write_text(txt, encoding="utf-8")
    print(f"wrote {a.out} ({len(txt.split())} words)")

if __name__ == "__main__":
    main()
