<p align="center"><img src="docs/icon.png" width="128" alt="Perch icon: a white outline of a bird on black"></p>

<h1 align="center">Perch</h1>

<p align="center">Puts the MacBook notch to use: music, files, a focus timer, your clipboard and quick controls.</p>

Move the pointer to the notch and Perch opens. Move away and it closes. When you're not using it, it's invisible.

## Features

| Tab | What it does |
|---|---|
| **Home** | Clock, plus artwork, a progress bar you can drag, and playback buttons for whatever is playing: Spotify, Apple Music, a browser and other apps. Swipe sideways with two fingers to switch between players. |
| **System** | CPU, memory, disk and battery. Volume and brightness sliders. Keep awake, dark mode, mute and lock. |
| **Tray** | Drop files in, then drag them out to another app or AirDrop them. Right-click to convert images and PDFs. |
| **Focus** | A focus and break timer with a to-do list. While it runs, the time left shows beside the closed notch. |
| **Clipboard** | Your last 40 copied texts and images. Click one to copy it again. Off until you turn it on. |

Perch can also replace the macOS volume and brightness pop-up with a small one beside the notch.

## Install

You need macOS 27 and Apple's Command Line Tools with Swift 6.2 or later. Full Xcode isn't needed. If you don't have the tools, run `xcode-select --install`.

```sh
git clone https://github.com/AryanMahajan/Perch.git
cd Perch
./scripts/build.sh --run
```

This creates `build/Perch.app` and opens it. To keep it, move it to your Applications folder.

Perch has no Dock icon. Look for the bird in the menu bar, which has these options:

- **Show Volume and Brightness in Notch**
- **Start at Login**. Turn it on after moving the app to its final place.
- **Quit Perch**

## Using it

**Music**
- Click the artwork to open the app that's playing.
- With two or more players, swipe on the player or click an app icon under the clock.
- macOS only lets Perch control the app that played last. Spotify and Apple Music work at any time. For other apps you'll see an "Open" button until they play again.

**Tray**
- Drag a file up to the notch and the tray opens by itself. Drop it on **AirDrop** to send it straight away.
- Double-click a file to open it. Right-click for Show in Finder, AirDrop, Convert to and Remove.
- Your originals are never moved, changed or deleted. Dragging out always makes a copy.
- Images convert to PNG, JPEG, HEIC or PDF. PDFs convert to one PNG or JPEG per page. New files are saved next to the original.

**Focus**
- Set the length with the 5-minute and 1-minute buttons before you start, from 1 to 120 minutes.
- The break starts by itself. The next focus session waits for you.

## Permissions

Perch works without any of these. macOS asks the first time a feature needs one.

| Permission | Needed for |
|---|---|
| Automation | The dark mode button, and controlling Spotify or Apple Music when they weren't the last to play |
| Accessibility | Showing the volume and brightness keys in the notch |
| Paste from Other Apps | Clipboard history |

Perch makes no network requests. See [Privacy](docs/PRIVACY.md) for what it stores.

## Troubleshooting

**Perch keeps losing its permissions.** macOS ties them to the app's signature, and the default one changes with every build. Remove Perch from the list in System Settings → Privacy & Security and allow it again, or [sign with your own certificate](docs/DEVELOPMENT.md#signing).

**An app won't accept a file from the tray.** Try dragging the same file from Finder. Some apps refuse certain types; WhatsApp, for example, turns down `.md` files.

**The volume or brightness slider is dimmed.** The current output or screen doesn't let apps change it. This is common with HDMI displays. Brightness only works on the Mac's own screen.

**Music doesn't show up.** The app has to share what it's playing with macOS. If it's missing from Now Playing in Control Center, Perch can't see it either.

## Known limits

- Not yet tested with full-screen apps or external displays.
- Some features use private macOS functions, so a macOS update could break them. [Development](docs/DEVELOPMENT.md#private-macos-functions) lists them. For the same reason, Perch can't be sold on the Mac App Store.

## Documentation

- [Development](docs/DEVELOPMENT.md): how the code is organised, building, signing and adding a tab
- [Privacy](docs/PRIVACY.md): what Perch reads and stores

## License

[MIT](LICENSE)
