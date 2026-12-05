# AGENTS.md

Guidelines for coding agents working in `macos-display-menu`.

## Project Overview

Native macOS menu bar utility built with Swift Package Manager (`Package.swift`) and AppKit (`CoreGraphics` + `AppKit`, macOS 14+).

- `Sources/DisplayMenu/main.swift`: Sets `NSApplication.shared.setActivationPolicy(.accessory)` and launches `AppDelegate`.
- `Sources/DisplayMenu/AppDelegate.swift`: Manages `NSStatusItem`, `NSPopover`, global/local `NSEvent` monitors for hover-to-open and outside-click-to-close, and display refresh triggers.
- `Sources/DisplayMenu/DisplayManager.swift`: Queries `CGDisplayCopyAllDisplayModes`, filters to the five built-in Retina scaling presets matching System Settings > Displays, and applies changes via `CGConfigureDisplayWithDisplayMode(..., .permanently)`.
- `Sources/DisplayMenu/DisplayMenuViewController.swift`: Pure AppKit popover UI (`NSStackView`, hover-highlighted `PresetRowView` rows, `Open on hover` toggle, `Quit` button).
- `Resources/Info.plist` & `VERSION`: App metadata (`LSUIElement = true`) and semantic version (`0.0.1`).
- `Casks/display-menu.rb`: Homebrew Cask definition (updated automatically by `.github/workflows/release.yml` on release).
- `build.sh`: Builds release binary (`swift build -c release --disable-sandbox`), assembles `build/DisplayMenu.app`, injects `VERSION` into `Info.plist`, and ad-hoc signs with `codesign`.

## Build & Verification

```bash
./build.sh
codesign --verify --verbose=2 build/DisplayMenu.app
```

## Important Constraints

1. **No `SwiftUIMacros` (`@State`, etc.)**: Command Line Tools-only environments may lack `SwiftUIMacros` compiler plugins. Keep the UI in pure AppKit (`DisplayMenuViewController.swift`).
2. **`NSPopover` layout & click behavior**:
   - Do **not** set `translatesAutoresizingMaskIntoConstraints = false` on `DisplayMenuViewController.view`; `NSPopover` requires default autoresizing on the root view.
   - Keep `popover.behavior = .applicationDefined` with explicit `.leftMouseDown`/`.rightMouseDown` monitors so clicking the status bar icon never triggers `.transient` auto-close on `mouseDown`.
3. **Display mode filtering**:
   - Query `CGDisplayCopyAllDisplayModes` with `kCGDisplayShowDuplicateLowResolutionModes` so 1× native panel dimensions are available to identify the 2× Default mode.
   - Do **not** filter out `kDisplayModeNotPresetFlag` (`0x200`); macOS sets that flag on synthesized Retina scaled presets.
4. **Versioning**: Keep `VERSION` and `Resources/Info.plist` (`CFBundleShortVersionString`) in sync.
