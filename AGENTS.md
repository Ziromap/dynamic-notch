# Working on Dynamic Notch with an AI agent

[Español](AGENTS.es.md)

This file is for Claude, Codex, Cursor, Copilot or any other coding agent, and for the person guiding it.
Read it before changing anything. It explains how the app is built and the rules that keep new features
looking and behaving like the rest of the app, so you don't have to start from scratch.

Your own version can have whatever you like. If you want a change to come back into this repository, it has
to follow this guide. The look and feel of Dynamic Notch is not up for change in a contribution.

## What the app is

Dynamic Notch is a menu-bar app for macOS (no Dock icon). It draws a black shape over the MacBook's notch.
The shape grows into a card when you hover over it or click it. On screens without a notch it becomes a
small pill in the menu bar, hidden while idle (an invisible area brings it down). The card has tabs: Music, Clock, Calendar, Stopwatch, Timer,
Clipboard, Shelf, System, Mirror, Quick Notes, Tools and Settings.

- Swift 6 with strict concurrency, AppKit and SwiftUI, Swift Package Manager. No Xcode project.
- No third-party dependencies.
- The source code keeps its first name, **Isla**: targets `Isla` and `IslaCore`, bundle id `local.isla`.
  Don't rename them: saved settings live under that name.

## Layout

| Path | What lives there |
| --- | --- |
| `Sources/IslaCore` | Pure logic with no AppKit or SwiftUI: geometry, parsers, maths, text. Everything testable goes here. |
| `Sources/Isla` | The app: the floating panel (`IslaApp.swift`), state (`IslandModel.swift`), the island and its tabs (`IslandView.swift`, `WidgetViews.swift`), Settings (`IslandSettings.swift`), one file per larger feature. |
| `Tests/IslaCoreTests` | Tests with Swift Testing (`@Test`, `#expect`), tests for every `IslaCore` file. |
| `scripts/qa.sh` | The full check. It ends in `APROBADO` (passed) or `RECHAZADO` (failed). |
| `scripts/bundle.sh` | Builds the `.app` (`--open`, `--install`, `--dmg`). |

## Commands

```bash
swift build -Xswiftc -warnings-as-errors   # must build with no warnings
swift test                                 # must pass
scripts/qa.sh                              # must end in APROBADO
swift run Isla                             # run it (quit from the menu-bar icon)
```

`ISLA_*` environment variables open the unbundled app in a given state, with made-up data.
For example, `ISLA_EXPANDED=1 ISLA_TAB=music ISLA_MUSIC=1 swift run Isla` opens the Music tab with a demo song.
`CLAUDE.md` lists all of them. Use them to see your change and to take screenshots. Never take screenshots
with someone's real songs, files, calendar, clipboard or device names.

## How we work

1. **Smallest complete change.** Reuse what exists before writing anything new. Don't add options,
   abstractions or "for later" code nobody asked for.
2. **Logic in `IslaCore`, with a test.** A parser, a calculation or a rule gets a small test.
3. **Build with no warnings, then run `swift test` and `scripts/qa.sh`.** QA also checks that the app
   doesn't crash, uses under 1 % CPU at rest and stays under 150 MB of memory.
4. **Have someone else review it.** That can be a person or a fresh agent. Give them the change and the
   request, not your opinion of it.
5. **Look at it.** Run it with the `ISLA_*` variables and check it in both the collapsed and the open island.
6. Commits, the README, the CHANGELOG and releases are written in English first, with Spanish alongside.

## House rules

- **Nothing runs at rest.** Timers, polling and animations run only while they're on screen: use the view's
  `.task`, or a `TimelineView` whose period becomes long when nothing changes.
- **Reduce Motion is respected.** Use `IslandMotion.reduced` (a short ease) instead of springs, and turn off
  blur, scale and bounce effects.
- **Only public APIs.** No private frameworks and nothing that needs System Integrity Protection turned off.
- **Privacy first.** Nothing leaves the Mac unless a feature needs it. A new connection is off by default
  unless the feature can't work without it, can always be turned off, and goes in `PRIVACY.md`.
  No analytics and no accounts.
- **Ask before acting.** Anything that deletes, quits an app or changes the system takes two steps: the
  button asks first, then acts. Deleting moves things to the Trash when it can.
- **Two languages.** Every visible text uses `tr("Spanish", "English")` from `Localization.swift`. Never
  write a user-facing string in only one language.
- **Accessibility.** Icon-only buttons get `.accessibilityLabel` and `.help`. Toggles also get `.accessibilityValue`.
- **Concurrency.** UI code is `@MainActor`. The build uses Swift 6 strict concurrency, so silence nothing
  with `@unchecked` or `nonisolated(unsafe)` unless there's a stated reason.

## Visual identity: keep it

The app should look like one piece. A new feature reuses these:

- **The island is black.** The shape, its notch-shaped top and its corners live in `IslandShape`. The
  Settings themes (Classic, Blur, Glass) change only the material. Don't add colored backgrounds, borders or
  new shapes for the island.
- **White on black.** Text and icons are white at set strengths:
  - 1 for the main content;
  - about 0.5–0.6 for secondary text;
  - 0.35–0.45 for captions and section titles;
  - 0.08–0.12 for the fill of cards and buttons.

  Color is only for meaning: red for danger or full, orange for warning, green for done, red also for today in the Calendar, and the album's
  own colors in Music. Don't add brand colors.
- **System font, SF Symbols.** `.font(.system(size:weight:))`, usually 11–14 pt semibold or medium, bigger
  only for a tab's main figure (the clock, the timer). Icons are SF Symbols, never images you add.
- **Shapes.** Cards are `RoundedRectangle(cornerRadius: 12, style: .continuous)` at `.white.opacity(0.08)`.
  Pills and buttons are `Capsule`. Always use continuous corners.
- **Ready-made pieces** (in `WidgetViews.swift` unless noted):
  - `SectionTitle` and `SectionDivider` for sections;
  - `ModeButton` for a small on/off toggle;
  - `ProgressRing` for a percentage;
  - `PillSlider` for a slider;
  - `MediaButton` and `RoundButton` for larger controls;
  - `PressScale` as the button style for every button (`IslandView.swift`).
- **Motion.** Use `IslandMotion`:
  - `expand` and `collapse` for the shape;
  - `contentIn` and `contentOut` for content;
  - springs elsewhere of about `response 0.3–0.55` and `dampingFraction 0.8–0.9`.

  Bounce is only for things the user throws or opens. Everything has to be interruptible: never block input
  during an animation.
- **Size.** Content never makes the island taller than the maximum height set in Settings. Long content
  scrolls inside it.

If a feature seems to need something outside this list, keep it out of the contribution and raise it in the
pull request first.

## Adding a tab

1. Add a case to `IslandTab` in `IslandModel.swift`. Give it an `icon` (an SF Symbol) and a `title` (`tr`).
   Add it to `IslandModel.defaultHidden` if not everyone needs it.
2. Put its view in its own file, or in `WidgetViews.swift` if it's small, using the pieces above. Show it
   from the `switch` in `ExpandedContent` (`IslandView.swift`).
3. Any option it has goes in `IslandModel` (saved with `UserDefaults`) and is shown in `IslandSettings.swift`.
   It also has to be reset by "Reset all settings".
4. Add an `ISLA_*` demo hook in `QA` (`IslaApp.swift`) if it shows personal data, and document it in `CLAUDE.md`.
5. Put the logic in `IslaCore` and write tests. Run QA, look at it, and check Reduce Motion.

## Proposing a change

Open a pull request with:
- what it does;
- screenshots taken with the `ISLA_*` demo hooks;
- the output of `scripts/qa.sh`.

Releases, signing and the version number belong to the maintainer.
