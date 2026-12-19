<p align="center">
  <img src="docs/icono.png" width="128" height="128" alt="Dynamic Notch icon">
</p>

<h1 align="center">Dynamic Notch</h1>

<p align="center">
  The iPhone's Dynamic Island, on your Mac's notch.<br>
  <a href="../../releases/latest"><b>Download the latest version</b></a> · <a href="README.es.md">Español</a>
</p>

<p align="center">
  <img src="docs/en/hero.gif" width="680" alt="Dynamic Notch opens and closes over the notch, showing the song that's playing">
</p>

A menu bar app (no Dock icon) that blends into the notch and opens with an animation when you click it (or, if you prefer, just by hovering).

## In action

**Every tab:** quick notes, music, clock, calendar and reminders, stopwatch, timer, clipboard, file shelf and batteries.

<p align="center"><img src="docs/en/tour.gif" width="680" alt="A tour of the tabs with Dynamic Notch open"></p>

**Covers:** flip through the albums of the playlist that's playing, and click one to play it.

<p align="center"><img src="docs/en/covers.gif" width="680" alt="The Covers view in the Music tab, with the albums of the playing playlist"></p>

**Live activities and alerts:** with Dynamic Notch closed, music, the stopwatch and the timer stay in view beside the notch. It also lets you know when you connect your AirPods, plug in the charger, or a device is running low.

<p align="center"><img src="docs/en/activities.gif" width="680" alt="Activities beside the notch and the AirPods, charging and low battery alerts"></p>

**Drag files onto the notch:** keep them on the shelf for later or send them with AirDrop.

<p align="center"><img src="docs/en/drop.gif" width="680" alt="Drop zones for files: Shelf and AirDrop"></p>

**Three themes:** Classic, Blur and Glass.

<p align="center"><img src="docs/en/themes.gif" width="680" alt="Dynamic Notch in the Classic, Blur and Glass themes"></p>

*The animations use demo data.*

## What it does

- **Music:** artwork, controls, progress bar and a visualizer in the artwork's colours (Music and Spotify), or the Covers view to flip through the playlist's albums.
- **Live activities beside the notch:** music, stopwatch, timer, next event and shelf; up to 3 at once, as on iOS.
- **Tabs:** clock, calendar and reminders, stopwatch, timer, clipboard, file shelf (with AirDrop), batteries (Mac, AirPods and other devices), system, mirror (camera) and quick notes saved to Notes.
- **Tools:** a calculator for everyday and developer math (units, currencies, px to rem, hex and bitwise), an eyedropper that keeps your HEX colors and turns one into a 50–1000 palette, date and time math with world clocks, and QR codes with your logo, styles and colors taken from the logo.
- **Themes:** Classic (black), Blur and Glass (Liquid Glass under a black gradient, as on iOS 27).
- In Spanish or English, following your Mac's language.

## Install

1. Download `Dynamic-Notch-<version>.dmg` from [Releases](../../releases).
2. Open it and drag **Dynamic Notch** onto the **Applications** folder.
3. Open the app from Applications. The first time, macOS says it can't verify it, because it isn't notarized by Apple. Go to **System Settings › Privacy & Security**, scroll down to the message about Dynamic Notch and click **Open Anyway**. You only do this once.

The app opens by itself when you log in; you can turn that off from its menu in the menu bar (a square with a shape at the top, like the app icon), where **Quit** is too.

**Requires** macOS 15 or later, on a Mac with a notch. The Blur and Glass themes need macOS 26.

## Permissions

Each permission is asked for only when you use the feature that needs it:

| Permission | What for |
|---|---|
| Automation (Music, Spotify, Finder, Notes) | Artwork and controls; selected files for the shelf; saving notes |
| System audio recording | Moving the visualizer to the music. Nothing is recorded |
| Calendars and Reminders | Your next event and today's reminders |
| Camera | The Mirror tab. Nothing is recorded |
| Accessibility | Only if you turn on cutting and pasting files with ⌘X / ⌘V in Finder |

The System tab can free up space by deleting caches that rebuild themselves (browsers, Xcode, npm…). It always shows you what it will delete and asks first.

Your data never leaves your Mac. The only internet connection is to download the artwork of the song playing in Spotify (Spotify gives the artwork as a link).

## Build from source

You need Xcode or the command line tools with Swift 6.

```bash
swift build                 # build
swift test                  # tests
scripts/bundle.sh --install # build the app and install it in Applications
scripts/bundle.sh --dmg     # build the DMG to share
scripts/qa.sh               # full QA: ends in APROBADO (passed) or RECHAZADO (failed)
```

## Privacy, terms and license

- [Privacy Policy](PRIVACY.md#privacy-policy): what the app uses, what it stores and how to delete it.
- [Terms of Use](TERMS.md#terms-of-use)
- [MIT License](LICENSE) for the code. The Dynamic Notch name and icon are reserved (see the [terms](TERMS.md#terms-9)).
- [Changelog](CHANGELOG.md#english) · [Security](SECURITY.md#reporting-a-vulnerability)
- Questions or problems? Open an issue on [Issues](../../issues).

Dynamic Notch is not affiliated with Apple.

Made by Jarov Dávila.
