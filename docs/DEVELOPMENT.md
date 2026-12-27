# Development

Perch is a Swift package that uses SwiftUI and AppKit, with no outside dependencies.

## Building

```sh
./scripts/build.sh          # builds build/Perch.app
./scripts/build.sh --run    # also restarts Perch
./scripts/make-dmg.sh       # also packs it into build/Perch-<version>.dmg
PERCH_PIN=1 build/Perch.app/Contents/MacOS/Perch   # keeps the panel open; quit the running copy first
swift scripts/make-icon.swift   # redraws the app and menu bar icons
```

Use the script rather than `swift run`. Perch needs its app bundle for the icons, permissions and media helper.

The project builds with only the Command Line Tools. They don't include the plugin behind `@State`, so views write `private let isHovered = State(initialValue: false)` and use `.wrappedValue`. `@Observable` and `@Environment` work normally.

There is no test suite in the repository yet.

### Signing

The default signature is ad-hoc, so macOS treats each build as a new app and forgets its permissions. To keep them, create a code signing certificate in Keychain Access (Certificate Assistant → Create a Certificate → type: Code Signing) and pass its name:

```sh
PERCH_SIGN_ID="Your Certificate Name" ./scripts/build.sh --run
```

### Releasing

GitHub Actions builds a DMG for every push to `main` and every pull request. Find it under Artifacts on the run's page. To publish a release:

1. Change `CFBundleShortVersionString` in `Resources/Info.plist`, and raise `CFBundleVersion` by one.
2. Commit, then push a matching tag: `git tag v0.2.0 && git push origin v0.2.0`.

The workflow stops if the tag and version differ. The app is signed ad-hoc and isn't notarized, so people have to allow it in System Settings the first time.

## Layout

```
Sources/Perch/
  AppDelegate.swift    Menu bar item
  AppModel.swift       Owns all shared state, and the list of tabs
  Shell/               The notch window: position, opening, closing, shape, tabs
  Modules/             One folder or file per tab
  Levels/              Volume and brightness display beside the closed notch
  Updates/             Update check and installer
  Support/             Shortcut, audio, display, AppleScript and login item helpers
Sources/PerchNowPlaying/   Media helper, loaded by a separate process
Resources/             Info.plist and icons
scripts/               Build and icon scripts
```

## How it works

### The window

`NotchController` owns one borderless panel above the menu bar. The window never changes size; only what's drawn inside it does, which keeps the animation smooth. It ignores the mouse unless the pointer is over the open panel, so it doesn't block the menu bar.

While closed, a global mouse monitor watches for the pointer. While open, the position is checked every 16 ms, because that monitor doesn't report events over Perch's own window. The panel stays open during a drag, while a menu is open and while you're typing a to-do.

`NotchState.live` decides what may show beside the closed notch. Only two things do: a volume or brightness change, and a running timer. Music never does.

### Media players

macOS only shares what's playing with Apple's own programs. `NowPlayingHelper` therefore starts the `perl` that comes with macOS, which loads `libPerchNowPlaying.dylib` from the app bundle. The two exchange one JSON object per line. The helper runs only while Home is visible.

Commands need care. macOS lets this helper control **only the active player**, and quietly gives a command meant for any other player to the active one. So:

1. The active player gets the command through the helper, which checks that it's still active first.
2. Spotify and Apple Music are controlled with AppleScript when they aren't active.
3. Anything else shows an "Open" button.

Keep that check if you change this code. Without it, pausing one app can pause another.

If the helper can't run, Perch falls back to AppleScript for Spotify and Apple Music.

### Files

`TrayStore.items` stays in the order files were added; `arranged` is the sorted order on screen. `TrayGrid` holds the tile positions, which the view and the selection rectangle both use, so change them there.

The tray stores bookmarks, which follow a file when it's moved or renamed. Dragging out only offers a copy, so the receiving app can't move the original. The converter never overwrites: it adds a number if the name is taken.

### Mirror

The camera starts only from a click, never because the panel opened, since the notch is easy to touch by accident. `MirrorView` stops it when it disappears. Keep both if you change this code.

### Updates

`Updater` asks GitHub for the latest release and offers it in the menu. `UpdateInstaller` downloads the DMG, compares its SHA-256 with the one GitHub lists, checks the version, bundle identifier and signature, and swaps the app in one step. Nothing is touched if a check fails.

Builds are signed ad-hoc, so the signature shows that the app is intact, not who made it. Trust rests on the GitHub account that publishes the releases. The release asset has to be named `Perch-<version>.dmg`.

## Adding a tab

1. Create a view and a `PerchModule` with an id, title, SF Symbol, panel size and content. `Modules/HomeModule.swift` is the shortest example.
2. If it has state that should survive the panel closing, add the store to `AppModel`.
3. Add it to `modules` in `AppModel`. `TabLayout` handles the order and hiding. The first half of the visible tabs goes left of the notch and the rest goes right.

A tab's view only exists while it's selected and the panel is open. Do repeating work in `.task`, so it stops when the tab closes.

## Private macOS functions

These have no public equivalent, so a macOS update could break them.

| Used for | Function | If it's missing |
|---|---|---|
| Media players | MediaRemote | Spotify and Apple Music still work through AppleScript |
| Brightness | DisplayServices | The slider is dimmed and the keys go to macOS |
| Lock button | `SACLockScreenImmediate` in login.framework | The button is disabled |
