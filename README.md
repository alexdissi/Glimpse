<div align="center">

<img src="docs/icon.png" width="128" alt="Glimpse app icon">

# Glimpse

**Your screenshots, named and searchable.**

Glimpse is a macOS menu-bar app that gives every screenshot a real name, reads the text in it, and lets you find it again in a second. Everything runs on your Mac.

[![Latest release](https://img.shields.io/github/v/release/alexdissi/Glimpse?label=release&color=4f6bff)](https://github.com/alexdissi/Glimpse/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/alexdissi/Glimpse/total?color=4f6bff)](https://github.com/alexdissi/Glimpse/releases)
[![CI](https://github.com/alexdissi/Glimpse/actions/workflows/ci.yml/badge.svg)](https://github.com/alexdissi/Glimpse/actions/workflows/ci.yml)
![macOS 26+](https://img.shields.io/badge/macOS-26%2B-0f1011?logo=apple&logoColor=white)
![Swift 6.2](https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white)
![On-device](https://img.shields.io/badge/privacy-on--device-22a06b)

[**Download Glimpse.dmg**](https://github.com/alexdissi/Glimpse/releases/latest/download/Glimpse.dmg)

<img src="docs/onboarding.png" width="720" alt="Glimpse welcome screen">

</div>

## Why

`Screenshot 2026-11-30 at 11.42.07.png` tells you nothing. Glimpse turns it into `stripe-pricing-page.png` a second after you take it, indexes every word on screen, and keeps your Desktop clean.

## Features

| | |
|---|---|
| **Real names** | Names come from the text on screen, the app and the window. Apple Intelligence sharpens them when it's on. Pick a style: clean, dated, by app or your own template. |
| **Search inside screenshots** | Every word is read with Apple Vision and indexed. Type `invoice` and get the screenshot that had it. |
| **Notch** | On a MacBook with a notch, point at it to capture an area, window, screen or scrolling page. New screenshots drop into it with Copy, Edit and Beautify. |
| **Safe copy** | Emails, API keys, tokens and card numbers are blurred in everything you copy. The original file never changes. |
| **Markup editor** | Arrows, boxes, highlights that snap to text, numbered steps, pen, text and pixelate. |
| **Beautify** | Put a screenshot on a gradient, mesh or pattern background with padding, corners and shadow, ready to share. |
| **Scrolling capture** | Capture a whole page and Glimpse stitches it together. |
| **Tidy Desktop** | Screenshots older than a day move into a dated folder in your library. |
| **Six app icons** | Classic, Daylight, Electric, Ink, Aurora and Paper. |

<p align="center">
  <img src="docs/naming.png" width="420" alt="Choosing a naming style">
  <img src="docs/icons.png" width="420" alt="Choosing an app icon">
</p>

## Shortcuts

| Action | Shortcut |
|---|---|
| Capture an area | <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>2</kbd> |
| Capture the screen | <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>1</kbd> |
| Capture a window | <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>2</kbd> |
| Scrolling capture | <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>6</kbd> |
| Open the library | <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>L</kbd> |

While selecting: <kbd>Space</kbd> switches between area and window, <kbd>⇧</kbd> drag makes a square, arrow keys move the selection, <kbd>Esc</kbd> cancels.

## Install

1. Download [`Glimpse.dmg`](https://github.com/alexdissi/Glimpse/releases/latest/download/Glimpse.dmg) from the latest release.
2. Open it and drag **Glimpse** into **Applications**.
3. The app is not notarized yet, so macOS blocks the first launch. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
4. Allow **Screen & System Audio Recording** when Glimpse asks. The welcome tour walks you through it.

Requires macOS 26 or later. Apple Intelligence naming needs a Mac that supports it.

## Privacy

- Text recognition runs with Apple Vision on your Mac.
- Smarter names use Apple Intelligence on your Mac.
- No account, no analytics, no network calls. Screenshots and their index stay in your folders.

## Build from source

You need Xcode 26 or the Command Line Tools with the macOS 26 SDK.

```sh
git clone https://github.com/alexdissi/Glimpse.git
cd Glimpse
./Scripts/test.sh              # run the tests
./Scripts/build.sh             # build build/Glimpse.app
./Scripts/build.sh --install   # build and copy it to /Applications
./Scripts/make-dmg.sh          # package build/Glimpse.dmg
```

## Releases

Versions follow `MAJOR.MINOR.PATCH`. The number lives in [`VERSION`](VERSION), is written into the app at build time and shows in Settings and in the menu.

```sh
./Scripts/release.sh patch   # 1.0.0 → 1.0.1
./Scripts/release.sh minor   # 1.0.1 → 1.1.0
./Scripts/release.sh 2.0.0   # any exact version
```

The script bumps `VERSION`, commits, tags `vX.Y.Z` and pushes. The [Release workflow](.github/workflows/release.yml) then tests, builds `Glimpse.app`, packages `Glimpse.dmg` and publishes the GitHub release with its changelog.

## Project layout

```
Sources/
  GlimpseCore/   naming, text recognition, sensitive-data detection, search index (SQLite FTS), scroll stitching
  Glimpse/       the app: capture, menu bar, notch, library, editor, beautify, onboarding, settings
Tests/           GlimpseCore tests (swift-testing)
Scripts/         build, test, icon, DMG and release
```
