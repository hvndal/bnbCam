"""Tests for check_catalog.py. Run: python3 -m unittest discover -s tools/l10n -v"""
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import check_catalog as cc  # noqa: E402

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]
FIXTURE = HERE / "fixtures" / "sample.xcstrings"
LANGS = ROOT / "docs" / "localization" / "languages.json"


class SpecTests(unittest.TestCase):
    def test_specs_ignore_position_and_percent_escape(self):
        self.assertEqual(cc.specs("%1$@ has %2$lld photos, 100%%"), cc.specs("%@ has %lld photos"))

    def test_specs_detect_missing(self):
        self.assertNotEqual(cc.specs("Welcome, %@"), cc.specs("Willkommen"))


class CatalogTests(unittest.TestCase):
    def setUp(self):
        self.report = cc.check(FIXTURE, LANGS, wave=1)

    def test_key_count(self):
        self.assertEqual(self.report["keys"], 4)

    def test_german_mismatch_and_missing_are_flagged(self):
        de = self.report["languages"]["de"]
        self.assertEqual(de["translated"], 2)  # Cancel, Welcome (translated state, wrong specifier)
        self.assertEqual(de["missing"], 2)     # "%lld photos" and "Colour" have no de entry
        issues = {(p["lang"], p["key"], p["issue"]) for p in self.report["problems"]}
        self.assertIn(("de", "Welcome, %@", "format-specifier-mismatch"), issues)

    def test_french_needs_review_counted(self):
        fr = self.report["languages"]["fr"]
        self.assertEqual(fr["needsReview"], 1)
        self.assertEqual(fr["missing"], 1)     # "Colour" missing in fr

    def test_regional_variant_inherits(self):
        self.assertEqual(self.report["languages"]["fr-CA"]["missing"], 0)
        self.assertEqual(self.report["languages"]["en-GB"]["translated"], 1)

    def test_wave_filter(self):
        self.assertNotIn("pl", self.report["languages"])
        self.assertIn("pl", cc.check(FIXTURE, LANGS, wave=2)["languages"])

    def test_strict_exit_code(self):
        self.assertEqual(cc.main(["--catalog", str(FIXTURE), "--strict"]), 1)
        self.assertEqual(cc.main(["--catalog", str(FIXTURE)]), 0)


if __name__ == "__main__":
    unittest.main()
