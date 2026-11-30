# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos (the app), web (the landing page in `site/`)

## Stack

- App: Swift 6.2, SwiftUI and AppKit, Swift Package Manager, macOS 26+.
- Landing page: Astro, in `site/` inside this repository (user's choice).

## Users

Mac users who take a lot of screenshots for work (developers, designers, product people, support) and lose them on the Desktop under names like `Screenshot 2026-11-30 at 11.42.07.png`. Their job: capture something, share or annotate it quickly, and find it again days later.

## Product Purpose

Glimpse is a menu-bar app that takes the screenshot, gives it a real name from what is on screen, reads every word inside so it can be searched, and keeps the Desktop tidy. Success: the user never renames or hunts for a screenshot again.

## Positioning

Free and open source, fully on-device. Text recognition uses Apple Vision and naming uses Apple Intelligence on the Mac; no account, no uploads, no analytics. On MacBooks with a notch, the notch becomes the capture launcher and shows each new screenshot.

Reference products named by the user: clevershot.app (same category, the original model for the app) and Linear (visual quality bar).

## Operating Context

Captures by global shortcut (⇧⌘2 area, ⇧⌘1 screen, ⌥⇧⌘2 window, ⌥⇧⌘6 scrolling, ⌥⇧⌘L library), from the menu bar or from the notch. Results go to a corner preview or the notch, then to a library window.

## Capabilities and Constraints

Real names (clean, dated, by app or template), search inside screenshots (SQLite FTS), notch integration, safe copy (blurs emails, keys, tokens, card numbers in what is copied), markup editor (arrow, box, highlight snapping to text, steps, pen, text, pixelate), Beautify (gradient, mesh, pattern backgrounds), scrolling capture, tidy Desktop, six app icons, self-timer, bug reports.

Distribution: free DMG on GitHub Releases (`https://github.com/alexdissi/Glimpse/releases/latest/download/Glimpse.dmg`), currently v1.0.0. Not notarized: first launch needs Privacy & Security → Open Anyway. Requires macOS 26.

## Brand Commitments

- Name: Glimpse. Mark: "Split", a rounded square cut on the diagonal, upper half solid, lower half at 38% (or blue on some icon variants).
- Accent: electric blue `#4f6bff`. Classic icon tile: graphite gradient `#2b2d33` → `#0d0e10`.
- Voice: short, plain, concrete. English UI copy.

## Evidence on Hand

App icon: `docs/icon.png`. No testimonials, user counts, press, ratings or reviews exist; never invent them. No pricing: the app is free.

## Product Principles

1. Everything stays on the Mac.
2. The screenshot is useful the second after it is taken: named, searchable, shareable.
3. Zero setup beyond one permission.
4. Native, fast and quiet; it lives in the menu bar and the notch.
