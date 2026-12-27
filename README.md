<p align="center"><img src="docs/icon.png" width="128" alt="Perch icon: a white outline of a bird on black"></p>

<h1 align="center">Perch</h1>

<p align="center">Puts the MacBook notch to use: music, files, a focus timer, your clipboard, notes, a mirror and quick controls.</p>

Move the pointer to the notch and Perch opens. Move away and it closes. When you're not using it, it's invisible.

## Features

| Tab | What it does |
|---|---|
| **Home** | Clock and battery level, including Bluetooth accessories that share theirs, plus artwork, a progress bar you can drag, and playback buttons for whatever is playing: Spotify, Apple Music, a browser and other apps. Swipe sideways with two fingers to switch between players. |
| **System** | CPU, memory, disk and battery. Volume and brightness sliders, and a button to switch between speakers and headphones. Keep awake, dark mode, mute and lock. |
| **Tray** | Drop files in, then drag them out to another app or AirDrop them, one or several at a time. Sort them by name, kind, size or date. Right-click to convert images and PDFs. |
| **Focus** | A focus and break timer with a to-do list. While it runs, the time left shows beside the closed notch. |
| **Clipboard** | Your last 40 copied texts and images. Click one to copy it again, search, or pin the ones you use often. Off until you turn it on. |
| **Notes** | A page for quick notes, saved as you type. |
| **Mirror** | Check how you look and whether your mic hears you before a call. Both start only when you click, and nothing is recorded. |

Perch can also replace the macOS volume and brightness pop-up with a small one beside the notch.

## Install

Perch needs macOS 27 and a Mac with Apple silicon.

### Download

1. Download the `.dmg` from [Releases](https://github.com/AryanMahajan/Perch/releases), open it and drag Perch to Applications.
2. Open Perch. macOS will block it the first time, because it isn't notarized by Apple.
3. Go to System Settings → Privacy & Security, scroll down and click **Open Anyway**.

Only do this if you trust the source. Otherwise, build it yourself.

### Build it yourself

You need Apple's Command Line Tools with Swift 6.2 or later. Full Xcode isn't needed. If you don't have the tools, run `xcode-select --install`.

```sh
git clone https://github.com/AryanMahajan/Perch.git
cd Perch
./scripts/build.sh --run
```

This creates `build/Perch.app` and opens it. To keep it, move it to your Applications folder. To make a DMG instead, run `./scripts/make-dmg.sh`.

### Build it with an AI agent

Open a coding agent that can run commands on your Mac, such as Claude Code, Codex or Cursor, and paste this:

> Clone https://github.com/AryanMahajan/Perch.git, then follow the Setup section of AGENTS.md. Ask me before installing anything.

To change something, describe it in the same chat. [AGENTS.md](AGENTS.md) gives the agent the setup steps and the project's rules.

### After it opens

Perch has no Dock icon. Look for the bird in the menu bar, which has these options:

- **Tabs**. Choose which ones to show.
- **Open with Shortcut**
- **Show Volume and Brightness in Notch**
- **Start at Login**. Turn it on after moving the app to its final place.
- **Check for Updates** and **Check for Updates Automatically**
- **Quit Perch**

## Using it

**Keyboard and tabs**
- Press **⌃⌥P** (Control-Option-P) to open or close Perch from anywhere. Choose another shortcut, or turn it off, in the bird menu.
- Left and right arrows switch tabs, Command-1 to Command-7 jump to one, and Escape closes.
- Right-click a tab to move or hide it. Bring it back under **Tabs** in the bird menu.

**Updates**
- Perch looks for a new version on GitHub once a day. When there is one, a dot appears beside the bird. Open the menu and choose **Update to Perch…** to install it.
- Nothing is installed until you click. Turn off **Check for Updates Automatically** to keep Perch completely offline.
- macOS may ask for permissions again after an update.

**Music**
- Click the artwork to open the app that's playing.
- With two or more players, swipe on the player or click an app icon under the clock.
- macOS only lets Perch control the app that played last. Spotify and Apple Music work at any time. For other apps you'll see an "Open" button until they play again.

**Tray**
- Drag a file up to the notch and the tray opens by itself. Drop it on **AirDrop** to send it straight away.
- To select several files, Command-click them, Shift-click for a range, or drag a rectangle from an empty spot. Then drag any of them to take them all. AirDrop, Convert to and Remove also work on the whole selection.
- **Sort** arranges by date added, name, kind, size or date modified. Scroll to see more files.
- Double-click a file to open it. Right-click for Show in Finder, AirDrop, Convert to and Remove.
- Your originals are never moved, changed or deleted. Dragging out always makes a copy.
- Images convert to PNG, JPEG, HEIC or PDF. PDFs convert to one PNG or JPEG per page. New files are saved next to the original.

**Focus**
- Set the length with the 5-minute and 1-minute buttons before you start, from 1 to 120 minutes.
- The break starts by itself. The next focus session waits for you.

**Clipboard**
- Pinned items stay at the top and are saved on your Mac. The rest is forgotten when Perch quits.

**Mirror**
- Click **Turn on camera**. It turns off when the panel closes, when you change tab, or after 5 minutes.
- Click **Check mic** and speak. The bar shows how loud your Mac's current microphone hears you.
- With more than one camera, choose one at the bottom left of the picture.

## Permissions

Perch works without any of these. macOS asks the first time a feature needs one.

| Permission | Needed for |
|---|---|
| Automation | The dark mode button, and controlling Spotify or Apple Music when they weren't the last to play |
| Accessibility | Showing the volume and brightness keys in the notch |
| Paste from Other Apps | Clipboard history |
| Camera | The mirror |
| Microphone | The mic check |

The only thing Perch uses the internet for is updates, from GitHub, and you can turn that off. See [Privacy](docs/PRIVACY.md) for what it stores.

## Troubleshooting

**Perch keeps losing its permissions.** macOS ties them to the app's signature, and the default one changes with every build. Remove Perch from the list in System Settings → Privacy & Security and allow it again, or [sign with your own certificate](docs/DEVELOPMENT.md#signing).

**An app won't accept a file from the tray.** Try dragging the same file from Finder. Some apps refuse certain types; WhatsApp, for example, turns down `.md` files.

**The volume or brightness slider is dimmed.** The current output or screen doesn't let apps change it. This is common with HDMI displays. Brightness only works on the Mac's own screen.

**Music doesn't show up.** The app has to share what it's playing with macOS. If it's missing from Now Playing in Control Center, Perch can't see it either.

## Known limits

- Video thumbnails from Chrome can look soft, because it only gives macOS a small picture.
- Not yet tested with full-screen apps or external displays.
- Some features use private macOS functions, so a macOS update could break them. [Development](docs/DEVELOPMENT.md#private-macos-functions) lists them. For the same reason, Perch can't be sold on the Mac App Store.

## Contributing

Bug reports, ideas and pull requests are welcome, whether or not you use an AI agent. [AGENTS.md](AGENTS.md) has the setup guide and a short list of rules.

## Documentation

- [Development](docs/DEVELOPMENT.md): how the code is organised, building, signing and adding a tab
- [Privacy](docs/PRIVACY.md): what Perch reads and stores

## License

[MIT](LICENSE)
