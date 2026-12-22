---
name: check
description: Checks that a change to Mast works - build, unit tests, daemon checks, clicks through the real app, pictures of every screen. Use after changing Swift code, scripts or the default settings, and before saying that such a change is done.
---

Build first, then run what the change calls for. Run independent checks at the same time.

| Changed | Run |
|---|---|
| `Sources/MastCore` | everything |
| `Sources/MastDaemon`, `scripts/`, `Resources/blocks.default.json` | `swift test`, `./scripts/test-daemon.sh`, `./scripts/test-app.sh` |
| `Sources/MastApp` | `./scripts/test-app.sh`, render |
| only documents | nothing |

- Build: `./scripts/build.sh`
- Render: `build/mast --render build/screens`; add `--cyrillic` after touching type or layout
- `test-app.sh` covers the screen for a few seconds at a time. Tell the user before starting it.

Look at the pictures of the screens that changed (`build/screens`, `build/live`), not only at the exit codes. Look for: cut or wrapped text, uneven edges, large light areas, more than one yellow button, a color or size that is not in `DESIGN.md`.

If clicks in `test-app.sh` miss after a layout change, correct the points in `Tests/Live/Driver.swift`. Do not loosen a check to make it pass. New behavior gets a check of its own, and the expected count in the script goes up with it.

Report what ran with its numbers, and what was not checked.
