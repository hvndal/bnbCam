> **Update 2026-12-05:** the app now ships all 52 catalog languages at once (English variants, the European languages, Arabic, Hebrew, Urdu, Indic languages, CJK, Indonesian, Malay, Thai, Vietnamese). Spanish for Latin America uses `es-419`. The catalog lives at `BeforeCam/Resources/Localizable.xcstrings`; the wave plan below is kept for history.

# Languages and localization plan

Decided 2026-12-02 at the owner's request: the app is multi-language from day one. The machine-readable list is [languages.json](languages.json); the checker is [tools/l10n/check_catalog.py](../../tools/l10n/check_catalog.py).

## Language waves

| Wave | When | Languages |
|---|---|---|
| **1** | v1.0 launch | English (US, the source), with variants **en-CA, en-GB, en-AU**; French **fr** (France) and **fr-CA**; **German**; Spanish **es** (Spain) and **es-MX**; **Italian**; **Japanese** |
| **2** | v1.1 | Portuguese (pt-BR, pt-PT), Dutch, Swedish, Danish, Norwegian, Finnish, Polish |
| **3** | by demand | Greek, Czech, Hungarian, Romanian, Turkish, Croatian, Slovak, Slovenian, Catalan, Korean, Chinese (Simplified, Traditional), Thai, Vietnamese, Indonesian, Malay, Ukrainian |
| not planned | | Arabic, Hebrew (right-to-left). The code must stay RTL-safe, but a shipped RTL language needs its own design and QA pass. |

Regional variants (en-CA, en-GB, en-AU, fr-CA, es-MX) override **only the strings that differ** from their base language (spelling such as colour or centre, vocabulary, units). Everything else inherits. Apple maps New Zealand to English (Australia) and Ireland to English (U.K.), so there is no separate en-NZ or en-IE. Switzerland and Austria are served by German (plus French and Italian for Switzerland).

### Why these languages

- **Apple's App Store listing languages** (verified on developer.apple.com, 2026-12-02): 49 listing languages and locales, including English (U.S.), (U.K.), (Australia), (Canada), French and French (Canada), German, Italian, Japanese, Spanish (Spain) and (Mexico), Portuguese (Brazil) and (Portugal), Dutch, the Nordic languages and many more. Japan's default listing language is Japanese with English (US) as the extra.
- **Airbnb's footprint** (partial evidence, not authoritative): Airbnb says it has supported 62 languages since a 2019 expansion; I could not find a current official list. Its mobile app follows the device language. The United States is the largest market (about 1.2 million listings in a July 2026 census by a third party); older 2020-21 data puts France, Italy, Brazil, the UK and Spain next. Europe, the Middle East and Africa led nights booked in 2025 (about 215 million of roughly 533 million nights and experiences, per a Statista summary). Country-level nights booked for Germany, Canada, Australia and Japan were not found.
- The owner asked for the major English variants, French, German, the major European languages and Japan.

## Rules

1. **One String Catalog.** `Localizable.xcstrings` for UI text and `InfoPlist.xcstrings` for the permission purpose strings (camera, location, microphone, photo library) and the display name. Source language English (US).
2. **No concatenated sentences.** Use format strings with positional placeholders (`%1$@`) so translators can reorder words. Plurals use the catalog's plural variations. Never build a plural by adding "s".
3. **No text baked into images or icons.** App Store screenshots need one set per language (see below).
4. **Formatters, not format strings,** for dates, numbers, currency and units (`Locale`, `Measurement`). Prices come from StoreKit.
5. **Evidence stays language-neutral.** The amber stamp and the manifest use ISO 8601 timestamps with a zone abbreviation and a decimal point in coordinates, in every language, so the evidence reads the same everywhere. Manifest JSON keys are always English. Human-readable PDF text is localized.
6. **Evidence-pack language is selectable per export** (default: the app language). A host in Germany may need to send the pack to Airbnb support in English. Rendering a language other than the current one means loading that language's strings bundle explicitly rather than relying on the current locale; the implementer must verify the exact API.
7. **No in-app language picker.** The app follows the iOS per-app language setting, as Airbnb's app follows the device language. (Confirm Apple's current guidance when implementing.)
8. **Layout survives longer text.** Plan for roughly 30 to 40 percent longer text in German and some other languages (rule of thumb, not verified for this app). No fixed-width labels, no `lineLimit(1)` on content that can be translated, tab-bar labels must still fit (for example the German word for Settings). Japanese needs a different line height and proper line breaking. Test with Xcode's double-length pseudolanguage and with Dynamic Type at AX3.
9. **Right-to-left safe code** even though no RTL language ships: use leading and trailing, never left and right.
10. **Fonts.** Fraunces and IBM Plex Mono do not cover Japanese; the system font cascade supplies Japanese glyphs. Whether Fraunces covers every Latin accent needed for the wave 1 and 2 languages must be checked against the font's glyph coverage before bundling it (unverified). Check mixed-font rendering visually in a real build.
11. **Region rules** live in the core package (`RegionRules`): paper size (US Letter for the US and Canada, A4 elsewhere, user-overridable; verify the full Letter list), measurement system from the locale, default claim window 14 days (configurable). Never hard-code a country in the UI.

## Translation workflow

- Claude drafts every wave-1 translation straight into the catalog with state `needs_review`. **Nothing ships until a native speaker or a paid proofreader has reviewed it.** Pay extra attention to the strings that carry legal or claim meaning: evidence-pack headings, the "how verification works" text, the privacy copy and paywall terms. Japanese needs a politeness-level decision (keigo) and a consistent term for "evidence".
- `python3 tools/l10n/check_catalog.py --catalog BeforeCam/Resources/Localizable.xcstrings --wave 1 --strict` must pass before every release: no missing strings, nothing left in `new` or `needs_review` at release time, no placeholder mismatches.
- Add new strings in English first; the checker lists what each language is missing.

## App Store side

- Localize the listing (name, subtitle, description, keywords, what's new) for each shipped language, using Apple's list above for the exact locale names.
- Screenshots: one set per language. The current Figma store screenshots are baked PNGs and stale, so plan to generate them from the live frames per language.
- Pricing: set base prices in USD and let the App Store convert to local currencies with Apple's price points (EUR, GBP, JPY, CAD, AUD and so on), overriding by hand where a local price looks wrong. VAT and sales taxes are handled by Apple. Confirm current rules in App Store Connect.
- Privacy policy and terms must exist in each shipped language and cover the EU and UK GDPR, Canada (PIPEDA, Quebec Law 25), Australia, Japan (APPI) and US state laws. **Take this to a professional;** this repo gives no legal advice.

## Testing

- Launch arguments such as `-AppleLanguages (de)` and `-AppleLocale de_DE` in UI tests to run the same screens in each wave-1 language, and capture screenshots for review.
- Xcode's double-length and right-to-left pseudolanguages in the scheme's run options.
- The catalog checker (above) in CI.
- A real device pass in German and Japanese before release.

## Risks and unverified items

- The `.xcstrings` JSON structure and some language identifiers (es-MX vs es-419, nb, sl) were written from documentation, not from an Xcode-generated catalog. Verify the first time a catalog exists.
- Machine-translated legal and claim vocabulary is the highest-risk content.
- Font coverage (Fraunces) and Japanese mixed-font rendering are unverified.
- The market data above is partial. Use real App Store analytics after launch to decide wave 3.

## Sources

- Apple, App Store localizations: https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations
- Airbnb, Now in 31 new languages (62 total): https://community.withairbnb.com/t5/Airbnb-updates/Airbnb-Now-in-31-new-languages/m-p/1177949
- Third-party Airbnb supply census (July 2026): https://dev.to/tonywangca/airbnbs-global-supply-map-where-785m-listings-actually-are-3bbh
- Statista, Airbnb nights and experiences by region: https://statista.com/statistics/1193543/airbnb-nights-experiences-by-region-worldwide
