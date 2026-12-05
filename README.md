# DisplayMenu

A lightweight native macOS menu bar app that displays the five built-in display scaling sizes and lets you switch display resolution with a single click.

## Features

- **Menu bar icon** (`LSUIElement` accessory app — stays out of the Dock).
- **Hover or click to open**: Hovering over the menu bar icon opens the popover automatically; clicking pins it open, and clicking outside closes it.
- **Native System Settings presets**: Lists the five built-in Retina display sizes (ordered from **More Space** to **Larger Text** with **Default** marked).
- **Instant switching**: Applies resolution changes via `CoreGraphics` (`CGConfigureDisplayWithDisplayMode`).

## Install

```sh
brew tap neves/macos-display-menu https://github.com/neves/macos-display-menu
brew install --cask --no-quarantine display-menu
```

## Requirements

- macOS 14.0+
- Xcode Command Line Tools (Swift 6.0+)

## Build & Run

```bash
./build.sh
open build/DisplayMenu.app
```

If macOS Gatekeeper warns on a downloaded build that isn't notarized with an Apple Developer ID, open **System Settings → Privacy & Security → Open Anyway** or run:

```bash
xattr -cr /Applications/DisplayMenu.app
```

## Versioning & Releases

The current version is stored in [`VERSION`](VERSION) (`0.0.1`) and [`Resources/Info.plist`](Resources/Info.plist). Pushing a change to `VERSION` or `Resources/Info.plist` on `main` (or pushing a `v*` tag) triggers `.github/workflows/release.yml` to build `DisplayMenu.app`, package `DisplayMenu-<version>.zip`, and publish a GitHub Release.
