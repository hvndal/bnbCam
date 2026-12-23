# Screen audit and overhaul, slice 2

Date: 2026-12-22. Every screen and its actions were read in the code, compared with the rules below, and changed where they fell short.

**Status: written, not yet built.** There is no Xcode on the machine this was written on. Swift syntax is checked and the pure save logic was run on Linux, but no screen here has been compiled, run on a simulator or seen on a phone. See "Test on an iPhone first".

## The rules

1. **A capture is never lost.** The camera's bytes are on disk before anything else happens. Anything unfinished is finished at the next launch.
2. **Never claim more than is true.** No "saved" before it is saved, no stamp mentioned in a file that carries none, no import called live.
3. **One action colour.** Rust (`BC.Color.action`) means "do this next" and is used for nothing else. One such button per screen. Selection is royal blue, status is green, amber or red.
4. **Setup never blocks a picture.** No stay, no room and no name are needed to take one.
5. Touch targets are at least 44 pt. Every icon button has a spoken label. Reduce Motion and Reduce Transparency are respected.

## How pictures used to get lost, and what happens now

| Before | Now |
|---|---|
| Closing the camera stopped the session while a picture was still being processed | `CameraController.stop()` waits for pictures in progress |
| Closing the camera or taking a call during a video dropped the finished file: nobody was listening any more | The recording is written straight into the inbox and is sealed however it ended |
| A second quick shot replaced the callback of the first | Each shot has its own `PhotoProcessor` |
| The stamp was drawn before the original was safely stored; an error lost both | Original first (`CaptureJournal`), then stamp, then seal. If drawing fails twice, the original is sealed and the screen says the stamp is missing |
| A failed database save left a record in memory that vanished at the next launch | The record is taken out again, the bytes stay in the inbox, and the app says so |
| Without a stay, the shutter only played a demo and saved nothing | Pictures go to "Quick captures" |
| "Save to Photos" failures were ignored; the option was off and hidden in Settings | Asked once after the first picture. A failed copy is shown, kept and can be retried |
| Videos had no visible time stamp | A second copy is made with a running clock, place, property and record number. The recording itself is never altered |
| Failed imports were skipped and still reported as a success | Counted and shown |
| A full phone failed at the moment of the shot | Checked before the shot; videos stop cleanly while there is still room to save them |
| The recorded time was the time of saving | It is the time of exposure (photo) or of the first frame (video) |

## Screen by screen

| Screen | Changed |
|---|---|
| **Camera** | New layout with Liquid Glass controls. Top pill always says where the picture goes (room, stay, phase) and opens one tray: phase, stay, rooms, free-form, skip this room, add a room, grid. Shutter is free again as soon as the camera has the picture. Full seal animation once per visit, then a check on the thumbnail. Live time is always visible because it is always printed. Volume buttons and Camera Control take pictures on iOS 26 |
| **Stays** | Empty screen starts with "Take a photo now"; "New stay" is second. The guide appears once there is a stay. Plus button is plain toolbar glass |
| **New stay** | Third choice, "Just take photos". Rooms are optional. Main button at the bottom, in reach. Focused and free-form stays open the camera next |
| **Stay detail** | Free-form section with all pictures without a room. Rooms can be skipped (swipe or long-press) and stop counting as missing. Main button works without rooms. Checking all seals no longer freezes the screen |
| **Room gallery** | Also shows free-form pictures. Import errors are shown |
| **Photo and video detail** | Video: switch between stamped copy and original, length, stamp progress. File under another room later (the room is a label and is not sealed). Item, purchase date and cost when damage is flagged. No second stamp drawn over a stamped picture. One share button instead of two |
| **Compare** | Free-form pictures included. Two texts that were English in every language are translated. Bigger steppers, usable with VoiceOver |
| **Timeline** | Spoken labels on thumbnails |
| **Export** | Time-stamped copies sit next to the originals. A file that cannot be copied stops the export instead of being left out silently. Item, purchase date and cost in the PDF and the manifest |
| **Onboarding, Settings** | Rust removed from decoration. Appearance names translated. Turning on Photos copies asks for access right away and switches back if refused |
| **Floating camera button** | Uses today's stay only, never a past one |
| **Paywall, plans, reports list, verify, language picker, splash** | Read, no change beyond the shared main button |

## What a damage claim needs

Checked against the published Host Damage Protection terms (2026) and the platform's help pages on 2026-12-22. App text stays generic and names no platform.

| Asked for | In the app |
|---|---|
| Ask the guest within 14 days of check-out, file with evidence within 30 | Both countdowns, already there |
| Evidence that is genuine and not altered, including by AI | Untouched original plus SHA-256, sealed order, live or imported label. A stamp is only ever on a separate copy |
| Photos and videos from before and after | Same-angle overlay, compare screen, before and after pages in the PDF |
| Item, make and model, purchase date, condition, cost to repair or replace | New fields on flagged captures |
| Receipts and repair estimates | Reminder under those fields. They can be added as imported photos |

No app can promise that a claim is accepted.

## Seal format

Photos keep format v2. Videos use v3, which adds one line, `duration=`. Seals made by earlier builds keep their exact text.

Videos taken with earlier builds get no stamped copy: those builds noted when the recording ended, so a running clock would show the wrong time.

## Decision for the owner

"Quick captures" stays do not count towards the number of properties in a plan. Someone on the one-property plan could therefore photograph several places there. This keeps the camera from ever refusing a picture; change `PlanRules.activePlaces` to count them instead.

## Test on an iPhone first

1. Take a photo, close the camera at once, open the stay: it must be there.
2. Take ten photos as fast as possible: all ten, in order.
3. Record a video and press the X while recording. Again with a phone call. Again by going to the home screen.
4. Record a video and force-quit the app. Open it: "Unfinished captures recovered".
5. Open the stamped copy of a portrait and a landscape video: the clock is upright, at the bottom, and runs.
6. Turn on Photos copies, then remove access in iOS Settings and take a picture: the failure is shown with a retry.
7. Export a packet and compare the SHA-256 of one original with the manifest.
8. Camera controls over a white wall, with Reduce Transparency on, and at the largest text size.
