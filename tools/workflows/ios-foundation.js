export const meta = {
  name: 'ios-foundation',
  description: 'Research, read Figma into specs, freeze the Swift contract, build the pure-Swift core and app shell, then adversarially review it (no compiler on this machine)',
  whenToUse: 'First workflow of the bnbCam iOS build',
  phases: [
    { title: 'Research', detail: '6 researchers: SDK, capture and evidence, export, StoreKit, tooling, localization' },
    { title: 'Design specs', detail: '3 agents turn Figma screens into docs/design' },
    { title: 'Contract', detail: 'architect freezes models, protocols, ownership; two reviewers check it' },
    { title: 'Foundation', detail: 'core package, app shell, localization layer, plan docs in parallel' },
    { title: 'Review', detail: 'seven lenses, two-skeptic verification, targeted fixes' },
    { title: 'Critic', detail: 'what is missing, unverified or risky' },
  ],
}

const ROOT = '/mnt/storage/Android/bnbCam'
const FIGMA = '3nH5SjFK581zba2yJK8QLY'

const CONTEXT = [
  'PROJECT: an iPhone app for short-term-rental (Airbnb) hosts, co-hosts and cleaners. It takes BEFORE and AFTER photos of every room of a stay with tamper-evident metadata (capture time, GPS, heading, device) so the host has claim-grade evidence for a damage claim, then compiles an evidence pack (PDF + ZIP with a SHA-256 manifest) and shares it through Messages, Mail or Files. No accounts and no backend: photos stay on the iPhone until the user exports. The working name in the Figma file is StayShot; the FINAL brand name is NOT chosen yet, so the name must live in one place (Brand.swift plus one project.yml variable).',
  'ROOT: ' + ROOT + ' (a git repo was initialised; NOTHING is committed; never run git commit, push or add remotes). Existing starter: BnbCam/BnbCamApp.swift, BnbCam/ContentView.swift, BnbCam/Assets.xcassets, project.yml (XcodeGen), README.md, .gitignore.',
  'MACHINE: Linux (Ubuntu 26.04, x86_64). There is NO Swift toolchain, NO Xcode, NO xcodegen here and you must NOT try to install or download anything. You cannot compile. Therefore every Swift file you write must be written with extreme care to compile first time under Xcode 26 / Swift 6.x toolchain in Swift 5 language mode, and you must never claim code compiles or works. Python 3 is available for cross-checking algorithms (hashlib, zlib.crc32, zipfile, plistlib, json).',
  'PLATFORM FACTS (verified by research on 2026-12-02): Apple requires apps uploaded to App Store Connect since 2026-04-28 to be built with Xcode 26 or later using the iOS 26 SDK. Today is 2026-12-02. Do NOT use any iOS 27 API (your knowledge of it is unreliable). Minimum deployment target: iOS 18.0 (decision for now; the SDK researcher may argue otherwise with evidence). Liquid Glass APIs (glassEffect and friends) exist from iOS 26 only: use them ONLY behind an availability check with a material fallback, and ONLY if you verified the exact API signature on developer.apple.com.',
  'STACK RULES: SwiftUI + Observation (@Observable) + SwiftData + NavigationStack. ZERO third-party dependencies (no SwiftPM packages besides the local one). SWIFT_VERSION 5.0 in project.yml (Swift 5 language mode) so Swift 6 strict-concurrency errors do not appear; still write clean @MainActor / Sendable code. iPhone only (TARGETED_DEVICE_FAMILY 1), portrait.',
  'MODULES: (1) local Swift package Packages/BnbCamCore: PURE Swift, must compile on Linux and macOS: Foundation only, no Apple-only imports except inside #if canImport(...). Holds value types, SHA-256, CRC32, store-only ZIP writer, manifest, claim-window math, stamp text formatting, plan catalog and entitlement rules, with XCTest tests. (2) app target BnbCam (SwiftUI, SwiftData, AVFoundation, CoreLocation, PDFKit/UIKit rendering, StoreKit 2). (3) test target BnbCamTests.',
  'EVIDENCE RULES (these are product promises in the design copy): the ORIGINAL photo bytes are never edited after capture; EXIF/GPS metadata is embedded at write time through ImageIO; the SHA-256 is computed over the exact bytes written to disk; the amber stamp (timestamp, GPS, heading, room, property code) is rendered onto a SEPARATE derivative copy, never the original; camera capture only (no camera-roll import); capture time uses the device clock PLUS a monotonic uptime reading so clock tampering can be flagged. Photos stay in the app container (Application Support), not the Photos library, unless the user explicitly saves a copy.',
  'TESTABILITY: Simulators and CI have no camera. Every hardware service sits behind a protocol with a Fake implementation (FakeCameraService generates deterministic sample images with CoreGraphics, no binary assets) so the app can be demoed in the Simulator and unit-tested.',
  'DESIGN SOURCE: Figma file key ' + FIGMA + ' (page 03 App 01, node ids listed in your task). The file is FULLY token-driven. Token facts (current hex values): Color modes Mid (default app canvas), Light (sheet surfaces) and Dark. Mid: canvas #FAF5EA, surface #FFFDF8, text primary #2A1B14, text secondary #6B5648, hairline #E2D6C0, strong border #2A1B14, inverse bg #2A1B14, inverse text #FFFDF8. Light: canvas #FDFAF3, surface #FFFFFF, hairline #EDE3D0. Dark: canvas #1E1511, surface #2B2019, text primary #FFFDF8, text secondary #CDBDA9, hairline #4A3B30, inverse bg #FFFDF8, inverse text #2A1B14. Accent (signal): fill #B84A32 (white text on it, 5.17:1), text on Mid/Light #8F3320, text on Dark #EBA088. Stamp (camera overlays only): fill #F2A900, text #2A1B14. Status: danger #A3162F (Dark #F29AAB), warning #7A4F00 (Dark #E3B35A), success/check green #2F7D5B (text #1F5C42, Dark #5DB38A). Viewfinder bg #000000. Typography: Large Title Fraunces Regular 34, Title Fraunces Regular 28, Headline SF Pro Semibold 17, Body SF Pro Regular 17, Callout 16, Footnote 13, Caption 12, Stamp IBM Plex Mono Medium 11, Stamp Large 13, Numeral IBM Plex Mono Regular 40. Fraunces and IBM Plex Mono are OFL fonts that may or may not be bundled yet: Theme must fall back gracefully (system serif / system monospaced) when the font file is missing. 4pt grid, 20pt screen margins, 44pt minimum touch targets, primary frame 402x874, Dynamic Type must scale all text.',
  'PRICING LADDER (product ids are placeholders until the bundle id is registered): tiers Starter (free, 1 property, last 3 stays), Solo (1 property), Duo (2), Host (up to 5), Portfolio (up to 25 plus co-host and cleaner seats). Each paid tier has monthly, yearly and one non-consumable lifetime purchase. One auto-renewable subscription group with levels Solo < Duo < Host < Portfolio. Product id pattern: bnbcam.sub.<tier>.<monthly|yearly> and bnbcam.lifetime.<tier>. Prices are NOT hard-coded in app code (StoreKit supplies them); only the .storekit test file carries display prices: Solo 3.99 / 29.99 / 79.99, Duo 6.99 / 49.99 / 129.99, Host 11.99 / 89.99 / 229.99, Portfolio 24.99 / 199.99 / 499.99 (USD).',
  'AUDIENCE AND LOCALE (hard rule, the owner asked for it explicitly): the audience is GLOBAL with the United States and Canada first. Nothing in the app, the sample data, the tests, the docs or the defaults may be tied to one city, region or country, and above all nothing India-specific (no Mohali, no Sector 62, no IST, no Punjab coordinates, no rupee). Concretely: (1) never hard-code a time zone, locale, currency, unit system, paper size or date format: use TimeZone.current (show its abbreviation, for example PST or EST), Locale.current and the StoreKit storefront currency; (2) the app is MULTI-LANGUAGE from day one. The source of truth is docs/localization/LANGUAGES.md and docs/localization/languages.json (read them). Wave 1 (v1.0): English US as source with en-CA, en-GB and en-AU variants, French (fr and fr-CA), German, Spanish (es and es-MX), Italian, Japanese. Wave 2: pt-BR, pt-PT, nl, sv, da, nb, fi, pl. Rules: every user-facing string lives in a String Catalog (Localizable.xcstrings, plus InfoPlist.xcstrings for the permission purpose strings and display name); strings are never concatenated (positional placeholders, plural variations); no text baked into images; layout must survive about 40 percent longer text (German) and Japanese line metrics; code must be right-to-left safe (leading and trailing, never left and right) although no RTL language ships; the stamp and the manifest stay language-neutral (ISO 8601 timestamps, decimal point, English JSON keys) while human-readable PDF text is localized; the evidence-pack language is selectable per export (default: the app language); there is NO in-app language picker (the app follows the iOS per-app language setting); translations are AI drafts with state needs_review until a native speaker reviews them; (3) units: metric or imperial follow the locale with a manual override in Settings (GPS accuracy, distances); (4) the PDF default page size is US Letter for the US and Canada and A4 everywhere else, user-overridable; (5) sample and demo data in code, fakes, previews, tests and docs must be North American and neutral: properties Cedar Lane Loft (Mount Pleasant, Vancouver BC, PROP-01) and Garden Studio (East Austin, TX, PROP-02), guest A. Moreau, reservation code HMQ4X2PZ, time zone PST, coordinates 49.26340 N 123.10050 W, money in USD; (6) privacy: the app handles photos and precise GPS, so a privacy policy and terms are required before TestFlight external testing and App Store review, written to cover US state privacy laws and Canada (PIPEDA, Quebec Law 25); flag this for the owner to take to a professional, do not give legal advice.',
  'WORKING RULES: Write files only inside ' + ROOT + ' (use docs/, Packages/, BnbCam/ and so on). Never write to /tmp or the home directory. Temporary scratch goes in ' + ROOT + '/.scratch/ (gitignored). Never claim something was compiled, run or tested unless you actually executed it (Python cross-checks count only for what Python verified). Cite a URL for every Apple API claim you rely on.',
].join('\n\n')

// ---------- schemas ----------
const RESEARCH_SCHEMA = { type: 'object', properties: {
  topic: { type: 'string' }, summary: { type: 'string' },
  decisions: { type: 'array', items: { type: 'object', properties: { decision: { type: 'string' }, why: { type: 'string' }, source: { type: 'string' } }, required: ['decision', 'why'] } },
  pitfalls: { type: 'array', items: { type: 'string' } },
  verifiedFacts: { type: 'array', items: { type: 'object', properties: { fact: { type: 'string' }, url: { type: 'string' } }, required: ['fact', 'url'] } },
  writtenFile: { type: 'string' } }, required: ['topic', 'summary', 'decisions', 'pitfalls', 'verifiedFacts', 'writtenFile'] }

const DESIGN_SCHEMA = { type: 'object', properties: {
  group: { type: 'string' }, specFile: { type: 'string' },
  screens: { type: 'array', items: { type: 'object', properties: { name: { type: 'string' }, nodeId: { type: 'string' }, summary: { type: 'string' } }, required: ['name', 'nodeId', 'summary'] } },
  gaps: { type: 'array', items: { type: 'string' } } }, required: ['group', 'specFile', 'screens', 'gaps'] }

const CONTRACT_SCHEMA = { type: 'object', properties: {
  files: { type: 'array', items: { type: 'object', properties: { path: { type: 'string' }, purpose: { type: 'string' }, owner: { type: 'string' } }, required: ['path', 'purpose', 'owner'] } },
  sliceOwnership: { type: 'array', items: { type: 'object', properties: { slice: { type: 'string' }, ownsPaths: { type: 'array', items: { type: 'string' } }, mayCall: { type: 'array', items: { type: 'string' } } }, required: ['slice', 'ownsPaths', 'mayCall'] } },
  deploymentTarget: { type: 'string' },
  decisions: { type: 'array', items: { type: 'string' } },
  openQuestions: { type: 'array', items: { type: 'string' } } }, required: ['files', 'sliceOwnership', 'deploymentTarget', 'decisions', 'openQuestions'] }

const FOUNDATION_SCHEMA = { type: 'object', properties: {
  role: { type: 'string' }, filesWritten: { type: 'array', items: { type: 'string' } },
  notes: { type: 'array', items: { type: 'string' } }, knownGaps: { type: 'array', items: { type: 'string' } } }, required: ['role', 'filesWritten', 'notes', 'knownGaps'] }

const FINDINGS_SCHEMA = { type: 'object', properties: {
  lens: { type: 'string' }, filesReviewed: { type: 'array', items: { type: 'string' } },
  findings: { type: 'array', items: { type: 'object', properties: {
    file: { type: 'string' }, line: { type: 'integer' }, severity: { type: 'string', enum: ['blocker', 'major', 'minor'] },
    claim: { type: 'string' }, evidence: { type: 'string' }, fix: { type: 'string' } }, required: ['file', 'severity', 'claim', 'evidence', 'fix'] } } }, required: ['lens', 'filesReviewed', 'findings'] }

const VERDICT_SCHEMA = { type: 'object', properties: { real: { type: 'boolean' }, reasoning: { type: 'string' }, correctedFix: { type: 'string' } }, required: ['real', 'reasoning'] }

const FIX_SCHEMA = { type: 'object', properties: {
  file: { type: 'string' }, applied: { type: 'array', items: { type: 'string' } },
  skipped: { type: 'array', items: { type: 'object', properties: { claim: { type: 'string' }, reason: { type: 'string' } }, required: ['claim', 'reason'] } } }, required: ['file', 'applied', 'skipped'] }

const CRITIC_SCHEMA = { type: 'object', properties: {
  missing: { type: 'array', items: { type: 'string' } }, unverified: { type: 'array', items: { type: 'string' } },
  risks: { type: 'array', items: { type: 'string' } }, statusFile: { type: 'string' }, nextWorkflow: { type: 'string' } }, required: ['missing', 'unverified', 'risks', 'statusFile', 'nextWorkflow'] }

// ---------- research ----------
const RESEARCH = [
  { key: 'sdk', title: 'SwiftUI, SwiftData and iOS 26 SDK building blocks',
    brief: 'Verify on developer.apple.com: (1) Liquid Glass in SwiftUI: exact signatures and availability of glassEffect, GlassEffectContainer, glass button styles, tab bar behaviour, and the correct pattern for a material fallback below iOS 26. (2) SwiftData: @Model rules, relationships and delete rules, ModelContainer setup, @Query, #Predicate limitations, storing external binary data, schema migration basics, known pitfalls on iOS 18. (3) Observation @Observable vs ObservableObject, NavigationStack with a typed path, ShareLink, sheets. (4) Dynamic Type with custom fonts (Font.custom with relativeTo) and the system serif design (Font.system with design .serif, which is Apple New York). (5) Recommend the minimum deployment target (iOS 17, 18 or 26) with the latest Apple iOS version-adoption statistics you can find, and say what each choice costs in API availability.' },
  { key: 'capture', title: 'Camera capture, location, metadata and tamper-evidence on iOS',
    brief: 'Verify on developer.apple.com and primary sources: (1) AVCaptureSession + AVCapturePhotoOutput pipeline for a SwiftUI app (UIViewRepresentable preview layer, session queue isolation, permission flow, photo delegate callbacks, fileDataRepresentation, HEIC vs JPEG choice, orientation, lens/zoom info) and what Swift 5-mode concurrency pitfalls exist. (2) Writing EXIF/GPS/TIFF/maker metadata into the exact output bytes with ImageIO (CGImageDestination, kCGImagePropertyGPS* keys, UserComment) WITHOUT re-encoding twice. (3) CoreLocation: precise vs approximate authorization, requesting a one-shot fix, heading (CLHeading, true vs magnetic), accuracy fields, what to do when there is no fix. (4) Hashing: CryptoKit SHA256 streaming over files. (5) Tamper evidence design that is realistic for a v1 with no backend: monotonic clock (ProcessInfo.systemUptime / clock_gettime) vs wall clock mismatch detection, Secure Enclave signing of the manifest (CryptoKit SecureEnclave.P256), App Attest limits, RFC 3161 timestamp authorities, and the real status of C2PA/Content Credentials on iOS (is there a usable SDK; license; effort). Recommend what ships in v1 and what is v2. (6) What Airbnb actually asks for as damage-claim evidence (Airbnb help center, Host Damage Protection) and any 2026 rule about AI-edited or unverifiable photos, so the metadata we capture matches.' },
  { key: 'export', title: 'Evidence pack export: PDF, ZIP, manifest, sharing',
    brief: 'Verify: (1) PDF generation with UIGraphicsPDFRenderer (A4 and US Letter, page geometry, drawing images downsampled, text with attributed strings, memory behaviour with 60+ photos, how to keep the PDF under mail limits) and MKMapSnapshotter for a capture-points map. (2) The ZIP file format byte-for-byte from the PKWARE APPNOTE: local file header, central directory, end of central directory, signatures, version needed, general-purpose flag bit 11 for UTF-8 names, store method 0, DOS date/time encoding, CRC-32 polynomial and table algorithm, sizes limit before ZIP64 is needed. Produce a precise byte-layout cheat sheet and a Python snippet that builds the same archive with zipfile so tests can cross-check. (3) Manifest design: JSON schema with SHA-256 per file, canonical encoding (sorted keys, no whitespace variance), how a recipient verifies with only built-in tools (shasum / certutil), and an offline verify.html idea. (4) Sharing: ShareLink / UIActivityViewController, MFMailComposeViewController attachment limits and the real size cap of Mail, Messages and WhatsApp, and whether a verification link needs a backend. Recommend the v1 export design.' },
  { key: 'storekit', title: 'StoreKit 2 subscriptions plus lifetime purchases, App Review rules',
    brief: 'Verify: (1) StoreKit 2 API for one auto-renewable subscription group with several levels (monthly and yearly per level) plus non-consumable lifetime products: Product.products(for:), purchase(), Transaction.currentEntitlements, Transaction.updates, AppStore.sync(), subscription status and upgrade/downgrade/crossgrade behaviour between levels, how an active lifetime purchase and a subscription interact, Ask to Buy pending state, offline behaviour. (2) SubscriptionStoreView and StoreView availability. (3) The .storekit configuration file format (JSON structure, fields, how to attach it to an Xcode scheme via XcodeGen) so we can write one by hand without Xcode. (4) Product id naming rules and App Store Connect fields. (5) App Review Guidelines 3.1.1, 3.1.2, 3.1.3, 5.1.1 (camera/location purpose strings) and what a compliant paywall must show. (6) Apple Small Business Program commission and current Apple Developer Program price. Recommend the entitlement model: how to turn StoreKit state into a PlanTier with a property cap, including a downgrade where the user has more properties than the new cap allows.' },
  { key: 'tooling', title: 'How a solo builder develops, builds and ships an iOS app from Linux',
    brief: 'Verify with prices and dates (search; today is 2026-12-02; cite pages): (1) Apple Developer Program enrollment: price, requirements, timeline, individual vs organization, fee waiver. (2) Ways to get macOS for builds: owning a Mac, renting (MacinCloud, MacStadium, Scaleway Mac mini, AWS EC2 Mac) with real prices, GitHub Actions macOS runners (which Xcode 26 images exist, minute pricing and free minutes for private repos), Xcode Cloud (free compute hours included with the Developer Program), Codemagic, Bitrise. (3) What can be validated on Linux: the Swift 6.4.3 Linux toolchain for Ubuntu 26.04 x86_64 exists (the tarball is 1,122,979,117 bytes per a HEAD request from download.swift.org); confirm that swift build and swift test work for a pure-Foundation package, that swiftc -parse can syntax-check files that import SwiftUI without the frameworks, and whether XcodeGen runs on Linux so project.yml can be validated by generating the project. (4) TestFlight flow: App Store Connect record, bundle id registration (cannot be changed after first upload), internal vs external testers, build upload tools (Xcode, Transporter, xcrun altool or notarytool replacements, fastlane), and review times. (5) Testing a camera app: Simulator limits, need for a real iPhone, how to get a build onto a device from a rented Mac or CI (ad hoc, TestFlight). Produce the cheapest realistic setups ranked for someone with a Linux machine and no Mac.' },
  { key: 'l10n', title: 'Localization of a SwiftUI app: String Catalogs, multi-language evidence packs, App Store metadata',
    brief: 'Read docs/localization/LANGUAGES.md and docs/localization/languages.json first. Then verify on developer.apple.com: (1) the exact JSON structure of Localizable.xcstrings and InfoPlist.xcstrings (sourceLanguage, strings, extractionState, localizations, stringUnit states, plural and device variations, substitutions, comments), how to hand-write one without Xcode, how Xcode extracts strings from SwiftUI Text and String(localized:), and the exact language identifiers Xcode uses for English (US, Canada, UK, Australia), French (Canada), Spanish (Spain, Mexico or Latin America), Portuguese, Norwegian Bokmal, Slovenian and Chinese. Correct tools/l10n/check_catalog.py and docs/localization/languages.json wherever they disagree with Apple. (2) How to render text in a language OTHER than the current one (needed for the evidence-pack PDF): the correct API for loading a specific .lproj bundle or a locale-specific String(localized:) overload, and its pitfalls with String Catalogs. (3) Per-app language settings on iOS and what Apple says about building an in-app language picker. (4) Pseudolanguages in Xcode schemes, UI-test launch arguments for language and region, and how to screenshot each language. (5) Text-expansion guidance from Apple, Japanese typography in SwiftUI (line breaking, line height, font cascade when a custom font lacks CJK glyphs) and right-to-left safety. (6) Glyph coverage of the OFL fonts Fraunces and IBM Plex Mono for Latin Extended (French, German, Spanish, Italian, Polish, Nordic) if documented. (7) Locale-aware APIs: Locale.measurementSystem, formatting with explicit locales, and a sourced list of regions that use US Letter paper. (8) App Store Connect metadata and screenshot localization per language and per-storefront price points. Recommend the v1 localization architecture.' },
]

function researchPrompt(r) {
  return [
    'You are a research agent preparing an iOS app build.',
    CONTEXT,
    'YOUR TOPIC: ' + r.title,
    r.brief,
    'METHOD: use web search (load WebSearch or the firecrawl tools through ToolSearch). Prefer developer.apple.com, official docs and primary sources. Every fact you rely on needs a URL you actually read. Do not download binaries. If something cannot be verified say so plainly and never guess an API name or a price.',
    'OUTPUT: first write a concise, well-organised markdown file to ' + ROOT + '/docs/research/' + r.key + '.md (Write tool; include a Sources section with URLs and the date 2026-12-02), then return the structured summary. Keep decisions concrete and actionable for the architect.',
  ].join('\n\n')
}

// ---------- design extraction ----------
const DESIGN = [
  { key: 'shell-home-settings', title: 'Onboarding, Home, Properties, Stays and Settings',
    screens: '17:195 Onboarding 1 Value; 17:266 Onboarding 2 Permissions; 17:368 Onboarding 3 Privacy; 17:490 Permission Denied; 41:3914 Precise Location Off; 30:4353 Splash; 17:534 Home Properties Default; 17:713 Properties Empty; 17:788 Property Default; 17:1035 New Stay Sheet; 52:4964 New Stay Validation Error; 17:1072 Stay Default; 52:4984 Stay Last Day; 52:4847 Properties Loading; 52:4923 Properties Error; 24:3011 Settings List; 24:3211 How Verification Works; 24:3295 Stamp Style; 24:3470 Privacy; 24:3731 Settings Notifications; 24:3637 Lock Screen Deadline plus Checkout; 24:3693 Lock Screen Last Day' },
  { key: 'capture-review', title: 'Capture (viewfinder and states) and Review (grid, compare, flag damage)',
    screens: '20:860 Viewfinder Before Default; 20:1046 Before Close-up Prompt; 20:1217 Viewfinder Success; 20:1396 After Match Before; 20:1568 Video Recording; 20:1729 Low GPS; 20:1906 Offline; 20:2083 Error; 20:2260 Camera Permission Denied; 20:2332 Note Sheet; 20:2589 Proof Layer Sheet; 58:4187 Low Light; 58:4356 No GPS Fix; 58:4503 Storage Low; 22:2126 Review Grid by Room; 22:2324 Review Compare; 22:2559 Flag Damage Sheet; 22:2626 Review Grid Empty' },
  { key: 'export-paywall-handoff', title: 'Export, Paywall and the Handoff specs',
    screens: '22:2713 Export Builder; 22:2877 Export Building Progress; 22:3034 Mail Composer Large Attachment Warning; 22:3083 Export Success; 22:3185 Export Error; 27:69 Paywall Default; 27:211 Paywall All Plans Scrolled; 27:399 Paywall Success; 27:432 Paywall Offline; 102:516 Loading Prices; 102:670 Purchase in Progress; 102:813 Purchase Failed; 102:952 Pending Ask to Buy; 102:1104 Restoring; 102:1249 Nothing to Restore; 102:1386 Invite a Host; 27:484 Paywall Rules (doc); 130:1514 Pricing Ladder proposed (doc, page 04). ALSO read the whole page 06 Handoff (page id 3:7: Handoff/DECISIONS and every spec, haptics, motion, SwiftUI naming and QA text block) and record all of it' },
]

function designPrompt(d) {
  return [
    'You are a design-spec extraction agent. You turn Figma screens into precise, buildable written specs for SwiftUI engineers who cannot open Figma.',
    CONTEXT,
    'YOUR GROUP: ' + d.title,
    'SCREENS (node id then name): ' + d.screens,
    'FIGMA MECHANICS: first load the Figma MCP tools with ToolSearch (query: select:mcp__e96fa46f-33a9-4b6c-a88e-1e6c9e2be9f4__create_session,mcp__e96fa46f-33a9-4b6c-a88e-1e6c9e2be9f4__get_screenshot,mcp__e96fa46f-33a9-4b6c-a88e-1e6c9e2be9f4__use_figma,mcp__e96fa46f-33a9-4b6c-a88e-1e6c9e2be9f4__get_metadata). Call create_session once with fileKey ' + FIGMA + ' and a short description (reading screens into engineering specs), and pass the returned sessionId on every call. The file is READ-ONLY for you: never mutate it (only read-only use_figma scripts that return data; never create, move, rename or delete anything). Another process may be editing the file while you work; record the node ids you read. get_screenshot returns a short-lived image URL: download it with curl -f -sS -L -o ' + ROOT + '/docs/design/refs/<nodeId with the colon replaced by a dash>.png "<url>" (never save to /tmp or the home folder) and LOOK at it with the Read tool, because the picture is the source of truth for layout. Use read-only use_figma scripts (one page switch per call: await figma.setCurrentPageAsync) to dump every text string verbatim, auto-layout direction/padding/gap, sizes, corner radii, which color variables are bound, text style names, component instance names and variant properties, and any annotation text (haptics, motion, VoiceOver). Return only compact data from scripts.',
    'OUTPUT: write ONE markdown file ' + ROOT + '/docs/design/' + d.key + '.md. For each screen: node id, purpose, the user flow (what leads here and where it goes), layout top to bottom with exact copy strings (verbatim, including punctuation), every component and its variants, every state and edge case shown, color-token and text-style names used, spacing in pt, haptics, motion, VoiceOver labels and any accessibility notes from the file, and a SwiftUI mapping suggestion (views, modifiers, which system component to use). Also list design gaps (anything ambiguous or contradictory, for example screens that still use the old single-plan paywall pricing). SAMPLE DATA NOTE: the intended sample data is North American (Cedar Lane Loft in Vancouver BC, Garden Studio in Austin TX, PST, North American coordinates, USD); if any screenshot or string still shows India-specific sample data (Mohali, Sector 62, IST, Punjab coordinates, rupee), list it under gaps and write the North American equivalent in your spec. Be exhaustive and exact: the engineers will rely on this file instead of the Figma file. Then return the structured summary.',
  ].join('\n\n')
}

// ---------- contract ----------
function contractPrompt(research, design) {
  return [
    'You are the ARCHITECT of an iOS app. You write the FROZEN CONTRACT that every later parallel agent builds against. Quality here decides whether 20 agents produce code that fits together. There is no compiler: be meticulous.',
    CONTEXT,
    'READ FIRST: every file in ' + ROOT + '/docs/research/ and ' + ROOT + '/docs/design/ (and look at a few PNGs in docs/design/refs with the Read tool). Research summaries (JSON): ' + JSON.stringify(research.map(r => ({ topic: r.topic, summary: r.summary, decisions: r.decisions }))).slice(0, 14000),
    'WRITE THESE FILES (adjust names only if there is a strong reason; record every file in your output):',
    '1. docs/ARCHITECTURE.md: module layout, dependency direction (BnbCam app depends on BnbCamCore, never the reverse), naming and file conventions, concurrency rules (what is @MainActor, what is an actor, Sendable), error handling, how fakes are injected, the single-source Brand rule, localisation policy (String(localized:) with English now), accessibility rules, and the OWNERSHIP MAP: which later slice may write which directories (slices: onboarding, home-properties-stays, capture, review, export, settings, paywall-entitlements, theme-and-components). Slices may only edit their own directories and may only call contract symbols.',
    '2. Packages/BnbCamCore/Package.swift (swift-tools-version 5.9, library BnbCamCore, test target BnbCamCoreTests, platforms iOS 18 and macOS 14, no dependencies) and Sources/BnbCamCore/Domain/*.swift: public Sendable Codable value types and enums: typed ids, EvidencePhase (before/after), CaptureSource, GeoFix, HeadingFix, CaptureMetadata (device clock instant, monotonic uptime seconds, time zone id, optional GeoFix and HeadingFix, device model, OS version, app version, lens description, pixel size, source), EvidenceItem (what the manifest needs per photo), RoomTemplate catalog, ClaimWindow, ExportOptions (layout side-by-side or stacked, include timestamps, include notes, include map, include metadata table, include manifest), ExportPackSummary, PlanTier and BillingPeriod and ProductCatalog (product id strings per the pricing ladder, property caps, seat counts), and Manifest types (Codable, schemaVersion, canonical JSON encoding rules). Types only plus trivial computed properties: implementations of algorithms belong to the Core-implementation agent, so declare the algorithm entry points (public enum or struct namespaces with fully typed signatures and a fatalError-free placeholder body such as returning an empty value or throwing a clearly named not-yet-implemented error) in files named Sources/BnbCamCore/Algorithms/SHA256.swift, CRC32.swift, ZipWriter.swift, ManifestBuilder.swift, ClaimClock.swift, StampFormatter.swift, EntitlementRules.swift. Also declare Sources/BnbCamCore/Localization/RegionRules.swift (paper size and measurement system by region, claim-window default; see AUDIENCE AND LOCALE) and Sources/BnbCamCore/Localization/SupportedLanguages.swift (a typed list mirroring docs/localization/languages.json). State precisely in doc comments what each must do.',
    '3. BnbCam/Brand.swift (display name constant, bundle id placeholder, support strings), BnbCam/Navigation/Route.swift (typed routes for every screen in the design), BnbCam/Persistence/Models.swift (SwiftData @Model classes for Property, Stay, StayRoom, Capture, DamageFlag, AppSettings with correct relationships, delete rules and defaults; follow the SwiftData rules from the sdk research exactly), BnbCam/Contracts/*.swift: protocols CameraService, LocationService, EvidenceFileStore (write original bytes, read, delete, produce stamped derivative, free-space check), PDFExporting, ShareService, EntitlementProviding, TimeSource, plus AppEnvironment (a struct or @Observable class holding the services, with static live and fake factories declared; bodies are filled by the app-shell agent). Every protocol method fully typed with async/throws decided. Include doc comments describing behaviour and error cases.',
    '4. docs/CONTRACT.md: a one-page index of every contract symbol (file, type, one-line meaning) so reviewers can verify that code only references symbols that exist.',
    'QUALITY BAR: every file must be syntactically valid Swift that would compile if all referenced symbols exist; no TODO placeholders in signatures; no iOS 27 API; no invented Apple API (verify anything unusual on developer.apple.com via web search and note the URL in a doc comment). Keep the contract small enough to hold in a head but complete enough that the slices never need to invent shared types.',
    'FIGMA NOTE: the design agents recorded design gaps; reflect any that affect the model (for example the pricing ladder replaced the old single Host plan) in docs/ARCHITECTURE.md.',
    'Design summaries (JSON): ' + JSON.stringify(design.map(d => ({ group: d.group, screens: d.screens.map(s => s.name + ' ' + s.nodeId), gaps: d.gaps }))).slice(0, 9000),
    'Return the structured output when all files are written.',
  ].join('\n\n')
}

function contractReviewPrompt(lens, contract) {
  return [
    'You review a FROZEN CONTRACT for an iOS app. No compiler exists on this machine, so you are the compiler. Be adversarial and exact.',
    CONTEXT,
    'LENS: ' + lens,
    'Files (from the architect): ' + JSON.stringify(contract.files.map(f => f.path)),
    'Read docs/ARCHITECTURE.md, docs/CONTRACT.md, Packages/BnbCamCore/**, BnbCam/Brand.swift, BnbCam/Navigation/**, BnbCam/Persistence/**, BnbCam/Contracts/** under ' + ROOT + ', plus docs/design/*.md and docs/research/*.md as needed. Report findings with file, line, severity (blocker = would not compile or would break the architecture; major = a real defect or missing piece the slices would trip on; minor = polish), the claim, quoted evidence, and a concrete fix. If you claim an Apple API is wrong or missing, give the developer.apple.com URL you read.',
  ].join('\n\n')
}

// ---------- foundation ----------
const FOUNDATION = [
  { key: 'core-impl', title: 'Implement the pure-Swift core package and its tests',
    brief: [
      'You own Packages/BnbCamCore/Sources/BnbCamCore/Algorithms/** and Packages/BnbCamCore/Tests/**. Do not edit contract files in Domain/ (if you find a defect there, report it in knownGaps instead).',
      'Implement for real (no placeholders): SHA256 (pure Swift streaming implementation verified against the FIPS 180-4 test vectors: empty string, "abc", the 448-bit message, one million "a"; on Apple platforms an optional CryptoKit fast path behind #if canImport(CryptoKit) must produce identical results), CRC32 (IEEE 802.3, table driven), ZipWriter (store-only, UTF-8 names with general-purpose flag bit 11, DOS time/date, local headers with real sizes and CRC, central directory, end record, rejects paths with .. or absolute paths, writes to a Data buffer AND provides a streaming API to a FileHandle-like sink without holding the whole archive in memory), ManifestBuilder (canonical JSON: sorted keys, stable number formatting, ISO-8601 UTC dates, SHA-256 per file plus a root hash over the canonical manifest bytes), ClaimClock (days remaining in the claim window with an injected calendar and time zone, end-of-day semantics, Day N of M label), StampFormatter (the exact amber stamp lines from docs/design/capture-review.md: timestamp with zone, GPS with accuracy, heading, address line, property code, room and shot counter, plus the no-fix and low-accuracy variants), EntitlementRules (map a set of owned product ids and subscription state to a PlanTier and property cap; downgrade over-cap behaviour: existing data stays readable and exportable, new properties blocked).',
      'Write XCTest tests that are correct by construction: for ZIP and CRC and SHA use Python (hashlib, zlib, zipfile) in Bash to compute EXPECTED values and byte-for-byte reference archives, embed those expected constants in the tests, and say in a comment how each constant was produced. Also write a Python script docs/tools/verify_zip.py that checks a ZIP produced by the Swift code with zipfile.testzip once someone runs it on a Mac or Linux toolchain. Never claim the Swift tests were run.',
    ].join('\n') },
  { key: 'app-shell', title: 'Build the app shell: project config, theme, environment, fakes, root navigation',
    brief: [
      'You own: project.yml, BnbCam/Info.plist keys (via project.yml info properties), BnbCam/PrivacyInfo.xcprivacy, BnbCam/App/**, BnbCam/Theme/**, BnbCam/Environment/**, BnbCam/Services/Fake/**, BnbCam/Services/Live/** only for tiny glue, BnbCam/Resources/** (EXCEPT Localizable.xcstrings and InfoPlist.xcstrings, which the l10n agent owns; but project.yml must declare knownRegions and the development language for all wave-1 languages), BnbCamTests/**, Configuration/**, README.md. Do NOT edit contract files (Brand.swift, Route.swift, Persistence/Models.swift, Contracts/**); report defects in knownGaps.',
      'Deliver: (1) project.yml for XcodeGen: app target BnbCam (iOS 18.0, iPhone only, portrait, SWIFT_VERSION 5.0, bundle id from one variable, display name from one variable defaulting to StayShot, Info.plist usage strings for camera, location when in use, microphone for video, photo-library-add, UILaunchScreen, encryption export compliance flag ITSAppUsesNonExemptEncryption false, supported orientations), local package dependency on Packages/BnbCamCore, BnbCamTests target, a scheme with a StoreKit configuration reference to Configuration/StoreKit/Products.storekit and test action, and fonts listed under UIAppFonts as optional entries guarded so a missing font file does not break the build (explain how). (2) Configuration/StoreKit/Products.storekit hand-written JSON for the full ladder using the exact format from docs/research/storekit.md, with one subscription group (levels Solo to Portfolio, monthly and yearly) and four non-consumable lifetime products, display prices from the pricing ladder, and no free trials. (3) PrivacyInfo.xcprivacy with the required-reason APIs we actually use (UserDefaults, file timestamps, system boot time or disk space where used) and collected-data declarations (none, no tracking) following Apple docs. (4) Theme: Color tokens as dynamic colors for Mid/Light/Dark exactly per the hex list in CONTEXT, typography with Font.custom(relativeTo:) and graceful fallback to the system serif or monospaced design when Fraunces or IBM Plex Mono are not bundled, spacing (4pt grid), radii, and small reusable components every slice needs (primary button, secondary button, chip, card, stamp label, section header, glass container with a material fallback below iOS 26). (5) AppEnvironment live and fake factories, FakeCameraService (CoreGraphics generated sample rooms), FakeLocationService, in-memory SwiftData container for previews and tests, TimeSource implementations, and a Fake EntitlementProviding that can emulate every tier. (6) App entry point, root TabView with Stays, Capture, Export and Settings tabs each showing a clearly marked placeholder screen that later slices replace, onboarding gate, and the environment injection. Replace the starter ContentView. (7) README.md rewritten as a developer quick-start that is honest that nothing has been compiled yet.',
    ].join('\n') },
  { key: 'l10n', title: 'Build the localization layer: String Catalogs, region rules, wave-1 translations',
    brief: [
      'You own: BnbCam/Resources/Localizable.xcstrings, BnbCam/Resources/InfoPlist.xcstrings, Packages/BnbCamCore/Sources/BnbCamCore/Localization/**, the matching tests under Packages/BnbCamCore/Tests/ (files named Localization*), docs/localization/**, and tools/l10n/**. Do not touch other paths.',
      'Read docs/localization/LANGUAGES.md, docs/localization/languages.json and docs/research/l10n.md first: they are the source of truth for languages, waves and rules.',
      'Deliver: (1) Localizable.xcstrings containing EVERY user-facing string found in docs/design/*.md and in the app shell (screen titles, buttons, empty states, errors, toasts, permission prompts, onboarding, settings, paywall copy that is not price data, export labels, notification text, VoiceOver labels): English (US) as source, a translator comment for each (what it is, where it appears, maximum length if constrained), positional placeholders and plural variations wherever numbers appear. Then draft translations for every WAVE 1 language in languages.json (fr; fr-CA overrides only where they differ; de; es; es-MX overrides only where they differ; it; ja; en-CA, en-GB and en-AU overrides only where spelling or vocabulary differs) with state needs_review, using the exact catalog structure from docs/research/l10n.md. (2) InfoPlist.xcstrings for NSCameraUsageDescription, NSLocationWhenInUseUsageDescription, NSMicrophoneUsageDescription, NSPhotoLibraryAddUsageDescription and CFBundleDisplayName in the same languages. (3) The RegionRules and SupportedLanguages implementations in the core package (the contract declares them): paper size by region (Letter for the US and Canada, A4 otherwise, injectable for tests), measurement system from a locale, default claim window, and a language list mirrored from languages.json, with a test that reads docs/localization/languages.json and fails if the Swift list and the JSON drift apart. (4) Run python3 tools/l10n/check_catalog.py --catalog BnbCam/Resources/Localizable.xcstrings --wave 1 and python3 -m unittest discover -s tools/l10n, fix everything they report, and quote the final output in your notes. Never claim translations are reviewed: they are AI drafts that need a native speaker.',
    ].join('\n') },
  { key: 'docs-plan', title: 'Write the plan and how-to-work documents',
    brief: [
      'You own docs/PLAN.md, docs/HOW-TO-WORK.md, docs/RELEASE.md, docs/PRICING.md and docs/OPEN-DECISIONS.md. Use the research files under docs/research/ and the design specs under docs/design/ as the factual base and quote prices and rules only as they appear there (with the date 2026-12-02).',
      'PLAN.md: a start-to-finish roadmap with milestones M0 to M7 (foundation, vertical slice capture-to-PDF, review and compare, onboarding and settings, paywall and entitlements, polish and accessibility, TestFlight beta, App Store launch), each with scope, exit criteria, what can be verified on Linux versus only on a Mac or CI, estimated effort in days, risks, and what the human must do versus what the AI does. HOW-TO-WORK.md: the practical day-to-day workflow for a solo builder with a Linux machine and Claude: the loop (Claude writes and reviews code on Linux, Core package compiled and tested with the Swift toolchain here if installed, app target built by macOS CI or a rented Mac, device testing on a real iPhone through TestFlight), the exact steps and costs of each setup option ranked cheapest first (verified prices only), what to ask Claude for at each stage, how to review diffs, how to report build errors back, git branching and commit habits, and a weekly rhythm. RELEASE.md: Apple Developer enrollment, bundle id and name decision timing (bundle id cannot change after first upload), App Store Connect record, in-app purchase setup for the ladder, privacy nutrition labels, screenshots (note the Figma store screenshots are stale PNG renders), App Review checklist including camera and location purpose strings and paywall rules, TestFlight steps, launch checklist. PRICING.md: the ladder, product ids, entitlement rules, downgrade handling, lifetime cost caveat, Apple commission, with a table. OPEN-DECISIONS.md: every decision still owed by the human (final name, market and currency, Mac strategy, font files, GitHub repo, trademark search, Apple Developer account type) with a recommendation for each.',
    ].join('\n') },
]

function foundationPrompt(f) {
  return [
    'You are an implementation agent. You build against a FROZEN CONTRACT. No compiler exists on this machine: write code that compiles first time, reread every file you write, and verify each symbol you use exists in docs/CONTRACT.md or the standard SDK.',
    CONTEXT,
    'FIRST read ' + ROOT + '/docs/ARCHITECTURE.md and ' + ROOT + '/docs/CONTRACT.md, then every contract file they list, then the research and design docs relevant to your task.',
    'YOUR TASK: ' + f.title,
    f.brief,
    'DISCIPLINE: only write the paths you own; if you need a contract change, do not make it: record it in knownGaps. Return the structured summary when done (filesWritten must list every file you created or changed).',
  ].join('\n\n')
}

// ---------- review ----------
const LENSES = [
  { key: 'compile-consistency', brief: 'You are the compiler front end. For EVERY Swift file in the repo, check that each identifier, type, protocol requirement, initializer label, enum case, generic constraint and import resolves to something that exists (in the contract files, in other files, or in the SDK). Check access control (public in the package so the app can use it), missing imports, mismatched async/throws, non-exhaustive switches, duplicate declarations, and Linux-incompatible imports inside Packages/BnbCamCore.' },
  { key: 'apple-api-reality', brief: 'List every Apple framework API the code uses (SwiftUI, SwiftData, AVFoundation, CoreLocation, ImageIO, UIKit, PDFKit, StoreKit, MapKit, CryptoKit, os). For each one that you are not 100 percent sure exists with that exact signature and availability for an iOS 18.0 deployment target built with the iOS 26 SDK, verify it on developer.apple.com via web search and cite the URL. Flag APIs that need an availability check, are deprecated, or do not exist. Anything you cannot verify is a finding.' },
  { key: 'concurrency-swiftdata', brief: 'Review Swift 5 language mode correctness plus actor isolation: @MainActor usage, Sendable crossing, AVFoundation session queue and delegate callbacks, CoreLocation delegate threading, async continuations resumed exactly once, Task lifetimes, retain cycles. Review SwiftData rules: @Model class requirements, relationship inverses and delete rules, #Predicate limits, ModelContext usage off the main actor, default values, uniqueness, and migration safety.' },
  { key: 'design-fidelity', brief: 'Compare the Theme and shell code with the design source of truth (the hex list and typography in CONTEXT, docs/design/*.md and the PNGs under docs/design/refs which you must LOOK at). Verify every color token for Mid, Light and Dark, the type ramp, spacing, radii, the 44pt target rule, Dynamic Type scaling, the amber stamp rule (camera overlays only), VoiceOver labels, contrast, and that copy strings match the design verbatim where they exist.' },
  { key: 'project-config', brief: 'Validate project.yml against the XcodeGen spec (targets, sources, packages, info properties, settings, schemes, test targets, StoreKit config reference), Info.plist keys and usage strings, PrivacyInfo.xcprivacy correctness against Apple documentation (required-reason API codes and collected data types), Configuration/StoreKit/Products.storekit against the real .storekit JSON structure, .gitignore, UIAppFonts handling when fonts are missing, bundle id and name variables, and README honesty. Use Python (plistlib, json, yaml if available) to parse every config file you can and report parse errors.' },
  { key: 'algorithm-verifier', brief: 'You verify the pure algorithms in Packages/BnbCamCore by cross-checking with Python. For SHA-256, CRC-32, the ZIP byte layout (local header, central directory, end record, sizes, flags, DOS date/time), canonical manifest JSON, ClaimClock day math and StampFormatter output, re-derive expected results independently with Python (hashlib, zlib, zipfile, struct) and compare with what the Swift code and the test constants would produce by careful hand-trace. Check every constant embedded in tests. Flag any off-by-one, endianness, overflow (UInt32 wrapping operators), sign or time-zone error.' },
  { key: 'i18n-readiness', brief: 'Review localization readiness against docs/localization/LANGUAGES.md. Find user-facing strings that bypass the String Catalog (Text(verbatim:), interpolation built from sentence fragments, concatenation, plurals built by appending s), hard-coded locales, time zones, currencies, units or date formats, text baked into images, fixed-width or lineLimit(1) labels that cannot survive 40 percent longer text, left and right instead of leading and trailing, formatters created without a locale, an evidence-pack path that assumes the current language, a stamp or manifest that depends on the locale, InfoPlist strings that are not localizable, project.yml missing knownRegions or the development language, and any India-specific or single-region sample data. Run python3 tools/l10n/check_catalog.py --catalog BnbCam/Resources/Localizable.xcstrings --wave 1 --strict and python3 -m unittest discover -s tools/l10n and report every problem they print.' },
]

function reviewPrompt(l) {
  return [
    'You are an adversarial reviewer. No compiler exists on this machine, so your reading is the only check. Assume there are bugs and find them. Do NOT edit any file.',
    CONTEXT,
    'LENS: ' + l.key,
    l.brief,
    'SCOPE: everything under ' + ROOT + ' (Swift sources, project.yml, plists, .storekit, docs). Start with docs/ARCHITECTURE.md and docs/CONTRACT.md. Report only real, specific findings: file, line, severity (blocker = will not compile or ship broken; major = real defect; minor = polish), the claim, quoted evidence, and a concrete fix. Do not pad with style opinions. If a lens finds nothing real, return an empty findings array.',
  ].join('\n\n')
}

function verifyPrompt(f, role) {
  const lensText = role === 'defect'
    ? 'Read the cited file and lines yourself. Is the defect actually present? Quote the offending lines. Default to real=false if you cannot quote them or the behaviour is actually correct.'
    : 'Judge the claim and the proposed fix against Swift and Apple API reality (verify any API claim on developer.apple.com via web search and cite the URL) and against the frozen contract in docs/CONTRACT.md. Set real=true only if the problem is genuine AND the proposed fix (or your correctedFix) is correct and does not break the contract. Default to real=false when an API claim cannot be verified.'
  return [
    'You are a skeptical verifier of a code-review finding for an iOS project in ' + ROOT + '. There is no compiler on this machine.',
    'FINDING: ' + JSON.stringify(f),
    lensText,
    'Return real, reasoning and, when the fix needs changing, correctedFix.',
  ].join('\n\n')
}

function fixPrompt(file, items) {
  return [
    'You apply VERIFIED review findings to ONE file in an iOS project (' + ROOT + '). There is no compiler: after each edit reread the surrounding code and check every symbol you touch exists.',
    CONTEXT,
    'FILE: ' + file,
    'FINDINGS TO FIX (each was confirmed by independent skeptics): ' + JSON.stringify(items),
    'Make the minimal correct edits with the Edit tool. Do not refactor, do not touch other files (if a finding truly needs another file, put it in skipped with the reason). Return what you applied and what you skipped.',
  ].join('\n\n')
}

// ================= run =================
phase('Research')
const researchThunks = RESEARCH.map(r => () => agent(researchPrompt(r), { label: 'research:' + r.key, phase: 'Research', schema: RESEARCH_SCHEMA }))
const designThunks = DESIGN.map(d => () => agent(designPrompt(d), { label: 'design:' + d.key, phase: 'Design specs', schema: DESIGN_SCHEMA }))
const firstWave = await parallel([...researchThunks, ...designThunks])
const research = firstWave.slice(0, RESEARCH.length).filter(Boolean)
const design = firstWave.slice(RESEARCH.length).filter(Boolean)
log('Research ' + research.length + '/' + RESEARCH.length + ' done, design specs ' + design.length + '/' + DESIGN.length + ' done')
if (research.length < RESEARCH.length) log('MISSING research: ' + RESEARCH.filter((r, i) => !firstWave[i]).map(r => r.key).join(', '))
if (design.length < DESIGN.length) log('MISSING design specs: ' + DESIGN.filter((d, i) => !firstWave[RESEARCH.length + i]).map(d => d.key).join(', '))
if (research.length === 0 || design.length === 0) throw new Error('Research or design wave produced nothing; stop and inspect')

phase('Contract')
const contract = await agent(contractPrompt(research, design), { label: 'architect', phase: 'Contract', effort: 'xhigh', schema: CONTRACT_SCHEMA })
if (!contract) throw new Error('Architect failed')
log('Contract written: ' + contract.files.length + ' files')

const contractReviews = (await parallel([
  () => agent(contractReviewPrompt('Swift compile correctness and Apple API reality of the contract files', contract), { label: 'contract-review:compile', phase: 'Contract', effort: 'high', schema: FINDINGS_SCHEMA }),
  () => agent(contractReviewPrompt('Completeness: can every screen and flow in docs/design be built using only contract symbols? List missing types, protocol methods, routes, persistence fields and enum cases', contract), { label: 'contract-review:complete', phase: 'Contract', effort: 'high', schema: FINDINGS_SCHEMA }),
])).filter(Boolean)
const contractFindings = contractReviews.flatMap(r => r.findings).filter(f => f.severity !== 'minor')
log('Contract review: ' + contractFindings.length + ' blocker/major findings')
let contractFix = null
if (contractFindings.length) {
  contractFix = await agent([
    'You are the architect again. Apply these reviewer findings to the FROZEN CONTRACT files under ' + ROOT + '. Verify each is real before changing anything (read the file); for each real one make the minimal correct edit; keep docs/CONTRACT.md in sync. You may edit contract files in this step only. Findings: ' + JSON.stringify(contractFindings),
    CONTEXT,
    'Return which findings you applied and which you rejected with reasons.',
  ].join('\n\n'), { label: 'contract-fix', phase: 'Contract', effort: 'high', schema: FIX_SCHEMA })
}

phase('Foundation')
const foundation = (await parallel(FOUNDATION.map(f => () => agent(foundationPrompt(f), { label: 'foundation:' + f.key, phase: 'Foundation', effort: 'high', schema: FOUNDATION_SCHEMA })))).filter(Boolean)
log('Foundation agents done: ' + foundation.map(f => f.role + ' (' + f.filesWritten.length + ' files)').join('; '))

phase('Review')
const reviews = (await parallel(LENSES.map(l => () => agent(reviewPrompt(l), { label: 'review:' + l.key, phase: 'Review', effort: 'high', schema: FINDINGS_SCHEMA })))).filter(Boolean)
const raw = reviews.flatMap(r => r.findings.map(f => ({ ...f, lens: r.lens })))
const seen = new Set()
const deduped = []
for (const f of raw) {
  const key = (f.file || '') + '|' + (f.line || 0) + '|' + f.claim.toLowerCase().replace(/[^a-z0-9]+/g, ' ').slice(0, 60)
  if (seen.has(key)) continue
  seen.add(key)
  deduped.push(f)
}
const minor = deduped.filter(f => f.severity === 'minor')
const toVerify = deduped.filter(f => f.severity !== 'minor')
log('Review: ' + raw.length + ' raw findings, ' + deduped.length + ' after dedupe, ' + toVerify.length + ' blocker/major to verify, ' + minor.length + ' minor (not auto-fixed)')

const verified = await parallel(toVerify.map(f => async () => {
  const votes = (await parallel([
    () => agent(verifyPrompt(f, 'defect'), { label: 'verify-defect:' + (f.file || '').split('/').pop(), phase: 'Review', schema: VERDICT_SCHEMA }),
    () => agent(verifyPrompt(f, 'fix'), { label: 'verify-fix:' + (f.file || '').split('/').pop(), phase: 'Review', schema: VERDICT_SCHEMA }),
  ])).filter(Boolean)
  const confirmed = votes.length > 0 && votes.every(v => v.real)
  const corrected = votes.map(v => v.correctedFix).filter(Boolean)[0]
  return { f, confirmed, corrected, votes: votes.length }
}))
const confirmed = verified.filter(Boolean).filter(v => v.confirmed).map(v => ({ ...v.f, fix: v.corrected || v.f.fix }))
const rejected = verified.filter(Boolean).filter(v => !v.confirmed).map(v => v.f.file + ': ' + v.f.claim)
log('Verified: ' + confirmed.length + ' confirmed, ' + rejected.length + ' rejected')

const byFile = {}
for (const c of confirmed) { const k = c.file || 'misc'; (byFile[k] = byFile[k] || []).push({ line: c.line, severity: c.severity, claim: c.claim, evidence: c.evidence, fix: c.fix }) }
const fixes = (await parallel(Object.entries(byFile).map(([file, items]) => () => agent(fixPrompt(file, items), { label: 'fix:' + file.split('/').pop(), phase: 'Review', effort: 'high', schema: FIX_SCHEMA })))).filter(Boolean)

phase('Critic')
const critic = await agent([
  'You are the completeness critic and the keeper of the truth. Read everything under ' + ROOT + ' (docs, Packages, BnbCam, project.yml, Configuration).',
  CONTEXT,
  'Write ' + ROOT + '/docs/STATUS.md: an honest status report with sections: What exists (file inventory with one line each), What was verified and how (Python cross-checks, reviews, which claims were checked against developer.apple.com), What was NEVER built or run (nothing has been compiled; list exactly what is therefore unproven), Known defects and rejected review findings, Minor findings not fixed (below), and the exact next steps for the vertical-slice workflow. Never overstate: the honest headline is written and reviewed, never built, unless a file proves otherwise.',
  'Minor findings not auto-fixed: ' + JSON.stringify(minor.map(m => m.file + ': ' + m.claim)).slice(0, 6000),
  'Then return: what is MISSING for the vertical slice (property, stay, capture, review, PDF/ZIP export, share), what is UNVERIFIED, the top RISKS, the status file path, and a one-paragraph spec for the next workflow (slice implementation).',
].join('\n\n'), { label: 'critic', phase: 'Critic', effort: 'high', schema: CRITIC_SCHEMA })

return {
  research: research.map(r => ({ topic: r.topic, file: r.writtenFile, decisions: r.decisions.slice(0, 6).map(d => d.decision), pitfalls: r.pitfalls.slice(0, 4) })),
  design: design.map(d => ({ group: d.group, file: d.specFile, screens: d.screens.length, gaps: d.gaps })),
  contract: { files: contract.files.map(f => f.path), deploymentTarget: contract.deploymentTarget, decisions: contract.decisions, openQuestions: contract.openQuestions, sliceOwnership: contract.sliceOwnership, reviewFindings: contractFindings.length, contractFix },
  foundation: foundation.map(f => ({ role: f.role, files: f.filesWritten.length, notes: f.notes, knownGaps: f.knownGaps })),
  review: { raw: raw.length, verifiedConfirmed: confirmed.length, rejected, minorCount: minor.length, fixes },
  critic,
}