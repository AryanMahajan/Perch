# Privacy

Perch has no account, no analytics and no network code. Everything stays on your Mac.

## What it stores

| Data | Where | How to remove it |
|---|---|---|
| Tray: file names, locations and references, never the files themselves | `~/Library/Application Support/Perch/tray.json` | **Clear** in the Tray tab |
| To-dos | `~/Library/Application Support/Perch/todos.json` | Delete them in the Focus tab |
| Settings: timer lengths, how the tray is sorted, and whether clipboard history and the volume display are on | macOS preferences for `local.perch.app` | `defaults delete local.perch.app` |

## What it reads but doesn't save

- **Clipboard:** only if you turn history on. Up to 40 items are kept in memory and forgotten when you turn it off or quit. Items that password managers mark as private are skipped, but one that doesn't mark them would be recorded.
- **What's playing:** title, artist, album, artwork and position, only while the Home tab is open.
- **Camera:** only after you click **Turn on camera** in the Mirror tab, and only until that tab closes. The picture is shown and never recorded or saved. The microphone is never used.
- **Volume and brightness keys:** only if you turn on the notch display. Perch listens for the media keys and doesn't receive ordinary typing.
- **Pointer position:** used to know when you reach the notch.
- **System readings:** CPU, memory, disk and battery, only while the System tab is open. Home also reads the battery while it's open.

## Removing Perch completely

1. Turn off **Start at Login** in the menu bar menu, then quit Perch.
2. Delete `Perch.app`.
3. Delete the folder `~/Library/Application Support/Perch`.
4. Run `defaults delete local.perch.app`.
