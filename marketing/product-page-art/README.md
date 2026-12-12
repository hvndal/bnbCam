# Product page art (ElevenLabs illustrations)

Hand-painted gouache style illustrations for the App Store product page, shown with captions that say what the app does at each step. Made with ElevenLabs (model `krea-3`) in flow `zxDWdQhExi74R6DijUUe`. Created 2026-12-11.

## The four scenes
| # | Scene | Caption (English) |
|---|-------|-------------------|
| 1 | Guest photographing the living room at check-in, shield stamp by the phone | Snap every room before you unpack / Time-stamped, located and sealed on your iPhone |
| 2 | Host photographing a bedroom before guests arrive, clipboard with ticks | Hosts: record the room before guests arrive / Guided room checklists for hosts and guests |
| 3 | Check-out: same room, same angle, before and after photo cards with shield stamps | Compare check-in and check-out / Same room, same angle, side by side |
| 4 | Relieved person with stamped photos and a report flying to a coin and a returned-deposit envelope | Turn your photos into proof / Export a PDF report for any deposit or damage claim |

## Folders
- `original-16x9/` first renders (1360x768). Two takes (a, b) for scenes 1 to 3, one for scene 4, plus two style samples. These were generated at 16:9 by mistake (the node's aspect ratio parameter was 16:9 although the prompt said 4:5).
- `art-4x5-1080x1350/` plain 4:5 images. Scenes 1 and 2 are crops of the 16:9 originals; scenes 3 and 4 are the native 4:5 regenerations resized.
- `native-4x5-1824x2288/` scenes 3 and 4 regenerated natively at 4:5, 2K (two takes each, `-a` and `-b`).
- `art-4x5-captioned-1080x1350/` English captions on the 4:5 images.
- `localized/<locale>/` captioned 4:5 JPGs (1080x1350) for all 50 App Store locales, 4 per locale: `1_` guest, `2_` host (the take with the man and clipboard), `3_` check-out, `4_` refund.
- `captions.en.json` English captions, `captions.i18n.json` the 8 strings per language (44 languages) in this order: scene 1 headline, subtitle, scene 2 headline, subtitle, and so on.

## Scripts (run from repo root)
- `python3 -I tools/make_art.py` crops, resizes and captions the English versions.
- `python3 -I tools/make_localized_art.py [fonts_dir]` renders every locale. Needs Pillow with raqm and Noto Sans fonts for each script (Latin, Arabic, Hebrew, Devanagari, Bengali, Gujarati, Kannada, Malayalam, Oriya, Gurmukhi, Tamil, Telugu, Thai, and CJK JP/KR/SC/TC). Arabic, Hebrew and Urdu are laid out right to left. Latin words such as iPhone and PDF fall back to Noto Sans because the Indic, Arabic, Hebrew and Thai fonts lack Latin glyphs.

## Cost
Regenerating scenes 3 and 4 at 4:5 / 2K: 4 images x 301 credits = 1,204 credits. The first 16:9 round was spent in another thread.

## Caveats
- Translations were written by Claude and have not been checked by native speakers. Review before shipping, especially the Indic languages, Arabic, Hebrew and Urdu.
- Illustrations are AI-generated. They are marketing art and not real app footage; do not use them as an App Store app preview.
- Real app screenshots are separate (Figma file `UMXOue1AAXoBUvdNKETNMI`, see `fastlane/screenshots/README.md`).
- Scenes 1 and 2 have two takes each (`-a`, `-b`) and scenes 3 and 4 have `native-a`/`native-b`; only the `a` take of each scene (scene 2 uses `b`) is localized. Edit `BASE` in `tools/make_localized_art.py` to switch.
