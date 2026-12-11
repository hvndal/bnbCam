# App screens

These are the **approved design screens** exported from the Figma file (`UMXOue1AAXoBUvdNKETNMI`, pages "Screens Light" and "Screens Dark") on 2026-12-11. They are not captures of the running app: the Swift code has not been compiled yet, so the real app can differ in small ways until it is built and checked on an iPhone.

## All screens at a glance

![Light mode contact sheet](screens/contact-sheet-light.jpg)

![Dark mode contact sheet](screens/contact-sheet-dark.jpg)

## Where the code already differs from these designs

| Screen | Design shown here | What the code does (`BeforeCam/Views`) |
|---|---|---|
| Onboarding | 2 pages (welcome, privacy and permissions) | 7 pages: welcome, add a stay, three "how sealing works" steps, privacy and permissions, then the paywall (`Onboarding/OnboardingView.swift`) |
| Paywall | Old sketch with placeholder prices (yearly $24.99, lifetime $49.99) | Four plans by number of properties (1, 2, 3, unlimited), each sold monthly, yearly or lifetime, lifetime selected by default (`Paywall/PaywallView.swift`, `Models/Plan.swift`). Prices are in `docs/UPLOAD-GUIDE.md` |
| Reports tab | No design frame | Implemented in `Reports/` |

Known flaw in the design file: the dark-mode welcome frame has a light background with white text, so its title is unreadable in the export below. The code uses the adaptive colour `BC.Color.bgPrimary` for that screen, so the app itself should not have this problem. Check it on a device.

## Light mode

| | | |
|---|---|---|
| **01 Welcome**<br><img src="screens/light/01-welcome.jpg" width="260"> | **02 Privacy and permissions**<br><img src="screens/light/02-privacy-and-permissions.jpg" width="260"> | **03 Stays**<br><img src="screens/light/03-stays.jpg" width="260"> |
| **04 New stay**<br><img src="screens/light/04-new-stay.jpg" width="260"> | **05 Check-in checklist**<br><img src="screens/light/05-check-in-checklist.jpg" width="260"> | **06 Camera**<br><img src="screens/light/06-camera.jpg" width="260"> |
| **07 Photo details**<br><img src="screens/light/07-photo-details.jpg" width="260"> | **08 Timeline**<br><img src="screens/light/08-timeline.jpg" width="260"> | **09 Before / after**<br><img src="screens/light/09-before-after.jpg" width="260"> |
| **10 Export proof**<br><img src="screens/light/10-export-proof.jpg" width="260"> | **11 Settings**<br><img src="screens/light/11-settings.jpg" width="260"> | **12 Paywall (old sketch)**<br><img src="screens/light/12-paywall-old-sketch.jpg" width="260"> |

## Dark mode

The Figma file has no dark frame for screens 02 and 06 (the camera is dark in both modes).

| | | |
|---|---|---|
| **01 Welcome**<br><img src="screens/dark/01-welcome.jpg" width="260"> | **03 Stays**<br><img src="screens/dark/03-stays.jpg" width="260"> | **04 New stay**<br><img src="screens/dark/04-new-stay.jpg" width="260"> |
| **05 Check-in checklist**<br><img src="screens/dark/05-check-in-checklist.jpg" width="260"> | **07 Photo details**<br><img src="screens/dark/07-photo-details.jpg" width="260"> | **08 Timeline**<br><img src="screens/dark/08-timeline.jpg" width="260"> |
| **09 Before / after**<br><img src="screens/dark/09-before-after.jpg" width="260"> | **10 Export proof**<br><img src="screens/dark/10-export-proof.jpg" width="260"> | **11 Settings**<br><img src="screens/dark/11-settings.jpg" width="260"> |
| **12 Paywall (old sketch)**<br><img src="screens/dark/12-paywall-old-sketch.jpg" width="260"> | | |

## Store screenshots

The App Store screenshots are a separate set (page "📲 App Store Screenshots" in the same Figma file). See `docs/UPLOAD-GUIDE.md` for how to export them.
