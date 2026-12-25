# Contributing to Perch

These rules are for everyone, whether you write the code yourself or use an AI agent. Agents should read this file before changing anything.

Perch is a macOS notch app in Swift. [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) explains how it works.

## Build and check

```sh
./scripts/build.sh --run
```

It needs macOS 27 and Swift 6.2 or later. Full Xcode isn't required. There is no test suite yet, so run the app and try what you changed.

## Must follow

These protect the people using Perch. A pull request that breaks one won't be merged.

1. **Never move, change or delete someone's files.** The tray holds references and only offers copies. The converter always writes a new file.
2. **No network requests, analytics or accounts.** If a feature truly needs the network, open an issue first.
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
