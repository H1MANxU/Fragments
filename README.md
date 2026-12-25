# Fragments

I wanted my Mac desktop to feel like my own, so I built Fragments. It's a native macOS app that lets you arrange and customize the things you actually want on your desktop.

[Download Fragments](https://github.com/H1MANxU/Fragments/releases) · [Build from source](#build-from-source)

## What it can do

- Arrange, resize and add multiple desktop widgets in Studio.
- Customize widget backgrounds with photos, GIFs, muted looping videos, solid colors or gradients.
- Save separate layouts and keep your images, positions and settings when switching between them.
- Use the focus timer, clock, calendar, reminders, photo galleries, system monitor and shortcuts.
- Control local music or an existing YouTube Music session in Brave or Chrome, with album artwork, track info and playback progress.
- Set a static wallpaper or optional muted video wallpaper.

## Screenshots

Real screenshots of the desktop widgets from development.

| Focus timer | Calendar |
| --- | --- |
| ![Focus timer](docs/screenshots/focus.webp) | ![Calendar](docs/screenshots/calendar.webp) |

![System monitor and shortcuts](docs/screenshots/system.webp)

## Installation

Requires macOS 14 or later. Release builds target both Apple Silicon (M-series) and Intel Macs. The app has been used on an M4 Mac; Intel desktop behavior still needs hands-on testing.

1. Open [Releases](https://github.com/H1MANxU/Fragments/releases) and download the universal ZIP from the latest published release.
2. Extract it and move Fragments.app into Applications.
3. Open Fragments. The F menu opens Studio, hides tiles or quits the app.

No Xcode is needed for a prebuilt release. Check the release notes to see whether the app has been notarized. An archive marked `unnotarized` is ad-hoc signed and may be blocked by macOS. If blocked, use a notarized release when available or build from source instead. Verify the ZIP against the published SHA-256 checksum before installing.

## Using Fragments

- **Studio:** add tiles, drag the handles to resize, and choose background, opacity, crop, blur, darkness and text color.
- **Focus:** choose a preset or enter a custom duration in Studio (1 second to 24 hours). The menu bar displays remaining time while running. At zero, Fragments rings for up to 20 seconds while running. Dismiss the alarm from the Focus tile or the F menu. Enable Notifications for Fragments for completion alerts, including a notification sound when allowed. A muted Mac or sleep can delay or suppress alerts.
- **Layouts:** save named layouts from My layouts. Recent layouts restore previous arrangements. The latest layout is saved automatically.
- **Music:** open YouTube Music in Brave or Chrome, then connect the browser in the tile. Playback continues in the browser. macOS may request automation or media-key permissions for controls. Local music is also supported.
- **Wallpaper:** only applying wallpaper changes the system wallpaper. Stop the optional video wallpaper or quit Fragments to stop it.

## Build from source

Install Apple's Command Line Tools or Xcode, with a macOS 14 or newer SDK.

```bash
git clone https://github.com/H1MANxU/Fragments.git
cd Fragments
bash Build.command
```

To test and build a universal distribution archive:

```bash
bash TestCore.command
bash TestMac.command
bash Release.command
```

The universal ZIP and checksum are written to `dist/release/`. See [release and notarization instructions](docs/RELEASING.md) for publishing.

## A little about the implementation

Fragments is built with Swift, SwiftUI, AppKit, SQLite and a small C core for geometry, timing and system metrics. UI, desktop windows, media, persistence and layout logic are separate components.

Settings, layouts and imported images live in `~/Library/Application Support/Fragments/`. Linked videos, audio and shortcuts still depend on their original files. Replacing the app does not intentionally remove this data. Back it up before upgrades.

Weather is optional and uses Open-Meteo. Calendar access is optional and read-only. Music playback uses your existing browser session or chosen local files. No chatbot service is required.
