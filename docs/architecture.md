# Architecture

## Overview

Mast is two programs. The **app** runs for each logged-in user: menu bar, windows, break screen, night ticket, hiding sleeping apps. The **daemon** runs as root: it owns the settings and the PIN, writes `/etc/hosts` and browser policies, and puts apps to sleep. They talk through files. Everything that can be decided without the system lives in **MastCore**, a library both use.

```
MastApp ──request──▶ MastDaemon ──▶ /etc/hosts, policies, night
   ▲                     │
   └── settings, status ─┘
        both use MastCore
```

## Folders

```
Package.swift
Sources/
  MastCore/        settings model, schedule, night rules, board events, hosts text; no AppKit
  MastApp/
    App/           start, app delegate, timer
    DesignSystem/  colors, type, spacing, own controls
    Features/      Overview, Blocks, Night, Settings, Onboarding, PIN, overlays
    System/        audio, camera, media, shared state, talking to the daemon
  MastDaemon/      main loop, requests, hosts, browser policies, sleeping apps
Tests/
  MastCoreTests/   the daemon is tested by scripts/test-daemon.sh
Resources/         Info.plist, icon, default settings, adult list
scripts/           build, install, uninstall, tests
packaging/         Homebrew formula
docs/
```

## Rules that must not break

- The app never writes settings. It asks, the daemon checks.
- The daemon trusts nothing in `/Users/Shared`: every request is checked for type, size and content.
- `MastCore` imports no interface framework and reads no clock by itself; time is passed in. That is what makes it testable.
- Schedule rules exist once, in `MastCore`.
- A feature does not import another feature. Shared looks go to `DesignSystem`.
- No colors, sizes or fonts outside `DesignSystem`.
- No third-party packages.
- A listed app is never closed while it may hold work. If in doubt, it sleeps.
- Mast builds with the Command Line Tools alone, because Homebrew users build it.

## Why it is built this way

- **Native Swift.** Overlays, sound, camera and power state, and launchd need native code in any stack; Electron or Tauri would only add a second language. The price: macOS only, and drawn controls need their own accessibility work.
- **A package, no Xcode project.** Shared rules exist once and are tested. `build.sh` assembles the app bundle. Xcode is needed only for `swift test`.
- **Files instead of XPC.** XPC protects a privileged service by checking who signed the caller. Mast is signed ad hoc on each Mac, so there is no identity to check. The PIN grants a change, not the caller; without a PIN any program can change the settings. Worth another look with a Developer ID.
- **A code from a phone instead of e-mail.** A person who approves a reset by e-mail needs a server, their address on it, and network requests, which Mast does not make. An authenticator app (TOTP, `PhoneCode`) needs none of it. The app makes up the key and shows it once as a QR code; the daemon keeps it in `pin.json` and never publishes it. Whoever scans the code themselves is not protected, just as with a PIN they chose themselves.
- **An own Homebrew tap, built from source.** A cask needs notarization, which needs a paid membership. The price: a second command after installing.
- **Apps sleep instead of being closed.** Closing costs people unsaved work, whatever the warning. Only refusing to open apps would leave a browser that is open all day usable all night. So the app hides them and the daemon stops them (SIGSTOP). Only an app in its first 10 seconds, which can hold no work, is refused with SIGKILL. A stopped app cannot answer a shutdown, so everything wakes for a minute then.
- **`/etc/hosts` first, browser policies on top.** The hosts file covers every program but has no wildcards. Policies cover subdomains, but only in some browsers and only up to 1,000 entries, and a browser that misses a change takes 15 minutes to notice. Chromium watches only `/Library/Managed Preferences/<user>/<browser>.plist`, where the user is the login name, which can be `root` for a program opened from the Dock. So after each change the daemon announces it the way macOS does for a profile (`_CFPreferencesPostValuesChangedInDomains`) and writes an empty file there, and the browser reads all policies about six seconds later. Restarting `cfprefsd` instead does harm: programs that are open keep the old values until they are restarted. They hold only what is closed at all hours.
- **A short list of adult sites.** It once had 80,000 names. Most were hardly ever visited, some were ordinary sites, and the DNS service of Windows, which a Windows version would depend on, stops answering with that many. So it holds the most visited ones, about 5,000 names with their subdomains, and people add what is missing.
- **Conventional Commits.** The next version and the changelog can be read from the history. A shell hook checks the form, so nothing has to be installed.
