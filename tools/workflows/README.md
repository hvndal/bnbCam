# Workflows

`ios-foundation.js` is a Claude Code **Workflow** script: a deterministic fan-out of sub-agents that builds the iOS foundation. It is saved here so the build can be run later from any session.

## Run it

1. Open this repo in Claude Code (any machine), with the **Figma connector** enabled (the design agents read the Figma file `3nH5SjFK581zba2yJK8QLY`; they never write to it).
2. Say: `Run the workflow in tools/workflows/ios-foundation.js`. Claude calls the Workflow tool with `scriptPath` pointing at this file. Workflows only run when you ask for multi-agent work in your own words or have ultracode on.
3. Expect roughly 50 to 70 agents and a long run. Progress shows in `/workflows`.

The script writes to the repo (docs, `Packages/BnbCamCore`, app shell) and never commits, pushes or installs anything.

## What it does, in phases

| Phase | Agents | Output |
|---|---|---|
| Research | 6 (SDK, capture and evidence, export, StoreKit, tooling, localization) | `docs/research/*.md` with sources |
| Design specs | 3 (shell/home/settings, capture/review, export/paywall/handoff) | `docs/design/*.md` + PNGs in `docs/design/refs/` |
| Contract | 1 architect + 2 reviewers + fixer | frozen models, protocols, routes, ownership map |
| Foundation | 4 (pure-Swift core + tests, app shell + theme + fakes, localization layer with wave-1 String Catalogs, plan docs) | `Packages/BnbCamCore`, `BnbCam/`, `BnbCam/Resources/*.xcstrings`, `docs/PLAN.md` etc. |
| Review | 7 lenses (incl. i18n readiness), then 2 skeptics per blocker/major finding, then fixers | confirmed fixes only |
| Critic | 1 | `docs/STATUS.md`: honest report of what was and was NOT verified |

There is no compiler on the dev machine, so the review phase is adversarial reading plus Python cross-checks of the algorithms (SHA-256, CRC-32, ZIP layout). Nothing it produces counts as built until a macOS CI run or an Xcode build says so.

## Editing the script

- `ROOT` at the top is the repo path (`/mnt/storage/Android/bnbCam`). Change it if the repo moves.
- `CONTEXT` holds every hard rule given to every agent: stack, evidence promises, design tokens, pricing ladder, and the **audience and locale rule** (global, US and Canada first; no India-specific data). Edit rules there, not in individual prompts.
- To iterate without resending the script, edit this file and call the Workflow tool again with `scriptPath`.

## History

- 2026-12-02: first run started and was stopped before any agent finished. Partial design screenshots from it were not kept in the repo because they showed the old sample data.
