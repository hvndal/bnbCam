# Audience and locale rules

The owner asked for these explicitly on 2026-12-02. They apply to code, sample data, tests, previews, docs and design.

**Audience: global, United States and Canada first.** Nothing in the app may be tied to one city, region or country by default. The earlier design used India-specific sample data (Mohali, Sector 62, IST, Punjab coordinates, rupee). That was removed from the Figma file and must never reappear.

## Rules

1. **No hard-coded time zone, locale, currency, unit system, paper size or date format.**
   - Time zone: `TimeZone.current`, show its abbreviation (PST, EST, ...). Store instants in UTC plus the zone identifier.
   - Currency: whatever StoreKit returns for the storefront. Never format prices by hand.
   - Dates and numbers: `Locale.current` formatters.
2. **Languages: multi-language from day one.** Wave 1 (v1.0): English (US) with en-CA, en-GB and en-AU variants, French (fr and fr-CA), German, Spanish (es and es-MX), Italian, Japanese. Wave 2: Portuguese (BR, PT), Dutch, Swedish, Danish, Norwegian, Finnish, Polish. Wave 3 by demand. Everything lives in one String Catalog; no concatenated sentences; evidence stays language-neutral; the evidence-pack language is selectable per export. Full plan, rules, workflow and risks: [localization/LANGUAGES.md](localization/LANGUAGES.md). The machine-readable list is [localization/languages.json](localization/languages.json).
3. **Units:** metric or imperial follows the locale, with a manual override in Settings (GPS accuracy, distances).
4. **PDF page size:** US Letter by default in the US and Canada, A4 elsewhere, user-overridable.
5. **Sample, demo and test data must be North American and neutral:**
   - PROP-01 Cedar Lane Loft, Mount Pleasant, Vancouver BC, 2 bed / 1 bath
   - PROP-02 Garden Studio, East Austin TX, 1 bed / 1 bath
   - Guest A. Moreau, reservation code HMQ4X2PZ, stay 01-04 Dec 2026
   - Time zone PST, coordinates 49.26340 N 123.10050 W, money in USD
6. **Claim window:** Airbnb host damage claims must be filed within 14 days (verify the current rule before quoting); make the window configurable per stay.
7. **Privacy:** the app handles photos and precise GPS. A privacy policy and terms are required before TestFlight external testing and App Store review, covering US state privacy laws and Canada (PIPEDA, Quebec Law 25). The owner should take this to a professional; this repo gives no legal advice.

## Checklist for any PR or workflow run

- [ ] No place names, time zones or currencies in code except the sample data above.
- [ ] `grep -rniE "mohali|sector 62|kasauli|punjab|\bIST\b|₹|\+05:30"` over code, docs and Figma text returns nothing.
- [ ] Strings localizable; units and paper size derived from locale.
