# Privacy

Perch has no account and no analytics. What you do with it stays on your Mac.

## Network use

Updates are the only thing Perch goes online for:

- Once a day it asks GitHub for the latest version. GitHub sees what any website sees, such as your IP address and that the request came from Perch. Nothing about you or your files is sent.
- If you choose to install an update, it's downloaded from GitHub.

Turn off **Check for Updates Automatically** in the menu bar menu and Perch makes no requests unless you click **Check for Updates**.

## What it stores

| Data | Where | How to remove it |
|---|---|---|
| Tray: file names, locations and references, never the files themselves | `~/Library/Application Support/Perch/tray.json` | **Clear** in the Tray tab |
| To-dos | `~/Library/Application Support/Perch/todos.json` | Delete them in the Focus tab |
| Notes | `~/Library/Application Support/Perch/notes.txt` | Delete the text in the Notes tab |
| Pinned clipboard items, unencrypted | `~/Library/Application Support/Perch/pins.json` | Unpin or remove them in the Clipboard tab |
| Settings: timer lengths, how the tray is sorted, tab order, the shortcut, when it last looked for updates, and which options are on | macOS preferences for `local.perch.app` | `defaults delete local.perch.app` |

## What it reads but doesn't save

- **Clipboard:** only if you turn history on. Up to 40 items are kept in memory and forgotten when you turn it off or quit. Only items you pin are saved. Items that password managers mark as private are skipped, but one that doesn't mark them would be recorded.
- **What's playing:** title, artist, album, artwork and position, only while the Home tab is open.
- **Camera:** only after you click **Turn on camera** in the Mirror tab, and only until that tab closes. The picture is shown and never recorded or saved.
- **Microphone:** only after you click **Check mic**, and only until the Mirror tab closes. Perch reads how loud it is and keeps no sound.
- **Keyboard shortcut:** macOS tells Perch only when the shortcut is pressed. It doesn't see your other keys.
- **Volume and brightness keys:** only if you turn on the notch display. Perch listens for the media keys and doesn't receive ordinary typing.
- **Pointer position:** used to know when you reach the notch.
- **System readings:** CPU, memory, disk and battery, only while the System tab is open. Home also reads the battery levels of the Mac and its Bluetooth accessories while it's open.

## Removing Perch completely

1. Turn off **Start at Login** in the menu bar menu, then quit Perch.
2. Delete `Perch.app`.
3. Delete the folder `~/Library/Application Support/Perch`.
4. Run `defaults delete local.perch.app`.
