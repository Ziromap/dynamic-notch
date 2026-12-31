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

**Synced lyrics:** turn them on in the Music tab and the line being sung lights up word by word, as on iPhone. Scroll through the song or click a line to jump there.

<p align="center"><img src="docs/en/lyrics.gif" width="680" alt="Synced lyrics in the Music tab, the current line lighting up as it's sung"></p>

**System:** CPU and memory with the apps that use the most (and a button to quit them), your AI agents' usage, keep your Mac awake, batteries and storage. Put the sections in the order you like.

<p align="center"><img src="docs/en/system.gif" width="680" alt="The System tab: AI agents usage and Keep awake"></p>

**Tools:** a calculator with conversions and currencies, an eyedropper with 50–1000 palettes, date math with world clocks, and QR codes with your logo.

<p align="center"><img src="docs/en/tools.gif" width="680" alt="The Tools tab: calculator, color palette, date math and a QR code with a logo"></p>

**Live activities and alerts:** with Dynamic Notch closed, music, the stopwatch and the timer stay in view beside the notch. It also lets you know when you connect your AirPods, plug in the charger, or a device is running low.

<p align="center"><img src="docs/en/activities.gif" width="680" alt="Activities beside the notch and the AirPods, charging and low battery alerts"></p>

**Drag files onto the notch:** keep them on the shelf for later or send them with AirDrop.

<p align="center"><img src="docs/en/drop.gif" width="680" alt="Drop zones for files: Shelf and AirDrop"></p>

**The Shelf:** click files to select them, then send them with AirDrop or convert them all at once; the copies appear on the Shelf. Switch to a list to see whole names.

<p align="center"><img src="docs/en/shelf.gif" width="680" alt="The Shelf: three images selected and converted to HEIC one after another, then the list view with whole names and file kinds"></p>

**Calendar:** see your week, month or year, hide the events to leave only the month, and add one by writing "Dinner with Ana tomorrow 8 pm".

<p align="center"><img src="docs/en/calendar.gif" width="680" alt="The Calendar tab: the week, the month with and without its events, a new event written in one phrase, and the year"></p>

**Focus:** work in rounds of 25 + 5 or 50 + 10 minutes from the Timer tab. An alert tells you when to rest, and the time left stays beside the notch.

<p align="center"><img src="docs/en/focus.gif" width="680" alt="Focus in the Timer tab: choosing a session, the second round counting down, the alert to take a break, the break, and the time left beside the closed notch"></p>

**No notch?** On displays without one, Dynamic Notch is a small pill in the menu bar. It hides while nothing is going on and drops down when you point at the top center or an alert comes in.

<p align="center"><img src="docs/en/no-notch.gif" width="680" alt="On a display without a notch, the hidden pill drops down under the pointer, opens, then an AirPods alert brings it down on its own"></p>

**Three themes:** Classic, Blur and Glass.

<p align="center"><img src="docs/en/themes.gif" width="680" alt="Dynamic Notch in the Classic, Blur and Glass themes"></p>

*The animations use demo data.*

## What it does

- **Music:** artwork, controls, progress bar and a visualizer in the artwork's colours (Music and Spotify), synced lyrics (from LRCLIB, off until you turn them on), or the Covers view to flip through the playlist's albums. Any other app playing sound gets previous, pause and next.
- **Live activities beside the notch:** music, stopwatch, timer, next event, shelf, Keep awake, volume and camera or microphone in use; up to 3 at once, as on iOS.
- **Tabs:** clock, calendar (today and tomorrow, the week, the month or the year, and new events in one phrase: "Meeting tomorrow 3 pm") and reminders, stopwatch, timer (with Focus, Pomodoro-style: 25 + 5 or 50 + 10, four rounds), clipboard, file shelf (with AirDrop), batteries (Mac, AirPods and other devices), system, mirror (camera) and quick notes saved to Notes.
- **System:** CPU and memory with the apps using the most, Keep awake (1 h, 2 h or no limit, with a countdown beside the notch), Claude Code and Codex usage (off until you turn it on; read from their local logs, nothing is sent), batteries and storage, in the order you choose.
- **Shelf:** click files to select them (⇧ for a range, ⌘A for all), then send them with AirDrop or convert them all at once: images to JPG, PNG, HEIC or PDF, videos to MP4 or M4A audio. Icons or a list with whole names.
- **No notch?** On other displays Dynamic Notch is a small pill in the menu bar that hides while nothing is going on and drops down when you point at the top center.
- **Tools:** a calculator for everyday and developer math (units, currencies, px to rem, hex and bitwise), an eyedropper that keeps your HEX colors and turns one into a 50–1000 palette, date and time math with world clocks, and QR codes with your logo, styles and colors taken from the logo.
- **Themes:** Classic (black), Blur and Glass (Liquid Glass under a black gradient, as on iOS 27).
- In Spanish or English, following your Mac's language.

## Install

1. Download `Dynamic-Notch-<version>.dmg` from [Releases](../../releases).
2. Open it and drag **Dynamic Notch** onto the **Applications** folder.
3. Open the app from Applications. The first time, macOS says it can't verify it, because it isn't notarized by Apple. Go to **System Settings › Privacy & Security**, scroll down to the message about Dynamic Notch and click **Open Anyway**. You only do this once.

The app opens by itself when you log in; you can turn that off from its menu in the menu bar (a square with a shape at the top, like the app icon), where **Quit** is too.

**Requires** macOS 15 or later; on a Mac without a notch, or on an external display, it shows as a pill. With several displays, rest the pointer at the top centre of one and Dynamic Notch moves there. The Blur and Glass themes need macOS 26.

## Permissions

Each permission is asked for only when you use the feature that needs it:

| Permission | What for |
|---|---|
| Automation (Music, Spotify, Finder, Notes) | Artwork and controls; selected files for the shelf; saving notes |
| System audio recording | Moving the visualizer to the music. Nothing is recorded |
| Calendars and Reminders | Your events, from the calendars you choose (iCloud, Google, Outlook…), today's reminders, and adding the events you write |
| Camera | The Mirror tab. Nothing is recorded |
| Accessibility | Only if you turn on cutting and pasting files with ⌘X / ⌘V in Finder, pasting directly from the clipboard search, keeping clear of the app's menus, or the buttons for music apps other than Music and Spotify |

The System tab can free up space by deleting caches that rebuild themselves (browsers, Xcode, npm…). It always shows you what it will delete and asks first.

Your data never leaves your Mac. The app only goes online for the Spotify artwork, the update check (you can turn it off), exchange rates when you type a currency, and lyrics if you turn them on. The [Privacy Policy](PRIVACY.md#privacy-policy) lists exactly what each one sends.

## Build from source

You need Xcode or the command line tools with Swift 6.

```bash
swift build                 # build
swift test                  # tests
scripts/bundle.sh --install # build the app and install it in Applications
scripts/bundle.sh --dmg     # build the DMG to share
scripts/qa.sh               # full QA: ends in APROBADO (passed) or RECHAZADO (failed)
```

Adding something with Claude or another AI agent? Point it to [AGENTS.md](AGENTS.md) first: how the app is built and the rules that keep its look and feel.

## Privacy, terms and license

- [Privacy Policy](PRIVACY.md#privacy-policy): what the app uses, what it stores and how to delete it.
- [Terms of Use](TERMS.md#terms-of-use)
- [MIT License](LICENSE) for the code. The Dynamic Notch name and icon are reserved (see the [terms](TERMS.md#terms-9)).
- [Changelog](CHANGELOG.md#english) · [Security](SECURITY.md#reporting-a-vulnerability)
- Questions or problems? Open an issue on [Issues](../../issues).

Dynamic Notch is not affiliated with Apple.

Made by Jarov Dávila, with the help of AI (Claude). See [how the app was made](TERMS.md#terms-9).
