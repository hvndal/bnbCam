#!/usr/bin/env python3
"""Check App Store metadata limits and rebuild docs/app-store-metadata.csv.

    python3 tools/aso/check_metadata.py          # check only
    python3 tools/aso/check_metadata.py --write  # check, then rewrite the CSV

Rules checked for every folder in fastlane/metadata:
  name <= 30, subtitle <= 30, keywords <= 100, promotional text <= 170, description <= 4000
  keywords: comma separated, no spaces after commas, no repeats
  no third-party brand names (Airbnb, Booking.com, Vrbo and similar) anywhere
The text files are the source of truth; the CSV is only a spreadsheet view of them.
"""
import csv
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
META = os.path.join(ROOT, "fastlane", "metadata")
CSV = os.path.join(ROOT, "docs", "app-store-metadata.csv")
LIMITS = {"name": 30, "subtitle": 30, "keywords": 100, "promotional_text": 170, "description": 4000}
BRANDS = re.compile(r"airbnb|booking\.com|vrbo|expedia|agoda|homeaway|tripadvisor", re.I)
ORDER_FIRST = ["en-US", "en-GB", "en-AU", "en-CA"]


def read(locale, field):
    with open(os.path.join(META, locale, field + ".txt"), encoding="utf-8") as f:
        return f.read().strip()


def main():
    locales = sorted(d for d in os.listdir(META) if os.path.isdir(os.path.join(META, d)))
    locales = [l for l in ORDER_FIRST if l in locales] + [l for l in locales if l not in ORDER_FIRST]
    problems, rows = [], []
    for loc in locales:
        v = {f: read(loc, f) for f in LIMITS}
        for f, limit in LIMITS.items():
            if len(v[f]) > limit:
                problems.append(f"{loc}/{f}: {len(v[f])} characters, limit {limit}")
            if BRANDS.search(v[f]):
                problems.append(f"{loc}/{f}: names a third-party brand")
        words = v["keywords"].split(",")
        if any(w != w.strip() or not w for w in words):
            problems.append(f"{loc}/keywords: spaces around commas or an empty entry")
        if len(set(words)) != len(words):
            problems.append(f"{loc}/keywords: repeated keyword")
        rows.append([loc, v["name"], v["subtitle"], v["keywords"], len(v["keywords"]),
                     v["promotional_text"], v["description"]])
    for p in problems:
        print("problem:", p)
    if "--write" in sys.argv:
        with open(CSV, "w", encoding="utf-8", newline="") as f:
            w = csv.writer(f)
            w.writerow(["locale", "name", "subtitle", "keywords", "keywords_chars", "promotional_text", "description"])
            w.writerows(rows)
        print(f"wrote {os.path.relpath(CSV, ROOT)} ({len(rows)} locales)")
    print(f"{len(locales)} locales checked, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
