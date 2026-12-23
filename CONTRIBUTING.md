# Contributing

Bug reports and small fixes are welcome. For a new feature, open an issue first.

```
./scripts/build.sh          # needs only the Command Line Tools
swift test                  # needs Xcode
./scripts/test-daemon.sh    # the daemon against temporary files, about 25 seconds
./scripts/test-app.sh       # the real app driven with clicks, about 2 minutes
build/mast --render out     # every screen as a PNG
```

To try the app and the daemon together without touching the system, point both at one folder; `AGENTS.md` has the commands.

CI builds, runs `swift test` and `test-daemon.sh`, and installs the Homebrew formula. `test-app.sh` needs an unlocked screen, so run it yourself after changing the app.

Branch from `develop` and open the pull request into `develop`, not `main`: `main` is the last release.

Before a pull request, read the rules and reasons in [docs/architecture.md](docs/architecture.md), and [DESIGN.md](DESIGN.md) if you change the interface. No third-party packages.

The Windows version is in `windows/`, with a README of its own; GitHub builds and tests it.

## Commits

[Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/). Turn on the hooks once per clone, they check the message and stop personal data:

```
git config core.hooksPath .githooks
```

```
fix(breaks): keep every display covered

Cmd-H hid the break screen, and a display connected during a break was
left open.
```

| Type | For | Version |
|---|---|---|
| `feat` | something new for the people who use Mast | minor |
| `fix` | a bug they could meet | patch |
| `perf` | the same, faster or lighter | patch |
| `refactor` | code changes, behavior does not | – |
| `docs`, `test`, `build`, `ci`, `chore`, `revert` | what the word says; `chore` is the last resort | – |

Scopes, if one fits: `breaks`, `blocks`, `night`, `pin`, `hosts`, `app`, `daemon`, `core`, `ui`, `install`, `git`.

- First line: up to 72 characters, small letter, no full stop, "add" and not "added".
- Body: needed for `feat` and `fix`. What was wrong or missing and why this way; the diff already shows how. Lines up to 72 characters.
- `!` after the type and a `BREAKING CHANGE:` line at the end when older settings or commands stop working.
- An issue: `Fixes #12` at the end.
- One commit, one change. If the first line needs "and", make two commits.
