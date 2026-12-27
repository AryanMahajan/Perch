# Perch: setup and contributing

For everyone, whether you work by hand or with an AI agent. Agents should read this file before doing anything.

Perch is a macOS notch app in Swift, with no outside dependencies. [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) explains how it works.

# Setup

## 1. Check the Mac

```sh
sw_vers -productVersion   # 27.0 or later
uname -m                  # arm64
swift --version           # Swift 6.2 or later
```

- If `swift` is missing, install Apple's Command Line Tools with `xcode-select --install`. It opens a window that the person has to confirm. Full Xcode isn't needed.
- If macOS is older than 27, stop. Perch won't run, and lowering the version in `Package.swift` won't fix that.

## 2. Get the code

Skip this if you're already in the project folder.

```sh
git clone https://github.com/AryanMahajan/Perch.git
cd Perch
```

## 3. Build and open

```sh
./scripts/build.sh --run
```

This creates `build/Perch.app`, closes any running Perch and opens the new one. The first build takes the longest. Use the script rather than `swift run`, which leaves out the icons and the media helper.

## 4. Check that it works

```sh
pgrep -lx Perch                                          # prints a process number
codesign --verify --deep --strict build/Perch.app        # prints nothing if it's fine
```

Then ask the person to look, since an agent usually can't see the screen:

- There's a bird in the menu bar. Perch has no Dock icon.
- Moving the pointer to the notch opens the panel, and moving away closes it.

## 5. Install it (optional)

Quit Perch from the bird menu, move `build/Perch.app` to Applications and open it there. Turn on **Start at Login** in the bird menu only after moving it. To make a DMG instead, run `./scripts/make-dmg.sh`.

## Permissions

Perch opens without any. macOS asks when a feature first needs one, and only the person should answer. Agents shouldn't change privacy settings themselves. The [README](README.md#permissions) lists what each one is for.

macOS may forget them after a rebuild. [Signing](docs/DEVELOPMENT.md#signing) explains how to avoid that.

## If something goes wrong

| Problem | Try |
|---|---|
| `external macro implementation type 'SwiftUIMacros.StateMacro' could not be found` | The code uses `@State`, which needs full Xcode. Write `State(initialValue:)` as the other views do. |
| The build fails after updating macOS or the tools | Delete the `.build` folder and build again. |
| Perch is running but nothing opens | Check that the pointer reaches the very top of the screen. On a Mac without a notch, aim for the middle of the menu bar. |
| Two Perches appear in search | There's a second copy on the Mac. Keep one. |
| macOS blocks a downloaded copy | System Settings → Privacy & Security → **Open Anyway**. Copies you build yourself aren't blocked. |

If the build still fails, show the full error before changing any code.

# Contributing

There is no test suite yet, so run the app and try what you changed.

## Must follow

These protect the people using Perch. A pull request that breaks one won't be merged.

1. **Never move, change or delete someone's files.** The tray holds references and only offers copies. The converter always writes a new file.
2. **No analytics or accounts, and no network requests except updates.** The update check only talks to GitHub, can be turned off, and never installs without a click. If another feature truly needs the network, open an issue first.
3. **Stay invisible when idle.** Only a running timer or a volume or brightness change may show beside the closed notch. Music may not.
4. **Commands go to the right player or nowhere.** Keep the active-player check described in the development guide.
5. **Ask for permissions only when a feature needs them,** and keep working if the answer is no. Anything that records what people do is off by default.
6. **No secrets or personal data** in code, commits or screenshots.

## Please try to

Use your judgement here. If you have a good reason to do otherwise, say so in the pull request.

- Keep each pull request to one change. For a large feature, open an issue first.
- Avoid new dependencies. Apple's frameworks usually cover it.
- Match the code around you, and write comments that explain why rather than what.
- Keep opening and closing fast and smooth. Do slow work after the panel has opened, and stop it when the tab closes.
- Respect Reduce Motion, and give icon-only buttons an accessibility label.
- If you use a private macOS function, handle it being missing and add it to the table in the development guide.
- Update the docs when behaviour changes.

## Using an AI agent

- You're responsible for what you submit. Read it, run it, and be able to explain it.
- Say what you tested and what you couldn't.
- Agents should ask before installing software, changing system settings, deleting files they didn't create, or pushing.
- Leave AI tools out of commit co-author lines.

## Pull requests

Describe what changed and why, and how you checked it. Add a screenshot or recording if it's visible. The build has to pass.

By contributing, you agree that your work is released under the [MIT license](LICENSE).
