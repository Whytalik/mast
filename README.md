<p align="center">
  <img src="docs/assets/readme/icon.png" width="128" alt="Mast icon: a mast with a sail and a yellow rope around it">
</p>

<h1 align="center">Mast</h1>

<p align="center">
  <strong>Decide once, in a calm moment. Mast holds you to it.</strong><br>
  Work breaks, blocked sites and apps, and a quiet night, in one free app for the Mac.<br>
  A first test version for Windows is out.
</p>

<p align="center">
  <a href="#install"><img src="https://img.shields.io/badge/macOS-Install_with_Homebrew-F0C850?style=for-the-badge&labelColor=11161D" height="34" alt="Install on macOS with Homebrew"></a>
  <a href="https://github.com/Whytalik/mast/releases/download/windows-v0.2.0/Mast-Setup-0.2.0.exe"><img src="https://img.shields.io/badge/Windows-Download_test_version-8FAEF5?style=for-the-badge&labelColor=11161D" height="34" alt="Download the test version for Windows"></a>
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#windows-test-version">Windows</a> ·
  <a href="#what-it-does">Features</a> ·
  <a href="#private-by-default">Privacy</a> ·
  <a href="#limits">Limits</a> ·
  <a href="docs/TROUBLESHOOTING.md">Troubleshooting</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <a href="https://github.com/Whytalik/mast/actions/workflows/build.yml"><img src="https://github.com/Whytalik/mast/actions/workflows/build.yml/badge.svg?branch=main" alt="Build status"></a>
  <a href="#what-you-need"><img src="https://img.shields.io/badge/macOS-14.2%2B-black" alt="macOS 14.2 or later"></a>
  <a href="#windows-test-version"><img src="https://img.shields.io/badge/Windows-10%20%7C%2011%20test-8FAEF5" alt="Windows 10 and 11, test version"></a>
  <a href="Package.swift"><img src="https://img.shields.io/badge/Swift-no%20dependencies-F0C850" alt="Swift, no dependencies"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license"></a>
</p>

<p align="center">
  <a href="https://send.monobank.ua/jar/AM9t199bJ1"><img src="https://img.shields.io/badge/%E2%99%A5_Donate-ECC85A?style=for-the-badge&labelColor=ECC85A" height="34" alt="Donate to Mast"></a>
</p>

<p align="center">
  <img src="docs/assets/readme/tour.gif" width="840" alt="The Mast window: the next 24 hours, groups of blocked sites and apps, the night, and the break screen">
</p>

Odysseus had himself tied to the mast before the sirens began to sing. Mast works the same way: you agree on the limits in advance, and a system service keeps them when you would rather not.

| Breaks | Blocks | Night |
|---|---|---|
| The screen is covered for 10 minutes after 50 minutes of work. Calls are never interrupted. | Sites and apps close together, at the hours you choose, for the whole Mac. | Listed apps sleep until morning, with your unsaved work inside. |

## What it does

### Breaks that really happen

<p align="center">
  <img src="docs/assets/readme/break.png" width="760" alt="Break screen: a dark ticket with a countdown, a small exercise and the time to come back">
</p>

- **A covered screen and one small exercise.** Set the length of work and break, and the days of the week. You can postpone twice, by 5 minutes. There is no close button.
- **Never in the middle of a call.** Mast shows that it sees the call, and in which app, and waits as long as it takes, also when you are muted. It is built for Zoom, Teams, Webex, FaceTime, Slack, Discord and calls in the browser.
- **It notices when you were away.** If you have already left the Mac for as long as a break, the countdown starts again.
- **Video and music pause** and go on afterwards.
- **Eye rest, if you want it.** Every 20 minutes a banner reminds you to look far away for a moment. It does not stop you from working.
- **Dark at all hours,** so a late break does not light up the room.

### Sites and apps, closed together

<p align="center">
  <img src="docs/assets/readme/group.png" width="640" alt="An open group with its sites, apps and hours">
</p>

- **One group, one rule.** Put YouTube and the TV app into one group, and they close and open together: during your free time, at hours of their own, or only on some days.
- **The whole Mac at once.** Sites are blocked through `/etc/hosts`, not by a browser extension. For groups that are closed at all hours, a policy in Chrome, Edge, Brave, Vivaldi, Chromium and Arc also covers every subdomain.
- **Apps sleep, they are not closed.** An open app is hidden and stopped with everything in it, unsaved text included, and wakes when its group opens.
- **Adult sites** have one switch, which closes the 540 most popular ones at all hours. Add any that are missing yourself. The best known ones and those you add are also covered with all their subdomains by the browser policy; Firefox needs a restart for that and covers only the best known.

### A quiet night

<p align="center">
  <img src="docs/assets/readme/night.png" width="760" alt="Night settings: hours, evenings and the apps that sleep">
</p>

- **Browsers, chats, games:** you choose the apps, the hours and the evenings. Off until you switch it on.
- **No surprise.** A hint comes 5 minutes before, then a small ticket in the corner counts down the last minute. You can ask for 5 more minutes, twice.
- **Your work stays.** What was open in the evening is there in the morning.

### Always at hand, hard to talk round

<p align="center">
  <img src="docs/assets/readme/menu.png" width="32%" alt="Menu bar panel: time until the break, the call that is going on, and what comes next">
  <img src="docs/assets/readme/ticket.png" width="32%" alt="A ticket in the corner: night in one minute, with a button for 5 more minutes">
  <img src="docs/assets/readme/pin.png" width="32%" alt="PIN pad">
</p>

- **In the menu bar:** the countdown and what comes next, one click away. During a call it says "call" instead of the time.
- **A PIN for the settings.** Give it to someone you trust, and you cannot change the limits on impulse. The settings lock again after 2 minutes without a click. A forgotten PIN resets after 24 hours, long enough for the impulse to pass.
- **Or a code from their phone.** Pair the phone of someone you trust: they scan a QR code with any authenticator app. From then on a forgotten PIN is reset only with the 6 digits their phone shows, and waiting no longer helps. It works without the internet.
- **A way out for an hour.** "Unblock" opens every site and app, also at night, and holds back the breaks. It works three times a day, shows up only after the PIN if there is one, and everything closes again by itself, or earlier with "Block again". Firefox has to be restarted to notice, for adult sites only. Another number, 0 to 5, counts only from the next day.
- **Days off.** Five a year, for holidays: everything is open until 04:00.
- **For a child's Mac,** choose "For someone else" at the first launch. Then only an administrator can reset the PIN, or the phone you pair.

## Install

### macOS

```
brew install whytalik/tap/mast
mast-setup install
```

Homebrew builds Mast on your Mac. The second command puts it in place and asks for an administrator password, because the part that blocks runs as a system service.

Then open Mast. **Nothing is limited until you finish a short setup:** who the Mac is for, which sites close, and what the day looks like.

<p align="center">
  <img src="docs/assets/readme/setup.png" width="760" alt="Second step of the setup: which sites should close, next to a preview of the next 24 hours">
</p>

### Windows (test version)

1. Download **[Mast-Setup-0.2.0.exe](https://github.com/Whytalik/mast/releases/download/windows-v0.2.0/Mast-Setup-0.2.0.exe)** and open it. It needs Windows 10 (2004 or later) or 11, 64-bit, and an administrator password.
2. The file is not signed yet, so Windows says "Windows protected your PC". Choose **More info**, then **Run anyway**.
3. Finish the short setup.

It has the breaks, the blocked sites and the PIN. **Apps and night time are not in it yet,** and it has not been tried on many computers: please [report what does not work](https://github.com/Whytalik/mast/issues/new/choose). To remove it, use **Settings → Apps**. [What it changes on your computer](https://github.com/Whytalik/mast/blob/windows-v0.2.0/windows/README.md)

The rest of this page is about the Mac version.

### Update

```
brew upgrade mast
mast-setup install
```

Your settings stay. Without the second command the old version keeps running.

### Uninstall

```
mast-setup uninstall
brew uninstall mast
```

In this order, because Homebrew alone cannot remove the system service. If you have already removed the package, run `sudo bash "/Library/Application Support/Mast/uninstall.sh"`.

## Private by default

Mast makes no network requests. No account, no analytics, no update check. There is no networking in the code, and there are no third-party packages that could add some.

To notice a call, it looks at which app uses the microphone and whether a camera is on. It never records sound or picture.

<details>
<summary><strong>What it changes on your Mac</strong></summary>

| Where | What |
|---|---|
| `/Applications/Mast.app` | the app, started for every user |
| `/Library/Application Support/Mast/` | the service, your settings, the PIN as a PBKDF2 hash and the key of the paired phone, both readable by root only |
| `/Library/LaunchDaemons/app.mast.blockd.plist`<br>`/Library/LaunchAgents/app.mast.agent.plist` | start at boot and at login |
| `/etc/hosts` | a section between the `mast-blocks` markers. It also turns off iCloud Private Relay, which would let Safari around the blocks |
| `/Library/Managed Preferences/` | policies for Chrome, Edge, Brave, Vivaldi, Chromium and Arc: DNS over HTTPS off, sites closed at all hours blocked with all subdomains |
| `/Library/Preferences/org.mozilla.firefox.plist` | policies for Firefox: DNS over HTTPS off, the best known adult sites blocked with all subdomains |
| `/Users/Shared/mast-*.json` | the timer, and requests from the app to the service |
| `~/Library/Logs/Mast.log` | the log |

`mast-setup uninstall` removes all of it except the logs and each user's own app preferences. Policies and hosts entries that are not from Mast stay as they are.

</details>

## What you need

- macOS 14.2 or later, or Windows for the [test version](#windows-test-version)
- An administrator password for the installation
- Xcode Command Line Tools, which Homebrew needs anyway

## Questions

<details>
<summary><strong>Can I lose work when an app goes to sleep?</strong></summary>

No. The app is stopped, not closed, and goes on where it was. Only its connections drop, so a download in it stops. An app you try to open while it should sleep is refused at once, before there is anything to lose.
</details>

<details>
<summary><strong>Why does it need an administrator password?</strong></summary>

Blocking sites for the whole Mac and stopping apps needs a system service. The password is asked for when you install, update or remove Mast, and to reset a PIN on a Mac set up for someone else or when the paired phone is lost.
</details>

<details>
<summary><strong>Why does my browser say it is managed by an organization?</strong></summary>

Mast sets a browser policy, so that sites cannot get around the blocks. No organization is involved, and the policy goes away when you remove Mast.
</details>

<details>
<summary><strong>Can I just switch it off?</strong></summary>

Without a PIN, yes, in the settings. With a PIN, whoever holds it decides. An administrator can always remove Mast.
</details>

## Limits

What Mast cannot do:

- **An administrator can undo everything.** For real protection, use a standard account every day and leave the administrator password with the person who holds the PIN.
- **A VPN, a proxy or an unlisted browser** may resolve names on its own and get around the blocks.
- **Safari and Firefox, and groups with open hours in any browser,** close your sites with the usual subdomains only (`www`, `m`, `mobile`, `old` and a few more). Add others by hand.
- **Rarely visited adult sites** are not on the list. Add them by hand, under Blocks.
- **The same content at another address** is not blocked until you add that address.
- **All users of the Mac share the limits.**
- **A user can stop their own menu bar app** from the terminal. Breaks end then; closed sites and sleeping apps do not depend on it.
- **A sleeping app loses its connections,** so a download in it stops.
- **An app in full screen** stays in view when it falls asleep, until you switch to another desktop. It does not respond.
- **An app is recognised by its bundle identifier.** A copy with a changed one is not recognised.

## When something misbehaves

[Troubleshooting](docs/TROUBLESHOOTING.md) covers a site that still opens, a browser "managed by your organization", breaks that do not come, and more. If it does not help, [open an issue](https://github.com/Whytalik/mast/issues/new/choose).

## Build it yourself

```
git clone https://github.com/Whytalik/mast.git
cd mast
./scripts/build.sh
./scripts/install.sh
```

No Xcode project, no packages to fetch. To remove it, run `./scripts/uninstall.sh`.

## Documentation

| Document | What is in it |
|---|---|
| [Troubleshooting](docs/TROUBLESHOOTING.md) | Common problems and their fixes |
| [Architecture](docs/architecture.md) | How the parts fit together, the rules, and why it was built this way |
| [Design system](DESIGN.md) | Colors, type, controls and words |
| [Contributing](CONTRIBUTING.md) | Build, tests, commits |
| [Security](SECURITY.md) | How to report a problem privately |

## Support Mast

Mast is free and made by one person.

<a href="https://send.monobank.ua/jar/AM9t199bJ1"><img src="https://img.shields.io/badge/%E2%99%A5_Donate-ECC85A?style=for-the-badge&labelColor=ECC85A" height="34" alt="Donate to Mast"></a>

What helps:

- **[Donate once](https://send.monobank.ua/jar/AM9t199bJ1)**, any amount, by card. The page belongs to monobank, a Ukrainian bank; some foreign cards may be declined.
- **[Star the repository](https://github.com/Whytalik/mast)**, so that others find it.
- **Tell someone** who loses evenings to a feed.
- **[Report a problem](https://github.com/Whytalik/mast/issues/new/choose)** or [send a change](CONTRIBUTING.md).

After a few weeks of use Mast may ask for a star or a donation in a small ticket after a break: every three months at most, never on a Mac set up for someone else, and never again if you say so.

## Acknowledgements

The list of adult sites comes from [StevenBlack/hosts](https://github.com/StevenBlack/hosts) and the lists it merges, the choice of the most visited ones from the [Tranco](https://tranco-list.eu) ranking, see [THIRD_PARTY.md](THIRD_PARTY.md).

## License

[MIT](LICENSE)
