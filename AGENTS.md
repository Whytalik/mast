# Notes for coding agents

## What this is

Mast — a macOS self-control tool: 50/10 work/break timer, site blocking via `/etc/hosts`, and a "night time" that puts listed apps to sleep. A Swift package (SwiftUI in AppKit windows), no Xcode project, no third-party packages. `docs/architecture.md` holds the rules and the reasons, `DESIGN.md` the look. Comments, UI strings, logs and the README are in English only.

## Commands

```
./scripts/build.sh       # swift build both binaries into build/, assemble + ad-hoc sign build/Mast.app
./scripts/test-daemon.sh   # daemon end to end on temporary files, 77 checks, ~40 s
./scripts/test-app.sh      # the real app driven with clicks, 65 checks, ~2 min; covers the screen at times. With names it runs only those: window apps access full
./scripts/build.sh && build/mast --render build/screens   # every screen as a PNG
swift test               # MastCore; needs Xcode, not only the Command Line Tools
./scripts/install.sh     # sudo; copies to /Applications and /Library, (re)loads LaunchDaemon + LaunchAgent
./scripts/uninstall.sh   # sudo; removes everything incl. the /etc/hosts section
./scripts/readme-pictures.sh     # redraw docs/assets from the app; needs ffmpeg
./scripts/update-adult-list.sh   # refresh Resources/adult.txt from StevenBlack/hosts, the most visited ones by Tranco
```

Checking the UI without installing:
- `build/mast --render <folder>` — every screen as a PNG with sample data (the pictures of the README come from here)
- `build/Mast.app/Contents/MacOS/mast --sandbox <folder>` — the real app against one folder that holds `blocks.json` (copy `Resources/blocks.default.json`). For a daemon behind it: `build/blockd --dir <folder> --hosts <folder>/hosts --request <folder>/mast-request.json --result <folder>/mast-result.json --policy-dir <folder>/pol`. Night time in such a daemon stops real apps: keep it off.

Checking the daemon safely (does not touch real files):
- `build/blockd --dry` — prints the resulting hosts file instead of writing it
- `build/blockd --once --dir <tmpdir> --hosts <file> --request <file> --result <file> --policy-dir <folder>` — one cycle against custom paths. Without root the daemon refuses to start unless all five paths are given

App log: `~/Library/Logs/Mast.log`.

## Architecture

Two programs that talk only through files, and a library both use:

- **`Sources/MastCore`** — pure rules, time is passed in: `Config.swift` (the `blocks.json` model and its `sanitized()`), `Schedule.swift` (`inRange`), `NightState.swift`, `HostsFile.swift`, `Board.swift` (events on Overview), `Pauses.swift` (how often blocking may be turned off), `PhoneCode.swift` (codes of the paired phone), `AppSleep.swift`, `CallTracker.swift`, `EyeRest.swift` (when the eye rest banner comes).
- **`Sources/MastApp`** — menu bar agent (`LSUIElement`), a LaunchAgent in every logged-in GUI session. `App/AppDelegate.swift` has the timer, menu, overlays and night handling; `App/AppModel.swift` what the window shows; `DesignSystem/`, `Features/`, `System/`. It never writes root-owned config; it asks the daemon. One instance per user (lock file): launchd starts it with `--background`, a start by hand opens the window.
- **`Sources/MastDaemon`** — root LaunchDaemon, 1-second loop that a request cuts short: requests, `tickNight()` and `tickApps()` every tick (`AppSleep` decides: SIGSTOP for listed apps that are open, SIGCONT later, SIGKILL only within 10 s of an app being opened; `AppGate` gives 60 s when a group closes), `slowCycle()` every 20 ticks (PIN reset expiry, `status.json`, time zone, the `/etc/hosts` section between the `# >>> mast-blocks` / `# <<< mast-blocks` markers including the Private Relay switch, DNS cache, policies for six Chromium browsers in `/Library/Managed Preferences`: `DnsOverHttpsMode=off` and `URLBlocklist` with the closed sites and `adult-popular.txt`, what Mast added is remembered in `policy-sites.json`; `WebsiteFilter` for Firefox, only adult sites, because Firefox reads it at start). `--remove` undoes the hosts section and the policies.

### File-based IPC and state

| Path | Owner | Purpose |
|---|---|---|
| `/Library/Application Support/Mast/blocks.json` | root | the config (groups, free ranges, adult flag and own adult sites, `night`) — schema in `Resources/blocks.default.json` |
| `…/pin.json`, `…/night-state.json` | root, 0600 | PBKDF2 PIN hash + `resetAt`, key of the paired phone; night snooze state |
| `…/status.json`, `…/night.json` | root, 0644 | daemon publishes state for the app to read |
| `/Users/Shared/mast-request.json` → `mast-result.json` | app → daemon | request `{id, op, pin, …}`; reply `{id, ok, error}`. Ops: `check`, `apply`, `setPin`, `removePin`, `forgot`, `cancelReset`, `guardPin`, `nightExtend`, `disable`, `dayOff`, `enable`, `setLimit`, `leaving`, `pairPhone`, `unpairPhone`, `phoneCode`, `phoneReset` |
| `/Users/Shared/mast-state.json` | 0666 | timer/break state and break history shared by all users' app instances (`Shared` class, dates stored as epoch doubles). `seen` = last tick of any active session; on `reload()` the countdown is shifted by the gap, or restarted if the gap ≥ one break (nobody at the Mac = break taken) |

`DaemonClient.send()` in the app writes the request and polls for a result with a matching `id` (20 s timeout). The daemon publishes the state before the slow work (`slowCycle()` can take seconds: DNS cache, preferences service). The daemon validates everything it accepts through `MastConfig.sanitized()` (`validHost`, `validRange`, `protectedApps` it must never touch). A new config field goes into `MastConfig` with a default for older files.

`setupDone` is false only in the default file: nothing is limited until the first launch is finished. A file without the field counts as set up.

Night time is off unless `enabled` is explicitly true. If it is switched on during the night, or the Mac wakes during it, the daemon gives 60 s of grace; a boot during the night gives none.

`disable` turns blocking off for an hour, `dayOff` until 04:00 (`off.json`, published as `offUntil` in `night.json`): no hosts section, no site policies, nothing asleep, and the app starts no breaks; its countdown stands still. A second request during the hour is refused. Afterwards the night and the groups give their usual minute of grace.

A paired phone (`PhoneCode`, TOTP) replaces the 24-hour reset: `phoneCode` spends a code, `phoneReset` with the same code sets a new PIN within 5 minutes. Its mistakes are counted apart from those of the PIN. An administrator can always reset.

The app forgets the entered PIN after 2 minutes without a click or key in its window (`lockIfIdle`), 10 while a phone is being paired. Unblock and Day off are hidden while it is locked.

`Pauses` in MastCore counts them: 3 unblocks a day (`setLimit`, 0 to 5, once a day, valid from the next day) and 5 days off a calendar year. A day begins at 04:00. `enable` ends a pause early without the PIN; the pause stays used.

Eye rest is off by default and belongs to the user alone (`eyeRest`, `eyeEvery`, `eyeSeconds` in the user defaults, no PIN). It is only a reminder: the banner takes no focus and no clicks, and it comes only while breaks run and never during a call, whatever `deferCalls` says. It goes at once when a call, free time, the night or an unblock begins.

Menu bar titles stay as short as "50 min": macOS hides an item that does not fit beside the notch.

Sleeping apps: the daemon publishes their ids as `asleep` in `night.json`, the app hides their windows, and 3 s later the daemon stops them. What sleeps is also in `asleep.json`, so that a restarted daemon can wake it; a stopped daemon wakes everything. On shutdown or logout the app sends `leaving`, and everything wakes for a minute to answer the quit request.

Identifiers: bundle id `app.mast.Mast`, launchd labels `app.mast.agent` / `app.mast.blockd`.

## Rules learned the hard way

- After any change to the interface, render the screens and look at the pictures. `DESIGN.md` says what they must look like.
- No large light area anywhere: a break at night must not light up the room.
- Group names come in any language. Use the system font, and render with `--cyrillic` after touching type.
- Never list a real app in a test: the daemon stops apps by bundle id anywhere on the Mac. Tests use their own stand-in apps (`test.mast.*`).
- `install.sh` started through the system password dialog cannot read the Desktop folder; the `install-local` skill copies the files elsewhere first.

Homebrew: `packaging/mast.rb` builds from source and relies on the `build/ Resources/ scripts/` layout, because `install.sh` resolves paths relative to itself.

## Windows

`windows/` is a program of its own in C# with Avalonia, with the same rules and look: `Core` (the rules of MastCore), `Service` (settings, PIN, hosts, browser rules; the only part with administrator rights), `App` (window, timer, breaks), `Render` (pictures and clicks), `Tests`, `Installer`. It shares `Resources/` with the Mac version. No apps and no night time yet. A rule changed in `MastCore` changes in `Core` too, with the same example in both tests.

- App and service talk over the named pipe `mast`, one line of JSON each way; the app checks that the other end runs in session 0. The service alone reads `C:\ProgramData\Mast`.
- The DNS service of Windows gets slow with 10,000 names in hosts and stops with 80,000. Keep the list near 5,000.
- `Mast.Service --dir … --hosts … --registry … --pipe …` runs it on files and a registry key of its own.
- Most of it builds on a Mac (`dotnet build windows/Render`), but only runs on Windows. `.github/workflows/windows.yml` tests the service, draws every screen (artifact `screens`) and installs, uses and removes the real thing (artifact `installer`).

## Constraints from the README

- Protection is only real if the main account is a standard user; an admin can undo everything with `sudo`.
- Browser DNS-over-HTTPS bypasses `/etc/hosts`: Firefox is handled by `install.sh` (enterprise policy), Chromium browsers by the daemon (forced managed preferences, all users).
